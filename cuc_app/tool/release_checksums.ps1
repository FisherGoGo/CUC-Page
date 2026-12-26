#requires -Version 7.0
param([string]$Destination = 'preview')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$target = Join-Path $root $Destination
$packages = 'CUC-Page-Setup.exe', 'CUC-Page-Windows.zip', 'CUC-Page-arm64.apk', 'CUC-Page.apk'
$lines = foreach ($name in $packages) {
    $file = Get-Item -LiteralPath (Join-Path $target $name)
    if ($file.Length -le 0) { throw "Empty package $name." }
    $digest = Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256
    "$($digest.Hash.ToLowerInvariant())  $name"
}
$manifest = Join-Path $target 'SHA256SUMS.txt'
[IO.File]::WriteAllText($manifest, ($lines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
$lines
