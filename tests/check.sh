#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/modules
for test in Sweep Play Windows; do
  swiftc -swift-version 5 -O -target arm64-apple-macosx14.2 -module-cache-path build/modules house/{Parkour,PlayPhysics,WindowCourse,House,Island}.swift Jukebox.swift Signals.swift Shelf.swift "tests/$test/main.swift" -o "build/check-$test"
  "build/check-$test"
done
compiler=(-swift-version 5 -O -target arm64-apple-macosx14.2 -module-cache-path build/modules)
swiftc "${compiler[@]}" Shelf.swift tests/Shelf/main.swift -o build/check-Shelf
build/check-Shelf --strip
swiftc "${compiler[@]}" Signals.swift tests/Signals/main.swift -o build/check-Signals
build/check-Signals
swiftc "${compiler[@]}" Jukebox.swift tests/Meter/Meter.swift -o build/check-Meter
build/check-Meter
