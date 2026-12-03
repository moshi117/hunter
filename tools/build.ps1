# HUNTER Windows build.
# Exports HUNTER.pck from the working tree, pairs it with the release template as HUNTER.exe,
# adds Godot-Source.zip (git archive of HEAD), runs act-check + smoke on the exported build,
# and zips everything to build\<Name>-Windows.zip.
#   .\tools\build.ps1 -Name HUNTER-M1-Preview [-Bench] [-AllowDirty] [-CopyRuntimeAppearance]
param(
    [string]$Name = 'HUNTER-Build',
    [string]$Godot = (Join-Path $PSScriptRoot '..\..\godot-tooling\Godot_v4.7.2-stable_win64_console.exe'),
    [string]$Template = (Join-Path $PSScriptRoot '..\..\godot-tooling\templates\windows_release_x86_64.exe'),
    [switch]$Bench,
    [switch]$AllowDirty,
    [switch]$CopyRuntimeAppearance,
    [string]$LocalWarehouseArmor = ''
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Tooling = Split-Path (Resolve-Path $Godot).Path
if ((git -C $Root status --porcelain) -and -not $AllowDirty) {
    throw 'Working tree has uncommitted changes. Commit first, or pass -AllowDirty.'
}
$commit = git -C $Root rev-parse --short HEAD
$ArmorSlot = 'local_appearance\warehouse\sam_warehouse.glb'
$Appearance = [ordered]@{}
if ($CopyRuntimeAppearance) {
    # Only gameplay paths. Imported GLBs contain their own textures and buffers.
    foreach ($slot in @(
        'local_appearance\firefly\protagonist\firefly.glb',
        'local_appearance\firefly\protagonist\firefly_motion.glb',
        'local_appearance\firefly\protagonist\firefly_research.png'
    )) {
        $Appearance[$slot] = Join-Path $Root $slot
    }
    $PortraitVariants = [ordered]@{
        smile = 'firefly_smile.png'; think = 'firefly_think.png'; shy = 'firefly_shy.png'
        alert = 'firefly_alert.png'; combat = 'firefly_combat.png'
        sam_alert = 'sam_alert.png'; sam_combat = 'sam_combat.png'
    }
    $FireflySlot = 'local_appearance\firefly\protagonist'
    $OptionalAppearance = @(
        "$FireflySlot\firefly_neutral.png",
        'local_appearance\shiori\shiramine_shiori.glb',
        $ArmorSlot
    )
    $OptionalAppearance += @($PortraitVariants.Values | ForEach-Object { Join-Path $FireflySlot $_ })
    foreach ($slot in $OptionalAppearance) {
        $source = Join-Path $Root $slot
        if (Test-Path -LiteralPath $source -PathType Leaf) { $Appearance[$slot] = $source }
    }
    $PackedPortraits = @($PortraitVariants.Keys | Where-Object {
        $Appearance.Contains((Join-Path $FireflySlot $PortraitVariants[$_]))
    })
}
if ($LocalWarehouseArmor) { $Appearance[$ArmorSlot] = $LocalWarehouseArmor }
foreach ($source in $Appearance.Values) {
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing runtime appearance file: $source" }
}

$BuildRoot = Join-Path $Root 'build'
$Out = [IO.Path]::GetFullPath((Join-Path $BuildRoot $Name))
if ((Split-Path $Out) -ne $BuildRoot -or $Name -ne (Split-Path $Out -Leaf)) { throw "Invalid build name: $Name" }
if (Test-Path -LiteralPath $Out) {
    $existing = Get-Item -LiteralPath $Out -Force
    if ($existing.FullName -ne $Out -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected build directory: $Out"
    }
    Remove-Item -LiteralPath $Out -Recurse -Force
}
New-Item -ItemType Directory -Force $Out | Out-Null

Write-Host "Exporting pack from $commit ..."
$log = Join-Path $Out 'export.log'
$proc = Start-Process -FilePath (Resolve-Path $Godot).Path -NoNewWindow -PassThru -Wait `
    -ArgumentList @('--headless', '--path', "`"$Root`"", '--export-pack', '"Windows Desktop"', "`"$Out\HUNTER.pck`"") `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
if ($proc.ExitCode -ne 0 -or -not (Test-Path "$Out\HUNTER.pck")) { throw "Export failed, see $log" }
Remove-Item $log, "$log.err" -ErrorAction SilentlyContinue

Copy-Item (Resolve-Path $Template).Path "$Out\HUNTER.exe"
foreach ($asset in $Appearance.GetEnumerator()) {
    $destination = Join-Path $Out $asset.Key
    New-Item -ItemType Directory -Force (Split-Path $destination) | Out-Null
    Copy-Item -LiteralPath $asset.Value -Destination $destination
}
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
function Test-PackageAppearance([string]$Check, [string]$Marker, [string[]]$Extra = @()) {
    $checkLog = Join-Path $Out "$Check.log"
    $probe = Start-Process -FilePath "$Out\HUNTER.exe" -WorkingDirectory $Out `
        -ArgumentList (@('--headless', '--', "--$Check") + $Extra) -NoNewWindow -PassThru `
        -RedirectStandardOutput $checkLog -RedirectStandardError "$checkLog.err"
    $null = $probe.Handle
    if (-not $probe.WaitForExit(30000)) {
        $probe.Kill()
        throw "Exported $Check timed out."
    }
    if ($probe.ExitCode -ne 0 -or -not (Select-String -LiteralPath $checkLog -Pattern "^$Marker$")) {
        throw "Exported $Check failed. See $checkLog"
    }
    Write-Host $Marker
}
if ($CopyRuntimeAppearance) {
    Test-PackageAppearance 'firefly-package-check' 'FIREFLY_PACKAGE_OK' @("--firefly-portraits=$($PackedPortraits -join ',')")
}
if ($Appearance.Contains($ArmorSlot)) { Test-PackageAppearance 'warehouse-armor-check' 'WAREHOUSE_ARMOR_PACKAGE_OK' }

$zip = Join-Path $Root "build\$Name-Windows.zip"
if (Test-Path $zip) { Remove-Item $zip }
Start-Sleep -Milliseconds 900
Compress-Archive -Path "$Out\*" -DestinationPath $zip
Write-Host "BUILD OK: $zip"
