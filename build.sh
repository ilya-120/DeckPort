#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=dist/DeckPort.app
mkdir -p .build/DeckPort.iconset "$app/Contents/MacOS" "$app/Contents/Resources/UI"
if [ ! -f .build/DeckPort.icns ] || [ scripts/icon.m -nt .build/DeckPort.icns ]; then
  scripts/cc.sh scripts/icon.m -o .build/icon
  .build/icon
  iconutil -c icns .build/DeckPort.iconset -o .build/DeckPort.icns
fi
scripts/cc.sh -O2 -Wl,-headerpad,0x1000 Sources/main.m -o .build/DeckPort
cp .build/DeckPort "$app/Contents/MacOS/"
cp .build/DeckPort.icns "$app/Contents/Resources/"
cp UI/* "$app/Contents/Resources/UI/"
cp Sources/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
