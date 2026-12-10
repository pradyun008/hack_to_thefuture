# Planned Moves Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Directions follow the efficient path by planning the whole series of sayable moves.
**Architecture:** A* over sayable moves in `Directions`, guided by a walking-distance field to the goal; `way()` says the first move.
**Tech Stack:** Swift; tests compiled with swiftc via `tests/run-regressions.sh`.
**Spec:** docs/superpowers/specs/2026-12-10-planned-moves-design.md

## Global Constraints
- Move phrasing unchanged: 45 degree turns, "half a step" or whole steps of 2.5 ft.
- Every spoken move's straight walk is clear of walls (`Floor.isClear`).

## Review Focus
1. Goals reached by entering a room (settle rule) vs by reaching a point (doors, front door, stairs).
2. Search budget exhausted in a big open floor: fallback still gives a move.
3. Run time per direction on a phone (release build): a few tens of ms at most.

### Task 1: Plan the series of moves

**Files:** Modify `HouseTour/HouseTour/Directions.swift`, `HouseTour/HouseTour/Pathfinder.swift`; Test `tests/RouteRegression.swift`

**Interfaces:**
- Produces: `Floor.walkingDistances(toRoom room: Int) -> (CGPoint) -> Double?` (distance to the nearest open spot in the room); `Directions.planMoves(to target: CGPoint, from p: CGPoint, heading: Double, into room: Int?, _ plan: Floor) -> [CGPoint]?` (the ends of each move).

- [ ] Step 1: failing test `directionsFollowThePath`: for every same-floor pair in both houses, a walker doing exactly what's said walks at most 1.2 x the grid path's length + 3 ft, on at least 95% of trips; and Waterville Family room -> Living room walks at most 1.15 x + 2 ft.
- [ ] Step 2: run, expect FAIL.
- [ ] Step 3: implement `walkingDistances(toRoom:)` and `planMoves`; `way()` uses its first move, falling back to `bestMove`.
- [ ] Step 4: run `bash tests/run-regressions.sh`, expect all PASS.
- [ ] Step 5: commit "Plan the whole series of moves to the goal".

### Task 2: Visualizer
- [ ] Re-record After with `tools/record-routes.sh` and republish the artifact's two After files; check Family room -> Living room.
