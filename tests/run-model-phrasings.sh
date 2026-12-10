#!/bin/bash
# How well questions are understood: meaning matching, with the on-device
# model settling close calls. Needs Apple Intelligence on
# this Mac, so it isn't part of run-regressions.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
build="$(mktemp -d "${TMPDIR:-/tmp}/house-tour-model.XXXXXX")"
swiftc -parse-as-library -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$build/modules" \
  HouseTour/HouseTour/House.swift HouseTour/HouseTour/Rail.swift HouseTour/HouseTour/Pathfinder.swift \
  HouseTour/HouseTour/Explorer.swift HouseTour/HouseTour/Directions.swift HouseTour/HouseTour/Guide.swift \
  HouseTour/HouseTour/Intent.swift HouseTour/HouseTour/Rooms.swift HouseTour/HouseTour/KeywordLabeller.swift \
  HouseTour/HouseTour/MeaningLabeller.swift HouseTour/HouseTour/ModelLabeller.swift \
  tests/TestSupport.swift tests/Phrasings.swift tests/ModelPhrasings.swift -O -o "$build/model"
"$build/model"
