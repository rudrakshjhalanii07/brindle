#!/bin/bash
# Builds Brindle.app and opens it. Needs only Apple's Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
if ! xcode-select -p >/dev/null 2>&1; then
    echo "Apple's Command Line Tools are missing. Run:  xcode-select --install"; exit 1
fi
app="build/Brindle.app"
target="$(uname -m)-apple-macos14.0"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
rm -rf build
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
echo "Building..."
xcrun clang -target "$target" -isysroot "$sdk" -O2 -c ThirdParty/MultitouchBridge.c -o build/bridge.o
xcrun swiftc -target "$target" -sdk "$sdk" -swift-version 5 -O -module-name Brindle \
    -import-objc-header ThirdParty/MultitouchBridge.h Sources/*.swift build/bridge.o \
    -framework AppKit -framework CoreAudio -framework AudioToolbox -o "$app/Contents/MacOS/Brindle"
cp Info.plist "$app/Contents/"
cp Resources/Brindle.icns "$app/Contents/Resources/"
cp LICENSE "$app/Contents/Resources/LICENSE-Brindle.txt"
cp ThirdParty/LICENSE-Kinara.txt "$app/Contents/Resources/"
# The hardened runtime stops other programs loading their code into Brindle to borrow its permissions.
codesign --force --options runtime --sign - "$app"
pkill -x Brindle || true
# Each build has a new signature, so macOS must be asked for permission again.
tccutil reset Accessibility dev.brindle.app >/dev/null 2>&1 || true
tccutil reset ScreenCapture dev.brindle.app >/dev/null 2>&1 || true
open "$app"
echo "Done. Brindle is in your menu bar."
