# HUNTER per-scene 2560x1440 performance sampler (T14 / A6).
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\bench_scenes.ps1 [-Scene all|district|district15|district11|district03|district18|cafe|warehouse_elite] [-Duration 60]
param(
    [ValidateSet('all', 'district', 'district15', 'district11', 'district03', 'district18', 'cafe', 'warehouse_elite')]
    [string]$Scene = 'all',
    [ValidateSet('clear', 'cloudy', 'rain', 'sakura_breeze')]
    [string]$Weather = 'clear',
    [int]$Duration = 60,
    [double]$MinFps = 120.0,
    [double]$MaxP99 = 8.33,
    [string]$Godot = (Join-Path $PSScriptRoot '..\..\godot-tooling\Godot_v4.7.2-stable_win64_console.exe')
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Runner = (Resolve-Path $Godot).Path
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogDir = Join-Path $Root "logs\scene-bench-$Stamp"
New-Item -ItemType Directory -Force $LogDir | Out-Null

$out = Join-Path $LogDir 'scene-bench.out.txt'
$err = Join-Path $LogDir 'scene-bench.err.txt'
$argsList = @(
    '--path', "`"$Root`"",
    '--fullscreen', '--resolution', '2560x1440',
    '--script', 'res://tools/qa/bench_scene.gd',
    '--',
    "--bench-scene=$Scene",
    "--bench-weather=$Weather",
    "--bench-duration=$Duration",
    "--min-fps=$MinFps",
    "--max-p99=$MaxP99"
)

$expected = if ($Scene -eq 'all') { 7 } else { 1 }
$timeoutSec = [math]::Max(45, ($Duration * $expected) + 45)
$proc = Start-Process -FilePath $Runner -ArgumentList $argsList -NoNewWindow -PassThru `
    -RedirectStandardOutput $out -RedirectStandardError $err
$null = $proc.Handle
$finished = $proc.WaitForExit($timeoutSec * 1000)
if (-not $finished) {
    $proc.Kill()
    Write-Host "SCENE BENCHMARK TIMEOUT after $timeoutSec s"
    exit 1
}
$proc.WaitForExit()
$exitCode = $proc.ExitCode

$text = (Get-Content $out -Raw -ErrorAction SilentlyContinue) + "`n" + (Get-Content $err -Raw -ErrorAction SilentlyContinue)
$rows = @()
foreach ($m in [regex]::Matches($text, 'SCENE_BENCHMARK (\{[^\r\n]*\})')) {
    $d = $m.Groups[1].Value | ConvertFrom-Json
    $pass = ($d.width -eq 2560 -and $d.height -eq 1440 -and $d.fps -ge $MinFps -and $d.p99_ms -le $MaxP99)
    $rows += [pscustomobject]@{
        Scene = $d.scene
        Pass = $pass
        Res = "$($d.width)x$($d.height)"
        Sec = $d.duration_sec
        AvgFps = $d.fps
        P95ms = $d.p95_ms
        P99ms = $d.p99_ms
        Maxms = $d.max_ms
        GPU = $d.gpu
    }
}

$rows | Format-Table -AutoSize
$rows | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 (Join-Path $LogDir 'summary.json')
Write-Host "logs: $LogDir"

if ($exitCode -ne 0 -or $text -notmatch 'SCENE_BENCHMARK_OK' -or $rows.Count -ne $expected -or ($rows | Where-Object { -not $_.Pass }) -or (Get-Item $err).Length -gt 0) {
    Write-Host 'SCENE BENCHMARK FAILED'
    exit 1
}
Write-Host 'SCENE BENCHMARK OK'
exit 0
