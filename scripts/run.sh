#!/bin/bash
# Compila, impacchetta e avvia l'app mostrando il log nel terminale.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/bundle.sh
pkill -x CallCopilot 2>/dev/null || true

# Lanciata con `open` (non eseguita direttamente) così macOS attribuisce i
# permessi all'app e non al Terminale.
OUT=$(tty 2>/dev/null || echo /dev/null)
echo "Avvio. Log anche in ~/CallCopilot/logs/app.log. Per uscire: icona nella barra dei menu → Esci."
open -W --stdout "$OUT" --stderr "$OUT" build/CallCopilot.app
