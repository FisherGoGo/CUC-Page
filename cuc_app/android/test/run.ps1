#requires -Version 7.0
param(
    [Parameter(Mandatory)][ValidatePattern('^emulator-[0-9]{4,5}$')][string]$Serial,
    [string]$Sdk = ($env:ANDROID_HOME ?? $env:ANDROID_SDK_ROOT ?? "$env:LOCALAPPDATA\Android\Sdk"),
    [string]$Studio = ($env:ANDROID_STUDIO_HOME ?? "$env:ProgramFiles\Android\Android Studio"),
    [string]$Libraries
)
$ErrorActionPreference = 'Stop'
$android = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $android
$native = "$android\app\src\main\kotlin\cn\cuchelper\cuc_helper"
$adb = "$Sdk\platform-tools\adb.exe"
$tools = "$Sdk\build-tools\36.0.0"
$platform = "$Sdk\platforms\android-36\android.jar"
$jdk = "$Studio\jbr\bin"
$kotlin = "$Studio\plugins\Kotlin\kotlinc\lib"
$webkit = "$android\app\libs\webkit-1.12.1.aar"

function Invoke-ProbeTool([string]$Binary, [string[]]$Arguments) {
    & $Binary @Arguments
    if ($LASTEXITCODE) { throw "$Binary failed with code $LASTEXITCODE" }
}
function Invoke-ProbeAdb([string[]]$Arguments) {
    Invoke-ProbeTool $adb (@('-s', $Serial) + $Arguments)
}

if ((Invoke-ProbeAdb @('shell','getprop','ro.kernel.qemu')) -ne '1' -and
    (Invoke-ProbeAdb @('shell','getprop','ro.boot.qemu')) -ne '1') {
    throw 'Only an isolated Android emulator is supported.'
}
if ((Invoke-ProbeAdb @('shell','getprop','sys.boot_completed')) -ne '1') {
    throw 'Wait until the emulator has finished booting.'
}
if ((Get-FileHash -LiteralPath $webkit).Hash -ne
    '18A0A51AD129E0C8563F031D46C8A7E61169F56AE84E562A0D75686941262111') {
    throw 'WebKit checksum mismatch'
}
if (-not $Libraries -and (Test-Path -LiteralPath "$root\build\offline-android\libs" -PathType Container)) {
    $Libraries = "$root\build\offline-android\libs"
}
if (-not $Libraries) {
    # Older builds kept their dependencies next to signed.apk.
    $build = Get-ChildItem -LiteralPath "$root\build\offline-android" -Directory |
        Where-Object { Test-Path -LiteralPath "$($_.FullName)\signed.apk" } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $build) { throw 'Supply -Libraries or first run tool/build-android-offline.ps1.' }
    $Libraries = "$($build.FullName)\libs"
}
$deps = @(
    'androidx.annotation-annotation-jvm.jar', 'androidx.collection-collection-jvm.jar',
    'androidx.core-core.jar', 'io.flutter-flutter_embedding_release.jar', 'androidx.tracing-tracing.jar'
) | ForEach-Object { (Get-Item -LiteralPath "$Libraries\$_").FullName }
$sources = @('CampusEndpoint','CampusSites','CampusCache','CampusBrowser','CampusChannel','CampusSession') |
    ForEach-Object { (Get-Item -LiteralPath "$native\$_.kt").FullName }

$id = [Guid]::NewGuid().ToString('N')
$package = "cn.cuchelper.sessioncheck.p$id"
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$target = [IO.Path]::Combine($temp, "cuc-session-$id")
$installed = $false
$prior = $env:CUC_TEST_SIGNING_PASSWORD
New-Item -ItemType Directory -Path $target | Out-Null
try {
    New-Item -ItemType Directory -Path "$target\classes","$target\dex" | Out-Null
    $archive = [IO.Compression.ZipFile]::OpenRead($webkit)
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToFile(
            $archive.GetEntry('classes.jar'), "$target\webkit.jar")
    } finally { $archive.Dispose() }

    $jars = @("$kotlin\kotlin-stdlib.jar","$target\webkit.jar") + $deps
    $cp = (@($platform) + $jars) -join ';'
    Invoke-ProbeTool "$jdk\java.exe" (@(
        '-cp',"$kotlin\*", 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler',
        '-no-stdlib','-no-reflect','-jvm-target','17','-classpath',$cp,
        '-d',"$target\classes","$PSScriptRoot\ProbeActivity.kt"
    ) + $sources)
    Invoke-ProbeTool "$jdk\jar.exe" @('cf',"$target\classes.jar",'-C',"$target\classes",'.')
    Invoke-ProbeTool "$jdk\java.exe" (@(
        '-cp',"$tools\lib\d8.jar",'com.android.tools.r8.D8','--min-api','24','--release',
        '--lib',$platform,'--output',"$target\dex","$target\classes.jar"
    ) + $jars)

    # A random package isolates the WebView, Keystore and no-backup directory for every run.
    $manifest = (Get-Content -Raw -LiteralPath "$PSScriptRoot\AndroidManifest.xml").
        Replace('package="cn.cuchelper.sessioncheck"', "package=""$package""")
    Set-Content -LiteralPath "$target\AndroidManifest.xml" -Value $manifest -Encoding utf8
    Invoke-ProbeTool "$tools\aapt2.exe" @(
        'link','-I',$platform,'--manifest',"$target\AndroidManifest.xml",'--min-sdk-version','24',
        '--target-sdk-version','36','--version-code','1','--version-name','0.1','-o',"$target\base.apk"
    )
    $apk = [IO.Compression.ZipFile]::Open("$target\base.apk", 'Update')
    try {
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $apk, "$target\dex\classes.dex", 'classes.dex') | Out-Null
    } finally { $apk.Dispose() }
    $info = Invoke-ProbeTool "$tools\aapt.exe" @('dump','badging',"$target\base.apk")
    if (($info -match '^uses-permission') -or -not ($info -match "^package: name='$([Regex]::Escape($package))'")) {
        throw 'Expected an isolated test package with no permissions.'
    }

    $env:CUC_TEST_SIGNING_PASSWORD = [Guid]::NewGuid().ToString('N')
    Invoke-ProbeTool "$jdk\keytool.exe" @(
        '-genkeypair','-alias','probe','-keystore',"$target\probe.p12",'-storetype','PKCS12',
        '-storepass:env','CUC_TEST_SIGNING_PASSWORD','-keyalg','RSA','-keysize','2048',
        '-validity','1','-dname','CN=Ephemeral Android Test','-noprompt'
    )
    Invoke-ProbeTool "$jdk\java.exe" @(
        '-jar',"$tools\lib\apksigner.jar",'sign','--ks',"$target\probe.p12",'--ks-key-alias','probe',
        '--ks-pass','env:CUC_TEST_SIGNING_PASSWORD','--v4-signing-enabled','false',
        '--out',"$target\probe.apk","$target\base.apk"
    )
    $env:CUC_TEST_SIGNING_PASSWORD = $prior
    Invoke-ProbeAdb @('install','-t',"$target\probe.apk")
    $installed = $true

    $processes = @()
    foreach ($phase in 1..4) {
        Invoke-ProbeAdb @('shell','am','force-stop',$package)
        Invoke-ProbeAdb @('shell','am','start','-n',"$package/cn.cuchelper.cuc_helper.ProbeActivity",
            '--ei','phase',"$phase")
        $deadline = [DateTime]::UtcNow.AddSeconds(60)
        $finished = $false
        do {
            Start-Sleep -Milliseconds 500
            $lines = @(Invoke-ProbeAdb @('logcat','-d','-s','CucSessionSmoke:I') |
                Where-Object { $_.Contains("$package ") })
            if ($lines -match "FAIL-$phase ") { throw ($lines -match "FAIL-$phase ") }
            $done = ($lines -match "DONE-$phase pid=") | Select-Object -Last 1
            if ($done -match "DONE-$phase pid=(\d+)") {
                if ($processes -contains $Matches[1]) { throw 'Expected a separate process.' }
                $processes += $Matches[1]
                $lines -match "PASS-$phase "
                $done
                $finished = $true
                break
            }
        } while ([DateTime]::UtcNow -lt $deadline)
        if (-not $finished) { throw "No completion signal from phase $phase" }
    }
    Write-Output 'All four isolated session checks passed.'
} finally {
    $env:CUC_TEST_SIGNING_PASSWORD = $prior
    if ($installed) {
        try { Invoke-ProbeAdb @('uninstall',$package) }
        catch { Write-Warning "Could not remove test package $package" }
    }
    $actual = (Resolve-Path -LiteralPath $target).Path
    if ($actual -eq [IO.Path]::Combine($temp, "cuc-session-$id") -and
        [IO.Path]::GetFileName($actual) -eq "cuc-session-$id") {
        Remove-Item -LiteralPath $actual -Recurse -Force
    }
}
