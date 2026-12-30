#!/bin/bash
# Archives the app and uploads it to App Store Connect for TestFlight. Usage: testflight.sh <build number>
# Needs the app record for KAM_BUNDLE_ID in App Store Connect and the Apple account signed in to Xcode. The upload can also use an App Store
# Connect API key: KAM_ASC_KEY (path of the .p8 file), KAM_ASC_KEY_ID and KAM_ASC_ISSUER.
# The upload carries no game data; testers pick their own folder in the app ("Choose game folder...").
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
. ./local.env
export KAM_BUILD_NUMBER="${1:?build number, higher than the last upload}"
export KAM_ALL_MISSIONS=YES # Testers can choose any mission, their progress stays as it is
# The archive takes the engine that lies in build/ios. Build 8 went up with an old one, without the fix it was meant to bring
KAM_TARGET=ios ./build_engine.sh > build/engine.txt 2>&1 || { tail -20 build/engine.txt; echo "engine build failed"; exit 1; }
rm -rf build/gamedata && mkdir -p build/gamedata
xcodegen > /dev/null
rm -rf build/KaM.xcarchive build/export
xcodebuild -project KaM.xcodeproj -scheme KaM -configuration Release -destination "generic/platform=iOS" \
  -archivePath build/KaM.xcarchive -derivedDataPath build/xcode-release -allowProvisioningUpdates archive 2>&1 \
  | grep -E "error:|ARCHIVE" | tee build/archive.txt
grep -q "ARCHIVE SUCCEEDED" build/archive.txt || { echo "archive failed"; exit 1; }
cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$KAM_TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>testFlightInternalTestingOnly</key><true/>
</dict></plist>
PLIST
auth=(-allowProvisioningUpdates)
[ -z "${KAM_ASC_KEY:-}" ] || auth+=(-authenticationKeyPath "$KAM_ASC_KEY" -authenticationKeyID "$KAM_ASC_KEY_ID" -authenticationKeyIssuerID "$KAM_ASC_ISSUER")
xcodebuild -exportArchive -archivePath build/KaM.xcarchive -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export "${auth[@]}" 2>&1 | grep -v "^$" | tail -15
