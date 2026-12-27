#requires -Version 7.0
param(
    [string]$Destination = 'preview',
    [Parameter(Mandatory)][string]$BuildDirectory,
    [switch]$Local,
    [string]$Sdk = ($env:ANDROID_HOME ?? $env:ANDROID_SDK_ROOT ?? "$env:LOCALAPPDATA\Android\Sdk"),
    [string]$Studio = ($env:ANDROID_STUDIO_HOME ?? "$env:ProgramFiles\Android\Android Studio")
)
$ErrorActionPreference = 'Stop'
$BuildDirectory = (Resolve-Path -LiteralPath $BuildDirectory).Path
$root = Split-Path -Parent $PSScriptRoot
$tools = "$Sdk\build-tools\36.0.0"
$java = "$Studio\jbr\bin\java.exe"
$signer = "$tools\lib\apksigner.jar"
if ((Get-FileHash -LiteralPath "$root\$Destination\CUC-Page.apk").Hash -ne
    (Get-FileHash -LiteralPath "$BuildDirectory\signed.apk").Hash) {
    throw 'The preview APK is not from this build'
}
Push-Location -LiteralPath $BuildDirectory
try {
    # Work on an unsigned copy, keeping the universal APK byte-identical.
    Copy-Item -LiteralPath 'base.apk' -Destination 'arm64-only.apk'
    $zip = [IO.Compression.ZipFile]::Open("$BuildDirectory\arm64-only.apk", 'Update')
    try {
        foreach ($entry in @($zip.Entries | Where-Object { $_.FullName -match '^lib/(x86_64|armeabi-v7a)/' })) {
            $entry.Delete()
        }
    } finally { $zip.Dispose() }
    & "$tools\zipalign.exe" -f -P 16 4 arm64-only.apk arm64-aligned.apk
    if ($LASTEXITCODE) { throw 'Alignment failed' }
    & "$PSScriptRoot\sign-android.ps1" -Action Sign -Studio $Studio -Sdk $Sdk -Local:$Local -Source 'arm64-aligned.apk' -Output 'arm64-signed.apk'
    & $java -jar $signer verify --verbose arm64-signed.apk
    if ($LASTEXITCODE) { throw 'Signature verification failed' }
    & "$tools\zipalign.exe" -c -P 16 4 arm64-signed.apk
    if ($LASTEXITCODE) { throw 'ARM64 alignment verification failed' }
    $info = & "$tools\aapt.exe" dump badging arm64-signed.apk
    $info | Select-String '^(package:|native-code:|application:)'
    $permissions = @($info -match '^uses-permission')
    if ($LASTEXITCODE -or -not ($info -match "^native-code: 'arm64-v8a'\s*$") -or
        $permissions.Count -ne 1 -or
        $permissions[0] -notmatch "^uses-permission: name='android\.permission\.INTERNET'\s*$") {
        throw 'Unexpected ARM64 contents'
    }
    Copy-Item -LiteralPath 'arm64-signed.apk' -Destination "$root\$Destination\CUC-Page-arm64.apk"
    Write-Output "$root\$Destination\CUC-Page-arm64.apk"
} finally { Pop-Location }
