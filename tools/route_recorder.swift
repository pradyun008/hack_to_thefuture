// Records what the app's own direction code says and does, for the laptop
// visualizer: for every pair of rooms on a floor, the route the code plans,
// each spoken direction, and where an Explorer ends up doing exactly what it
// was told; and for a 1 ft lattice of indoor spots, where "back on the path"
// puts you. Build it with tools/record-routes.sh. With -D GRID it records the
// grid path (Pathfinder.swift); without, Floor.walk's door line.
import Foundation
import CoreGraphics

// Stand-ins for the phone hardware, as in tests/RouteRegression.swift. Everything
// else is the app's real code.
final class Haptics {
    func blocked(_ kind: CellKind) {}
    func frontDoor() {}
    func stairs(up: Bool) {}
    func opening() {}
    func fixture() {}
    func path(on: Bool) {}
    func step() {}
}
final class SpatialAudio {
    func wallWarning() {}
    func face(_ heading: Double) {}
    func moveListener(to point: CGPoint) {}
    func setWind(_ on: Bool) {}
    func setBeacon(_ on: Bool) {}
    func boostBeacon() {}
    func chime() {}
    func turnTick() {}
}
final class Speaker {
    var isNarrating = false
    @discardableResult func request(_ message: String) -> Bool { true }
    func say(_ message: String, interrupt: Bool = false, dedupe: Double = 0) {}
}
enum Setting {
    case wind, speakObstacles, speakRooms, speakDoors, beacon, stepTaps, speakAhead, turnTicks
    var isOn: Bool { false }
}

struct Pt: Encodable { let x, y: Double }
func pt(_ p: CGPoint) -> Pt { Pt(x: (p.x * 100).rounded() / 100, y: (p.y * 100).rounded() / 100) }

struct Leg: Encodable {
    let text: String       // Directions.leg, exactly as spoken
    let from: Pt           // where the walker stood when it was said
    let aim: Pt?           // the point the app worked the turn and steps out from
    let turn: Int          // the spoken turn, degrees, + is right
    let feet: Double       // the spoken distance
    let walked: [Pt]       // the real Explorer's positions while doing exactly that
    let roomAfter: String
}
struct Trip: Encodable {
    let floor: Int
    let from: String, to: String
    let route: [Pt]        // the route the code plans
    let feet: Double       // its length
    let ended: String
    let first: String      // the first line, from Directions.stepsTo
    let legs: [Leg]
    let arrived: Bool
}
struct Snap: Encodable {
    let x, y, sx, sy: Double   // a spot, and where "back on the path" put you
    let walk: Double?          // the grid walk between them, -1 if none (grid builds only)
}
struct Recording: Encodable {
    let route: String      // which code planned the route
    let trips: [Trip]
    let snaps: [[Snap]]    // per floor: a spot, and where "back on the path" put you
}

/// The move in a spoken line: degrees to turn (+ right) and feet to walk.
func parseMove(_ text: String) -> (turn: Int, feet: Double)? {
    let t = text.lowercased()
    var turn = 0
    if !t.contains("straight ahead") {
        guard let r = t.range(of: #"turn (\d+) degrees( (left|right))?"#, options: .regularExpression) else { return nil }
        let words = t[r].split(separator: " ")
        turn = Int(words[1])! * (words.count > 3 && words[3] == "left" ? -1 : 1)
    }
    if t.contains("half a step") { return (turn, Explorer.stride / 2) }
    guard let r = t.range(of: #"(\d+) steps?"#, options: .regularExpression),
          let n = Double(t[r].split(separator: " ")[0]) else { return nil }
    return (turn, n * Explorer.stride)
}

let house = try House(data: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
func explorer(at p: CGPoint, floor f: Int) -> Explorer {
    let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: Speaker(), onRail: false)
    e.faceHead(0)
    e.teleport(to: p, floor: f, heading: 0)
    return e
}

var trips: [Trip] = []
for (f, plan) in house.floors.enumerated() {
    for (s, start) in plan.rooms.enumerated() where !start.isStairs {
        // Every trip starts at the room's centre, when that's open floor in the room.
        let c = CGPoint(x: start.rect.midX, y: start.rect.midY)
        guard plan.obstacle(at: c) == nil, plan.roomIndex(at: c) == s else { continue }
        for (g, goal) in plan.rooms.enumerated() where g != s && !goal.isStairs {
            let e = explorer(at: c, floor: f)
            #if GRID
            let planned = plan.path(from: c, to: plan.target(ofRoom: g))
            let route = planned?.points.map(pt) ?? []
            let feet = planned?.feet ?? 0
            #else
            let center = CGPoint(x: goal.rect.midX, y: goal.rect.midY)
            let w = plan.walk(from: c, in: s, to: g, end: center)
            var route = [pt(c)]
            if let d0 = w?.doors.first { route.append(pt(plan.nearestPoint(onDoor: d0, from: c))) }
            route += (w?.doors ?? []).map { pt(plan.doors[$0].point) } + [pt(center)]
            let feet = w?.feet ?? 0
            #endif
            let first = Directions.stepsTo(room: g, onFloor: f, e)
            var legs: [Leg] = []
            var ended = "gave up after 20 directions"
            e.touchDown()
            // Do exactly what's said: turn the spoken amount, walk the spoken
            // distance, then ask again (a single tap repeats the leg from where you are).
            for _ in 0..<20 {
                guard e.currentRoom != g, let leg = Directions.leg(to: g, onFloor: f, e) else { break }
                let from = e.position
                var move = parseMove(leg.text)
                if move == nil {
                    // "Right here": stand still, as a person would. The app's
                    // timer names the room after 0.35 s of that.
                    if plan.roomIndex(at: e.position) == g {
                        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
                        if e.currentRoom == g { break }
                    }
                    // Still not there: take a step ahead, the most a person
                    // could make of it.
                    move = (0, Explorer.stride)
                }
                guard let move else { break }
                e.faceHead(e.heading + Double(move.turn) * .pi / 180)
                var walked = [pt(from)]
                let nudges = Int((move.feet / 0.05).rounded())
                for k in 1...max(1, nudges) {
                    e.drag(by: CGVector(dx: 0, dy: -0.05))
                    if k % 10 == 0 || k == nudges { walked.append(pt(e.position)) }
                }
                legs.append(Leg(text: leg.text, from: pt(from), aim: leg.aim.map(pt), turn: move.turn, feet: move.feet,
                                walked: walked, roomAfter: e.currentRoom.map { plan.rooms[$0].name } ?? "outside"))
                if e.position.distance(to: from) < 0.05 { ended = "stuck: did what it said and didn't move"; break }
            }
            if e.currentRoom == g { ended = "arrived" }
            trips.append(Trip(floor: f, from: start.name, to: goal.name, route: route, feet: (feet * 10).rounded() / 10,
                              ended: ended, first: first, legs: legs, arrived: e.currentRoom == g))
        }
    }
}

var snaps: [[Snap]] = []
for (f, plan) in house.floors.enumerated() {
    var floorSnaps: [Snap] = []
    if let rail = Rail(tour: house.tour), rail.run(onFloor: f) != nil {
        for y in 0..<Int(house.height) {
            for x in 0..<Int(house.width) {
                let spot = CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)
                guard plan.obstacle(at: spot) == nil, plan.roomIndex(at: spot) != nil else { continue }
                let e = explorer(at: spot, floor: f)
                e.toggleRail()
                let p = pt(e.position)
                #if GRID
                let walk = plan.path(from: spot, to: e.position).map { ($0.feet * 10).rounded() / 10 } ?? -1
                #else
                let walk: Double? = nil
                #endif
                floorSnaps.append(Snap(x: spot.x, y: spot.y, sx: p.x, sy: p.y, walk: walk))
            }
        }
    }
    snaps.append(floorSnaps)
}
#if GRID
let kind = "grid"
#else
let kind = "walk"
#endif
FileHandle.standardOutput.write(try JSONEncoder().encode(Recording(route: kind, trips: trips, snaps: snaps)))
