param(
    [switch]$ImportGodot,
    [string]$Filter = '*'
)

$ErrorActionPreference = 'Stop'
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$SourceDir = Join-Path $Repo 'art\vrm_source'
$OutDir = Join-Path $Repo 'art\characters\cast'
$SpecsPath = Join-Path $Repo 'docs\VRM_CHARACTER_SPECS.json'
$PyScript = Join-Path $PSScriptRoot 'convert_vrm_to_godot.py'

$BlenderCandidates = @(
    (Join-Path $Repo '..\blender-tooling\blender-4.5.3-windows-x64\blender.exe'),
    (Join-Path $Repo '..\blender-tooling\portable\blender-4.5.3-windows-x64\blender.exe')
)
$Blender = $BlenderCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $Blender) {
    Write-Error 'Blender 4.5 executable not found under ..\blender-tooling\'
    exit 1
}

$VrmProfile = Join-Path $Repo '..\hunter-blender-vrm-profile'
if (Test-Path $VrmProfile) {
    $env:BLENDER_USER_CONFIG = Join-Path $VrmProfile 'config'
    $env:BLENDER_USER_EXTENSIONS = Join-Path $VrmProfile 'extensions'
}

if (-not (Test-Path $SourceDir)) {
    New-Item -ItemType Directory -Force -Path $SourceDir | Out-Null
    Write-Output "Created empty source directory: $SourceDir"
    Write-Output 'Place VRoid/VRM files (<character_id>.vrm) inside and re-run this script.'
    exit 0
}

$Specs = (Get-Content $SpecsPath -Raw -Encoding UTF8 | ConvertFrom-Json).characters
$Inputs = Get-ChildItem $SourceDir -File | Where-Object { $_.Extension -in @('.vrm', '.glb') -and $_.BaseName -like $Filter }
if ($Inputs.Count -eq 0) {
    Write-Output "No .vrm/.glb files matched in $SourceDir (Filter=$Filter)"
    exit 0
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$Converted = 0
foreach ($File in $Inputs) {
    $Cid = $File.BaseName
    $Height = 1.61
    if ($Specs.PSObject.Properties.Name -contains $Cid) {
        $Height = [double]$Specs.$Cid.height_m
    }
    $OutFile = Join-Path $OutDir "$Cid.glb"
    Write-Output "Converting $Cid ($($File.Name), target=${Height}m) -> $OutFile"
    & $Blender --background --python $PyScript -- $File.FullName $OutFile --height $Height
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Conversion failed for $Cid"
        exit $LASTEXITCODE
    }
    $Converted++
}
Write-Output "VRM_BATCH_DONE: converted=$Converted"

if ($ImportGodot) {
    $Godot = Join-Path $Repo '..\godot-tooling\Godot_v4.7.2-stable_win64_console.exe'
    if (Test-Path $Godot) {
        & $Godot --headless --path $Repo --import
    }
}
