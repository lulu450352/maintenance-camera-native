#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -version
node scripts/test-camera-time.cjs
mkdir -p build
rm -rf build/CameraPro.xcresult
xcodebuild -project CameraPro.xcodeproj -scheme CameraPro -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/DerivedData" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" -resultBundlePath "$PWD/build/CameraPro.xcresult" build 2>&1 | tee "$PWD/build/xcodebuild.log"
APP="$PWD/build/DerivedData/Build/Products/Release-iphoneos/CameraPro.app"
test -f "$APP/Info.plist"
test -f "$APP/CameraWeb/index.html"
test ! -d "$APP/Resources"
mkdir -p build/ipa/Payload
rm -rf build/ipa/Payload/CameraPro.app
cp -R "$APP" build/ipa/Payload/CameraPro.app
APP="$PWD/build/ipa/Payload/CameraPro.app"
plutil -lint "$APP/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")" = tw.maintenance.camerapro.native
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Info.plist")" = 4.4.19
xattr -cr "$APP"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
rm -f build/CameraPro-v4.4.19.ipa
ditto -c -k --norsrc --keepParent "$PWD/build/ipa/Payload" "$PWD/build/CameraPro-v4.4.19.ipa"
unzip -t build/CameraPro-v4.4.19.ipa
printf '\nIPA: %s\n' "$PWD/build/CameraPro-v4.4.19.ipa"

