#!/bin/bash
# Baut ein Release-Archiv ohne Zertifikat und bettet nur die Berechtigungen ad hoc ein.
# Die echte Signatur entsteht erst beim Export. So wird kein Entwicklungszertifikat je Lauf erzeugt.
# Aufruf: archive.sh <Zielpfad.xcarchive> <Build-Nummer>
set -euo pipefail
ARCHIVE=$1; BUILD=$2; LOG="${RUNNER_TEMP:-/tmp}/archive.log"
xcodebuild archive -project Tageshain.xcodeproj -scheme Tageshain -configuration Release \
  -destination "generic/platform=iOS" -archivePath "$ARCHIVE" -derivedDataPath build-release \
  CURRENT_PROJECT_VERSION="$BUILD" CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1 || {
    grep -E "error:|ARCHIVE FAILED" "$LOG" | sort -u | head -60; tail -5 "$LOG"; exit 1; }
APP="$ARCHIVE/Products/Applications/Tageshain.app"
codesign -f -s - --entitlements Config/TageshainWidgets.entitlements "$APP/PlugIns/TageshainWidgets.appex"
codesign -f -s - --entitlements Config/Tageshain.entitlements "$APP"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -p - | grep -q group.de.rj.tageshain
for BUNDLE in "$APP" "$APP/PlugIns/TageshainWidgets.appex"; do
  plutil -extract CFBundleIdentifier raw "$BUNDLE/Info.plist"
  [ "$(plutil -extract CFBundleVersion raw "$BUNDLE/Info.plist")" = "$BUILD" ]
done
for F in Assets.car PrivacyInfo.xcprivacy Morgenlicht.caf Waldglocke.caf PlugIns/TageshainWidgets.appex/PrivacyInfo.xcprivacy; do test -f "$APP/$F" || { echo "Fehlt: $F"; exit 1; }; done
# Ohne diese Daten bietet iOS „Widget bearbeiten“ und die Kontrollzentrum-Elemente nicht an.
for F in Metadata.appintents PlugIns/TageshainWidgets.appex/Metadata.appintents; do test -f "$APP/$F/extract.actionsdata" || { echo "Fehlt: $F"; exit 1; }; done
grep -q ChooseDesignIntent "$APP/PlugIns/TageshainWidgets.appex/Metadata.appintents/extract.actionsdata"
echo "Archiv in Ordnung (Build $BUILD)"
