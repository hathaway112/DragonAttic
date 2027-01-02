#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
folder=build/previews
mkdir -p "$folder" build/modules
if [[ ! -e "$folder/海风手记.txt" ]];then print '今晚有海风，记得带件外套。' >"$folder/海风手记.txt"; fi
compiler=(-swift-version 5 -O -target arm64-apple-macosx14.2 -module-cache-path build/modules)
code=(house/{House,Island,Art}.swift Shelf.swift Signals.swift Jukebox.swift previews/World.swift)
swiftc "${compiler[@]}" "${code[@]}" previews/Comparison/main.swift -o "$folder/Comparison"
"$folder/Comparison"
tag=${1:-$(date +%Y%m%d-%H%M%S)}
swiftc "${compiler[@]}" "${code[@]}" previews/Movie.swift previews/Island/main.swift -o "$folder/Island"
"$folder/Island" "白龙小屋-玩法预览-$tag"
swiftc "${compiler[@]}" "${code[@]}" house/{Parkour,PlayPhysics,WindowCourse,RunnerArt}.swift previews/Movie.swift previews/Parkour/{Desktop,main}.swift -o "$folder/Parkour"
"$folder/Parkour" "白龙小屋-窗口跑酷-$tag"
