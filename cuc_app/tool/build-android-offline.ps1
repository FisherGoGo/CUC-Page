#requires -Version 7.0
<#
Build Flutter AOT + the native Kotlin Activity
directly from the installed SDKs and cached Android dependencies. No Gradle
distribution or NDK is needed. Use flutter build apk for projects with plugins.
#>
param(
    [string]$Destination = 'preview',
    [string]$Sdk = ($env:ANDROID_HOME ?? $env:ANDROID_SDK_ROOT ?? "$env:LOCALAPPDATA\Android\Sdk"),
    [string]$Studio = ($env:ANDROID_STUDIO_HOME ?? "$env:ProgramFiles\Android\Android Studio"),
    [string]$Flutter = (Split-Path -Parent (Split-Path -Parent (Get-Command flutter.bat).Source)),
    [string]$Cache = ($env:GRADLE_USER_HOME ?? "$env:USERPROFILE\.gradle"),
    [switch]$SmokeTest,
    [switch]$Local
)
$ErrorActionPreference = 'Stop'
$Local = $Local -or $SmokeTest
& "$PSScriptRoot\sign-android.ps1" -Action Check -Studio $Studio -Local:$Local
$root = Split-Path -Parent $PSScriptRoot
$src = "$root\android\app\src\main"
$tools = "$Sdk\build-tools\36.0.0"
$platform = "$Sdk\platforms\android-36\android.jar"
$jdk = "$Studio\jbr\bin"
$kotlin = "$Studio\plugins\Kotlin\kotlinc\lib"
$java = "$jdk\java.exe"
$cacheModules = "$Cache\caches\modules-2\files-2.1"
$webkit = "$root\android\app\libs\webkit-1.12.1.aar"
if ((Get-FileHash -LiteralPath $webkit -Algorithm SHA256).Hash -ne
    '18A0A51AD129E0C8563F031D46C8A7E61169F56AE84E562A0D75686941262111') {
    throw 'AndroidX WebKit 1.12.1 checksum mismatch'
}
$engine = (Get-Content -LiteralPath "$Flutter\bin\cache\engine.stamp" -Raw).Trim()
$abis = [ordered]@{'android-arm'='armeabi-v7a'; 'android-arm64'='arm64-v8a'; 'android-x64'='x86_64'}
$gradle = Get-Content -Raw -LiteralPath "$root\android\app\build.gradle.kts"
if ($gradle -notmatch '(?m)^\s*applicationId\s*=\s*"([a-z0-9._]+)"') { throw 'Missing applicationId' }
$app = $Matches[1]
if ($Local) { $app += '.local' }
$build = "$root\build\offline-android"
# Flutter includes --output and the entry point in its incremental cache key.
$out = "$build\work"

function Invoke-AndroidTool([string]$Binary, [string[]]$Arguments) {
    & $Binary @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Binary failed with code $LASTEXITCODE" }
}

function Get-CachedArtifact([string]$Coordinate) {
    $group, $module, $version = $Coordinate.Split(':')
    $files = @(Get-ChildItem -LiteralPath "$cacheModules\$group\$module\$version" -Recurse -File |
        Where-Object { $_.Extension -in '.aar','.jar' -and $_.BaseName -notmatch '-(sources|javadoc)$' })
    if ($files.Count -ne 1) { throw "Missing or ambiguous Gradle cache entry: $Coordinate" }
    return $files[0].FullName
}

function Copy-ZipEntry([string]$archive, [string]$entry, [string]$target) {
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try { [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($entry), $target) }
    finally { $zip.Dispose() }
}

$pubspec = Get-Content -LiteralPath "$root\pubspec.yaml" -Raw
if ($pubspec -notmatch '(?m)^version:\s*([\d.]+)\+(\d+)') { throw 'Expected a version and build number in pubspec.yaml' }
$versionName, $versionCode = $Matches[1], $Matches[2]

# Pin the native dependencies for Flutter's stock Android embedding.
$deps = @(
    "io.flutter:flutter_embedding_release:1.0.0-$engine",
    'com.getkeepsafe.relinker:relinker:1.4.5','com.google.guava:listenablefuture:1.0',
    'org.jetbrains.kotlinx:kotlinx-coroutines-core-jvm:1.8.1','org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1',
    'androidx.activity:activity:1.9.0','androidx.annotation:annotation-jvm:1.8.1',
    'androidx.annotation:annotation-experimental:1.4.0','androidx.arch.core:core-common:2.2.0',
    'androidx.arch.core:core-runtime:2.2.0','androidx.collection:collection-jvm:1.4.2',
    'androidx.concurrent:concurrent-futures:1.1.0','androidx.core:core:1.13.1','androidx.core:core-ktx:1.13.1',
    'androidx.customview:customview:1.0.0','androidx.exifinterface:exifinterface:1.4.1',
    'androidx.fragment:fragment:1.7.1','androidx.interpolator:interpolator:1.0.0',
    'androidx.loader:loader:1.0.0','androidx.savedstate:savedstate:1.2.1',
    'androidx.startup:startup-runtime:1.1.1','androidx.tracing:tracing:1.2.0',
    'androidx.versionedparcelable:versionedparcelable:1.1.1','androidx.viewpager:viewpager:1.0.0',
    'androidx.window:window:1.2.0','androidx.window:window-java:1.2.0','androidx.window.extensions.core:core:1.0.0'
)
foreach ($module in 'common','common-java8','runtime','process','livedata','livedata-core','viewmodel','viewmodel-savedstate') {
    $deps += "androidx.lifecycle:lifecycle-${module}:2.7.0"
}

function Assert-BuildPath {
    foreach ($path in "$root\build", $build, $out) {
        if ((Test-Path -LiteralPath $path) -and
            ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to use a linked build directory: $path"
        }
    }
}

Assert-BuildPath
if (([IO.Path]::GetFullPath("$root\$Destination") + '\').StartsWith("$out\", [StringComparison]::OrdinalIgnoreCase)) {
    throw "Choose a destination outside the temporary directory: $out"
}
# Never take over an existing directory, including another running build.
New-Item -ItemType Directory -Path $out | Out-Null
Push-Location -LiteralPath $root
try {
    foreach ($dir in 'classes','assets','libs','lib','java','res','dex') {
        New-Item -ItemType Directory -Path "$out\$dir" | Out-Null
    }
    $target = 'lib/main.dart'
    if ($SmokeTest) {
        $target = [IO.Path]::GetRelativePath($root, "$out\smoke.dart")
        Set-Content -LiteralPath "$out\smoke.dart" -Encoding utf8 -Value @'
import 'package:flutter/material.dart';
void main() => runApp(const MaterialApp(home: Center(child: Text('Native Flutter'))));
'@
    }
    $rules = @($abis.Keys | ForEach-Object { "android_aot_bundle_release_$_" })
    Invoke-AndroidTool "$Flutter\bin\flutter.bat" (@(
        '--no-version-check','--suppress-analytics','assemble',
        "--output=$([IO.Path]::GetRelativePath($root, "$out\aot"))", "-dTargetFile=$target",
        '-dTargetPlatform=android', '-dBuildMode=release', '-dMinSdkVersion=24',
        "-dAndroidArchs=$($abis.Keys -join ' ')", '-dTreeShakeIcons=false'
    ) + $rules)
    Copy-Item -LiteralPath "$out\aot\flutter_assets" -Destination "$out\assets" -Recurse
    foreach ($abi in $abis.Values) {
        New-Item -ItemType Directory -Path "$out\lib\$abi" | Out-Null
        $runtime = Get-CachedArtifact "io.flutter:$($abi.Replace('-','_'))_release:1.0.0-$engine"
        Copy-ZipEntry $runtime "lib/$abi/libflutter.so" "$out\lib\$abi\libflutter.so"
        Copy-Item -LiteralPath "$out\aot\$abi\app.so" -Destination "$out\lib\$abi\libapp.so"
    }

    Set-Location -LiteralPath $out
    Copy-Item -LiteralPath "$kotlin\kotlin-stdlib.jar" -Destination 'libs'
    # WebKit 1.12.1 has no runtime resources. Keep the offline path independent of Gradle.
    Copy-ZipEntry $webkit 'classes.jar' "$out\libs\androidx.webkit-webkit.jar"
    Copy-ZipEntry $webkit 'META-INF/androidx/webkit/webkit/LICENSE.txt' "$out\webkit-license.txt"
    $packages = @()
    $overlays = @()
    foreach ($dep in $deps) {
        $file = Get-CachedArtifact $dep
        $name = $dep.Split(':')[0..1] -join '-'
        if ($file.EndsWith('.jar')) {
            Copy-Item -LiteralPath $file -Destination "libs\$name.jar"
            continue
        }
        $aar = "$out\res\$name"
        [IO.Compression.ZipFile]::ExtractToDirectory($file, $aar)
        Copy-Item -LiteralPath "$aar\classes.jar" -Destination "libs\$name.jar"
        $packages += ([xml](Get-Content -Raw -LiteralPath "$aar\AndroidManifest.xml")).manifest.package
        if (Test-Path -LiteralPath "$aar\res") {
            Invoke-AndroidTool "$tools\aapt2.exe" @('compile','--dir',"$aar\res",'-o',"res\$name.zip")
            $overlays += @('-R',"res\$name.zip")
        }
    }

    $manifest = (Get-Content -LiteralPath "$src\AndroidManifest.xml" -Raw).
        Replace('<manifest ', ('<manifest package="' + $app + '" ')).
        Replace('${applicationName}', 'android.app.Application')
    Set-Content -LiteralPath "$out\AndroidManifest.xml" -Value $manifest -Encoding utf8
    Invoke-AndroidTool "$tools\aapt2.exe" @('compile','--dir',"$src\res",'-o','app-res.zip')
    Invoke-AndroidTool "$tools\aapt2.exe" (@('link','-I',$platform,'--manifest','AndroidManifest.xml',
        '--min-sdk-version','24','--target-sdk-version','36','--version-code',$versionCode,
        '--version-name',$versionName,'--java','java','--extra-packages',($packages -join ':'),
        '--auto-add-overlay','-o','base.apk') + $overlays + @('-R','app-res.zip'))

    $jars = @(Get-ChildItem -LiteralPath 'libs' -Filter '*.jar' | ForEach-Object { "libs\$($_.Name)" })
    $cp = (@($platform) + $jars) -join ';'
    $javaSources = @(Get-ChildItem -LiteralPath 'java',"$src\java" -Recurse -Filter '*.java' |
        ForEach-Object { $_.FullName })
    Invoke-AndroidTool "$jdk\javac.exe" (@('-encoding','UTF-8','-proc:none','-classpath',$cp,
        '--release','17','-d','classes') + $javaSources)
    Invoke-AndroidTool $java @('-cp',"$kotlin\*", 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler',
        '-no-stdlib','-no-reflect','-jvm-target','17','-classpath',"$cp;classes",
        '-d','classes',"$src\kotlin")
    Invoke-AndroidTool "$jdk\jar.exe" @('cf','app.jar','-C','classes','.')
    Invoke-AndroidTool $java (@('-cp',"$tools\lib\d8.jar",'com.android.tools.r8.D8',
        '--min-api','24','--release','--lib',$platform,'--output','dex','app.jar') + $jars)

    $archive = [IO.Compression.ZipFile]::Open("$out\base.apk", 'Update')
    try {
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, "$out\webkit-license.txt",
            'META-INF/androidx/webkit/webkit/LICENSE.txt') | Out-Null
        # Windows aapt2 -A emits backslashes for nested paths. Flutter asset lookup
        # requires forward slashes even when building the package on Windows.
        foreach ($file in Get-ChildItem -LiteralPath 'dex','lib','assets' -Recurse -File) {
            $entry = [IO.Path]::GetRelativePath($out,$file.FullName).Replace('\','/') -replace '^dex/', ''
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $entry) | Out-Null
        }
        $coroutines = [IO.Compression.ZipFile]::OpenRead("$out\libs\org.jetbrains.kotlinx-kotlinx-coroutines-android.jar")
        try {
            foreach ($service in $coroutines.Entries | Where-Object { $_.FullName -like 'META-INF/services/*' -and $_.Length }) {
                $source = $service.Open()
                $targetStream = $archive.CreateEntry($service.FullName).Open()
                try { $source.CopyTo($targetStream) }
                finally { $source.Dispose(); $targetStream.Dispose() }
            }
        } finally { $coroutines.Dispose() }
    } finally { $archive.Dispose() }
    Invoke-AndroidTool "$tools\zipalign.exe" @('-P','16','4','base.apk','aligned.apk')
    # Keep signing secrets out of the repository, command line and build logs.
    & "$PSScriptRoot\sign-android.ps1" -Action Sign -Studio $Studio -Sdk $Sdk -Local:$Local -Source 'aligned.apk' -Output 'signed.apk'
    $signer = "$tools\lib\apksigner.jar"
    Invoke-AndroidTool $java @('-jar',$signer,'verify','--verbose','signed.apk')
    Invoke-AndroidTool "$tools\zipalign.exe" @('-c','-P','16','4','signed.apk')
    $info = Invoke-AndroidTool "$tools\aapt.exe" @('dump','badging','signed.apk')
    $info | Select-String '^(package:|sdkVersion:|targetSdkVersion:|launchable-activity:|native-code:|application:)'
    $permissions = @($info -match '^uses-permission')
    if (-not ($info -match "^package: name='$([Regex]::Escape($app))' versionCode='$versionCode' versionName='$([Regex]::Escape($versionName))'") -or
        -not ($info -match "^launchable-activity: name='cn\.cuchelper\.cuc_helper\.MainActivity'") -or
        $permissions.Count -ne 1 -or
        $permissions[0] -notmatch "^uses-permission: name='android\.permission\.INTERNET'\s*$") {
        throw 'Unexpected app manifest'
    }
    $signed = [IO.Compression.ZipFile]::OpenRead("$out\signed.apk")
    try {
        if (-not $signed.GetEntry('assets/flutter_assets/AssetManifest.bin') -or
            -not $signed.GetEntry('assets/flutter_assets/fonts/MaterialIcons-Regular.otf') -or
            ($signed.Entries.FullName -match '\\')) { throw 'Malformed Flutter assets' }
        foreach ($abi in $abis.Values) {
            if (-not ($signed.GetEntry("lib/$abi/libflutter.so") -and $signed.GetEntry("lib/$abi/libapp.so"))) {
                throw "Missing native libraries for $abi"
            }
        }
    } finally { $signed.Dispose() }
    if ($SmokeTest) {
        Copy-Item -LiteralPath "$out\signed.apk" -Destination "$build\smoke.apk"
        Write-Output "Test build only: $build\smoke.apk"
    } else {
        New-Item -ItemType Directory -Path "$root\$Destination" -Force | Out-Null
        Copy-Item -LiteralPath "$out\signed.apk" -Destination "$root\$Destination\CUC-Page.apk"
        Write-Output "$root\$Destination\CUC-Page.apk"
        & "$PSScriptRoot\package-arm64.ps1" -BuildDirectory $out -Destination $Destination -Sdk $Sdk -Studio $Studio -Local:$Local
    }
    # Session tests need the JARs after packaging, not the temporary APKs.
    New-Item -ItemType Directory -Path "$build\libs" -Force | Out-Null
    Get-ChildItem -LiteralPath "$out\libs" -File -Filter '*.jar' | Copy-Item -Destination "$build\libs"
} finally {
    Pop-Location
    Assert-BuildPath
    if ((Resolve-Path -LiteralPath $out).Path -eq "$root\build\offline-android\work") {
        Remove-Item -LiteralPath $out -Recurse -Force
    }
}
