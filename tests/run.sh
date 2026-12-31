#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
case "${1:-}" in
  ""|offline|ui|background) ;;
  *) echo "Usage: $0 [offline|ui|background]" >&2; exit 64 ;;
esac
mkdir -p .build
node -e 'const b=Buffer.alloc(44100*4+44); b.write("RIFF");b.writeUInt32LE(b.length-8,4);b.write("WAVEfmt ",8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(2,22);b.writeUInt32LE(44100,24);b.writeUInt32LE(176400,28);b.writeUInt16LE(4,32);b.writeUInt16LE(16,34);b.write("data",36);b.writeUInt32LE(b.length-44,40);require("fs").writeFileSync(".build/silence.wav",b)'
if [ "${1:-}" = offline ]; then
  for file in UI/*.js; do node --check "$file"; done
  node tests/levels.js
  scripts/cc.sh tests/engine.m -o .build/engine
  exec .build/engine .build/silence.wav --offline
fi
if [ "${1:-}" = background ]; then
  node -e 'const fs=require("fs"), b=Buffer.alloc(44100*4*16+44);fs.readFileSync(".build/silence.wav").copy(b,0,0,44);b.writeUInt32LE(b.length-8,4);b.writeUInt32LE(b.length-44,40);fs.writeFileSync(".build/long.wav",b)'
  scripts/cc.sh tests/background.m -Wl,-headerpad,0x1000 -o .build/background
  exec .build/background
fi
if [ "${1:-}" != ui ]; then
  scripts/cc.sh tests/engine.m -o .build/engine
  .build/engine .build/silence.wav
  scripts/cc.sh tests/midi.m -o .build/midi
  .build/midi
fi
if [ "${1:-}" = ui ]; then
  app=.build/Test.app
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/UI"
  cp UI/* "$app/Contents/Resources/UI/"
  sed 's/DeckPort/Test/g;s/ddj400/ddj400.tests/g' Sources/Info.plist > "$app/Contents/Info.plist"
  scripts/cc.sh -DTEST_INTEGRATION=1 -Wl,-headerpad,0x1000 Sources/main.m -o "$app/Contents/MacOS/Test"
  codesign --force --sign - "$app"
  "$app/Contents/MacOS/Test"
fi
