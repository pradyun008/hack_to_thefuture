#!/usr/bin/env bash
# Records the app's routes and directions for the laptop visualizer.
# Usage: tools/record-routes.sh [source dir] [output dir]
# The source dir holds the app's Swift files (default HouseTour/HouseTour), so
# an older version exported with `git archive` can be recorded for comparison.
# Writes trips-house.json and trips-waterville.json to the output dir.
set -euo pipefail
cd "$(dirname "$0")/.."
src="${1:-HouseTour/HouseTour}"
out="${2:-.}"
mkdir -p "$out"
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
files=()
flags=()
for name in House Rail Pathfinder Explorer Directions; do
  [[ -f "$src/$name.swift" ]] && files+=("$src/$name.swift")
done
[[ -f "$src/Pathfinder.swift" ]] && flags+=(-D GRID)
# Top-level code has to live in a file called main.swift.
cp tools/route_recorder.swift "$build/main.swift"
swiftc -O ${flags[@]+"${flags[@]}"} -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$build/modules" \
  "${files[@]}" "$build/main.swift" -o "$build/recorder"
"$build/recorder" "$src/house.json" > "$out/trips-house.json"
"$build/recorder" "$src/waterville.json" > "$out/trips-waterville.json"
