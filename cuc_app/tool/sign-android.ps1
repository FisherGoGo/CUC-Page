#requires -Version 7.0
param(
    [Parameter(Mandatory)][string]$Studio,
    [Parameter(Mandatory)][string]$Sdk,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [switch]$CreateIfMissing
)

$ErrorActionPreference = 'Stop'
$key = Join-Path (Split-Path -Parent $PSScriptRoot) 'android\cuc-local-preview.keystore'
$jdk = Join-Path $Studio 'jbr\bin'
$signer = Join-Path $Sdk 'build-tools\36.0.0\lib\apksigner.jar'
if (-not $env:CUC_ANDROID_STORE_PASSWORD) {
    throw 'Set CUC_ANDROID_STORE_PASSWORD before building both Android packages.'
}
if (-not (Test-Path -LiteralPath $key)) {
    if (-not $CreateIfMissing) { throw 'Missing original signing key.' }
    & "$jdk\keytool.exe" -genkeypair -keystore $key -storetype PKCS12 `
        -storepass:env CUC_ANDROID_STORE_PASSWORD -alias cuc-local -keyalg RSA -keysize 2048 `
        -validity 3650 -dname 'CN=CUC Flutter Local Preview' -noprompt
    if ($LASTEXITCODE) { throw 'Key generation failed.' }
}
& "$jdk\java.exe" -jar $signer sign --ks $key --ks-key-alias cuc-local `
    --ks-pass env:CUC_ANDROID_STORE_PASSWORD --v4-signing-enabled false --out $Output $Source
if ($LASTEXITCODE) { throw 'Signing failed.' }
