# Fetches CC0-licensed 1K/2K PBR textures & sky panoramas from Poly Haven API into art/external/cc0/
# All assets are public-domain CC0 (https://polyhaven.com/license).
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$OutDir = Join-Path $Root 'art\external\cc0'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$Headers = @{ 'User-Agent' = 'HUNTER-OpenWorld-AssetFetcher/1.0' }

function Fetch-PolyHavenFile {
    param([string]$Slug, [string]$MapKey, [string]$Res, [string]$Ext, [string]$DestName)
    $dest = Join-Path $OutDir $DestName
    if (Test-Path $dest) {
        Write-Host "[cached] $DestName"
        return $true
    }
    $meta = Invoke-RestMethod -Uri "https://api.polyhaven.com/files/$Slug" -Headers $Headers -TimeoutSec 15
    $node = $meta.$MapKey
    if ($null -eq $node) { throw "Missing map key '$MapKey' for $Slug" }
    $url = $null
    if ($Res -eq '') {
        $url = $node.url
    } elseif ($node.$Res -and $node.$Res.$Ext) {
        $url = $node.$Res.$Ext.url
    } elseif ($node.$Res -and $node.$Res.url) {
        $url = $node.$Res.url
    }
    if (-not $url) { throw "Missing URL for $Slug / $MapKey / $Res / $Ext" }
    Write-Host "[download] $DestName <- $url"
    Invoke-WebRequest -Uri $url -OutFile $dest -Headers $Headers -TimeoutSec 40
    return $true
}

$manifest = @(
    @{ slug='kloofendal_48d_partly_cloudy_puresky'; key='tonemapped'; res=''; ext=''; out='sky_day.jpg' },
    @{ slug='golden_gate_hills'; key='tonemapped'; res=''; ext=''; out='sky_evening.jpg' },
    @{ slug='moonless_golf'; key='tonemapped'; res=''; ext=''; out='sky_night.jpg' },
    @{ slug='asphalt_02'; key='Diffuse'; res='1k'; ext='jpg'; out='asphalt_diff.jpg' },
    @{ slug='asphalt_02'; key='nor_gl'; res='1k'; ext='jpg'; out='asphalt_nor.jpg' },
    @{ slug='concrete_pavers_02'; key='Diffuse'; res='1k'; ext='jpg'; out='pavers_diff.jpg' },
    @{ slug='concrete_pavers_02'; key='nor_gl'; res='1k'; ext='jpg'; out='pavers_nor.jpg' },
    @{ slug='concrete_floor_02'; key='Diffuse'; res='1k'; ext='jpg'; out='concrete_diff.jpg' },
    @{ slug='concrete_floor_02'; key='nor_gl'; res='1k'; ext='jpg'; out='concrete_nor.jpg' },
    @{ slug='plastered_wall_02'; key='Diffuse'; res='1k'; ext='jpg'; out='plaster_diff.jpg' },
    @{ slug='plastered_wall_02'; key='nor_gl'; res='1k'; ext='jpg'; out='plaster_nor.jpg' }
)

foreach ($item in $manifest) {
    Fetch-PolyHavenFile -Slug $item.slug -MapKey $item.key -Res $item.res -Ext $item.ext -DestName $item.out | Out-Null
}

@"
# CC0 External Environment Assets (Poly Haven)

All files in this directory were fetched via \`tools/fetch_cc0_assets.ps1\` from **Poly Haven** under the **CC0 1.0 Universal (Public Domain)** license: https://polyhaven.com/license

| Local File | Source Asset | Usage |
| --- | --- | --- |
| \`sky_day.jpg\` | kloofendal_48d_partly_cloudy_puresky | District 7 sunlit afternoon sky panorama |
| \`sky_evening.jpg\` | golden_gate_hills | District 15 golden-hour commercial sky panorama |
| \`sky_night.jpg\` | moonless_golf | District 11 night industrial sky panorama |
| \`asphalt_diff.jpg\`, \`asphalt_nor.jpg\` | asphalt_02 (1K) | Open-world roads & avenues |
| \`pavers_diff.jpg\`, \`pavers_nor.jpg\` | concrete_pavers_02 (1K) | Sidewalks, plazas & park walkways |
| \`concrete_diff.jpg\`, \`concrete_nor.jpg\` | concrete_floor_02 (1K) | Skybridges, rooftops & warehouse decks |
| \`plaster_diff.jpg\`, \`plaster_nor.jpg\` | plastered_wall_02 (1K) | Academy City architectural facades |
"@ | Set-Content -Encoding utf8 (Join-Path $OutDir 'ATTRIBUTION.md')

Get-ChildItem $OutDir | Select-Object Name, Length
Write-Host 'CC0_ASSETS_READY'
