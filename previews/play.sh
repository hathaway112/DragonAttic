#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
folder=build/previews
mkdir -p "$folder" build/modules
swiftc -swift-version 5 -O -target arm64-apple-macosx14.2 -module-cache-path build/modules \
  house/{House,Island,Art,Parkour,PlayPhysics,WindowCourse,RunnerArt}.swift \
  Shelf.swift Signals.swift Jukebox.swift previews/{World,Movie}.swift \
  previews/Parkour/Desktop.swift previews/Play/main.swift -o "$folder/Play"
"$folder/Play" "白龙小屋-窗沿与鼠标-${1:-$(date +%Y%m%d-%H%M%S)}" "${2:-}"
