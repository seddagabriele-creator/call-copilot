#!/bin/bash
# Compila l'app e la impacchetta in build/CallCopilot.app.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP=build/CallCopilot.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/CallCopilot "$APP/Contents/MacOS/CallCopilot"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
# Prompt e template: l'app li legge dal bundle (vedi Resources.swift).
cp -R prompts "$APP/Contents/Resources/prompts"
cp -R docs/briefs "$APP/Contents/Resources/briefs"

# Firma. Con un certificato stabile i permessi (microfono, schermo…) restano
# tra una build e l'altra; con la firma ad hoc macOS li richiede ogni volta.
# Si può forzare un'identità con SIGN_IDENTITY="…".
IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  IDENTITIES=$(security find-identity -v -p codesigning 2>/dev/null || true)
  for candidate in "Apple Development" "CallCopilot"; do
    MATCH=$(echo "$IDENTITIES" | grep -o "\"$candidate[^\"]*\"" | head -n 1 | tr -d '"' || true)
    if [ -n "$MATCH" ]; then
      IDENTITY="$MATCH"
      break
    fi
  done
fi

if [ -n "$IDENTITY" ]; then
  codesign --force --sign "$IDENTITY" "$APP"
  echo "Firmata con: $IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "Nessun certificato trovato: firma ad hoc (macOS richiederà i permessi a ogni build)."
fi
echo "OK: $APP"
