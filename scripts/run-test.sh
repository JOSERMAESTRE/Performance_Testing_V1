#!/usr/bin/env bash
# Ejecuta la prueba de carga (Linux/macOS). Equivalente a scripts/run-test.ps1.
#
# Uso:
#   JMETER_HOME=/opt/apache-jmeter-5.6.3 ./scripts/run-test.sh [host] [port] [protocol] [tps] [ramp] [hold]
#
# Ejemplo:
#   ./scripts/run-test.sh fakestoreapi.com 443 https 20 20 120
set -euo pipefail

cd "$(dirname "$0")/.."

HOST="${1:-fakestoreapi.com}"
PORT="${2:-443}"
PROTOCOL="${3:-https}"
TPS="${4:-20}"
RAMPUP="${5:-20}"
HOLD="${6:-120}"

if [[ -z "${JMETER_HOME:-}" ]]; then
  echo "ERROR: defina JMETER_HOME (ruta de JMeter 5.6.3)." >&2
  exit 1
fi

RESULTS="results/login-load-test.jtl"
REPORT_DIR="reports/html"
mkdir -p results logs "$REPORT_DIR"
rm -f "$RESULTS"
rm -rf "$REPORT_DIR"
mkdir -p "$REPORT_DIR"

"$JMETER_HOME/bin/jmeter" -n \
  -t login-load-test.jmx \
  -q config/user.properties \
  -l "$RESULTS" \
  -j "logs/jmeter-$(date +%Y%m%d-%H%M%S).log" \
  -e -o "$REPORT_DIR" \
  -Jprotocol="$PROTOCOL" \
  -Jhost="$HOST" \
  -Jport="$PORT" \
  -Jtps="$TPS" \
  -Jrampup="$RAMPUP" \
  -Jhold="$HOLD" \
  -Jconcurrency=200 \
  -Jmax.rt.ms=1500 \
  -Jcsv.file=data/users.csv

echo ""
echo "Reporte HTML: $REPORT_DIR/index.html"

# Validacion de umbrales (requiere PowerShell 7).
if command -v pwsh >/dev/null 2>&1; then
  pwsh -NoProfile -File scripts/validate-results.ps1 \
    -ResultsFile "$RESULTS" \
    -RampUpSeconds "$RAMPUP"
else
  echo "ERROR: se requiere PowerShell 7 (pwsh) para validar los umbrales." >&2
  exit 1
fi
