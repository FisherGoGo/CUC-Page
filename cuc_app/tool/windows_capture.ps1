#requires -Version 7.4
# This entrypoint captures only Flutter's own render tree with in-memory data.
# Rebuild the regular entrypoint with windows_package.ps1 before distribution.
param([string]$Destination = 'preview')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$release = Join-Path $root 'build\windows\x64\runner\Release'
$output = Join-Path $root "$Destination\Windows.png"
Push-Location -LiteralPath $root
try {
  flutter build windows --release --no-pub -t tool/windows_capture.dart
  if ($LASTEXITCODE -ne 0) { throw 'Windows capture build failed.' }
} finally { Pop-Location }

$null = [IO.Directory]::CreateDirectory((Split-Path -Parent $output))
$app = Start-Process -FilePath (Join-Path $release 'CUC-Page.exe') -WorkingDirectory $release -WindowStyle Hidden -PassThru -Environment @{CUC_CAPTURE_PNG = $output}
try {
  if (-not $app.WaitForExit(20000)) { throw 'No frame was rendered in time.' }
  if ($app.ExitCode -ne 0) { throw "Renderer exited with code $($app.ExitCode)." }
  Add-Type -AssemblyName System.Drawing
  $image = [Drawing.Image]::FromFile($output)
  try { Write-Output "Rendered $($image.Width) x $($image.Height) to $output" }
  finally { $image.Dispose() }
} finally {
  if (-not $app.HasExited) { $app.Kill(); $null = $app.WaitForExit(3000) }
  $app.Dispose()
}
