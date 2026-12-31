#!/bin/bash
# Run in a clean checkout. The pkg has no installer scripts or external payloads.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Sources/Info.plist)
arch="${1:-universal}"
case "$arch" in
  universal) export DECKPORT_UNIVERSAL=1 ;;
  native) arch=$(uname -m) ;;
  *) echo "Usage: $0 [universal|native]" >&2; exit 64 ;;
esac
./build.sh
work=$(mktemp -d "$PWD/.build/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/root/DeckPort.app"
mkdir -p "$work/root"
ditto --noextattr --norsrc dist/DeckPort.app "$app"
binary="$app/Contents/MacOS/DeckPort"
if [ "$arch" = universal ]; then
  xcrun lipo -verify_arch x86_64 arm64 "$binary"
fi
mkdir -p "$app/Contents/Resources/Notices"
cp LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/Notices/"
codesign --force --sign - "$app"
codesign --verify --deep --strict --all-architectures "$app"
pkg="dist/DeckPort-$version-macOS-$arch.pkg"
pkgbuild --analyze --root "$work/root" "$work/components.plist"
/usr/libexec/PlistBuddy -c 'Set :0:BundleIsRelocatable false' \
   -c 'Set :0:BundleOverwriteAction upgrade' "$work/components.plist"
pkgbuild --root "$work/root" --component-plist "$work/components.plist" \
   --identifier local.deckport.ddj400.pkg --version "$version" \
   --install-location /Applications --ownership recommended "$pkg"
pkgutil --expand-full "$pkg" "$work/check"
codesign --verify --deep --strict --all-architectures "$work/check/Payload/DeckPort.app"
diff -qr "$app" "$work/check/Payload/DeckPort.app"
test ! -e "$work/check/Scripts"
shasum -a 256 "$pkg"
