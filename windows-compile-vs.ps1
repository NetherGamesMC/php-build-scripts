$ErrorActionPreference="Stop"
$ProgressPreference="SilentlyContinue"

# Entries may be "version@git-ref" to build from a ref instead of the php-<version> tag.
# 8.1 is EOL, no tag exists for the CVE-2026-109618/109619 fix
$PHP_VERSIONS=@("8.1.34@1d7dec178a094e6e75b229ce22754045f8c6070a", "8.2.36", "8.3.37", "8.4.28", "8.5.13", "8.6.0")

$PHP_SDK_VER="2.4.0"
$ARCH="x64"

#### NOTE: Tags with "v" prefixes behave weirdly in the GitHub API. They'll be stripped in some places but not others.
#### Use commit hashes to avoid this.

$LIBYAML_VER="0.2.5"
$PTHREAD_W32_VER="3.0.0"
$LEVELDB_MCPE_VER="1c7564468b41610da4f498430e795ca4de0931ff" #release not tagged
$LIBDEFLATE_VER="96836d7d9d10e3e0d53e6edb54eb908514e336c4" #1.24 - see above note about "v" prefixes
$LIBRDKAFKA_VER="2.12.1"
$LIBZSTD_VER="1.5.7"
$LIBGRPC_VER="1.76.0"
$LIBSNAPPY_VER="1.2.2"
$LIBDATACHANNEL_VER="443f6934d9007eb7076ab7825ba330f355fcbead" #v0.24.5 - see above note about "v" prefixes

$PHP_PMMPTHREAD_VER="6.3.1"
$PHP_YAML_VER="a7a3b8680b8fbf0895fd63371a0ffc1305b1a5b8"
$PHP_CHUNKUTILS2_VER="0.3.6"
$PHP_IGBINARY_VER="3.2.16"
$PHP_LEVELDB_VER="0.3.1"
$PHP_CRYPTO_VER="c4ae4bd3aece7f1cceee72199d98d1011595e62e" #release not tagged
$PHP_SNAPPY_VER="0.2.3"
$PHP_RECURSIONGUARD_VER="0.1.1"
$PHP_MORTON_VER="0.1.3"
$PHP_LIBDEFLATE_VER="0.2.2"
$PHP_XXHASH_VER="0.2.1"
$PHP_XDEBUG_VER="3.5.0"
$PHP_ARRAYDEBUG_VER="0.2.2"
$PHP_ENCODING_VER="1.0.1"
$PHP_VANILLAGENERATOR_VER="2.1.7"
$PHP_LIBKAFKA_VER="6.0.4"
$PHP_ZSTD_VER="0.15.2"
$PHP_GRPC_VER="1.76.0"
$PHP_WEBRTC_VER="0.3.1"

$PHP_IGBINARY_VER_PHP85="3.2.17RC1"
$PHP_IGBINARY_VER_PHP86="2b1f5d62e3037b07c2a46499ac32091cdb41fb40"
$PHP_XDEBUG_VER_PHP86="3.6.0alpha1"

function pm-echo {
    param ([string] $message)

    echo "[PocketMine] $message"
    echo "[PocketMine] $message" >> "$log_file"
}

function pm-echo-error {
    param ([string] $message)

    pm-echo "[ERROR] $message"
}

function pm-fatal-error {
    param ([string] $message)

    pm-echo-error $message
    exit 1
}

$library = ""
$library_version = ""
function write-library {
    param ([string] $library, [string] $version)

    Write-Host -NoNewline "[$library $version]"
    $script:library = $library
    $script:library_version = $version
}
function write-status {
    param ([string] $status)

    Write-Host -NoNewline " $status..."
    echo "[$library $library_version] $status..." >> $log_file
}
function write-download {
    write-status "downloading"
}
function write-extracting {
    write-status "extracting"
}
function write-configure {
    write-status "configuring"
}
function write-compile {
    write-status "compiling"
}
function write-install {
    write-status "installing"
}
function write-done {
    echo " done!"
    $script:library = ""
    $script:library_version = ""
}
function write-cached {
    write-status "using cache"
}

$log_file="$pwd\compile.log"
echo "" > "$log_file"
$outpath="$pwd"

pm-echo "PHP compiler for Windows"
date >> "$log_file"

pm-echo "Checking dependencies"

$script_dependencies = @("git", "cmake")
foreach ($dep in $script_dependencies) {
    $depInfo = Get-Command "$dep" -ErrorAction SilentlyContinue
    if ($depInfo -eq $null) {
        pm-fatal-error "$dep is required but can't be found in your PATH"
    } else {
        pm-echo "Found $dep in $($depInfo.Source)"
    }
}



pm-echo "Checking configuration options"

$PHP_VERSION_BASE="auto"
$PHP_VER=""
if ($env:PHP_VERSION_BASE -ne $null) {
    $PHP_VERSION_BASE=$env:PHP_VERSION_BASE
}

$PHP_GIT_REV_OVERRIDE=$env:PHP_GIT_REV

$PHP_DEBUG_BUILD=0
if ($env:PHP_DEBUG_BUILD -eq 1) {
	$PHP_DEBUG_BUILD=1
}

$MSBUILD_CONFIGURATION="RelWithDebInfo"

if ($PHP_DEBUG_BUILD -eq 0) {
    $OUT_PATH_REL="Release"
    $PHP_HAVE_DEBUG="enable-debug-pack"
    pm-echo "Building release binaries with debugging symbols"
} else {
    $OUT_PATH_REL="Debug"
    $PHP_HAVE_DEBUG="enable-debug"

    #I don't like this, but YAML will crash if it's not built with the same target as PHP
    $MSBUILD_CONFIGURATION="Debug"
    pm-echo "Building debug binaries"
}


function php-version-id {
    param ([string] $version)

    $parts = $version.Split(".")

	#TODO: patch is a pain because of suffixes and we don't really need it anyway
    $result = (([int]$parts[0]) * 10000) + (([int]$parts[1]) * 100)
    return $result
}

$PREFERRED_PHP_VERSION_BASE=""
switch ($env:PM_VERSION_MAJOR) {
    5 { $PREFERRED_PHP_VERSION_BASE="8.2" }
    $null { pm-fatal-error "Please specify PocketMine-MP major version by setting the PM_VERSION_MAJOR environment variable" }
    default { pm-fatal-error "PocketMine-MP $PM_VERSION_MAJOR is not supported by this version of the build script" }
}

$PM_VERSION_MAJOR=$env:PM_VERSION_MAJOR
pm-echo "Compiling with configuration for PocketMine-MP $PM_VERSION_MAJOR"

if ($PHP_VERSION_BASE -eq "auto") {
    $PHP_VERSION_BASE=$PREFERRED_PHP_VERSION_BASE
} elseif ($PHP_VERSION_BASE -ne $PREFERRED_PHP_VERSION_BASE) {
    pm-echo "[WARNING] $PHP_VERSION_BASE is not the default for PocketMine-MP $PM_VERSION_MAJOR"
    pm-echo "[WARNING] The build may fail, or you may not be able to use the resulting PHP binary"
}

foreach ($version in $PHP_VERSIONS) {
    if ($version -like "$PHP_VERSION_BASE.*") {
        $PHP_VER=($version -split "@")[0]
        $PHP_GIT_REV="php-$PHP_VER"
        if ($version.Contains("@")) {
            $PHP_GIT_REV=($version -split "@", 2)[1]
        }
        break
    }
}
if ($PHP_VER -eq "") {
    pm-echo-error "Unsupported PHP base version $PHP_VERSION_BASE"
    pm-echo-error "Example inputs: 8.2, 8.3"
    exit 1
}

if ($PHP_GIT_REV_OVERRIDE) {
    $PHP_GIT_REV=$PHP_GIT_REV_OVERRIDE
}

if ($PHP_GIT_REV -ne "php-$PHP_VER") {
    pm-echo "[WARNING] Building PHP $PHP_VER from ref $PHP_GIT_REV instead of the release tag"
}

$PHP_DISPLAY_VER="$PHP_VER"

$CMAKE_TARGET="Visual Studio 17 2022"

$VC_VER=""
$SDL_TOOLSET_FLAG=""
$CMAKE_TOOLSET_FLAG=""

$PHP_VERSION_ID = php-version-id $PHP_VER
if ($PHP_VERSION_ID -ge 80600) {
    $VC_VER="vs18"
    $CMAKE_TARGET="Visual Studio 18 2026"
    $SDK_TOOLSET_FLAG=""
    $CMAKE_TOOLSET_FLAG=""
} elseif ($PHP_VERSION_ID -ge 80400) {
    $VC_VER="vs17"
    $SDK_TOOLSET_FLAG="-s 14.44"
    $CMAKE_TOOLSET_FLAG="-T v143"
} else {
    #technically it's fine to build <8.4 with vs17, but this would make the binaries ABI-incompatible with community prebuilt extensions
    $VC_VER="vs16"
    $SDK_TOOLSET_FLAG="-s=14.29"
    $CMAKE_TOOLSET_FLAG="-T v142"
}

pm-echo "Selected PHP $PHP_VER ($PHP_VERSION_ID), SDK target $VC_VER ($SDK_TOOLSET_FLAG), CMake target $CMAKE_TARGET ($CMAKE_TOOLSET_FLAG)"

if ($PHP_VERSION_ID -ge 80500) {
    $PHP_IGBINARY_VER=$PHP_IGBINARY_VER_PHP85
}
if ($PHP_VERSION_ID -ge 80600) {
    $PHP_IGBINARY_VER=$PHP_IGBINARY_VER_PHP86
    $PHP_XDEBUG_VER=$PHP_XDEBUG_VER_PHP86
}
$PHP_JIT_ENABLE_ARG="no"
if ($PHP_VERSION_ID -ge 80400 -or $env:PHP_JIT_SUPPORT -eq 1) {
    $PHP_JIT_ENABLE_ARG="yes"
}

if ($PHP_JIT_ENABLE_ARG -eq "yes") {
    if ($PHP_VERSION_ID -lt 80400) {
        pm-echo "[WARNING] JIT in versions below PHP 8.4 is highly unstable and not recommended"
    } else {
        pm-echo "[WARNING] JIT in PHP 8.4 has not been tested, use it with caution"
    }
} else {
    pm-echo "JIT support in OPcache won't be compiled"
}

if ($env:SOURCES_PATH -ne $null) {
    $BASE_PATH=$env:SOURCES_PATH
} else {
    $BASE_PATH="C:\pocketmine-php"
}
$PHP_SDK_PATH="$BASE_PATH\php-sdk-binary-tools-$PHP_SDK_VER"
$SOURCES_PATH="$BASE_PATH\php-$PHP_DISPLAY_VER-$($OUT_PATH_REL.ToLower())"

pm-echo "Using path $SOURCES_PATH for PHP build sources"
if (-not (Test-Path "$BASE_PATH")) {
    mkdir "$BASE_PATH" >> $log_file 2>&1
}

if (Test-Path "$pwd\bin") {
    pm-echo "Deleting old binary folder..."
    Remove-Item -Recurse -Force "$pwd\bin" 2>&1
}
if (Test-Path $SOURCES_PATH) {
    pm-echo "Deleting old PHP build workspace $SOURCES_PATH..."
    Remove-Item -Recurse -Force $SOURCES_PATH 2>&1
}
$LIB_BUILD_DIR="$BASE_PATH\deps-build-php-$PHP_VERSION_BASE-$($OUT_PATH_REL.ToLower())"

if (Test-Path "$LIB_BUILD_DIR") {
    pm-echo "Deleting old deps build workspace $LIB_BUILD_DIR..."
    Remove-Item -Recurse -Force "$LIB_BUILD_DIR" >> $log_file 2>&1
}

$download_cache="$pwd\download_cache"
function download-file {
    param ([string] $url, [string] $prefix)

    $cached_filename="$prefix-$($url.Substring($url.LastIndexOf("/") + 1))"
    $cached_path="$download_cache\$cached_filename"

    if (!(Test-Path $download_cache)) {
        mkdir $download_cache >> $log_file 2>&1
    }

    if (Test-Path $cached_path) {
        echo "Cache hit for URL: $url" >> $log_file
    } else {
        echo "Downloading file from $url to $cached_path" >> $log_file
        #download to a tmpfile first, so that we don't leave borked cache entries for later runs
        Invoke-WebRequest -Uri $url -OutFile "$download_cache/.temp" >> $log_file 2>&1
        Move-Item "$download_cache/.temp" $cached_path >> $log_file 2>&1
    }
    if (!(Test-Path $cached_path)) {
        pm-fatal-error "Failed to download file from $url"
    }

    return $cached_path
}

function unzip-file {
    param ([string] $file, [string] $destination)

    #expand-archive doesn't respect script-local ProgressPreference
    #https://github.com/PowerShell/Microsoft.PowerShell.Archive/issues/77
    $oldProgressPref = $global:ProgressPreference
    $global:ProgressPreference = "SilentlyContinue"
    Expand-Archive -Path $file -DestinationPath $destination >> $log_file 2>&1
    $global:ProgressPreference = $oldProgressPref
}


function append-file-utf8 {
    param ([string] $line, [string] $file)

    Out-File -Append -FilePath $file -Encoding utf8 -InputObject $line
}

function create-extension-directories {
    param ([string] $basePath)

    $directories = @(
        "TSRM", "Zend", "Zend\Optimizer", "ext", "ext\bcmath", "ext\bcmath\libbcmath", "ext\bcmath\libbcmath\src",
        "ext\bz2", "ext\calendar", "ext\chunkutils2", "ext\chunkutils2\src", "ext\crypto", "ext\ctype",
        "ext\curl", "ext\date", "ext\date\lib", "ext\dom", "ext\dom\lexbor", "ext\dom\lexbor\selectors-adapted",
        "ext\dom\parentnode", "ext\ext-arraydebug-0.2.1", "ext\ext-encoding-1.0.0", "ext\ext-encoding-1.0.0\classes",
        "ext\ext-libdeflate-0.2.1", "ext\ext-pmmpthread-4aa34a27feaa43adba5f1e93939828d1d7afdefc",
        "ext\ext-pmmpthread-4aa34a27feaa43adba5f1e93939828d1d7afdefc\classes",
        "ext\ext-pmmpthread-4aa34a27feaa43adba5f1e93939828d1d7afdefc\src", "ext\ext-recursionguard-0.1.0",
        "ext\ext-vanillagenerator-2.1.7", "ext\ext-vanillagenerator-2.1.7\lib", "ext\ext-vanillagenerator-2.1.7\lib\biomes",
        "ext\ext-vanillagenerator-2.1.7\lib\chunk", "ext\ext-vanillagenerator-2.1.7\lib\generator",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\biomegrid", "ext\ext-vanillagenerator-2.1.7\lib\generator\ground",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\misc", "ext\ext-vanillagenerator-2.1.7\lib\generator\nether",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\nether\decorators", "ext\ext-vanillagenerator-2.1.7\lib\generator\nether\populators",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\object", "ext\ext-vanillagenerator-2.1.7\lib\generator\object\trees",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\object\trees\defaults", "ext\ext-vanillagenerator-2.1.7\lib\generator\overworld",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\overworld\carver", "ext\ext-vanillagenerator-2.1.7\lib\generator\overworld\decorators",
        "ext\ext-vanillagenerator-2.1.7\lib\generator\overworld\populators", "ext\ext-vanillagenerator-2.1.7\lib\noise",
        "ext\ext-vanillagenerator-2.1.7\lib\noise\octaves", "ext\ext-vanillagenerator-2.1.7\lib\objects",
        "ext\ext-vanillagenerator-2.1.7\lib\objects\blocks", "ext\ext-vanillagenerator-2.1.7\lib\objects\math",
        "ext\ext-vanillagenerator-2.1.7\lib\objects\random", "ext\ext-vanillagenerator-2.1.7\src", "ext\ext-xxhash-0.2.0",
        "ext\ffi", "ext\fileinfo", "ext\fileinfo\libmagic", "ext\filter", "ext\gd", "ext\gd\libgd", "ext\gmp",
        "ext\hash", "ext\hash\murmur", "ext\hash\sha3", "ext\hash\sha3\generic64lc", "ext\iconv",
        "ext\igbinary-8f8b7175c7859f1845bcdee6f7d0baeea7d07cb8", "ext\igbinary-8f8b7175c7859f1845bcdee6f7d0baeea7d07cb8\src",
        "ext\igbinary-8f8b7175c7859f1845bcdee6f7d0baeea7d07cb8\src\php7", "ext\json", "ext\lexbor", "ext\lexbor\lexbor",
        "ext\lexbor\lexbor\core", "ext\lexbor\lexbor\css", "ext\lexbor\lexbor\css\selectors", "ext\lexbor\lexbor\css\syntax",
        "ext\lexbor\lexbor\css\syntax\tokenizer", "ext\lexbor\lexbor\dom", "ext\lexbor\lexbor\dom\interfaces",
        "ext\lexbor\lexbor\encoding", "ext\lexbor\lexbor\html", "ext\lexbor\lexbor\html\interfaces",
        "ext\lexbor\lexbor\html\tokenizer", "ext\lexbor\lexbor\html\tree", "ext\lexbor\lexbor\html\tree\insertion_mode",
        "ext\lexbor\lexbor\ns", "ext\lexbor\lexbor\ports", "ext\lexbor\lexbor\ports\windows_nt",
        "ext\lexbor\lexbor\ports\windows_nt\lexbor", "ext\lexbor\lexbor\ports\windows_nt\lexbor\core",
        "ext\lexbor\lexbor\punycode", "ext\lexbor\lexbor\tag", "ext\lexbor\lexbor\unicode", "ext\lexbor\lexbor\url",
        "ext\libxml", "ext\mbstring", "ext\mbstring\libmbfl", "ext\mbstring\libmbfl\filters", "ext\mbstring\libmbfl\mbfl",
        "ext\mbstring\libmbfl\nls", "ext\morton", "ext\mysqli", "ext\mysqlnd", "ext\opcache", "ext\opcache\jit",
        "ext\opcache\jit\ir", "ext\opcache\jit\tls", "ext\openssl", "ext\pcre", "ext\pcre\pcre2lib", "ext\pdo",
        "ext\pdo_mysql", "ext\pdo_sqlite", "ext\pecl-file_formats-yaml-2.2.5", "ext\phar", "ext\php-ext-zstd-0.15.2",
        "ext\php-leveldb-88071eb1b1eae96af043229104b9d813f7cbe40c", "ext\php-rdkafka-6.0.4", "ext\protobuf",
        "ext\protobuf\third_party", "ext\protobuf\third_party\utf8_range", "ext\random", "ext\reflection",
        "ext\simplexml", "ext\snappy", "ext\sockets", "ext\sodium", "ext\spl", "ext\sqlite3", "ext\standard",
        "ext\standard\libavifinfo", "ext\tokenizer", "ext\uri", "ext\uri\uriparser", "ext\uri\uriparser\src",
        "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b", "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src",
        "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\base", "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\coverage",
        "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\debugger", "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\develop",
        "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\gcstats", "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\lib",
        "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\lib\maps", "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\profiler",
        "ext\xdebug-b8bc9425390ca7745abdc715a359d2f369c1a07b\src\tracing", "ext\xml", "ext\xmlreader", "ext\xmlwriter",
        "ext\zip", "ext\zlib", "main", "main\streams", "sapi", "sapi\cli", "win32"
    )

    foreach ($dir in $directories) {
        $path = Join-Path -Path $basePath -ChildPath $dir
        if (!(Test-Path $path)) {
            try {
                New-Item -Path $path -ItemType Directory -Force >> $log_file 2>&1
            } catch {
                pm-echo-error "Failed to create directory: $path" >> $log_file 2>&1
                pm-echo-error $_.Exception.Message >> $log_file 2>&1
            }
        }
    }
}

function download-sdk {
    write-library "PHP SDK" $PHP_SDK_VER

    if (Test-Path "$PHP_SDK_PATH") {
        write-cached
    } else {
        write-download
        $file = download-file "https://github.com/php/php-sdk-binary-tools/archive/refs/tags/php-sdk-$PHP_SDK_VER.zip" "php-sdk"
        write-extracting
        unzip-file $file $pwd
        Move-Item "php-sdk-binary-tools-php-sdk-$PHP_SDK_VER" $PHP_SDK_PATH
    }
    write-done
}


function sdk-command {
    param ([string] $command, [string] $errorMessage = "")

    New-Item task.bat -Value $command >> $log_file 2>&1
    echo "Running SDK command: $command" >> $log_file
    $wrap = "`"$PHP_SDK_PATH\phpsdk-starter.bat`" -c $VC_VER -a $ARCH $SDK_TOOLSET_FLAG -t task.bat 2>&1"
    echo "SDK wrapper command: $wrap" >> $log_file
    (& cmd.exe /c $wrap) >> $log_file
    $result=$LASTEXITCODE
    if ($result -ne 0) {
        if ($errorMessage -eq "") {
            pm-fatal-error "Error code $result running SDK build command"
        } else {
            pm-fatal-error $errorMessage
        }
    }
    Remove-Item task.bat
}

function download-php-deps {
    write-library "PHP prebuilt deps" "$PHP_VERSION_BASE/$VC_VER"
    write-download
    sdk-command "phpsdk_deps -u -t $VC_VER -b $PHP_VERSION_BASE -a $ARCH -d $DEPS_DIR || exit 1"
    write-done
}

function build-snappy {
    write-library "snappy" $LIBSNAPPY_VER
    write-download
    (& cmd.exe /c "git clone -b $LIBSNAPPY_VER https://github.com/google/snappy snappy 2>&1") >> $log_file
    Push-Location snappy

    (& cmd.exe /c "git submodule update --depth=1 --init 2>&1") >> $log_file

    write-configure
    sdk-command "cmake -GNinja^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DCMAKE_BUILD_TYPE=`"$MSBUILD_CONFIGURATION`"^`
        . || exit 1"

    write-compile
    sdk-command "cmake --build . || exit 1"
    write-install
    sdk-command "cmake -P cmake_install.cmake || exit 1"
    write-done
    Pop-Location
}

function build-grpc {
    write-library "grpc" $LIBGRPC_VER
    write-download
    (& cmd.exe /c "git clone -b v$LIBGRPC_VER --depth=1 https://github.com/grpc/grpc grpc 2>&1") >> $log_file
    Push-Location grpc

    (& cmd.exe /c "git submodule update --depth=1 --init 2>&1") >> $log_file

    write-configure
    sdk-command "cmake -GNinja^
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DCMAKE_BUILD_TYPE=`"$MSBUILD_CONFIGURATION`"^`
        -DZLIB_LIBRARY=`"$DEPS_DIR\lib\zlib_a.lib`"^`
        -DgRPC_BUILD_CSHARP_EXT=OFF^`
        -DgRPC_BUILD_GRPC_CSHARP_PLUGIN=OFF^`
        -DgRPC_BUILD_GRPC_NODE_PLUGIN=OFF^`
        -DgRPC_BUILD_GRPC_OBJECTIVE_C_PLUGIN=OFF^`
        -DgRPC_BUILD_GRPC_PYTHON_PLUGIN=OFF^`
        -DgRPC_BUILD_GRPC_RUBY_PLUGIN=OFF^`
        -DgRPC_SSL_PROVIDER=`"package`"^`
        -DgRPC_ZLIB_PROVIDER=`"package`"^`
        . || exit 1"

    write-compile
    sdk-command "cmake --build . || exit 1"
    write-install
    sdk-command "cmake -P cmake_install.cmake || exit 1"

    Move-Item "third_party\protobuf\php\ext\google\protobuf" "$SOURCES_PATH\ext\protobuf" >> $log_file 2>&1
    Move-Item "third_party\protobuf\third_party" "$SOURCES_PATH\ext\protobuf\third_party" >> $log_file 2>&1

@"
ARG_ENABLE("protobuf", "Enable Protobuf extension", "yes");

if (PHP_PROTOBUF != "no") {
  if (CHECK_LIB("upb_mini_table_lib.lib", "protobuf", PHP_PROTOBUF) &&
      CHECK_LIB("upb_message_lib.lib", "protobuf", PHP_PROTOBUF) &&
      CHECK_LIB("upb_base_lib.lib", "protobuf", PHP_PROTOBUF) &&
      CHECK_LIB("upb_reflection_lib.lib", "protobuf", PHP_PROTOBUF) &&
      CHECK_LIB("upb_wire_lib.lib", "protobuf", PHP_PROTOBUF)) {

    ADD_SOURCES(configure_module_dirname + "/third_party/utf8_range", "utf8_range.c", "PROTOBUF");
    ADD_FLAG("CFLAGS_PROTOBUF", "/I" + configure_module_dirname + "/third_party/utf8_range");
    EXTENSION("protobuf", "arena.c array.c convert.c def.c map.c message.c names.c print_options.c php-upb.c protobuf.c");

    AC_DEFINE('HAVE_PROTOBUF', 1, '');
  } else {
    WARNING("php-grpc not enabled; libraries and headers not found");
  }
}
"@ | Out-File -Encoding ascii -FilePath $SOURCES_PATH\ext\protobuf\config.w32

    write-done
    Pop-Location
}

function build-zstd {
    write-library "zstd" $LIBZSTD_VER
    write-download
    $file = download-file "https://github.com/facebook/zstd/archive/v$LIBZSTD_VER.zip" "zstd"
    write-extracting
    unzip-file $file $pwd
    Move-Item "zstd-$LIBZSTD_VER" libzstd >> $log_file 2>&1
    Push-Location libzstd

    write-configure
    sdk-command "cmake -G `"$CMAKE_TARGET`" -A `"$ARCH`"^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DBUILD_SHARED_LIBS=ON^`
        `"$pwd\build\cmake`" || exit 1"
    write-compile
    sdk-command "msbuild ALL_BUILD.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-install
    sdk-command "msbuild INSTALL.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-done
    Pop-Location
}

function build_rdkafka {
    write-library "librdkafka" $LIBRDKAFKA_VER
    write-download
    $file = download-file "https://github.com/confluentinc/librdkafka/archive/v$LIBRDKAFKA_VER.zip" "librdkafka"
    write-extracting
    unzip-file $file $pwd
    Move-Item "librdkafka-$LIBRDKAFKA_VER" librdkafka >> $log_file 2>&1
    Push-Location librdkafka

    write-configure
    sdk-command "cmake -G `"$CMAKE_TARGET`" -A `"$ARCH`"^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DBUILD_SHARED_LIBS=ON^`
        -DRDKAFKA_BUILD_EXAMPLES=OFF^`
        -DRDKAFKA_BUILD_TESTS=OFF^`
        -DWITH_ZSTD=ON^`
        -DWITH_SSL=ON^`
        -DWITH_CURL=OFF^`
        -DENABLE_LZ4_EXT=OFF^`
        `"$pwd`" || exit 1"

    write-compile
    sdk-command "msbuild ALL_BUILD.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-install
    sdk-command "msbuild INSTALL.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"

    # for no reason, php-rdkafka check for librdkafka and not rdkafka
    # move them to the appropriate location for php-rdkafka compatibility.
    Move-Item "$DEPS_DIR\lib\rdkafka.lib" "$DEPS_DIR\lib\librdkafka.lib" >> $log_file 2>&1
    Move-Item "$DEPS_DIR\lib\rdkafka++.lib" "$DEPS_DIR\lib\librdkafka++.lib" >> $log_file 2>&1

    write-done
    Pop-Location
}

function build-yaml {
    write-library "yaml" $LIBYAML_VER
    write-download
    $file = download-file "https://github.com/yaml/libyaml/archive/$LIBYAML_VER.zip" "yaml"
    write-extracting
    unzip-file $file $pwd
    Move-Item "libyaml-$LIBYAML_VER" libyaml >> $log_file 2>&1
    Push-Location libyaml

    write-configure
    sdk-command "cmake -G `"$CMAKE_TARGET`" $CMAKE_TOOLSET_FLAG^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DBUILD_SHARED_LIBS=ON^`
        -DCMAKE_POLICY_VERSION_MINIMUM=3.5^`
        `"$pwd`" || exit 1"
    write-compile
    sdk-command "msbuild ALL_BUILD.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-install
    sdk-command "msbuild INSTALL.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    Copy-Item "$MSBUILD_CONFIGURATION\yaml.pdb" "$DEPS_DIR\bin" >> $log_file 2>&1
    write-done
    Pop-Location
}

function build-pthreads4w {
    write-library "pthreads4w" $PTHREAD_W32_VER
    write-download
    $file = download-file "https://github.com/pmmp/DependencyMirror/releases/download/mirror/pthreads4w-code-v$PTHREAD_W32_VER.zip" "pthreads4w"
    write-extracting
    unzip-file $file $pwd
    Move-Item "pthreads4w-code-*" pthreads4w >> $log_file 2>&1
    Push-Location pthreads4w

    write-compile
    sdk-command "nmake VC || exit 1"

    write-install
    Copy-Item "pthread.h" "$DEPS_DIR\include" >> $log_file 2>&1
    Copy-Item "sched.h" "$DEPS_DIR\include" >> $log_file 2>&1
    Copy-Item "semaphore.h" "$DEPS_DIR\include" >> $log_file 2>&1
    Copy-Item "_ptw32.h" "$DEPS_DIR\include" >> $log_file 2>&1
    Copy-Item "pthreadVC3.lib" "$DEPS_DIR\lib" >> $log_file 2>&1
    Copy-Item "pthreadVC3.dll" "$DEPS_DIR\bin" >> $log_file 2>&1
    Copy-Item "pthreadVC3.pdb" "$DEPS_DIR\bin" >> $log_file 2>&1
    write-done
    Pop-Location
}

function build-leveldb {
    write-library "leveldb" $LEVELDB_MCPE_VER
    write-download
    $file = download-file "https://github.com/pmmp/leveldb/archive/$LEVELDB_MCPE_VER.zip" "leveldb"
    write-extracting
    unzip-file $file $pwd
    Move-Item leveldb-* leveldb >> $log_file 2>&1
    Push-Location leveldb

    write-configure
    sdk-command "cmake -G `"$CMAKE_TARGET`" $CMAKE_TOOLSET_FLAG^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DBUILD_SHARED_LIBS=ON^`
        -DLEVELDB_BUILD_BENCHMARKS=OFF^`
        -DLEVELDB_BUILD_TESTS=OFF^`
        -DZLIB_LIBRARY=`"$DEPS_DIR\lib\zlib_a.lib`"^`
        `"$pwd`" || exit 1"

    write-compile
    sdk-command "msbuild ALL_BUILD.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-install
    sdk-command "msbuild INSTALL.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    Copy-Item "$MSBUILD_CONFIGURATION\leveldb.pdb" "$DEPS_DIR\bin" >> $log_file 2>&1
    write-done
    Pop-Location
}

function build-libdeflate {
    write-library "libdeflate" $LIBDEFLATE_VER
    write-download
    $file = download-file "https://github.com/ebiggers/libdeflate/archive/$LIBDEFLATE_VER.zip" "libdeflate"
    write-extracting
    unzip-file $file $pwd
    Move-Item libdeflate-* libdeflate >> $log_file 2>&1
    Push-Location libdeflate

    write-configure
    #TODO: not sure why we have arch here but not on other cmake targets
    sdk-command "cmake -G `"$CMAKE_TARGET`" -A `"$ARCH`" $CMAKE_TOOLSET_FLAG^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DLIBDEFLATE_BUILD_GZIP=OFF^`
        -DLIBDEFLATE_BUILD_SHARED_LIB=ON^`
        -DLIBDEFLATE_BUILD_STATIC_LIB=OFF^`
        `"$pwd`" || exit 1"
    write-compile
    sdk-command "msbuild ALL_BUILD.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-install
    sdk-command "msbuild INSTALL.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    Copy-Item "$MSBUILD_CONFIGURATION\deflate.pdb" "$DEPS_DIR\bin" >> $log_file 2>&1
    write-done
    Pop-Location
}

function build-libdatachannel {
    write-library "libdatachannel" $LIBDATACHANNEL_VER
    write-download
    (& cmd.exe /c "git clone https://github.com/paullouisageneau/libdatachannel.git libdatachannel 2>&1") >> $log_file
    Push-Location libdatachannel
    write-status "preparing"
    (& cmd.exe /c "git checkout $LIBDATACHANNEL_VER 2>&1") >> $log_file
    (& cmd.exe /c "git submodule update --init --recursive 2>&1") >> $log_file

    write-configure
    sdk-command "cmake -G `"$CMAKE_TARGET`" -A `"$ARCH`" $CMAKE_TOOLSET_FLAG^`
        -DCMAKE_PREFIX_PATH=`"$DEPS_DIR`"^`
        -DCMAKE_INSTALL_PREFIX=`"$DEPS_DIR`"^`
        -DOPENSSL_ROOT_DIR=`"$DEPS_DIR`"^`
        -DNO_EXAMPLES=ON^`
        -DNO_TESTS=ON^`
        -DNO_MEDIA=ON^`
        `"$pwd`" || exit 1"
    write-compile
    sdk-command "msbuild ALL_BUILD.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    write-install
    sdk-command "msbuild INSTALL.vcxproj /p:Configuration=$MSBUILD_CONFIGURATION /m || exit 1"
    Copy-Item "$MSBUILD_CONFIGURATION\datachannel.pdb" "$DEPS_DIR\bin" >> $log_file 2>&1
    write-done
    Pop-Location
}

function download-php {
    write-library "PHP" $PHP_VER
    write-download

    $file = download-file "https://github.com/php/php-src/archive/$PHP_GIT_REV.zip" "php"
    write-extracting
    unzip-file $file $pwd
    Move-Item php-src-* $SOURCES_PATH >> $log_file 2>&1
    write-done
}

function get-extension-zip {
    param ([string] $name, [string] $version, [string] $url, [string] $extractedName)

    write-library "php-ext $name" $version
    write-download
    $file = download-file $url "php-ext-$name"
    write-extracting
    unzip-file $file $pwd
    write-done
}

function get-github-extension {
    param ([string] $name, [string] $version, [string] $user, [string] $repo, [string] $versionPrefix)
    get-extension-zip $name $version "https://github.com/$user/$repo/archive/$versionPrefix$version.zip" "$repo-$version"
}

function download-php-extensions {
    Push-Location "$SOURCES_PATH\ext" >> $log_file 2>&1
    get-github-extension "pmmpthread" $PHP_PMMPTHREAD_VER "axolotl-pm" "ext-pmmpthread"
    get-github-extension "vanillagenerator"      $PHP_VANILLAGENERATOR_VER      "NetherGamesMC" "ext-vanillagenerator"
    get-github-extension "yaml"                  $PHP_YAML_VER                  "php"      "pecl-file_formats-yaml"
    get-github-extension "chunkutils2"           $PHP_CHUNKUTILS2_VER           "axolotl-pm" "ext-chunkutils2"
    get-github-extension "igbinary"              $PHP_IGBINARY_VER              "igbinary" "igbinary"
    get-github-extension "leveldb"               $PHP_LEVELDB_VER               "axolotl-pm" "php-leveldb"
    get-github-extension "recursionguard"        $PHP_RECURSIONGUARD_VER        "axolotl-pm" "ext-recursionguard"
    get-github-extension "morton"                $PHP_MORTON_VER                "axolotl-pm" "ext-morton"
    get-github-extension "libdeflate"            $PHP_LIBDEFLATE_VER            "axolotl-pm" "ext-libdeflate"
    get-github-extension "xxhash"                $PHP_XXHASH_VER                "axolotl-pm" "ext-xxhash"
    get-github-extension "xdebug"                $PHP_XDEBUG_VER                "xdebug"   "xdebug"
    get-github-extension "arraydebug"            $PHP_ARRAYDEBUG_VER            "axolotl-pm" "ext-arraydebug"
    get-github-extension "encoding"              $PHP_ENCODING_VER              "axolotl-pm" "ext-encoding"
    get-github-extension "rdkafka"               $PHP_LIBKAFKA_VER              "arnaud-lb" "php-rdkafka"
    get-github-extension "zstd"                  $PHP_ZSTD_VER                  "kjdev"     "php-ext-zstd"
    get-github-extension "grpc"                  $PHP_GRPC_VER                  "larryTheCoder" "php-grpc"

    # Vanilla generator depend on this folder, the compiler will not be able
    # to find these dependencies if the folder name were to change
    Move-Item "ext-chunkutils2-$PHP_CHUNKUTILS2_VER" "chunkutils2" -Force
    Move-Item "ext-morton-$PHP_MORTON_VER" "morton" -Force
    get-github-extension "webrtc"                $PHP_WEBRTC_VER                "axolotl-pm" "ext-webrtc"

    write-library "php-ext crypto" $PHP_CRYPTO_VER
    write-download
    (& cmd.exe /c "git clone https://github.com/axolotl-pm/php-crypto.git crypto 2>&1") >> $log_file
    Push-Location crypto
    write-status "preparing"
    (& cmd.exe /c "git checkout $PHP_CRYPTO_VER 2>&1") >> $log_file
    (& cmd.exe /c "git submodule update --init --recursive 2>&1") >> $log_file
    write-done
    Pop-Location

    write-library "php-ext snappy" $PHP_SNAPPY_VER
    write-download
    (& cmd.exe /c "git clone https://github.com/kjdev/php-ext-snappy.git snappy 2>&1") >> $log_file
    Push-Location snappy
    write-status "preparing"
    (& cmd.exe /c "git checkout $PHP_SNAPPY_VER 2>&1") >> $log_file
    (& cmd.exe /c "git submodule update --init --recursive 2>&1") >> $log_file
    Push-Location snappy
    (& cmd.exe /c "git checkout $LIBSNAPPY_VER 2>&1") >> $log_file
    Pop-Location
    write-done
    Pop-Location

    Pop-Location
}

download-sdk

pm-echo "Checking that SDK can find Visual Studio"
#using CMAKE_TARGET for this is a bit meh but it's human readable at least
sdk-command "exit /b 0" "Please install $CMAKE_TARGET"

$DEPS_DIR="$BASE_PATH\deps-php-$PHP_VERSION_BASE-$($OUT_PATH_REL.ToLower())"
#custom libs depend on some standard libs, so prepare these first
#a bit annoying because this part of the build is slow and makes it take longer to find problems
download-php-deps
download-php

$curl_config_w32 = "$SOURCES_PATH\ext\curl\config.w32"
if (Test-Path $curl_config_w32) {
    $brotli_marker = 'brotlidec'
    $curl_content = [System.IO.File]::ReadAllText($curl_config_w32)
    if (-not $curl_content.Contains($brotli_marker)) {
        $brotli_original = 'ADD_FLAG("CFLAGS_CURL", "/D CURL_STATICLIB");'
        $brotli_replacement = @'
ADD_FLAG("CFLAGS_CURL", "/D CURL_STATICLIB");
			if (CHECK_LIB("brotlidec_a.lib;brotlidec.lib", "curl", PHP_CURL) &&
				CHECK_LIB("brotlicommon_a.lib;brotlicommon.lib", "curl", PHP_CURL)) {
				AC_DEFINE('HAVE_CURL_BROTLI', 1, 'Define to 1 if libcurl was built with brotli support.');
			}
'@
        [System.IO.File]::WriteAllText($curl_config_w32, $curl_content.Replace($brotli_original, $brotli_replacement))
        pm-echo "Patched ext/curl/config.w32 to link brotli libs"
    }
}

mkdir $LIB_BUILD_DIR >> $log_file 2>&1
cd $LIB_BUILD_DIR >> $log_file 2>&1

build-snappy
build-grpc
build-zstd
build_rdkafka
build-pthreads4w
build-yaml
#these two both need zlib from the standard deps
build-leveldb
build-libdeflate

build-libdatachannel

cd $BASE_PATH >> $log_file 2>&1

download-php-extensions

cd "$SOURCES_PATH"
write-library "PHP" $PHP_VER
write-configure

sdk-command "buildconf.bat"
sdk-command "configure^`
    --with-mp=auto^`
    --with-prefix=pocketmine-php-bin^`
    --with-php-build=`"$DEPS_DIR`"^`
    --$PHP_HAVE_DEBUG^`
    --disable-all^`
    --disable-cgi^`
    --enable-cli^`
    --enable-zts^`
    --enable-pdo^`
    --enable-arraydebug=shared^`
    --enable-bcmath^`
    --enable-calendar^`
    --enable-chunkutils2=shared^`
    --enable-com-dotnet^`
    --enable-ctype^`
    --enable-encoding=shared^`
    --enable-fileinfo=shared^`
    --enable-filter^`
    --enable-hash^`
    --enable-igbinary=shared^`
    --enable-json^`
    --enable-mbstring^`
    --enable-morton^`
    --enable-opcache^`
    --enable-opcache-jit=$PHP_JIT_ENABLE_ARG^`
    --enable-phar^`
    --enable-vanillagenerator=shared^`
    --enable-zstd^`
    --enable-snappy^`
    --enable-grpc=shared^`
    --enable-protobuf=shared^`
    --enable-recursionguard=shared^`
    --enable-sockets^`
    --enable-tokenizer^`
    --enable-webrtc=shared^`
    --enable-xmlreader^`
    --enable-xmlwriter^`
    --enable-xxhash^`
    --enable-zip^`
    --enable-zlib^`
    --with-bz2=shared^`
    --with-crypto=shared^`
    --with-curl^`
    --with-dom^`
    --with-ffi^`
    --with-gd=shared^`
    --with-gmp^`
    --with-iconv^`
    --with-leveldb=shared^`
    --with-libdatachannel=`"$DEPS_DIR`"^`
    --with-libdeflate=shared^`
    --with-libxml^`
    --with-mysqli=shared^`
    --with-mysqlnd^`
    --with-openssl^`
    --with-pcre-jit^`
    --with-pmmpthread=shared^`
    --with-pmmpthread-sockets^`
    --with-simplexml^`
    --with-sodium^`
    --with-sqlite3=shared^`
    --with-xdebug=shared^`
    --with-xdebug-compression^`
    --with-xml^`
    --with-yaml^`
    --with-rdkafka=shared^`
    --with-pdo-mysql^`
    --with-pdo-sqlite^`
    --without-readline"

if ($PHP_VERSION_ID -ge 80500) {
    # Create all required extension directories, we do this manually because we exceeded Makefile length limit...
    create-extension-directories "$SOURCES_PATH\x64\Release_TS"
    (Get-Content -Path "$SOURCES_PATH\Makefile") -replace "^BUILD_DIRS_SUB=.*", "BUILD_DIRS_SUB=" | Set-Content -Path "$SOURCES_PATH\Makefile"
}

write-compile
sdk-command "nmake"

write-install
sdk-command "nmake snap"

#remove ICU DLLs copied unnecessarily by nmake snap - this needs to be removed if we ever have ext/intl as a dependency
Remove-Item "$SOURCES_PATH\$ARCH\$($OUT_PATH_REL)_TS\php-$PHP_DISPLAY_VER\icu*.dll" >> $log_file 2>&1
#remove enchant dependencies which are unnecessarily copied - this needs to be removed if we ever have ext/enchant as a dependency
Remove-Item "$SOURCES_PATH\$ARCH\$($OUT_PATH_REL)_TS\php-$PHP_DISPLAY_VER\glib-*.dll" >> $log_file 2>&1
Remove-Item "$SOURCES_PATH\$ARCH\$($OUT_PATH_REL)_TS\php-$PHP_DISPLAY_VER\gmodule-*.dll" >> $log_file 2>&1
Remove-Item -Recurse "$SOURCES_PATH\$ARCH\$($OUT_PATH_REL)_TS\php-$PHP_DISPLAY_VER\lib\enchant\" >> $log_file 2>&1

cd $outpath >> $log_file 2>&1
Move-Item -Force "$SOURCES_PATH\$ARCH\$($OUT_PATH_REL)_TS\php-debug-pack-*.zip" $outpath
Remove-Item -Recurse bin -ErrorAction Continue >> $log_file 2>&1
mkdir bin >> $log_file 2>&1
Move-Item "$SOURCES_PATH\$ARCH\$($OUT_PATH_REL)_TS\php-$PHP_DISPLAY_VER" bin\php

mkdir bin\grpc >> $log_file 2>&1
Move-Item "$LIB_BUILD_DIR\grpc\grpc_php_plugin.exe" "bin\grpc\grpc_php_plugin.exe" >> $log_file 2>&1
Move-Item "$LIB_BUILD_DIR\grpc\third_party\protobuf\protoc.exe" "bin\grpc\protoc.exe" >> $log_file 2>&1

$php_exe = "$outpath\bin\php\php.exe"

if (!(Test-Path $php_exe)) {
    pm-fatal-error "Something has gone wrong. php.exe not found"
}
write-status "generating php.ini"

$php_ini="$outpath\bin\php\php.ini"

#all this work to make PS output utf-8/ascii instead of utf-16 :(
Out-File -FilePath $php_ini -Encoding ascii -InputObject ";Custom PocketMine-MP php.ini file"
append-file-utf8 "memory_limit=1024M" $php_ini
append-file-utf8 "display_errors=1" $php_ini
append-file-utf8 "display_startup_errors=1" $php_ini
append-file-utf8 "error_reporting=-1" $php_ini
append-file-utf8 "zend.assertions=-1" $php_ini
append-file-utf8 "extension_dir=ext" $php_ini
append-file-utf8 "extension=php_pmmpthread.dll" $php_ini
append-file-utf8 "extension=php_openssl.dll" $php_ini
append-file-utf8 "extension=php_chunkutils2.dll" $php_ini
append-file-utf8 "extension=php_igbinary.dll" $php_ini
append-file-utf8 "extension=php_leveldb.dll" $php_ini
append-file-utf8 "extension=php_crypto.dll" $php_ini
append-file-utf8 "extension=php_libdeflate.dll" $php_ini
append-file-utf8 "extension=php_encoding.dll" $php_ini
append-file-utf8 "extension=php_webrtc.dll" $php_ini
append-file-utf8 "igbinary.compact_strings=0" $php_ini
if ($PHP_VERSION_ID -lt 80500) {
    append-file-utf8 "zend_extension=php_opcache.dll" $php_ini
}
append-file-utf8 "opcache.enable=1" $php_ini
append-file-utf8 "opcache.enable_cli=1" $php_ini
append-file-utf8 "opcache.save_comments=1" $php_ini
append-file-utf8 "opcache.validate_timestamps=1" $php_ini
append-file-utf8 "opcache.revalidate_freq=0" $php_ini
append-file-utf8 "opcache.file_update_protection=0" $php_ini
append-file-utf8 "opcache.optimization_level=0x7FFEBFFF" $php_ini
append-file-utf8 "opcache.cache_id=PHP_BINARY ;prevent sharing SHM between different binaries - they won't work because of ASLR" $php_ini
append-file-utf8 ";Optional extensions, supplied for plugin use" $php_ini
append-file-utf8 "extension=php_fileinfo.dll" $php_ini
append-file-utf8 "extension=php_gd.dll" $php_ini
append-file-utf8 "extension=php_grpc.dll" $php_ini
append-file-utf8 "extension=php_protobuf.dll" $php_ini
append-file-utf8 "extension=php_vanillagenerator.dll" $php_ini
append-file-utf8 "extension=php_rdkafka.dll" $php_ini
append-file-utf8 "extension=php_mysqli.dll" $php_ini
append-file-utf8 "extension=php_sqlite3.dll" $php_ini
append-file-utf8 ";Optional extensions, supplied for debugging" $php_ini
append-file-utf8 "extension=php_recursionguard.dll" $php_ini
append-file-utf8 "recursionguard.enabled=0 ;disabled due to minor performance impact, only enable this if you need it for debugging" $php_ini
append-file-utf8 ";extension=php_arraydebug.dll" $php_ini
append-file-utf8 "" $php_ini
if ($PHP_JIT_ENABLE_ARG -eq "yes") {
    append-file-utf8 "; ---- ! WARNING ! ----" $php_ini
    append-file-utf8 "; JIT can provide big performance improvements, but it may make your server crash or behave in weird ways. Use it at your own risk." $php_ini
    append-file-utf8 "; See https://www.php.net/manual/en/opcache.configuration.php#ini.opcache.jit for possible options." $php_ini
    append-file-utf8 "opcache.jit=off" $php_ini
    append-file-utf8 "opcache.jit_buffer_size=128M" $php_ini
    append-file-utf8 "" $php_ini
}
append-file-utf8 ";WARNING: When loaded, xdebug 3.2.0 will cause segfaults whenever an uncaught error is thrown, even if xdebug.mode=off. Load it at your own risk." $php_ini
append-file-utf8 ";zend_extension=php_xdebug.dll" $php_ini
append-file-utf8 ";https://xdebug.org/docs/all_settings#mode" $php_ini
append-file-utf8 "xdebug.mode=off" $php_ini
append-file-utf8 "xdebug.start_with_request=yes" $php_ini
append-file-utf8 ";The following overrides allow profiler, gc stats and traces to work correctly in ZTS" $php_ini
append-file-utf8 "xdebug.profiler_output_name=cachegrind.%s.%p.%r" $php_ini
append-file-utf8 "xdebug.gc_stats_output_name=gcstats.%s.%p.%r" $php_ini
append-file-utf8 "xdebug.trace_output_name=trace.%s.%p.%r" $php_ini
write-done
pm-echo "Xdebug is included, but disabled by default. To enable it, change 'xdebug.mode' in your php.ini file."

pm-echo "NOTE: You may need to install VC++ Redistributable for the binaries to work. Download it here: https://aka.ms/vs/16/release/vc_redist.x64.exe"
pm-echo "PHP binary files installed in $outpath\bin"
pm-echo "If the binary doesn't work, please report an issue at https://github.com/pmmp/PHP-Binaries and attach the `"compile.log`" file"
