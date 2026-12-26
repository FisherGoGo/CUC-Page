#requires -Version 7.0
# Run from any directory. The dedicated DebugSessionSmoke profile is never
# permitted to navigate to a website. Do not run during another Windows build.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$previousSmoke = $env:CUC_SESSION_SMOKE
$previousPhase = $env:CUC_SESSION_PHASE
Push-Location -LiteralPath $root
try {
  flutter --no-version-check build windows --debug --no-pub -t tool/windows/session_smoke.dart
  if ($LASTEXITCODE) { throw 'Windows debug build failed.' }

  $env:CUC_SESSION_SMOKE = '1'
  $logFolder = [IO.Directory]::CreateDirectory((Join-Path $root '.qa\session-test'))
  $exe = Join-Path $root 'build\windows\x64\runner\Debug\CUC-Page.exe'
  $fixture = Join-Path $env:LOCALAPPDATA 'CUC-Helper\DebugSessionSmoke\campus-session.data'
  foreach ($phase in 'seed', 'restore', 'clean', 'recover') {
    $env:CUC_SESSION_PHASE = $phase
    $log = Join-Path $logFolder.FullName "$phase.txt"
    $errors = Join-Path $logFolder.FullName "$phase-errors.txt"
    $child = Start-Process -WindowStyle Hidden -FilePath $exe -Wait -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError $errors
    Get-Content -LiteralPath $log,$errors | Select-String -Pattern '^session smoke '
    if ($child.ExitCode -ne 0 -or
        !(Select-String -LiteralPath $log -Pattern "^session smoke $phase OK" -Quiet)) {
      throw "Session smoke failed at $phase."
    }
    if ($phase -eq 'seed') {
      $cipher = [IO.File]::ReadAllBytes($fixture)
      if (!$cipher.Length -or [Text.Encoding]::Unicode.GetString($cipher).Contains('example-')) {
        throw 'Expected protected data.'
      }
    } elseif (Test-Path -LiteralPath $fixture) {
      throw 'Session data survived sign-out.'
    }
  }
} finally {
  $env:CUC_SESSION_PHASE = $previousPhase
  $env:CUC_SESSION_SMOKE = $previousSmoke
  Pop-Location
}
