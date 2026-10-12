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

# Firma ad hoc con un requisito designato stabile: solo l'identificatore del bundle.
# È questo requisito che macOS salva quando concedi un permesso (Registrazione
# schermo, Microfono…). Con quello predefinito della firma ad hoc, l'hash della
# build, ogni build sarebbe un'app nuova e i permessi andrebbero ridati ogni volta.
# Un certificato auto-firmato non risolve: sui Mac che non lo conoscono la firma
# risulta non attendibile e il permesso, pur acceso, non vale.
# Rovescio della medaglia: chiunque firmi un'app con lo stesso identificatore ne
# eredita i permessi. Accettabile per uno strumento personale, non per un'app vera.
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist")
codesign --force --sign - \
  --requirements "=designated => identifier \"$BUNDLE_ID\"" \
  "$APP"
codesign --display --requirements - "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "OK: $APP (firma ad hoc, requisito designato: identifier \"$BUNDLE_ID\")"
