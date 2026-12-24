#!/bin/bash
# Compile LearningTrack AI et crée l'installateur .dmg. Outils Apple en ligne de commande requis.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=1.3.0
TRAVAIL="${TMPDIR:-/tmp}/learningtrack-construction"      # hors d'OneDrive, qui gêne la signature
APP="$TRAVAIL/LearningTrack AI.app"
# Le SDK 27 fait de @State une macro dont le module manque aux outils en ligne de commande.
SDK26=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
if [ -z "${SDKROOT:-}" ] && [ -d "$SDK26" ]; then export SDKROOT="$SDK26"; fi
swift build -c release --product LearningTrackAI --scratch-path "$TRAVAIL/build"
BIN="$(swift build -c release --product LearningTrackAI --scratch-path "$TRAVAIL/build" --show-bin-path)"
rm -rf "$APP" "$TRAVAIL/dmg"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$TRAVAIL/dmg"
cp "$BIN/LearningTrackAI" "$APP/Contents/MacOS/"
cp Ressources/formation-ai-delivery-lead.json "$APP/Contents/Resources/"
cp -R Ressources/Langues "$APP/Contents/Resources/"
cp Ressources/AppIcon.icns "$APP/Contents/Resources/"
[ -f "Docs/Guide utilisateur.pdf" ] && cp "Docs/Guide utilisateur.pdf" "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.learningtrack.ai</string>
<key>CFBundleName</key><string>LearningTrack AI</string>
<key>CFBundleDisplayName</key><string>LearningTrack AI</string>
<key>CFBundleExecutable</key><string>LearningTrackAI</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>4</string>
<key>CFBundleDevelopmentRegion</key><string>fr</string>
<key>CFBundleLocalizations</key><array><string>fr</string><string>en</string><string>es</string><string>ar</string></array>
<key>CFBundleAllowMixedLocalizations</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.education</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
P
for l in fr en es ar; do mkdir -p "$APP/Contents/Resources/$l.lproj"; done
xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
cp -R "$APP" "$TRAVAIL/dmg/"
ln -s /Applications "$TRAVAIL/dmg/Applications"
hdiutil create -volname "LearningTrack AI" -srcfolder "$TRAVAIL/dmg" -ov -format UDZO "$TRAVAIL/LearningTrack-AI-$VERSION.dmg" >/dev/null
echo "APP=$APP"; echo "DMG=$TRAVAIL/LearningTrack-AI-$VERSION.dmg"
