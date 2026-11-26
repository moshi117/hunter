# Fetch additional scenic CC0 PBR textures from Poly Haven (grass, brushed metal, architectural tile, timber).
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$OutDir = Join-Path $Root 'art\external\cc0'
New-Item -ItemType Directory -Force $OutDir | Out-Null

function Get-PolyHavenTexture([string]$Slug, [string]$Prefix) {
    $meta = Invoke-RestMethod -Uri "https://api.polyhaven.com/files/$Slug" -TimeoutSec 25
    $diffUrl = $meta.Diffuse.'1k'.jpg.url
    if (-not $diffUrl) { $diffUrl = $meta.Diffuse.'1k'.png.url }
    $norUrl = $meta.nor_gl.'1k'.jpg.url
    if (-not $norUrl) { $norUrl = $meta.nor_gl.'1k'.png.url }
    if ($diffUrl) {
        $dst = Join-Path $OutDir "${Prefix}_diff.jpg"
        if (-not (Test-Path $dst)) {
            Write-Host "[download] ${Prefix}_diff.jpg <- $diffUrl"
            Invoke-WebRequest -Uri $diffUrl -OutFile $dst -TimeoutSec 40
        }
    }
    if ($norUrl) {
        $dst = Join-Path $OutDir "${Prefix}_nor.jpg"
        if (-not (Test-Path $dst)) {
            Write-Host "[download] ${Prefix}_nor.jpg <- $norUrl"
            Invoke-WebRequest -Uri $norUrl -OutFile $dst -TimeoutSec 40
        }
    }
}

Get-PolyHavenTexture 'leafy_grass' 'grass'
Get-PolyHavenTexture 'brushed_concrete' 'arch_panel'
Get-PolyHavenTexture 'wood_planks' 'wood'
Get-PolyHavenTexture 'blue_metal_plate' 'metal'

$attrPath = Join-Path $OutDir 'ATTRIBUTION.md'
$extra = @"

### Scenic Expansion Pack (CC0 1.0 — Poly Haven)
- ``grass_diff.jpg`` / ``grass_nor.jpg``: ``leafy_grass`` (Poly Haven, CC0)
- ``arch_panel_diff.jpg`` / ``arch_panel_nor.jpg``: ``brushed_concrete`` (Poly Haven, CC0)
- ``wood_diff.jpg`` / ``wood_nor.jpg``: ``wood_planks`` (Poly Haven, CC0)
- ``metal_diff.jpg`` / ``metal_nor.jpg``: ``blue_metal_plate`` (Poly Haven, CC0)
"@
$existing = if (Test-Path $attrPath) { Get-Content $attrPath -Raw } else { '' }
if ($existing -notmatch 'leafy_grass') {
    Add-Content -Encoding utf8 -Path $attrPath -Value $extra
}
Write-Host 'SCENIC_CC0_READY'
Get-ChildItem $OutDir -Filter *.jpg | Select-Object Name, Length | Format-Table -AutoSize
