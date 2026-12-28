#requires -Version 7.0
# Build the user-level Setup from the exact contents of the portable archive.
# NSIS is a build tool, it is not installed on the target machine.
param(
    [string]$Destination = 'preview',
    [string]$Compiler = 'makensis.exe'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$target = Join-Path $root $Destination
$archive = Join-Path $target 'CUC-Page-Windows.zip'
$setup = Join-Path $target 'CUC-Page-Setup.exe'
$source = Join-Path $root 'windows\installer\setup.nsi'
$icon = Join-Path $root 'windows\runner\resources\app_icon.ico'
$spec = Get-Content -Raw -LiteralPath (Join-Path $root 'pubspec.yaml')
if ($spec -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)') { throw 'Expected version X.Y.Z+N.' }
$version, $build = $Matches[1], $Matches[2]
$nsis = (Get-Command -CommandType Application $Compiler -ErrorAction Stop).Source
if (-not (Test-Path -LiteralPath $archive -PathType Leaf)) { throw 'Run tool/windows_package.ps1 first.' }

# NSIS reads the extracted files directly. Only this invocation owns this folder.
$workId = [guid]::NewGuid().ToString('N')
$work = Join-Path $root "build\installer\$workId"
function Assert-InstallerWorkPath {
    foreach ($dir in "$root\build", "$root\build\installer", $work) {
        if ((Test-Path -LiteralPath $dir) -and
            ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to use a linked installer directory: $dir"
        }
    }
}

Assert-InstallerWorkPath
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $stage = Join-Path $work 'Windows'
    $manifest = Join-Path $work 'files.nsh'
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $stage)
    $files = @(Get-ChildItem -LiteralPath $stage -File -Recurse)
    $paths = @($files | ForEach-Object { [IO.Path]::GetRelativePath($stage, $_.FullName) })
    foreach ($item in 'CUC-Page.exe','flutter_windows.dll','data\app.so','data\icudtl.dat') {
        if ($paths -notcontains $item) { throw "Missing $item in ZIP." }
    }
    if ($paths -match '[^a-zA-Z0-9._\\ -]' -or $paths -contains 'Uninstall.exe') {
        throw 'Unsafe or reserved name in ZIP.'
    }
    $exeVersion = (Get-Item -LiteralPath (Join-Path $stage 'CUC-Page.exe')).VersionInfo
    if ($exeVersion.FileVersion -notlike "$version*") { throw 'Rebuild the portable ZIP with the current version.' }
    $folders = @(Get-ChildItem -LiteralPath $stage -Directory -Recurse |
        Sort-Object { $_.FullName.Length } -Descending |
        ForEach-Object { [IO.Path]::GetRelativePath($stage, $_.FullName) })
    # Remove only these files and then empty directories from deepest to shallowest.
    $lines = @(
        foreach ($path in $paths) { 'Delete "$INSTDIR\' + $path + '"' }
        foreach ($path in $folders) { 'RMDir "$INSTDIR\' + $path + '"' }
    )
    Set-Content -LiteralPath $manifest -Encoding utf8BOM -Value $lines
    $size = [Math]::Ceiling(($files | Measure-Object -Property Length -Sum).Sum / 1KB)
    & $nsis /V3 /INPUTCHARSET UTF8 "/DSTAGE=$stage" "/DOUTPUT=$setup" "/DICON=$icon" "/DMANIFEST=$manifest" "/DVERSION=$version" "/DBUILD=$build" "/DKIB=$size" $source
    if ($LASTEXITCODE -ne 0) { throw 'NSIS compiler failed.' }
    Write-Output "Built $setup from $($files.Count) portable files."
} finally {
    Assert-InstallerWorkPath
    if ((Resolve-Path -LiteralPath $work).Path -eq "$root\build\installer\$workId") {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
