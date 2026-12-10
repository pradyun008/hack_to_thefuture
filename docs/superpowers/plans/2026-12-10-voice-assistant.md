# Voice Assistant Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The hold-to-talk button understands questions by meaning, answers every question in the agreed grid with numbers the app calculates, and remembers the trip ("now what", "keep going", "take me there", "take me back").

**Architecture:** A labeller turns what was heard into an `Intent` (action, room words, other room words, detail). Apple's on-device model is the labeller on iOS 26 with Apple Intelligence. Keyword matching is the fallback, and it also takes over when the model fails or takes longer than 3 s. An `Assistant` class holds the memory: destination, last room mentioned, trip start, arrival, and a pending "which one?" question. It resolves room words to rooms and speaks the answer. `Answers` (about me) and `HouseFacts` (about the house) build every sentence from the map. Only open-ended house questions let the model write the reply, and only from `HouseFacts.factSheet`.

**Tech Stack:** Swift 5 and SwiftUI, iOS 17 deployment target. FoundationModels (iOS 26+) is used only behind availability checks. Tests are plain `swiftc` executables with hardware stubs, run by `tests/run-regressions.sh`.

**Spec:** `docs/superpowers/specs/2026-12-10-voice-assistant-questions.md`

## Global Constraints

- The app still runs on iOS 17. FoundationModels is only touched inside `#if canImport(FoundationModels)` plus `@available(iOS 26.0, macOS 26.0, *)`. Link it weakly (`-weak_framework FoundationModels` in OTHER_LDFLAGS).
- The model never calculates. Positions, distances, turns and steps all come from app code.
- **The guide starts only with a verb of going** (take, go, get to, bring, lead, walk, head, guide, "how do I get to"). A room alone gets a one-time answer plus "Say take me there to be guided."
- **Distances next to a direction are rough walking steps:** "around 8 steps" via `steps(_:)`. Never feet. The floor is named only when the room is on another floor.
- **Several rooms match:** ask "Which bedroom? …". Rooms with identical names (both floors' "Stairs") are not a choice: take the nearest, this floor first.
- **Can't answer:** "I don't know. You can ask me things like: where am I, what's around me, where's the kitchen, take me to the kitchen, or how many bedrooms are there." Use a real room of the house in place of "kitchen". Never guess.
- **The map wins over the summary** for counts.
- **"Where am I"** drops the floor surface.
- **"To walk there:"** is followed by a lowercase letter when the leg starts with a turn word (turn, straight, half, hold, right); room names keep their capital.
- Routes between rooms name at most 3 rooms passed through.
- The room next to the stairs skips closets.

## Review Focus

1. **Standing outside any room**, or on the stairs: every about-me and "this room" answer must say something sensible, never crash or name a nil room. Tests in Tasks 2 and 4.
2. **The model invents a room** for "this room" / "here" (seen in the spike: "what's this room like" → "kitchen"). The `room` guide offers `here`. The phrasing test checks it in Task 6.
3. **An unrelated reply to "Which bedroom?"** must drop the question and be answered normally, not taken as a choice. Test in Task 4.
4. **A room on the other floor** in where-is, how far, everything-from-here and route-between answers. Tests in Tasks 2 and 3.
5. **"Now what" right after arriving**, and "keep going" after "stop": memory must survive the guide clearing its own goal. Test in Task 4.

---

## File Structure

| File | Responsibility |
|---|---|
| `HouseTour/HouseTour/Intent.swift` (new) | `Intent`, `Action`. What was asked, before any room is resolved. |
| `HouseTour/HouseTour/Rooms.swift` (new) | `RoomRef`, `RoomMatch`, `Rooms.find`, `Rooms.choose`. Room words to rooms; the room-matching code moves here from `Question.swift`. |
| `HouseTour/HouseTour/Answers.swift` (new) | Sentences about me: where is, how far, am I in, nearest door, which floor, layout, one side, everything from here. |
| `HouseTour/HouseTour/HouseFacts.swift` (new) | Sentences about the house, plus `Floor.windowSpots(inRoom:)` and the model's fact sheet. |
| `HouseTour/HouseTour/Assistant.swift` (new) | Memory and dispatch: Intent → speech / guide / tour. |
| `HouseTour/HouseTour/KeywordLabeller.swift` (new, replaces `Question.swift`) | Offline labelling: heard → Intent. |
| `HouseTour/HouseTour/ModelLabeller.swift` (new) | On-device model labelling and open-ended answers. |
| `HouseTour/HouseTour/Guide.swift` | Adds `onArrive`. |
| `HouseTour/HouseTour/Explorer.swift` | `whereAmIText()`, no floor surface. `doorName`, `nearbyDoors`, `wallHint`, `leadsToCloset` become internal. |
| `HouseTour/HouseTour/Directions.swift` | `distanceToWall` becomes internal. |
| `HouseTour/HouseTour/AppModel.swift` | `answer(_:)` labels, then hands off to `Assistant`. |
| `HouseTour/HouseTour.xcodeproj/project.pbxproj` | New files added, `Question.swift` removed, weak link. |
| `tests/TestSupport.swift` (new) | Stubs and helpers moved out of `RouteRegression.swift`. |
| `tests/VoiceRegression.swift` (new) | Tests for Tasks 1–5. |
| `tests/ModelPhrasings.swift`, `tests/run-model-phrasings.sh` (new) | Phrasing accuracy on this Mac's model. Not in `run-regressions.sh`. |

Voice build line added to `tests/run-regressions.sh` (Task 1). Everything in the routes build, plus Intent, Rooms, Answers, HouseFacts, Assistant and KeywordLabeller, with `TestSupport.swift`, `VoiceRegression.swift` and `-O`. As each task's files appear, add them to this line and the routes line (routes needs TestSupport only).

---

### Task 1: Test support, Intent, room resolving

**Files:**
- Create: `tests/TestSupport.swift`, `tests/VoiceRegression.swift`, `HouseTour/HouseTour/Intent.swift`, `HouseTour/HouseTour/Rooms.swift`
- Modify: `tests/RouteRegression.swift` (stubs and helpers move out), `tests/run-regressions.sh`

**Interfaces:**
- Produces:
  - `enum Action: String, CaseIterable`. Cases:
    - Route about me: `goTo, mention, whereIs, howFar, nearestDoor, waysOut, frontDoor, nextStep, howMuchFurther, onTrack, whereGoing, stop, resume, takeBack`
    - Landmark about me: `whereAmI, amIIn, aroundMe, whatsAhead, walls, whichFloor`
    - Survey about me: `layout, oneSide, everything`
    - About the house: `describeRoom, tellMore, roomSize, floorSurface, windows, feature, roomType, routeBetween, distanceBetween, doorsOutside, stairs, aboutHouse, floors, roomCount, roomFloor, connects, houseQuestion`
    - Other: `tour, listRooms, unknown`
  - `struct Intent: Equatable { var action: Action; var room: String? = nil; var otherRoom: String? = nil; var detail: String? = nil }`. `room` is words as heard or given by the model ("the bedroom", "Bedroom 2", "here").
  - `struct RoomRef: Equatable, Hashable { let floor: Int; let index: Int }`
  - `enum RoomMatch: Equatable { case one(RoomRef), several(kind: String, [RoomRef]), none, here }`
  - `Rooms.find(_ words: String, in house: House, from floor: Int, at p: CGPoint) -> RoomMatch`
  - `Rooms.choose(_ heard: String, among: [RoomRef], in house: House, _ e: Explorer) -> RoomRef?`
  - `Rooms.normalize(_:)`: moved from `Question.normalize`; `Question` keeps a forwarder until Task 5.

- [ ] **Step 1: Move the support code.** Cut everything above `func pathsStayClear` in `RouteRegression.swift` (the stubs, `check`, `fail`, `load`, `eachPair`), plus `walker` and `follow`, into `tests/TestSupport.swift`. Add it to the routes build line. Run `bash tests/run-regressions.sh`.
  Expected: 22 PASS lines, exit 0.

- [ ] **Step 2: Write the failing tests** in `tests/VoiceRegression.swift`. It has `@main struct VoiceRegression` calling `roomsResolve()`, then printing `PASS: rooms resolve`. Add the voice build line to `run-regressions.sh`.
  ```swift
  func roomsResolve() throws {
      let h = try load("house"), w = try load("waterville")
      let at = CGPoint(x: 30, y: 30)
      let names = { (m: RoomMatch, h: House) -> [String] in
          if case let .several(_, refs) = m { return refs.map { h.floors[$0.floor].rooms[$0.index].name } }
          if case let .one(r) = m { return [h.floors[r.floor].rooms[r.index].name] }
          return [] }
      check(Set(names(Rooms.find("take me to the bedroom", in: h, from: 0, at: at), h)) ==
            ["Bedroom 2", "Primary bedroom", "Bedroom 3", "Bedroom 4"], "bedroom should be a choice of four")
      if case let .several(kind, _) = Rooms.find("the bedroom", in: h, from: 0, at: at) { check(kind == "bedroom", "kind word") }
      check(names(Rooms.find("bedroom 3", in: h, from: 0, at: at), h) == ["Bedroom 3"], "full name wins")
      check(names(Rooms.find("master bedroom", in: h, from: 0, at: at), h) == ["Primary bedroom"], "master = primary")
      check(names(Rooms.find("bedroom 2 closet", in: h, from: 0, at: at), h) == ["Bedroom 2 closet"], "longest name wins")
      if case let .one(r) = Rooms.find("the stairs", in: h, from: 1, at: at) { check(r.floor == 1, "stairs: this floor's") } else { fail("stairs should be one") }
      check(names(Rooms.find("a bathroom", in: w, from: 0, at: at), w).count == 4, "Waterville has four bath rooms")
      check(Rooms.find("here", in: h, from: 0, at: at) == .here && Rooms.find("this room", in: h, from: 0, at: at) == .here, "here")
      check(Rooms.find("the moon", in: h, from: 0, at: at) == .none, "no room")
      // Choosing after "Which bedroom?"
      let beds: [RoomRef] = [(1, "Bedroom 2"), (1, "Primary bedroom"), (1, "Bedroom 3"), (1, "Bedroom 4")]
          .map { f, n in RoomRef(floor: f, index: h.floors[f].rooms.firstIndex { $0.name == n }!) }
      let e = walker(h, at: h.floors[1].target(ofRoom: beds[2].index), floor: 1)
      check(Rooms.choose("bedroom 3", among: beds, in: h, e) == beds[2], "by name")
      check(Rooms.choose("the second one", among: beds, in: h, e) == beds[1], "by order")
      check(Rooms.choose("the closest one", among: beds, in: h, e) == beds[2], "nearest by walking")
      check(Rooms.choose("what's around me", among: beds, in: h, e) == nil, "unrelated isn't a choice")
  }
  ```
- [ ] **Step 3: Run it.** Run `bash tests/run-regressions.sh`. Expected: build fails, `cannot find 'Rooms' in scope`.
- [ ] **Step 4: Write `Intent.swift` and `Rooms.swift`.**
  - `find`:
    - `here`, `this room`, `in here` or `current room` alone → `.here`.
    - Otherwise use the old `Question.room` order: longest full name; then a kind word; then a room's last word.
    - A kind word with more than one match of distinct names → `.several(kind: <the kind word as heard, singular>, refs)`, in house order.
    - Identical names → nearest, this floor first (old `nearest`).
  - `choose`:
    - A name among the options (normalized, contained) wins.
    - Then ordinals, as words or digits: first/1st … fourth, and "last". "Bedroom 2" is matched as a name before "2" is taken as an ordinal.
    - Then closest / nearest / nearer, by walking distance (`floor.walkingDistances(toRoom:)` on the explorer's floor; other floors count as farther).
    - Otherwise nil.
- [ ] **Step 5: Run.** `bash tests/run-regressions.sh`. Expected: 22 route PASS lines plus `PASS: rooms resolve`, exit 0.
- [ ] **Step 6: Commit.** `git add tests HouseTour/HouseTour/Intent.swift HouseTour/HouseTour/Rooms.swift && git commit -m "Voice: intents and room resolving"`

### Task 2: Answers about me

**Files:**
- Create: `HouseTour/HouseTour/Answers.swift`
- Modify: `Explorer.swift` (`whereAmIText()`; helpers internal), `Directions.swift` (`distanceToWall` internal), `tests/VoiceRegression.swift`

**Interfaces:**
- Consumes: `RoomRef` (Task 1).
- Produces (all `static func … (…, _ e: Explorer) -> String` on `enum Answers`):
  - `whereIs(_ r: RoomRef, _ e:)`, `howFar(_ r:, _ e:)`, `amIIn(_ r:, _ e:)`
  - `nearestDoor(_ e:)`, `whichFloor(_ e:)`, `whatsAhead(_ e:)`
  - `layout(_ e:)`, `oneSide(_ side: Side, _ e:)`, `everything(only: [RoomRef]?, kind: String?, _ e:)`
  - `side(of target: CGPoint, _ e:) -> String`
  - `feetTo(_ r: RoomRef, _ e:) -> Double?`: walking feet to the room's doorway, through the stairs for another floor. Used by Assistant for "how much further".
  - `enum Side: String { case ahead, left, right, behind }`
  - `Explorer.whereAmIText() -> String`. `whereAmI()` now requests it.

- [ ] **Step 1: Write the failing tests.** Add `answersAboutMe()` to `VoiceRegression`. Place a walker with `walker(house, at: floor.target(ofRoom: i), floor:)`, then `teleport(to:floor:heading: 0)`.
  - Waterville, Family room, heading 0:
    - `whereIs(Kitchen)` == "Kitchen is on your right, around 8 steps. To walk there: turn 45 degrees right, 1 step."
  - O'Donnell, Family room, heading 0:
    - `whereIs(Laundry room)` == "Laundry room is behind you on your left, around 14 steps. To walk there: Kitchen, turn 90 degrees left, 8 steps."
    - `whereIs(Bedroom 2)` == "Bedroom 2 is upstairs. The stairs are around 15 steps away. To walk there: Kitchen, turn 90 degrees left, 8 steps."
    - `howFar(Kitchen)` has prefix "Kitchen, around " and suffix " steps."
    - `amIIn(Family room)` == "Yes, Family room."
    - `amIIn(Kitchen)` has prefix "No, you're in the Family room. Kitchen is "
    - `whereIs(Family room)` == "You're in the Family room."
    - `whichFloor` == "First floor."
    - `whereAmIText()` doesn't contain "floor." after the floor name, i.e. not "carpet floor"
    - `nearestDoor` has prefix "Nearest door: Door to Screened porch"
  - `layout` in the O'Donnell Family room:
    - has prefix "You're in the Family room, middle of the room."
    - contains "Fireplace, on your right"
    - contains "Door to Screened porch, ahead"
  - `oneSide(.right)` there has prefix "On your right: Fireplace" and contains ", then the wall, ".
  - `everything(only: nil, kind: nil)` from the O'Donnell Family room contains "Upstairs: " and none of the first-floor closets.
  - `everything(only: <the 4 bedrooms>, kind: "bedroom")` == "Bedrooms are upstairs."
  - **Outside** (teleport to `CGPoint(x: 1, y: 1)` on floor 0, checked to give `currentRoom == nil`):
    - `layout` == "You're outside the house."
    - `whereIs(Kitchen)` still has prefix "Kitchen is "
    - `amIIn(Kitchen)` has prefix "No, you're outside the house."
- [ ] **Step 2: Run.** `bash tests/run-regressions.sh`. Expected: build fails, `cannot find 'Answers'`.
- [ ] **Step 3: Write `Answers.swift`** and the Explorer/Directions access changes.
  - **Side words**, from `turnAngle`:
    - |a| ≤ 22.5: "ahead"
    - ≤ 67.5: "ahead on your left/right"
    - ≤ 112.5: "on your left/right"
    - ≤ 157.5: "behind you on your left/right"
    - otherwise "behind you"
    - `oneSide`/`everything` use quadrants of ±45°.
  - **Steps:**
    - Same floor: `Directions.feet(along: path.points, toRoom:on:) ?? path.feet` from position to `target(ofRoom:)`.
    - Other floor: `Directions.trip(...).feet`.
  - **"To walk there:"** uses `Directions.leg(...).text`, lowercased per the Global Constraint.
  - **Layout items:** each non-closet door of the room, each fixture in it, each `Floor.windowSpots(inRoom:)`, formatted "<Name>, <side>, <steps>" (windows named "Window"), nearest first, at most 6. Write `windowSpots` here in `HouseFacts.swift` with the algorithm in Task 3 Step 3. Task 3 adds its tests.
  - **`oneSide`:**
    - "On your <side>: <items in that quadrant, "<name>, <steps>">, then the wall, <steps>." For ahead, "Ahead: …".
    - Drop "then the wall" when the wall is no farther than the last item plus 0.5 ft.
    - With no items: "On your left: the wall, 5 steps."
    - No wall within 60 ft: "…, nothing else within 60 feet."
  - **`everything`:**
    - Same-floor rooms, not closets and not the current room, grouped "Ahead: A and B. On your right: C. Behind you: D. On your left: E." Empty groups are skipped.
    - Other floor: "Upstairs: N more rooms." / "Downstairs: …".
    - With `only` set, and every match on another floor: "<Kind>s are upstairs."
    - Otherwise the same groups, listing only matches, with other-floor matches by name: "Upstairs: Bedroom 2 and Bedroom 3."
- [ ] **Step 4: Run.** `bash tests/run-regressions.sh`. Expected: all PASS, plus `PASS: answers about me`.
- [ ] **Step 5: Commit.** `git commit -am "Voice: answers about where you are"` (after `git add` of Answers.swift).

### Task 3: Facts about the house

**Files:**
- Create: `HouseTour/HouseTour/HouseFacts.swift` (holds `windowSpots` from Task 2)
- Modify: `tests/VoiceRegression.swift`

**Interfaces:**
- Produces, on `enum HouseFacts`:
  - Room facts:
    - `describe(_ r: RoomRef, _ h: House) -> String`
    - `tellMore(_ r: RoomRef, _ h: House) -> String`
    - `size(_ r:, _ h:)`, `surface(_ r:, _ h:)`, `windows(_ r:, _ h:)`, `roomType(_ r:, _ h:)`, `roomFloor(_ r:, _ h:)`, `connects(_ r:, _ h:)`
  - Routes and layout:
    - `route(from a: RoomRef, to b: RoomRef, _ e: Explorer) -> String`
    - `distance(from a: RoomRef, to b: RoomRef, _ e: Explorer) -> String`
    - `doorsOutside(_ h:)`, `stairs(_ e: Explorer)`, `aboutHouse(_ h:)`
    - `floors(_ h:, detail: String?, from floor: Int)`, `roomCount(_ kind: String, _ h:)`
  - `feature(_ name: String, _ h:) -> String`
  - `factSheet(_ h: House) -> String`
  - `extension Floor { func windowSpots(inRoom r: Int) -> [CGPoint] }`

- [ ] **Step 1: Write the failing tests** `houseFacts()`. The values below are real, from the probe runs of 2026-12-10.
  - O'Donnell:
    - `route(Kitchen → Garage)` == "From the Kitchen, through the Foyer and Laundry room into the Garage, around 12 steps."
    - `route(Screened porch → Laundry room)` == "From the Screened porch, through the Family room, Dining area, Kitchen and 1 more room into the Laundry room, around 17 steps."
    - `doorsOutside` == "3 doors outside: Front door in the Foyer, Garage side door in the Garage, Garage door in the Garage."
    - `stairs` (from the Family room) has prefix "Stairs are off the Foyer."
    - `roomCount("bedroom")` == "4 bedrooms: Bedroom 2, Primary bedroom, Bedroom 3 and Bedroom 4."
    - `roomCount("bathroom")` == "2 full bathrooms and a half bath."
    - `roomFloor(Laundry room)` == "Laundry room is on the first floor."
    - `connects(Kitchen)` == "The Kitchen connects to the Formal dining room, Foyer, Storage nook and Dining area."
    - `aboutHouse` == "2011 O'Donnell Dr, Champaign, IL 61821. 4 bedrooms, 2.5 baths, 2,487 square feet, built 1985."
    - `floors(detail: "upstairs", from: 0)` == "Upstairs: Bedroom 2, Primary bedroom, Primary bath, Hall bath, Upstairs hall, Bedroom 3 and Bedroom 4."
    - `windows`: Primary bedroom "Primary bedroom has 3 windows.", Bedroom 2 "Bedroom 2 has 2 windows.", Garage "Garage has no windows."
    - `describe(Kitchen)` has prefix "Kitchen, first floor, " and contains "tile floor"/"carpet floor" or omits the surface when unknown, plus "1 window" and "ways out: ".
    - `feature("fireplace")` == "The fireplace is in the Family room."
    - `feature("piano")` == "There's no piano on the map."
    - `roomType(Half bath)` == "Half bath: a bathroom."
  - Waterville:
    - `doorsOutside` == "3 doors outside: Sliding door to the backyard in the Breakfast nook, Front door in the Foyer, Garage door in the Garage."
    - `route(Kitchen → Garage)` == "From the Kitchen, through the Breakfast nook and Laundry room into the Garage, around 9 steps."
    - `stairs` has prefix "Stairs are off the Foyer." (the closet is skipped)
    - `roomCount("bathroom")` == "3 full bathrooms and a half bath."
    - `windows(Half bath)` == "Half bath has 1 window."
    - `surface(Kitchen)` == "The Kitchen's floor isn't known."
  - Other floor:
    - `route(O'Donnell Kitchen → Bedroom 2)` has prefix "From the Kitchen, up the stairs to Bedroom 2, around " and suffix " steps."
  - Every `factSheet` line comes from these functions. The sheet contains `aboutHouse`, every non-closet room name, and the bathroom count sentence.
- [ ] **Step 2: Run.** Expected: build fails, `cannot find 'HouseFacts'`.
- [ ] **Step 3: Write `HouseFacts.swift`.**
  - **`windowSpots`:** group window cells into connected runs (8-neighbour flood fill). A run belongs to room r when one of its cells has a 4-neighbour open cell with `roomIndex == r`. Return each run's centre. Scan every cell on each call; a house is under 100k cells.
  - **`route`:**
    - The rooms passed are those sampled every 0.25 ft along `path(from: target(a), to: target(b)).points`, deduped, without the first and last.
    - Name 3 of them, then "and N more room(s)".
    - Steps: `Directions.feet(along:toRoom:on:) ?? feet`.
    - Other floor: path to `house.stairLanding`, plus landing to the target; "up the stairs"/"down the stairs".
  - **`stairs`:**
    - The first non-closet, non-outside neighbour of the stairs room.
    - Then, on the stairs' floor, " They're <side>, around N steps." (from `Answers`).
  - **Counts:**
    - Bathrooms are `kind == "bath"`; half when the name contains "half".
    - Bedrooms are names containing "bedroom", not closets.
    - Other kind words: rooms whose name contains the word.
    - Lists join with ", " and " and ".
  - **Sizes:** `room.size ?? rect` rounded to whole feet: "Kitchen is 12 by 14 feet."
  - **`tellMore`:** the `say` of the first tour step inside the room, else "That's all I know about the <room>."
  - **`factSheet`:** about house, floors with their rooms, counts, every room's describe line, doors outside, the stairs' room.
- [ ] **Step 4: Run.** Expected: all PASS, plus `PASS: house facts`.
- [ ] **Step 5: Commit.** `git add HouseTour/HouseTour/HouseFacts.swift tests && git commit -m "Voice: facts about the house"`

### Task 4: Assistant and memory

**Files:**
- Create: `HouseTour/HouseTour/Assistant.swift`
- Modify: `HouseTour/HouseTour/Guide.swift` (`var onArrive: ((RoomRef) -> Void)?`, called where "You're there." is said), `tests/VoiceRegression.swift`

**Interfaces:**
- Consumes: `Intent`, `Rooms`, `Answers`, `HouseFacts`, `Guide.start/stop/repeatLeg/running`.
- Produces:
  - `final class Assistant`, with:
    - `init(explorer: Explorer, guide: Guide, speech: Speaker, startTour: @escaping () -> Void, stopTour: @escaping () -> Bool)`. `stopTour` returns whether a tour was running.
    - `func handle(_ intent: Intent, heard: String)`
    - `var context: String`: one line per memory item for the model prompt, e.g. "Heading to: Kitchen", "Last room mentioned: Garage", "Just arrived in: Foyer", "Waiting for: which bedroom (Bedroom 2, …)".
    - `private(set) var destination: RoomRef?`, `lastMentioned: RoomRef?`, `tripStart: RoomRef?`, `arrivedIn: RoomRef?`, `pending: (intent: Intent, options: [RoomRef])?`
- Behaviour (spec, Route / about me):
  - `goTo` (room words or nil → `lastMentioned`) starts the guide. It sets `destination` and sets `tripStart` to the room you're in. It also stops a running tour.
  - `mention` gives `Answers.whereIs` + " Say take me there to be guided."
  - `nextStep`:
    - Guiding: `guide.repeatLeg()`.
    - Paused with a destination: resume.
    - After arriving: "You're in the <room>. Where to next?"
    - Otherwise: "You're not headed anywhere. Say take me to a room."
  - `stop`:
    - Guiding: `guide.stop(silently: true)`, then "Stopped. Say keep going to carry on to the <room>." The destination is kept.
    - Else stop the tour. Else "Nothing to stop."
  - `resume` restarts the guide to `destination`.
  - `takeBack` guides to `tripStart`, else "There's nowhere to go back to yet."
  - `howMuchFurther` and `whereGoing` give "<Room>, around N steps away." from `Answers.feetTo`.
  - `onTrack`: "Yes. " or "Not quite. " + `Directions.leg(...).text`. Yes means |turn to `leg.aim`| ≤ 22.5°, or no aim.
  - Arrival, via `guide.onArrive`: clears `destination` and sets `arrivedIn`.
  - **Rooms:**
    - `.several` → `pending`, then "Which <kind>? A, B, C, or D?"
    - The next `handle` first tries `Rooms.choose(heard, among:)`. A hit re-runs the pending intent with that room. A miss drops `pending` and handles normally.
    - `.here` → current room, or "You're outside the house." when nil.
    - `.none` for an action that needs a room → "Which room? Say its name."
    - Every resolved room sets `lastMentioned`.
  - `unknown` and `houseQuestion` give the can't-answer line, using the house's "Kitchen" or else its first non-closet room, lowercased. Empty `heard` gets "I didn't catch that. You can ask me things like: …".
  - Every other action maps one-to-one to `Answers`/`HouseFacts`/existing calls: `whereAmI` → `explorer.whereAmI()`, `waysOut`, `frontDoor`, `listRooms`, `aroundMe`, `walls`, `tour`. `stairs` takes no room; `roomCount`, `feature`, `floors` and `oneSide` use `detail`.
  - Speech: about-me answers use `speech.request` as today; replies to commands use `speech.say(_, interrupt: true)`.

- [ ] **Step 1: Write the failing tests** `assistantRemembers()`, using the real Guide with the stub Speaker on O'Donnell, starting in the Family room. Check `speech.said.last` and `guide.running` after each:
  1. `mention("kitchen")` → contains "Say take me there to be guided.", and the guide is not running.
  2. `goTo(nil)` ("take me there") → the guide is running and `destination` is the Kitchen.
  3. `stop` → the guide is not running; says "Stopped. Say keep going to carry on to the Kitchen."
  4. `nextStep` → the guide is running again.
  5. Drive the walker with `follow(...)` until "You're there.", then `nextStep` → "You're in the Kitchen. Where to next?"
  6. `takeBack` → the guide is running toward the Family room.
  7. `goTo("the bedroom")` → "Which bedroom? Bedroom 2, Primary bedroom, Bedroom 3, or Bedroom 4?", and the guide's goal is unchanged.
  8. Then `handle(Intent(action: .unknown), heard: "bedroom 3")` → the guide is running to Bedroom 3. A choice beats the label.
  9. `goTo("the bedroom")`, then `handle(.whereAmI, heard: "where am I")` → the pending question is dropped and a where-am-I sentence is said.
  10. `handle(.unknown, heard: "what's the weather")` → "I don't know. You can ask me things like: where am I, what's around me, where's the kitchen, take me to the kitchen, or how many bedrooms are there."
  11. Outside the house: `describeRoom("here")` → "You're outside the house."
- [ ] **Step 2: Run.** Expected: build fails, `cannot find 'Assistant'`.
- [ ] **Step 3: Write `Assistant.swift` and `Guide.onArrive`.**
- [ ] **Step 4: Run.** Expected: all PASS, plus `PASS: assistant remembers`. The route suite is still green (the Guide change is additive).
- [ ] **Step 5: Commit.** `git add -A HouseTour/HouseTour tests && git commit -m "Voice: assistant with trip memory"`

### Task 5: Keyword labeller, and wiring into the app

**Files:**
- Create: `HouseTour/HouseTour/KeywordLabeller.swift`
- Delete: `HouseTour/HouseTour/Question.swift`
- Modify: `AppModel.swift` (`answer(_:)`, `understood`, hints), `project.pbxproj` (add Intent, Rooms, Answers, HouseFacts, Assistant, KeywordLabeller; remove Question), `tests/VoiceRegression.swift`

**Interfaces:**
- Produces:
  - `enum KeywordLabeller { static func label(_ heard: String) -> Intent; static let hints: [String]; static func hints(for house: House) -> [String] }`
  - `Intent.room` is the whole normalized text when a room-taking action is chosen. `Rooms.find` picks the room out of it.

- [ ] **Step 1: Write the failing test** `keywordsLabel()`, a table of heard → action. Room words are checked by `Rooms.find` resolving them:
  - goTo:
    - "take me to the kitchen", "go to the kitchen", "how do I get to the garage"
    - "walk me to bedroom 3", "head to the kitchen", "guide me to the foyer"
  - mention: "kitchen please", "I need the bathroom"
  - whereIs: "where's the kitchen", "which way is the garage"
  - howFar: "how far is the kitchen"
  - nextStep: "now what", "what next", "where now", "again"
  - resume: "keep going", "continue", "let's go"
  - stop: "stop", "hold on", "cancel", "never mind"
  - takeBack: "take me back", "go back to where I was"
  - goTo with room nil: "take me there"
  - Today's set: whereAmI ("where am I"), aroundMe, walls, waysOut, frontDoor, listRooms, tour
  - whichFloor: "what floor am I on"
  - whatsAhead: "what's in front of me"
  - describeRoom: "tell me about the kitchen"
  - roomCount: "how many bathrooms" → detail "bathroom"
  - unknown: "what's the weather"
  - The rule test: none of the mention/whereIs/howFar phrasings label as goTo.
- [ ] **Step 2: Run.** Expected: build fails, `cannot find 'KeywordLabeller'`.
- [ ] **Step 3: Write `KeywordLabeller.swift`.**
  - Order: stop, tour, memory phrases (back, there, now what, keep going), going verbs, where/which way, how far, the old order for the rest.
  - The going verbs: "take me", "go to", "get to", "get me to", "bring me", "lead me", "walk me", "head to", "head over", "guide me", "navigate".
  - Delete `Question.swift`.
  - **AppModel:**
    - Build `Assistant` where `guide` is built. Both places (lines ~59 and ~211) are re-created on house change.
    - Pass `startTour` = `startTour()`, and `stopTour` = stop the tour if running, returning whether it was.
    - `answer(heard)` = `assistant.handle(KeywordLabeller.label(heard), heard: heard)`.
    - Log the action name and room words.
  - **pbxproj:** add new file refs and build files in the HouseTour group and Sources phase, following the existing `Guide.swift` entries. Remove `Question.swift`'s three entries.
- [ ] **Step 4: Run** `bash tests/run-regressions.sh`, then `xcodebuild -project HouseTour/HouseTour.xcodeproj -scheme HouseTour -destination 'generic/platform=iOS Simulator' -quiet build CODE_SIGNING_ALLOWED=NO`.
  Expected: all PASS, plus `PASS: keywords label`; the build exits 0.
- [ ] **Step 5: Commit.** `git add -A HouseTour tests && git commit -m "Voice: keyword labels feed the assistant"`

### Task 6: The on-device model

**Files:**
- Create: `HouseTour/HouseTour/ModelLabeller.swift`, `tests/ModelPhrasings.swift`, `tests/run-model-phrasings.sh`
- Modify: `AppModel.swift`, `project.pbxproj` (file, and `OTHER_LDFLAGS = "-weak_framework FoundationModels"` in both configurations)

**Interfaces:**
- Consumes: `Intent`, `Action`, `Assistant.context`, `HouseFacts.factSheet`, `KeywordLabeller.label`.
- Produces:
  - `enum ModelLabeller { static var isAvailable: Bool }`
  - `static func prewarm()`
  - `static func label(_ heard: String, rooms: [String], context: String) async -> Intent?` (nil on error, unavailable, or over 3 s)
  - `static func answer(_ question: String, facts: String) async -> String?` (nil when the reply is "I don't know")
  - All of it is iOS 26 / macOS 26 only inside; it reports unavailable elsewhere.

- [ ] **Step 1: Write the phrasing test** `tests/ModelPhrasings.swift`.
  - At least 5 phrasings for each of these actions, with the room expected: goTo, mention, whereIs, howFar, nextStep, resume, stop, takeBack, whereAmI, amIIn, aroundMe, whatsAhead, walls, whichFloor, layout, oneSide, everything, describeRoom, roomSize, windows, feature, routeBetween, doorsOutside, stairs, aboutHouse, roomCount, roomFloor, connects, houseQuestion, unknown.
  - Include "what's this room like" → describeRoom, room "here", and "get me to where the fridge would be" → goTo Kitchen.
  - Fail if:
    - fewer than 90% are right;
    - any phrasing without a verb of going comes back goTo;
    - any "this room"/"here" phrasing comes back with a named room.
  - `tests/run-model-phrasings.sh` builds it with the macOS SDK (Intent, Rooms, House, ModelLabeller) and runs it. It prints accuracy, the misses, and the median time.
- [ ] **Step 2: Run** `bash tests/run-model-phrasings.sh`. Expected: build fails, `cannot find 'ModelLabeller'`.
- [ ] **Step 3: Write `ModelLabeller.swift`.**
  - `@Generable struct Label { var action: LabelAction; @Guide(description: "The room they named, copied from the room list; 'here' for the room they are in; empty if none") var room: String; var otherRoom: String; @Guide(description: "A kind of room, a thing like fireplace, a side (left, right, ahead, behind), or upstairs/downstairs; empty if none") var detail: String }`
  - `@Generable enum LabelAction: String` mirrors `Action`.
  - **The session:** a fresh `LanguageModelSession(instructions:)` per question, at `temperature: 0`.
  - **The instructions:** the spike's text (one line per action with examples, and the verb-of-going rule), plus the house's room names.
  - **The prompt:** `context` lines, then `Said: "<heard>"`.
  - **The 3 s limit:** race the call against a 3 s sleep in a task group; the first to finish wins.
  - **`answer`:** instructions "Answer in one or two short sentences using only these facts about the house. If they don't say, reply exactly: I don't know." Then the facts, then the question.
  - **AppModel:**
    - Call `prewarm()` when listening starts.
    - `answer(heard)` becomes a `Task { @MainActor in … }`:
      - Use `ModelLabeller.label` when available, else `KeywordLabeller.label`.
      - For `houseQuestion`: `await ModelLabeller.answer`, and speak the reply with `speech.request`, else `assistant.handle(.unknown)`.
      - Everything else goes to `assistant.handle`.
    - A pending ask-which still goes through `assistant.handle`, which tries `Rooms.choose` first.
- [ ] **Step 4: Run** `bash tests/run-model-phrasings.sh`. Expected: "accuracy ≥ 90%", no goTo-without-verb misses, no invented rooms for "here", and the script exits 0. Tune only the instructions text to get there. Ledger the final accuracy.
- [ ] **Step 5: Run** `bash tests/run-regressions.sh` and the simulator build from Task 5. Expected: all PASS, build exit 0. Then `otool -L` on the built app binary shows FoundationModels as `weak`. Find it with `find ~/Library/Developer/Xcode/DerivedData -path '*Debug-iphonesimulator/HouseTour.app/HouseTour' | head -1`, and run `otool -l` on that binary: FoundationModels must be under `LC_LOAD_WEAK_DYLIB`.
- [ ] **Step 6: Commit.** `git add -A HouseTour tests && git commit -m "Voice: on-device model understands by meaning"`
