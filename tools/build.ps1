# HUNTER Windows build.
# Exports HUNTER.pck from the current commit, pairs it with the release template as HUNTER.exe,
# adds Godot-Source.zip (git archive of HEAD), runs act-check + smoke on the exported build,
# and zips everything to build\<Name>-Windows.zip.
#   .\tools\build.ps1 -Name HUNTER-M1-Preview [-Bench] [-AllowDirty]
param(
    [string]$Name = 'HUNTER-Build',
    [string]$Godot = (Join-Path $PSScriptRoot '..\..\godot-tooling\Godot_v4.7.2-stable_win64_console.exe'),
    [string]$Template = (Join-Path $PSScriptRoot '..\..\godot-tooling\templates\windows_release_x86_64.exe'),
    [switch]$Bench,
    [switch]$AllowDirty
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Tooling = Split-Path (Resolve-Path $Godot).Path
if ((git -C $Root status --porcelain) -and -not $AllowDirty) {
    throw 'Working tree has uncommitted changes. Commit first, or pass -AllowDirty.'
}
$commit = git -C $Root rev-parse --short HEAD
$Out = Join-Path $Root "build\$Name"
if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }
New-Item -ItemType Directory -Force $Out | Out-Null

Write-Host "Exporting pack from $commit ..."
$log = Join-Path $Out 'export.log'
$proc = Start-Process -FilePath (Resolve-Path $Godot).Path -NoNewWindow -PassThru -Wait `
    -ArgumentList @('--headless', '--path', "`"$Root`"", '--export-pack', '"Windows Desktop"', "`"$Out\HUNTER.pck`"") `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
if ($proc.ExitCode -ne 0 -or -not (Test-Path "$Out\HUNTER.pck")) { throw "Export failed, see $log" }
Remove-Item $log, "$log.err" -ErrorAction SilentlyContinue

Copy-Item (Resolve-Path $Template).Path "$Out\HUNTER.exe"
Copy-Item "$Root\README.md" "$Out\README.md"
Copy-Item "$Root\art\audio\ATTRIBUTION.md" "$Out\AUDIO-ATTRIBUTION.md"
foreach ($f in 'LICENSE.txt', 'COPYRIGHT.txt') { if (Test-Path "$Tooling\$f") { Copy-Item "$Tooling\$f" "$Out\$f" } }
git -C $Root archive --format=zip -o "$Out\Godot-Source.zip" HEAD
@(
    "commit: $commit$(if (git -C $Root status --porcelain) { ' (dirty working tree)' })"
    "built: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')"
    'engine: Godot 4.7.2 stable, Forward+ / Vulkan'
) | Set-Content -Encoding utf8 "$Out\BUILD-INFO.txt"

Write-Host 'Checking exported build ...'
$regressArgs = @{ Exe = "$Out\HUNTER.exe" }
if ($Bench) { $regressArgs.Bench = $true }
& (Join-Path $PSScriptRoot 'regress.ps1') @regressArgs
if ($LASTEXITCODE -ne 0) { throw 'Exported build failed its checks; package not zipped.' }

$zip = Join-Path $Root "build\$Name-Windows.zip"
if (Test-Path $zip) { Remove-Item $zip }
Start-Sleep -Milliseconds 900
Compress-Archive -Path "$Out\*" -DestinationPath $zip
Write-Host "BUILD OK: $zip"
