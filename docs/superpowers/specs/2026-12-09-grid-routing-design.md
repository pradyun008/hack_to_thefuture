# Grid routing: directions that never point through walls

Date: 2026-12-09 · Branch: `improving-clarity`

## Why

Spoken directions and route choice ignore the wall grid. `Floor.walk` only knows which
rooms each door joins, and `place()` is a straight line from the walker to the nearest
edge of the next door. In L-shaped rooms (Waterville foyer around the stairs) and at door
frames, directions point into walls. Recorded with the app's own code, a test walker that
does exactly what each direction says reaches the room in 99 of 256 same-floor trips at
O'Donnell and 85 of 242 at Waterville. Most failures end at a door frame, told "right here".
Triple-tap snap-back has the same blind spot: 5 to 30% of indoor spots per floor snap
through a wall.

## Goals

- Every direction that tells you how to get somewhere follows a path on the wall grid.
- Directions name the next corner, and the room you're walking into when the corner is
  past a door.
- Snap-back lands on a path point you could walk to.
- Proven by a regression test over every same-floor room pair in both houses.
- The laptop visualizer artifact shows the new code's recorded output, with the old
  code's recordings beside it for comparison.

## Non-goals

- The voice assistant changes (separate piece of work).
- Breaking the laptop viewer's trail at teleports.
- Changing the guided tour path or how walking on it works.
- Changing the map files or the tracer.

## Approaches considered

- **A. One grid route (picked).** Search the walkable grid from the walker to the goal,
  straighten it into corners, speak the next corner. Never crosses a wall; distances are
  walking distances; replaces the door-only route finder for directions.
- **B. Door chain plus grid inside rooms.** Keeps door choice by straight-line distance, so
  it can still pick a worse route, and leaves two systems to maintain.
- **C. Aim at door middles and patch blocked lines with a waypoint.** Smallest change,
  but still guesses; doesn't fix L-shaped rooms in general.

The user picked A.

## Design

**Path search (new `Pathfinder.swift`, an extension of `Floor`).** A navigation grid at
0.5 ft (each node covers 2×2 map cells; blocked if any of them blocks), built lazily once
per floor. A* with 8-way moves, no corner cutting, and an extra cost near walls so paths
run through the middle of doorways rather than along their frames. The result is
straightened into corners with line-of-sight checks against walls grown by the clearance,
so straight stretches keep the same distance from walls the search kept.
`Floor.path(from:to:) -> (points: [CGPoint], feet: Double)?`.

**Room goals.** A room's target point is its centre when that's open floor inside the room,
otherwise the open cell of the room nearest its centre. Arrival is still entering the room.

**One shared "way to" helper.** `Directions.way(to target:, _ e:)` returns the first corner,
the spoken turn and steps to it (existing `turnPhrase` and `steps`), the name of the room the
straight stretch walks into if it crosses a door, the total walking distance, and the aim
point for turn ticks. "Right here" is said only when the target itself is within reach.

**Callers switched to it.** `Directions.trip`, `leg` and `stepsTo` (guide and one-time room
answer); `Explorer.route(to:)` when off the path, front door and stairs directions; the door
phrases in where-am-I, ways-out and what's-around-me (aimed at the door's middle). Rail-mode
phrases are unchanged: the guided path is already clear of walls.

**Guide timing.** As now, a new direction on entering a room. New: also when the walker comes
within 1 ft of the current corner, so turns inside a room are spoken.

**Other floors.** Unchanged shape: a path to the stairs landing, "hold still on the stairs",
then a path from the landing on the other floor.

**Snap-back.** One search outward from the walker (a distance field over the grid, capped at
the floor) and the path point with the shortest walking distance wins; the existing
tie-break toward where you already were on the path stays.

## Proof

- New `tests/RouteRegression.swift`, run by `tests/run-regressions.sh`, for both houses and
  every same-floor room pair from the room's centre: every stretch of the path is clear of
  walls; a test walker that turns the spoken amount and walks the spoken steps (and steps
  once more when told "right here"), using the real collision code, reaches the room.
- Snap-back: from every open indoor spot (1 ft spacing), the chosen path point is reachable.
- The existing regressions keep passing.

## Visualizer

Re-record with the new code (route view: the grid path, each direction's corner, the test
walker; snap view: recorded snap points instead of the JavaScript copy). Add a before/after
switch fed by recordings of the code on `main`.

## Left to the builder

Exact clearance cost and wall growth, the corner reach distance (about 1 ft), merging a
corner that's under a step away into the next, and how the line names a room when a stretch
passes through two doors.
