#requires -Version 7.0
# Keep the release keystore out of the checkout. Only the JDK process that
# needs a password receives it. Never pass a password as a command argument.
using namespace System.IO
using namespace System.Security.Cryptography

param(
    [ValidateSet('Check', 'Initialize', 'Sign', 'Export', 'Restore')]
    [string]$Action = 'Check',
    [string]$Studio = ($env:ANDROID_STUDIO_HOME ?? "$env:ProgramFiles\Android\Android Studio"),
    [string]$Sdk = ($env:ANDROID_HOME ?? $env:ANDROID_SDK_ROOT ?? "$env:LOCALAPPDATA\Android\Sdk"),
    [switch]$Local,
    [string]$Source,
    [string]$Output,
    [string]$Backup,
    [System.Security.SecureString]$BackupPassword
)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'The signing store uses Windows DPAPI.' }
$identity = 'io.github.fishergogo.cucpage'
$expected = '26B17E6E44EDF40CE95F4E8032BAADB0FB4A54A902C8F9807FFB8F0D777FE499'
if ($Local) {
    $identity += '.local'
    $expected = ''
}
$folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "CUC-Page\Signing\$identity"
$key = Join-Path $folder 'release.p12'
$secretFile = Join-Path $folder 'password.dpapi'
$aliasName = 'cuc-page'
$jdk = Join-Path $Studio 'jbr\bin'
$signer = Join-Path $Sdk 'build-tools\36.0.0\lib\apksigner.jar'

function Invoke-SigningTool([string]$Program, [string[]]$Arguments, [string]$Password, [string]$NewPassword) {
    $start = [Diagnostics.ProcessStartInfo]::new((Join-Path $jdk $Program))
    $start.WorkingDirectory = $PWD.Path
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($arg in $Arguments) { $start.ArgumentList.Add($arg) }
    $start.Environment['CUC_SIGN_INPUT'] = $Password
    if ($NewPassword) { $start.Environment['CUC_SIGN_OUTPUT'] = $NewPassword }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $process.StandardInput.Close()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $null = $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode) {
            throw "$Program failed ($($process.ExitCode)). Check the keystore, password and build tools."
        }
        $stdout.GetAwaiter().GetResult()
    } finally {
        $start.Environment.Remove('CUC_SIGN_INPUT') | Out-Null
        $start.Environment.Remove('CUC_SIGN_OUTPUT') | Out-Null
        $process.Dispose()
    }
}

function Get-SignerDigest([string]$File, [string]$Password) {
    $certificate = Invoke-SigningTool 'keytool.exe' @(
        '-exportcert', '-rfc', '-keystore', $File, '-alias', $aliasName, '-storepass:env', 'CUC_SIGN_INPUT'
    ) $Password
    if ($certificate -notmatch '(?s)-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----') {
        throw 'Missing signing certificate.'
    }
    $der = [Convert]::FromBase64String($Matches[1])
    $digest = [Convert]::ToHexString([SHA256]::HashData($der))
    if ($expected -and $digest -ne $expected) { throw 'Wrong Android signing certificate. Restore the original backup.' }
    return $digest
}

function Copy-SigningStore([string]$From, [string]$To, [string]$Pass, [string]$NewPass) {
    if (Test-Path -LiteralPath $To) { throw 'Refusing to overwrite an existing keystore.' }
    $before = Get-SignerDigest $From $Pass
    $null = Invoke-SigningTool 'keytool.exe' @(
        '-importkeystore', '-noprompt', '-srckeystore', $From, '-srcstoretype', 'PKCS12',
        '-srcalias', $aliasName, '-srcstorepass:env', 'CUC_SIGN_INPUT', '-destkeystore', $To,
        '-deststoretype', 'PKCS12', '-deststorepass:env', 'CUC_SIGN_OUTPUT', '-destkeypass:env', 'CUC_SIGN_OUTPUT'
    ) $Pass $NewPass
    if ((Get-SignerDigest $To $NewPass) -ne $before) { throw 'Certificate mismatch after transfer.' }
}

if ($Action -in 'Export', 'Restore') {
    if (-not $Backup -or [Path]::GetExtension($Backup) -ne '.p12') { throw 'Specify -Backup with a .p12 path.' }
    $Backup = [Path]::GetFullPath($Backup, $PWD.Path)
    $checkout = [Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')) + '\'
    if ($Backup.StartsWith($checkout, [StringComparison]::OrdinalIgnoreCase)) { throw 'Keep backups outside the repository.' }
    if ($Action -eq 'Export' -and (Test-Path -LiteralPath $Backup)) { throw 'Select an unused backup filename.' }
    if ($Action -eq 'Restore' -and -not [File]::Exists($Backup)) { throw 'Backup not found.' }
}
if ($Action -in 'Initialize', 'Restore' -and (Test-Path -LiteralPath $folder)) {
    throw 'Signing directory already exists. No key was replaced.'
}
if ($Action -eq 'Initialize' -and -not $Local) { throw 'Use Restore for an existing release identity.' }

try {
    if ($Action -in 'Export', 'Restore') {
        if (-not $BackupPassword) {
            $BackupPassword = Read-Host '备份口令（至少 16 位英文字母、数字或符号）' -AsSecureString
            if ($Action -eq 'Export') {
                $confirm = Read-Host '再次输入备份口令' -AsSecureString
                if ([Net.NetworkCredential]::new('', $confirm).Password -cne
                    [Net.NetworkCredential]::new('', $BackupPassword).Password) { throw 'Backup passwords do not match.' }
            }
        }
        $portable = [Net.NetworkCredential]::new('', $BackupPassword).Password
        if ($portable -cnotmatch '^[!-~]{16,}$') { throw 'Use at least 16 printable ASCII characters without spaces.' }
    }
    if ($Action -in 'Initialize', 'Restore') {
        $temporary = "$folder-$([Guid]::NewGuid().ToString('N'))"
        $null = [Directory]::CreateDirectory($temporary)
        $newKey = Join-Path $temporary 'release.p12'
        $password = [Convert]::ToHexString([RandomNumberGenerator]::GetBytes(32))
        if ($Action -eq 'Initialize') {
            $null = Invoke-SigningTool 'keytool.exe' @(
                '-genkeypair', '-keystore', $newKey, '-storetype', 'PKCS12', '-storepass:env', 'CUC_SIGN_INPUT',
                '-alias', $aliasName, '-keyalg', 'RSA', '-keysize', '3072', '-sigalg', 'SHA256withRSA',
                '-validity', '14610', '-dname', "CN=$identity", '-noprompt'
            ) $password
        } else {
            Copy-SigningStore $Backup $newKey $portable $password
        }
        $null = Get-SignerDigest $newKey $password
        $wrapped = [ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($password), $null, 'CurrentUser')
        [File]::WriteAllBytes((Join-Path $temporary 'password.dpapi'), $wrapped)
        [Directory]::Move($temporary, $folder)
    }
    if (-not [File]::Exists($key) -or -not [File]::Exists($secretFile)) {
        throw "Missing $identity signing material. Restore a backup or use -Local with a separate development key."
    }
    $password = [Text.Encoding]::UTF8.GetString([ProtectedData]::Unprotect(
        [File]::ReadAllBytes($secretFile), $null, 'CurrentUser'))
    $digest = Get-SignerDigest $key $password
    if ($Action -eq 'Sign') {
        if (-not $Source -or -not $Output) { throw 'Specify -Source and -Output.' }
        $Source = [Path]::GetFullPath($Source, $PWD.Path)
        $Output = [Path]::GetFullPath($Output, $PWD.Path)
        if (-not [File]::Exists($Source) -or (Test-Path -LiteralPath $Output)) {
            throw 'Signing requires an existing APK and a new output file.'
        }
        $package = & "$Sdk\build-tools\36.0.0\aapt.exe" dump badging $Source
        $package = $package[0]
        if ($package -notmatch "^package: name='$([Regex]::Escape($identity))'") { throw 'APK application ID mismatch.' }
        $null = Invoke-SigningTool 'java.exe' @(
            '-jar', $signer, 'sign', '--ks', $key, '--ks-key-alias', $aliasName, '--ks-pass',
            'env:CUC_SIGN_INPUT', '--v4-signing-enabled', 'false', '--out', $Output, $Source
        ) $password
        $verify = & "$jdk\java.exe" -jar $signer verify --print-certs $Output
        if ($LASTEXITCODE -or -not ($verify -match "^Signer #1 certificate SHA-256 digest: $digest\s*$")) {
            throw 'APK signer verification failed.'
        }
    } elseif ($Action -eq 'Export') {
        Copy-SigningStore $key $Backup $password $portable
    }
    Write-Output "$identity signing certificate SHA-256 $digest"
} finally {
    $password = $portable = $null
}
