# Grid Routing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Directions and snap-back follow paths on the wall grid, so no direction points through a wall and a walker who does what it says arrives.

**Architecture:** A new `Pathfinder.swift` adds A* over a 0.5 ft navigation grid to `Floor`, plus corner straightening and a walking-distance field. `Directions` gets one shared `way(to:)` helper built on it; the guide, one-time room answers, front door, stairs and door phrases all call it. Snap-back picks the path point with the shortest walking distance. A route recorder in `tools/` re-records trips for the laptop visualizer.

**Tech Stack:** Swift 5 (iOS 17 app, macOS command-line regressions via `swiftc`), CoreGraphics.

**Spec:** `docs/superpowers/specs/2026-12-09-grid-routing-design.md`

## Global Constraints

- Navigation grid: 0.5 ft nodes, each covering 2×2 map cells (0.25 ft), blocked if any covered cell blocks (`Floor.obstacle(at:)` non-nil).
- Moves: 8-way, no corner cutting (a diagonal needs both orthogonal neighbours free).
- Steps are `Explorer.stride` = 2.5 ft; turns stay rounded to 45° by the existing `turnPhrase`.
- "Right here" only when the target itself is under 1.5 ft away (the existing `place()` threshold).
- Rail-mode phrases (`railRoute`, `place(..., turns: false)`) are unchanged.
- Every new or changed test runs from `tests/run-regressions.sh`; all existing regressions keep passing.
- New Swift files must be added to `HouseTour/HouseTour.xcodeproj/project.pbxproj` (PBXBuildFile, PBXFileReference, the HouseTour group, the Sources phase), mirroring how `Directions.swift` is listed.

## Review Focus

1. Walker standing within 0.5 ft of a wall or door frame, where its own grid node is blocked: a path must still be found (start from the nearest free node within 1 ft). Test in Task 1.
2. Goal room whose centre is not open floor in that room (Waterville foyer: centre is in the stairs): the target is the room's open cell nearest its centre. Test in Task 1.
3. Narrow doorways (Waterville pantry and half bath, about 2.25 ft) must stay passable despite the near-wall cost. Covered by the all-pairs test in Task 1.
4. Reaching a corner must give exactly one new direction, not a repeat each frame while within reach. Test in Task 3.
5. A goal on the other floor from every room: the direction leads to the stairs along a clear stretch. Test in Task 2.

---

### Task 1: Path search on the wall grid

**Files:**
- Create: `HouseTour/HouseTour/Pathfinder.swift`
- Create: `tests/RouteRegression.swift`
- Modify: `tests/run-regressions.sh` (compile and run the new regression, see Step 2)
- Modify: `HouseTour/HouseTour.xcodeproj/project.pbxproj` (add `Pathfinder.swift`)

**Interfaces:**
- Produces, all `extension Floor` in `Pathfinder.swift`:
  - `func path(from start: CGPoint, to end: CGPoint) -> (points: [CGPoint], feet: Double)?` — `points.first == start`, `points.last == end`, only corners in between, every straight stretch clear of blocking cells. Nil when either end has no free node within 1 ft or the ends aren't connected.
  - `func target(ofRoom room: Int) -> CGPoint` — the room's centre if it's open floor in that room, else the room's open cell centre nearest the room's centre.
  - `func isClear(_ a: CGPoint, _ b: CGPoint) -> Bool` — no blocking cell on the segment, sampled every 0.1 ft.
  - `func walkingDistances(from start: CGPoint) -> (CGPoint) -> Double?` — one Dijkstra over the grid from `start`; the returned closure gives walking feet to any point (via its nearest free node within 1 ft), nil if unreachable.
- Test stubs in `tests/RouteRegression.swift` are a copy of the ones at the top of `tests/ExplorerRegression.swift`, plus `func turnTick(right: Bool) {}` on `SpatialAudio`, a `said: [String]` log on `Speaker` (append in `say` and `request`), and `Setting` gaining `.turnTicks`.

- [ ] **Step 1: Write the failing tests** in `tests/RouteRegression.swift` (`@main struct RouteRegression`), for both `house` and `waterville`:
  - `pathsStayClear`: for every floor and every ordered pair of rooms (start = `target(ofRoom: s)`), `path` is non-nil; `points.first == start`, `points.last == end`; `isClear` holds for every consecutive pair; `feet` equals the summed segment lengths within 0.01.
  - `targetsAreInTheirRoom`: for every room, `obstacle(at: target) == nil` and `roomIndex(at: target) == room`. Explicitly Waterville first floor "Foyer".
  - `startsNextToWalls`: for every room, take the four points 0.3 ft inside each wall of its rect at the rect's mid-lines; for each that is open floor, `path(from: it, to: target(ofRoom: other))` is non-nil for some other room on the floor.
  - `walkingDistanceAgrees`: for 20 room pairs per floor, `walkingDistances(from: a)(b)` is within 1.0 ft of `path(from: a, to: b)!.feet` and never less than the straight-line distance minus 0.5.
  - Print `PASS: <house> grid paths` on success; `precondition` with a message naming house, floor and rooms on failure.
- [ ] **Step 2: Add to `tests/run-regressions.sh`** a third build: `swiftc -parse-as-library` with `House.swift Rail.swift Pathfinder.swift Explorer.swift Directions.swift tests/RouteRegression.swift` into `$tour_build_dir/routes`, then run it. Also add `Pathfinder.swift Directions.swift` to the existing ExplorerRegression build (Explorer will call Directions from Task 4 on).
- [ ] **Step 3: Run `bash tests/run-regressions.sh`.** Expected: build fails, `path` / `target(ofRoom:)` not found.
- [ ] **Step 4: Implement `Pathfinder.swift`.** Grid built lazily once per `Floor` (stored in a private final class cache keyed by `ObjectIdentifier(self)`, or a lazy property if made non-private in `House.swift`). Near-wall cost: a node within 1 node (0.5 ft) of a blocked node costs ×3 to enter, within 2 nodes ×1.5. Straighten by line of sight: from each kept point, jump to the farthest later node whose segment `isClear` and keeps every sample at least 0.4 ft from blocking cells (use `distanceToBlocking(from:within:)`); if no node past the next qualifies, take the next. Add the exact `start` and `end` as first and last points.
- [ ] **Step 5: Run `bash tests/run-regressions.sh`.** Expected: all previous PASS lines, plus `PASS: house grid paths` and `PASS: waterville grid paths`.
- [ ] **Step 6: Build the app** — `xcodebuild -project HouseTour/HouseTour.xcodeproj -scheme HouseTour -destination 'generic/platform=iOS Simulator' -quiet build` succeeds.
- [ ] **Step 7: Commit** — `git add HouseTour/HouseTour/Pathfinder.swift tests/RouteRegression.swift tests/run-regressions.sh HouseTour/HouseTour.xcodeproj/project.pbxproj && git commit -m "Find paths on the wall grid"`

### Task 2: Directions follow the grid path

**Files:**
- Modify: `HouseTour/HouseTour/Directions.swift` (`trip`, `leg`, `stepsTo`; new `Way` and `way(to:)`)
- Test: `tests/RouteRegression.swift`

**Interfaces:**
- Consumes: Task 1's `path(from:to:)`, `target(ofRoom:)`.
- Produces, in `Directions.swift`:
  - `struct Way { let text: String; let aim: CGPoint?; let feet: Double; let feetToRoom: Double?; let endsIn: Int? }` — `text` like `"Kitchen, turn 90 degrees right, 5 steps"`, `"turn 45 degrees left, 3 steps"` or `"right here"` (no trailing period, first letter as-is); `aim` the corner spoken about (nil for "right here"); `feet` the whole path; `feetToRoom` the path length until it first enters `goalRoom` (nil when no goal room); `endsIn` the room the spoken stretch ends in, nil if same as now.
  - `static func way(to target: CGPoint, goalRoom: Int?, _ e: Explorer) -> Way?` — path from `e.position` on `e.floor`; skip corners under 1.5 ft away; name the stretch's end room when it differs from `e.currentRoom`, using the door's `name` if the stretch crosses a named door into it.
  - `trip` keeps its signature and tuple; `firstDoorIsGoal` now means the spoken stretch ends in the goal room; `aim` is `Way.aim`. Same-floor target is `target(ofRoom: goal)`; other floor goes to `house.stairLanding` with the existing "hold still on the stairs" wording when on the stairs.
  - `stepsTo` and `leg` keep their signatures and sentence shapes ("Family room, 22 steps. Dining room, turn 45 degrees left, 3 steps.") using `feetToRoom` for the total.

- [ ] **Step 1: Write the failing tests** in `tests/RouteRegression.swift`:
  - `walkerArrives`: for both houses, every floor, every ordered pair of non-stairs rooms, a free-roam `Explorer` (`onRail: false`) teleported to `target(ofRoom: s)` facing 0, `touchDown()`, then up to 20 times while `currentRoom != g`: take `Directions.leg(to: g, onFloor: f, e)`; if it has an aim at least 1.5 ft away, `faceHead` by the rounded turn (`turnAngle` rounded to 45°, as `turnPhrase` does) and `drag(by: CGVector(dx: 0, dy: -0.1))` for spoken steps × 25 nudges; otherwise one step forward. `precondition(e.currentRoom == g)` naming the pair. This is the recorder's test walker; today it arrives in 99 of 256 (O'Donnell) and 85 of 242 (Waterville).
  - `aimsAreClear`: in the same loop, every leg with an aim has `floor.isClear(from, aim)`.
  - `otherFloorLeadsToStairs`: from every room's target on floor 0, `Directions.trip(to:onFloor: 1)` for the first non-stairs room on floor 1 is non-nil and its aim stretch is clear (Review Focus 5).
- [ ] **Step 2: Run `bash tests/run-regressions.sh`.** Expected: `walkerArrives` fails on the first unreachable pair.
- [ ] **Step 3: Implement `Way` and `way(to:)`, then rewrite `trip`'s internals on it.** Remove `toDoorway` and `doorLeg` if nothing else uses them.
- [ ] **Step 4: Run `bash tests/run-regressions.sh`.** Expected: all PASS lines including `PASS: <house> walker arrives everywhere`.
- [ ] **Step 5: Commit** — `git commit -am "Speak directions from the grid path"`

### Task 3: Guide speaks at corners

**Files:**
- Modify: `HouseTour/HouseTour/Guide.swift` (`update()`; new `static let cornerReach = 1.0`)
- Test: `tests/RouteRegression.swift` (compile `Guide.swift` into the routes build in `tests/run-regressions.sh`)

**Interfaces:**
- Consumes: `Directions.leg` from Task 2.
- Produces: `Guide.update()` also speaks the next leg when the walker is within `cornerReach` of the current `aim` and in the same room; it then re-aims, so the same corner never triggers twice.

- [ ] **Step 1: Write the failing test** `guideSpeaksAtCorners`: Waterville first floor, Family room → Living room. Make a `Guide` with the recording `Speaker`, call `start`, then follow its aims with the Task 2 walker, calling `guide.update()` after every nudge. Assert the walker arrives, and that no two consecutive entries in `speaker.said` are identical (Review Focus 4), and that at least one direction was said while `currentRoom` stayed the same as for the previous one (a corner inside a room).
- [ ] **Step 2: Run** — expected FAIL (no corner speech).
- [ ] **Step 3: Implement the corner check in `update()`.** Room-change behaviour stays as is.
- [ ] **Step 4: Run** — expected PASS.
- [ ] **Step 5: Commit** — `git commit -am "Guide gives the next direction at each corner"`

### Task 4: Front door, stairs and door phrases use the grid

**Files:**
- Modify: `HouseTour/HouseTour/Explorer.swift` (`route(to:room:...)` off-rail branch, `frontDoorDirections`, `stairsDirections`, `whereAmI`, `waysOut`)
- Modify: `HouseTour/HouseTour/Directions.swift` (`aroundMe` door phrases)
- Test: `tests/RouteRegression.swift`

**Interfaces:**
- Consumes: `Directions.way(to:goalRoom:_:)`.
- Produces: no new API. Door phrases aim at the door's middle (`door.point`) via `way`, keeping their current wording ("Opening to Dining area, turn 90 degrees right, 2 steps"). `route(to:)` off the rail uses `way(to: target, goalRoom: room, self)`; when `way` is nil it falls back to today's `place()` sentence.

- [ ] **Step 1: Write the failing test** `frontDoorReachable`: for both houses, from every room target on the front door's floor, a free-roam walker following `Explorer.route(to: house.frontDoor.point, room: nil)`'s aim (expose the aim by having the test call `Directions.way(to: house.frontDoor.point, goalRoom: nil, e)` exactly as `frontDoorDirections` does) ends within 1.5 ft of the front door point within 20 directions.
- [ ] **Step 2: Run** — expected FAIL for at least one room.
- [ ] **Step 3: Switch the listed callers to `way`.**
- [ ] **Step 4: Run** — all PASS, including `ExplorerRegression` unchanged.
- [ ] **Step 5: Commit** — `git commit -am "Front door, stairs and door directions follow the grid"`

### Task 5: Snap back to a path point you can walk to

**Files:**
- Modify: `HouseTour/HouseTour/Rail.swift` (new `project(_:run:near:reach:)`)
- Modify: `HouseTour/HouseTour/Explorer.swift` (`toggleRail`)
- Test: `tests/RouteRegression.swift`

**Interfaces:**
- Consumes: `Floor.walkingDistances(from:)`.
- Produces: `func project(_ p: CGPoint, run: Int, near: Double?, reach: (CGPoint) -> Double?) -> Double` in `Rail` — samples the run every 0.5 ft of arc length, scores each by `reach(point)` (unreachable samples skipped), applies the existing `tie` window and `near` tie-break to walking distance, and falls back to today's straight-line `project` if no sample is reachable. `toggleRail` calls it with `floor.walkingDistances(from: position)`.

- [ ] **Step 1: Write the failing test** `snapBackIsReachable`: for both houses and every floor with a run, from every open indoor point on a 1 ft lattice (x, y at n + 0.5), a fresh free-roam `Explorer` teleported there, `toggleRail()`; assert `floor.path(from: spot, to: e.position) != nil` and its `feet` is at most the walking distance to the run's nearest reachable sample + 2.5. Today 155/2043, 242/853, 73/1399 and 262/862 spots snap through walls.
- [ ] **Step 2: Run** — expected FAIL.
- [ ] **Step 3: Implement** the new `project` and the `toggleRail` call.
- [ ] **Step 4: Run** — all PASS; `ExplorerRegression`'s route-preservation checks still pass.
- [ ] **Step 5: Commit** — `git commit -am "Snap back to the nearest path point you can walk to"`

### Task 6: Route recorder and the laptop visualizer

**Files:**
- Create: `tools/route_recorder.swift` (from the session's recorder: same hardware stubs, records per trip `floor, from, to, route` (now `path(from:to:).points`), `feet, ended, first, legs[{text, from, aim, turn, steps, walked, roomAfter}]`, and per floor a 1 ft snap lattice `{x, y, sx, sy}` from `toggleRail`)
- Create: `tools/record-routes.sh` — builds the recorder against a source directory argument (default `HouseTour/HouseTour`) and writes `trips-house.json`, `trips-waterville.json` to an output directory argument
- Modify (outside the repo): the visualizer page in the session scratchpad and its artifact (slug `1c0892ce-e9b2-4995-b2d3-7b169bd18677`)

**Interfaces:**
- Consumes: everything above, unchanged.
- Produces: recordings for the current branch and for `main` (export `main`'s `HouseTour/HouseTour` with `git archive main HouseTour/HouseTour | tar -x -C <tmp>`; `main` has no `Pathfinder.swift`, so the script compiles whichever of `House Rail Pathfinder Explorer Directions` exist).

- [ ] **Step 1: Run** `bash tools/record-routes.sh HouseTour/HouseTour <out>/after` and against the `main` export into `<out>/before`. Expected: every after-trip `ended == "arrived"`; before-trips match the session's earlier counts (99 of 256, 85 of 242).
- [ ] **Step 2: Update the page:** a Before / After switch over both route and snap views; the snap view draws recorded snap points (no JavaScript snap code left); the route view's black line is labelled with whichever code produced it ("Floor.walk's door line" before, "Grid path" after); bottom notes say what changed.
- [ ] **Step 3: Look once** at the page served locally (After on Waterville Family room → Living room shows no red).
- [ ] **Step 4: Republish** the artifact with `index.html` and the four recording files.
- [ ] **Step 5: Commit** the recorder — `git add tools/route_recorder.swift tools/record-routes.sh && git commit -m "Add a route recorder for the laptop visualizer"`
