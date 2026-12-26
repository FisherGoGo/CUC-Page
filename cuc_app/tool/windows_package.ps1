#requires -Version 7.0
# Build the regular entrypoint, zip exactly its runtime files and verify the
# unpacked distribution. No machine-wide Visual C++ installation is required.
param([string]$Destination = 'preview')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$release = Join-Path $root 'build\windows\x64\runner\Release'
$output = Join-Path $root "$Destination\Windows"
$archive = Join-Path $root "$Destination\CUC-Page-Windows.zip"

Push-Location -LiteralPath $root
try {
  flutter build windows --release --no-pub -t lib/main.dart
  if ($LASTEXITCODE -ne 0) { throw 'Windows release build failed.' }
} finally {
  Pop-Location
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual Studio C++ tools were not found.' }
$crtVersion = (Get-Content -Raw -LiteralPath (Join-Path $vs 'VC\Auxiliary\Build\Microsoft.VCRedistVersion.default.txt')).Trim()
$crt = Get-ChildItem -LiteralPath (Join-Path $vs "VC\Redist\MSVC\$crtVersion\x64") -Directory -Filter 'Microsoft.VC*.CRT' |
    Select-Object -First 1
if (-not $crt) { throw 'The redistributable x64 runtime was not found.' }

$files = [ordered]@{}
foreach ($name in 'CUC-Page.exe', 'data\app.so', 'data\icudtl.dat', 'flutter_windows.dll') {
  if (-not (Test-Path -LiteralPath (Join-Path $release $name) -PathType Leaf)) { throw "Missing $name" }
}
$files['CUC-Page.exe'] = Join-Path $release 'CUC-Page.exe'
foreach ($dll in Get-ChildItem -LiteralPath $release -File -Filter '*.dll') {
  $files[$dll.Name] = $dll.FullName
}
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $release 'data') -Recurse -File) {
  $files[[IO.Path]::GetRelativePath($release, $file.FullName).Replace('\', '/')] = $file.FullName
}
foreach ($name in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  $files[$name] = (Get-Item -LiteralPath (Join-Path $crt.FullName $name)).FullName
}

$null = [IO.Directory]::CreateDirectory($output)
$stream = [IO.File]::Create($archive)
try {
  $zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
  try {
    foreach ($entry in $files.GetEnumerator()) {
      $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $entry.Value, $entry.Key)
    }
  } finally { $zip.Dispose() }
} finally { $stream.Dispose() }

[IO.Compression.ZipFile]::ExtractToDirectory($archive, $output, $true)
foreach ($entry in $files.GetEnumerator()) {
  $expected = (Get-FileHash -LiteralPath $entry.Value).Hash
  $actual = (Get-FileHash -LiteralPath (Join-Path $output $entry.Key)).Hash
  if ($actual -ne $expected) { throw "ZIP extraction mismatch: $($entry.Key)" }
}
Write-Output "Verified $($files.Count) Windows x64 files in $output"
Write-Output $archive
