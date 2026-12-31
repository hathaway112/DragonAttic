#!/bin/zsh
set -eu
cd "$(dirname "$0")"
dst="${1:-build/白龙小屋.app}"
bundle="$dst/Contents"
mkdir -p "$bundle/Resources" "$bundle/MacOS" build/modules
cp DragonInfo.plist "$bundle/Info.plist"
cp house-icon/AppIcon.icns assets/Attic.png assets/Dragon.png assets/Poses.png assets/Illustrations.txt "$bundle/Resources/"
flags=(-O -whole-module-optimization)
if [[ "${2:-}" == "test" ]]; then
  flags=(-Onone -D INTEGRATION)
  plutil -replace CFBundleIdentifier -string local.mafty.DragonAttic.Verify "$bundle/Info.plist"
fi
swiftc -swift-version 5 -target arm64-apple-macosx14.2 -module-cache-path build/modules "${flags[@]}" house/*.swift Shelf.swift Signals.swift Jukebox.swift -o "$bundle/MacOS/DragonAttic"
codesign --force --sign - "$dst"
codesign --verify --strict --verbose=2 "$dst"
