#!/bin/bash
set -euo pipefail
xcrun swiftc App/Catalog.swift Tests/main.swift -o testgame
./testgame
python3 icons.py
if ! command -v xcodegen >/dev/null; then brew install xcodegen; fi
xcodegen generate
build_app() {
  xcodebuild -project WristVideo.xcodeproj -target "$1" -sdk "$2" -configuration Release CONFIGURATION_BUILD_DIR="$PWD/out/$2" CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=NO build
}
build_app VideoWatch watchos
build_app WristVideo iphoneos
mkdir -p Payload/WristVideo.app/Watch
ditto out/iphoneos/WristVideo.app Payload/WristVideo.app
ditto out/watchos/VideoWatch.app Payload/WristVideo.app/Watch/VideoWatch.app
host=Payload/WristVideo.app
watch=$host/Watch/VideoWatch.app
test -x "$host/WristVideo"
test -x "$watch/VideoWatch"
test "$(plutil -extract WKCompanionAppBundleIdentifier raw "$watch/Info.plist")" = "$(plutil -extract CFBundleIdentifier raw "$host/Info.plist")"
plutil -p "$watch/Info.plist"
zip -qry WristVideo.ipa Payload
unzip -tq WristVideo.ipa
