<#
.SYNOPSIS
    Ejecuta la prueba de carga de login y valida los umbrales (SLA) automaticamente.

.DESCRIPTION
    Lanza JMeter en modo no-GUI contra el servicio de login, genera el JTL y el reporte
    HTML, y luego ejecuta scripts/validate-results.ps1. Devuelve exit code 0 si la prueba
    cumple los umbrales y 1 si no los cumple.

.EXAMPLE
    .\scripts\run-test.ps1
    .\scripts\run-test.ps1 -Tps 20 -Hold 60

.NOTES
    Variables de entorno:
      JMETER_HOME  ruta de instalacion de JMeter 5.6.3 (ej: C:\apache-jmeter-5.6.3)
#>
[CmdletBinding()]
param(
    [string]$HostName = "fakestoreapi.com",
    [int]$Port = 443,
    [ValidateSet("http", "https")][string]$Protocol = "https",
    [string]$LoginPath = "/auth/login",
    [int]$Tps = 20,
    [int]$RampUp = 20,
    [int]$Hold = 120,
    [int]$Concurrency = 200,
    [int]$MaxRtMs = 1500,
    [double]$MaxErrorPct = 3.0,
    [string]$CsvFile = "data/users.csv",
    [string]$ResultsFile = "results/login-load-test.jtl",
    [string]$ReportDir = "reports/html",
    [string]$RunId = (Get-Date -Format "yyyyMMdd-HHmmss"),
    [switch]$SkipValidation
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# --- Localizar JMeter -------------------------------------------------------
$jmeterHome = $env:JMETER_HOME
if (-not $jmeterHome) {
    $candidates = @(
        "C:\Users\$env:USERNAME\apache-jmeter-5.6.3",
        "C:\apache-jmeter-5.6.3",
        "C:\Program Files\apache-jmeter-5.6.3"
    )
    $jmeterHome = $candidates | Where-Object { Test-Path (Join-Path $_ "bin\jmeter.bat") } | Select-Object -First 1
}
$jmeter = if ($jmeterHome) { Join-Path $jmeterHome "bin\jmeter.bat" } else { (Get-Command jmeter -ErrorAction SilentlyContinue).Source }

if (-not $jmeter -or -not (Test-Path $jmeter)) {
    throw "No se encontro JMeter. Defina la variable de entorno JMETER_HOME (ej: C:\apache-jmeter-5.6.3)."
}

# --- Preparar directorios ---------------------------------------------------
New-Item -ItemType Directory -Force -Path (Split-Path $ResultsFile), $ReportDir, "logs" | Out-Null
if (Test-Path $ResultsFile) { Remove-Item $ResultsFile -Force }
if (Test-Path $ReportDir) { Remove-Item $ReportDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $ReportDir | Out-Null

$logFile = Join-Path "logs" "jmeter-$RunId.log"

Write-Host ""
Write-Host "=== Prueba de carga: login ===" -ForegroundColor Cyan
Write-Host ("Target      : {0} TPS (modelo abierto)" -f $Tps)
Write-Host ("Servicio    : {0}://{1}:{2}{3}" -f $Protocol, $HostName, $Port, $LoginPath)
Write-Host ("Duracion    : ramp-up {0}s + hold {1}s" -f $RampUp, $Hold)
Write-Host ("SLA         : RT <= {0} ms, error < {1} %" -f $MaxRtMs, $MaxErrorPct)
Write-Host ("Datos       : {0}" -f $CsvFile)
Write-Host ("JMeter      : {0}" -f $jmeter)
Write-Host ""

$arguments = @(
    "-n",
    "-t", "login-load-test.jmx",
    "-q", "config/user.properties",
    "-l", $ResultsFile,
    "-j", $logFile,
    "-e", "-o", $ReportDir,
    "-Jprotocol=$Protocol",
    "-Jhost=$HostName",
    "-Jport=$Port",
    "-Jlogin.path=$LoginPath",
    "-Jtps=$Tps",
    "-Jrampup=$RampUp",
    "-Jhold=$Hold",
    "-Jconcurrency=$Concurrency",
    "-Jmax.rt.ms=$MaxRtMs",
    "-Jcsv.file=$CsvFile"
)

& $jmeter @arguments
$jmeterExit = $LASTEXITCODE

if (-not (Test-Path $ResultsFile)) {
    throw "JMeter no genero el archivo de resultados ($ResultsFile). Revisar $logFile."
}

Write-Host ""
Write-Host ("Reporte HTML : {0}\index.html" -f (Resolve-Path $ReportDir))
Write-Host ("Resultados   : {0}" -f (Resolve-Path $ResultsFile))
Write-Host ("Log JMeter   : {0}" -f (Resolve-Path $logFile))
Write-Host ""

if ($jmeterExit -ne 0) {
    Write-Warning "JMeter finalizo con codigo $jmeterExit. Se analizan igualmente los resultados."
}

if ($SkipValidation) { exit 0 }

& (Join-Path $PSScriptRoot "validate-results.ps1") -ResultsFile $ResultsFile -MaxRtMs $MaxRtMs -MaxErrorPct $MaxErrorPct -RampUpSeconds $RampUp
exit $LASTEXITCODE
