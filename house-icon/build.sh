#!/bin/zsh
set -eu
cd -- "${0:A:h}"
mkdir -p AppIcon.iconset
swiftc -module-cache-path ./modules -target arm64-apple-macosx14.0 -swift-version 5 main.swift -o makeicon
./makeicon "$@"
