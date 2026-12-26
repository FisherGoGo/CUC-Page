#requires -Version 7.0
# Run from any working directory after flutter pub get. No account or network
# access is needed for the test fixtures. The generated inputs are read only.
param([switch]$Preview)
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
try {
  node tool/bundle_readers.mjs --check
  if ($LASTEXITCODE) { throw 'Generated sources differ. Run node tool/bundle_readers.mjs.' }

  $suites = @(Get-ChildItem -LiteralPath ../readers/test,tool -Recurse -File -Filter '*.test.mjs' |
      Sort-Object FullName | ForEach-Object { $_.FullName })
  if ($suites.Count -eq 0) { throw 'Missing Node test suites.' }
  node --test --test-reporter=spec @suites
  if ($LASTEXITCODE) { throw 'Node tests failed.' }

  $sources = @(Get-ChildItem -LiteralPath lib,test,tool,windows/test -Recurse -File -Filter '*.dart' |
      Where-Object { $_.Name -notlike '*.g.dart' } | Resolve-Path -Relative)
  dart format --output=none --set-exit-if-changed @sources
  if ($LASTEXITCODE) { throw 'Dart files need formatting.' }
  dart analyze --fatal-infos lib test tool windows/test
  if ($LASTEXITCODE) { throw 'Static analysis failed.' }
  flutter test --no-pub --reporter expanded
  if ($LASTEXITCODE) { throw 'Flutter tests failed.' }
  if ($Preview) {
    if (-not $IsWindows) { throw 'The preview renderer uses Windows fonts.' }
    flutter test --no-pub --reporter expanded tool/design_preview_test.dart
    if ($LASTEXITCODE) { throw 'Preview rendering failed.' }
  }
} finally {
  Pop-Location
}
