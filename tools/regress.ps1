# HUNTER regression runner.
# Runs the feel, action, ACT and chapter smoke checks; optionally the 1440p benchmark.
#   .\tools\regress.ps1                 # source project, all headless checks
#   .\tools\regress.ps1 -Bench          # also run the 2560x1440 fullscreen benchmark
#   .\tools\regress.ps1 -Exe build\X\HUNTER.exe   # exported build: act-check, smoke (+ bench)
# Exit code 0 only when every step passes. Logs go to logs\<timestamp>\.
param(
    [string]$Godot = (Join-Path $PSScriptRoot '..\..\godot-tooling\Godot_v4.7.2-stable_win64_console.exe'),
    [string]$Exe = '',
    [switch]$Bench,
    [double]$MinFps = 120.0,
    [double]$MaxP99 = 8.33,
    [int]$TimeoutSec = 240
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogDir = Join-Path $Root "logs\$Stamp"
New-Item -ItemType Directory -Force $LogDir | Out-Null

$UseExe = $Exe -ne ''
if ($UseExe) {
    $Runner = (Resolve-Path $Exe).Path
    $Base = @()
    $WorkingDir = Split-Path $Runner
} else {
    $Runner = (Resolve-Path $Godot).Path
    $Base = @('--path', $Root)
    $WorkingDir = $Root
}

function Invoke-Step([string]$Name, [string[]]$Arguments, [string]$Marker) {
    $out = Join-Path $LogDir "$Name.out.txt"
    $err = Join-Path $LogDir "$Name.err.txt"
    $quoted = $Arguments | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $proc = Start-Process -FilePath $Runner -WorkingDirectory $WorkingDir -ArgumentList $quoted -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $proc.Handle  # cache the handle so ExitCode stays readable after exit
    $finished = $proc.WaitForExit($TimeoutSec * 1000)
    if (-not $finished) { $proc.Kill(); }
    $watch.Stop()
    $text = (Get-Content $out -Raw -ErrorAction SilentlyContinue) + (Get-Content $err -Raw -ErrorAction SilentlyContinue)
    $code = if ($finished) { $proc.ExitCode } else { -1 }
    $ok = $finished -and $code -eq 0
    if ($Marker) { $ok = $ok -and $text -match [regex]::Escape($Marker) }
    $failure = ([regex]::Matches($text, '[A-Z_]+_FAILED[^\r\n]*') | ForEach-Object { $_.Value }) -join ' | '
    $detail = if (-not $finished) { "timeout after $TimeoutSec s" } elseif ($failure) { $failure } elseif (-not $ok) { "exit $code, marker '$Marker' missing" } else { '' }
    [pscustomobject]@{ Step = $Name; Pass = $ok; Seconds = [math]::Round($watch.Elapsed.TotalSeconds, 1); Detail = $detail; Text = $text }
}

$results = @()
if (-not $UseExe) {
    $results += Invoke-Step 'import' ($Base + @('--headless', '--import')) ''
    $results += Invoke-Step 'display' ($Base + @('--headless', '--script', 'res://tools/qa/check_display_settings.gd')) 'DISPLAY_SETTINGS_CHECK_OK'
    $results += Invoke-Step 'save-load' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_save_load.gd')) 'SAVE_LOAD_CHECK_OK'
    $results += Invoke-Step 'input' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_input.gd')) 'INPUT_CHECK_OK'
    $results += Invoke-Step 'feel' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_feel.gd')) 'FEEL_CHECK_OK'
    $results += Invoke-Step 'actions' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_actions.gd')) 'MOVE_CHECK_OK'
    $results += Invoke-Step 'tuning' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_tuning.gd')) 'TUNING_CHECK_OK'
    $results += Invoke-Step 'encounters' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_encounters.gd')) 'ENCOUNTER_CHECK_OK'
    $results += Invoke-Step 'unified-player' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_unified_player.gd')) 'UNIFIED_PLAYER_CHECK_OK'
    $results += Invoke-Step 'enemies' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_enemies.gd')) 'ENEMY_ARCHETYPE_CHECK_OK'
    $results += Invoke-Step 'warehouse' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_warehouse.gd')) 'WAREHOUSE_CHECK_OK'
    $results += Invoke-Step 'combat-depth' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_combat_depth.gd')) 'COMBAT_DEPTH_CHECK_OK'
    $results += Invoke-Step 'story-lint' ($Base + @('--headless', '--script', 'res://tools/qa/lint_story.gd')) 'STORY_LINT_OK'
    $results += Invoke-Step 'story-ext' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_story_extensibility.gd')) 'STORY_EXTENSIBILITY_OK'
    $results += Invoke-Step 'new-rpg' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_new_rpg_features.gd')) 'NEW_RPG_FEATURES PASS'
    $results += Invoke-Step 'open-world' ($Base + @('--headless', '--fixed-fps', '60', '--script', 'res://tools/qa/check_open_world.gd')) 'OPEN_WORLD_CHECK_OK'
}
$results += Invoke-Step 'act-check' ($Base + @('--headless', '--fixed-fps', '60', '--', '--act-check')) 'ACT_CHECK_OK'
$results += Invoke-Step 'smoke' ($Base + @('--headless', '--fixed-fps', '60', '--', '--smoke')) 'SMOKE_OK'

$benchData = $null
if ($Bench) {
    $b = Invoke-Step 'bench-1440p' ($Base + @('--fullscreen', '--resolution', '2560x1440', '--', '--act-benchmark')) 'ACT_BENCHMARK'
    $m = [regex]::Match($b.Text, 'ACT_BENCHMARK (\{[^\r\n]*\})')
    if ($m.Success) {
        $benchData = $m.Groups[1].Value | ConvertFrom-Json
        $sizeOk = $benchData.width -eq 2560 -and $benchData.height -eq 1440
        $perfOk = $benchData.fps -ge $MinFps -and $benchData.p99_ms -le $MaxP99
        $b.Pass = $b.Pass -and $sizeOk -and $perfOk
        $b.Detail = "{0}x{1} avg {2} fps, P99 {3} ms, {4}" -f $benchData.width, $benchData.height, $benchData.fps, $benchData.p99_ms, $benchData.gpu
    }
    $results += $b
}

$commit = (git -C $Root rev-parse --short HEAD 2>$null)
$dirty = [bool](git -C $Root status --porcelain 2>$null)
$summary = [pscustomobject]@{
    timestamp = $Stamp; commit = $commit; dirty = $dirty; runner = $Runner
    steps = $results | Select-Object Step, Pass, Seconds, Detail
    benchmark = $benchData
}
$summary | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 (Join-Path $LogDir 'summary.json')
$results | Format-Table Step, Pass, Seconds, Detail -AutoSize | Out-String -Width 220 | Write-Host
Write-Host "commit $commit$(if ($dirty) { ' (dirty)' })  logs: $LogDir"
if ($results | Where-Object { -not $_.Pass }) { Write-Host 'REGRESSION FAILED'; exit 1 }
Write-Host 'REGRESSION OK'
exit 0
