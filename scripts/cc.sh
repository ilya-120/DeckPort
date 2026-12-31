#!/bin/bash
set -eu
if [ -x .build/ziglang/zig ] && [ "${DECKPORT_UNIVERSAL:-0}" != 1 ]; then
  sdk="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX12.1.sdk}"
  export SDKROOT="$sdk"
  exec .build/ziglang/zig cc -target x86_64-macos.12.0 -isysroot "$sdk" -isystem "$sdk/usr/include" -F"$sdk/System/Library/Frameworks" -L"$sdk/usr/lib" -mmacosx-version-min=12.0 -fobjc-arc -fblocks -Wno-deprecated-declarations -Wno-nullability-completeness -Wno-macro-redefined -Wno-availability -Wno-gnu-folding-constant "$@" -framework Cocoa -framework WebKit -framework AudioToolbox -framework CoreAudio -framework CoreMIDI -framework CoreFoundation -lobjc
else
  if [ "${DECKPORT_UNIVERSAL:-0}" = 1 ]; then
    set -- -arch arm64 -arch x86_64 "$@"
  fi
  exec xcrun clang -mmacosx-version-min=12.0 -fobjc-arc -fblocks -Wno-deprecated-declarations "$@" -framework Cocoa -framework WebKit -framework AudioToolbox -framework CoreAudio -framework CoreMIDI -framework CoreFoundation
fi
