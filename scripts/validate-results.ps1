<#
.SYNOPSIS
    Analiza el JTL de una prueba de carga de login y evalua los umbrales (SLA).

.DESCRIPTION
    Calcula peticiones, tasa de error, throughput real y percentiles de tiempo de
    respuesta, y compara contra los umbrales del ejercicio:
      - TPS >= 20
      - Tiempo de respuesta maximo <= 1500 ms
      - Tasa de error < 3 %

    Exit code 0 = cumple todos los umbrales, 1 = al menos uno falla.

.EXAMPLE
    .\scripts\validate-results.ps1 -ResultsFile results/login-load-test.jtl
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ResultsFile,
    [double]$MaxRtMs = 1500,
    [double]$MaxErrorPct = 3.0,
    [double]$TargetTps = 20,
    [double]$RampUpSeconds = 0,
    [string]$JsonOut = "results/summary.json"
)

$ErrorActionPreference = "Stop"
$inv = [System.Globalization.CultureInfo]::InvariantCulture

if (-not (Test-Path $ResultsFile)) { throw "No existe el archivo de resultados: $ResultsFile" }

$rows = Import-Csv -Path $ResultsFile
if (-not $rows -or $rows.Count -eq 0) { throw "El archivo de resultados no contiene muestras." }

$total = $rows.Count
$elapsed = [double[]]($rows | ForEach-Object { [double]$_.elapsed })
$timestamps = [double[]]($rows | ForEach-Object { [double]$_.timeStamp })
$failed = @($rows | Where-Object { "$($_.success)".Trim() -eq "false" })
$errorCount = $failed.Count
$errorPct = 100.0 * $errorCount / $total

function Get-Percentile {
    param([double[]]$Values, [double]$Percentile)
    if (-not $Values -or $Values.Count -eq 0) { return 0 }
    $sorted = $Values | Sort-Object
    $rank = [Math]::Ceiling(($Percentile / 100.0) * $sorted.Count) - 1
    if ($rank -lt 0) { $rank = 0 }
    return [double]$sorted[$rank]
}

$sum = ($elapsed | Measure-Object -Sum).Sum
$avg = $sum / $total
$p50 = Get-Percentile $elapsed 50
$p90 = Get-Percentile $elapsed 90
$p95 = Get-Percentile $elapsed 95
$p99 = Get-Percentile $elapsed 99
$min = ($elapsed | Measure-Object -Minimum).Minimum
$max = ($elapsed | Measure-Object -Maximum).Maximum

$firstTs = ($timestamps | Measure-Object -Minimum).Minimum
$lastTs = ($timestamps | Measure-Object -Maximum).Maximum
$lastElapsed = [double]($rows | Where-Object { [double]$_.timeStamp -eq $lastTs } | Select-Object -First 1).elapsed
$windowSec = [Math]::Max(1.0, (($lastTs + $lastElapsed) - $firstTs) / 1000.0)
$throughput = $total / $windowSec

# Throughput en estado estable: excluye el ramp-up (donde la carga aun no es la objetivo).
$steadyStartTs = $firstTs + ($RampUpSeconds * 1000.0)
$steadyElapsed = @()
if ($steadyStartTs -lt $lastTs) {
    for ($i = 0; $i -lt $total; $i++) {
        if ($timestamps[$i] -ge $steadyStartTs) { $steadyElapsed += $elapsed[$i] }
    }
}
$steadyCount = $steadyElapsed.Count
$steadyWindowSec = if ($steadyCount -gt 0) { [Math]::Max(1.0, ($lastTs - $steadyStartTs) / 1000.0) } else { $windowSec }
$throughputSteady = if ($steadyCount -gt 0) { $steadyCount / $steadyWindowSec } else { $throughput }

# Pico: mejor ventana deslizante de 10 s sobre los timestamps ordenados
# (el JTL guarda las muestras en orden de finalizacion, no de llegada).
$maxWindowSec = 10.0
$peakTps = 0.0
$sortedTimestamps = @($timestamps | Sort-Object)
$j = 0
for ($i = 0; $i -lt $total; $i++) {
    while ($sortedTimestamps[$i] - $sortedTimestamps[$j] -gt ($maxWindowSec * 1000)) { $j++ }
    $inWindow = $i - $j + 1
    $tpsInWindow = $inWindow / $maxWindowSec
    if ($tpsInWindow -gt $peakTps) { $peakTps = $tpsInWindow }
}


$topCodes = $rows | Group-Object responseCode | Sort-Object Count -Descending
$topFailures = $failed | Group-Object failureMessage |
    Sort-Object Count -Descending | Select-Object -First 5

$checks = @(
    [pscustomobject]@{ Criterio = "TPS >= $TargetTps (estable)"; Valor = [Math]::Round($throughputSteady, 2); Cumple = ($throughputSteady -ge $TargetTps) },
    [pscustomobject]@{ Criterio = "p95 <= $MaxRtMs ms"; Valor = [Math]::Round($p95, 0); Cumple = ($p95 -le $MaxRtMs) },
    [pscustomobject]@{ Criterio = "Max RT <= $MaxRtMs ms"; Valor = [Math]::Round($max, 0); Cumple = ($max -le $MaxRtMs) },
    [pscustomobject]@{ Criterio = "Error < $MaxErrorPct %"; Valor = [Math]::Round($errorPct, 2); Cumple = ($errorPct -lt $MaxErrorPct) }
)
$global:LASTEXITCODE = 0
$overall = ($checks | Where-Object { -not $_.Cumple }).Count -eq 0

Write-Host ""
Write-Host "=== Resultados de la prueba ===" -ForegroundColor Cyan
Write-Host ("Archivo         : {0}" -f (Resolve-Path $ResultsFile))
Write-Host ("Peticiones      : {0:N0}" -f $total)
Write-Host ("Duracion        : {0:N1} s" -f $windowSec)
Write-Host ("Throughput      : {0:N2} req/s (estado estable: {1:N2} req/s, pico 10s: {2:N2} req/s)" -f $throughput, $throughputSteady, $peakTps)
Write-Host ("Errores         : {0:N0} ({1:N2} %)" -f $errorCount, $errorPct)
Write-Host ""
Write-Host "--- Tiempo de respuesta (ms) ---"
Write-Host ("Min / Avg / p50 : {0:N0} / {1:N0} / {2:N0}" -f $min, $avg, $p50)
Write-Host ("p90 / p95 / p99 : {0:N0} / {1:N0} / {2:N0}" -f $p90, $p95, $p99)
Write-Host ("Max             : {0:N0}" -f $max)
Write-Host ""
Write-Host "--- Distribucion de codigos de respuesta ---"
$topCodes | ForEach-Object { Write-Host ("  HTTP {0,-4} {1,6:N0}" -f $_.Name, $_.Count) }
if ($topFailures) {
    Write-Host ""
    Write-Host "--- Principales causas de fallo ---"
    $topFailures | ForEach-Object { Write-Host ("  {0,6:N0}  {1}" -f $_.Count, $_.Name) }
}
Write-Host ""
Write-Host "--- Evaluacion de umbrales ---"
foreach ($c in $checks) {
    $tag = if ($c.Cumple) { "OK  " } else { "FAIL" }
    $color = if ($c.Cumple) { "Green" } else { "Red" }
    Write-Host ("  [{0}] {1,-22} obtenido: {2}" -f $tag, $c.Criterio, $c.Valor) -ForegroundColor $color
}

$summary = [ordered]@{
    timestamp           = (Get-Date).ToString("o")
    resultsFile         = (Resolve-Path $ResultsFile).Path
    samples             = $total
    durationSeconds     = [Math]::Round($windowSec, 1)
    throughputRps       = [Math]::Round($throughput, 2)
    throughputSteadyRps = [Math]::Round($throughputSteady, 2)
    peakTps10s          = [Math]::Round($peakTps, 2)
    rampUpSeconds       = $RampUpSeconds
    errors              = $errorCount
    errorRatePct        = [Math]::Round($errorPct, 2)
    responseTimeMs      = [ordered]@{
        min = [Math]::Round($min, 0)
        avg = [Math]::Round($avg, 0)
        p50 = [Math]::Round($p50, 0)
        p90 = [Math]::Round($p90, 0)
        p95 = [Math]::Round($p95, 0)
        p99 = [Math]::Round($p99, 0)
        max = [Math]::Round($max, 0)
    }
    responseCodes       = @($topCodes | ForEach-Object { [ordered]@{ code = $_.Name; count = $_.Count } })
    thresholds          = @($checks | ForEach-Object { [ordered]@{ criterion = $_.Criterio; value = $_.Valor; passed = $_.Cumple } })
    overallResult       = if ($overall) { "PASS" } else { "FAIL" }
}

# JSON con cultura invariante (punto decimal)
$json = $summary | ConvertTo-Json -Depth 6 -Compress
if ($JsonOut) {
    $jsonDir = Split-Path -Parent $JsonOut
    if ($jsonDir) { New-Item -ItemType Directory -Force -Path $jsonDir | Out-Null }
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $JsonOut), $json, (New-Object System.Text.UTF8Encoding($false)))
}

Write-Host ""
if ($overall) {
    Write-Host "RESULTADO GLOBAL: PASS - la prueba cumple los umbrales definidos." -ForegroundColor Green
    exit 0
} else {
    Write-Host "RESULTADO GLOBAL: FAIL - la prueba NO cumple los umbrales definidos." -ForegroundColor Red
    exit 1
}
