#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ ! -f CameraPro.xcodeproj/project.pbxproj ]; then
  if ! command -v xcodegen >/dev/null; then brew install xcodegen; fi
  xcodegen generate --spec project.yml
fi
xcodebuild -project CameraPro.xcodeproj -scheme CameraPro -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/DerivedData" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
APP="$PWD/build/DerivedData/Build/Products/Release-iphoneos/CameraPro.app"
test -f "$APP/Info.plist"
test -f "$APP/Resources/index.html"
mkdir -p build/ipa/Payload
rm -rf build/ipa/Payload/CameraPro.app
cp -R "$APP" build/ipa/Payload/CameraPro.app
rm -f build/CameraPro-v4.1.0-unsigned.ipa
(cd build/ipa && zip -qry ../CameraPro-v4.1.0-unsigned.ipa Payload)
unzip -t build/CameraPro-v4.1.0-unsigned.ipa
printf '\nIPA: %s\n' "$PWD/build/CameraPro-v4.1.0-unsigned.ipa"
