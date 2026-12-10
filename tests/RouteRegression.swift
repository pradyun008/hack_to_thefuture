import Foundation
import CoreGraphics

// Hardware adapters are replaced; these tests exercise the real Floor path search,
// Directions, Guide and Explorer on macOS.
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
    func turnTick(right: Bool) {}
}
final class Speaker {
    var isNarrating = false
    var said: [String] = []
    @discardableResult func request(_ message: String) -> Bool { said.append(message); return true }
    func say(_ message: String, interrupt: Bool = false, dedupe: Double = 0) { said.append(message) }
}
enum Setting {
    case wind, speakObstacles, speakRooms, speakDoors, beacon, stepTaps, speakAhead, turnTicks
    var isOn: Bool { false }
}

/// Like precondition, but says what failed in optimised builds too.
func check(_ ok: @autoclosure () -> Bool, _ message: @autoclosure () -> String) {
    if !ok() { fail(message()) }
}

func fail(_ message: String) -> Never {
    print("FAIL: " + message)
    exit(1)
}

func load(_ name: String) throws -> House {
    try House(data: Data(contentsOf: URL(fileURLWithPath: "HouseTour/HouseTour/\(name).json")))
}

/// Every ordered pair of rooms on every floor.
func eachPair(_ house: House, _ body: (Int, Floor, Int, Int) -> Void) {
    for (f, plan) in house.floors.enumerated() {
        for s in plan.rooms.indices {
            for g in plan.rooms.indices where g != s { body(f, plan, s, g) }
        }
    }
}

func pathsStayClear(_ name: String, _ house: House) {
    eachPair(house) { f, plan, s, g in
        let a = plan.target(ofRoom: s), b = plan.target(ofRoom: g)
        let where_ = "\(name) floor \(f): \(plan.rooms[s].name) -> \(plan.rooms[g].name)"
        guard let path = plan.path(from: a, to: b) else { fail("No path: " + where_) }
        check(path.points.first == a && path.points.last == b, "Path doesn't start and end exactly: " + where_)
        var sum = 0.0
        for (p, q) in zip(path.points, path.points.dropFirst()) {
            check(plan.isClear(p, q), "Path crosses a wall at (\(p.x), \(p.y)) -> (\(q.x), \(q.y)): " + where_)
            sum += p.distance(to: q)
        }
        check(abs(sum - path.feet) < 0.01, "Path length is wrong: " + where_)
    }
}

func targetsAreInTheirRoom(_ name: String, _ house: House) {
    for (f, plan) in house.floors.enumerated() {
        for (i, room) in plan.rooms.enumerated() {
            let t = plan.target(ofRoom: i)
            check(plan.obstacle(at: t) == nil && plan.roomIndex(at: t) == i,
                         "\(name) floor \(f): target of \(room.name) isn't open floor in it")
        }
    }
}

func startsNextToWalls(_ name: String, _ house: House) {
    for (f, plan) in house.floors.enumerated() {
        for (i, room) in plan.rooms.enumerated() {
            let r = room.rect
            let spots = [CGPoint(x: r.minX + 0.3, y: r.midY), CGPoint(x: r.maxX - 0.3, y: r.midY),
                         CGPoint(x: r.midX, y: r.minY + 0.3), CGPoint(x: r.midX, y: r.maxY - 0.3)]
            for p in spots where plan.obstacle(at: p) == nil && plan.roomIndex(at: p) == i {
                let found = plan.rooms.indices.contains { g in g != i && plan.path(from: p, to: plan.target(ofRoom: g)) != nil }
                check(found, "\(name) floor \(f): no path from (\(p.x), \(p.y)) by a wall of \(room.name)")
            }
        }
    }
}

func walkingDistanceAgrees(_ name: String, _ house: House) {
    for (f, plan) in house.floors.enumerated() {
        var checked = 0
        for s in plan.rooms.indices {
            let a = plan.target(ofRoom: s)
            let field = plan.walkingDistances(from: a)
            for g in plan.rooms.indices where g != s && checked < 20 {
                let b = plan.target(ofRoom: g)
                guard let path = plan.path(from: a, to: b), let d = field(b) else {
                    fail("\(name) floor \(f): walking distance missing \(plan.rooms[s].name) -> \(plan.rooms[g].name)")
                }
                // An 8-way grid overstates a straight line by up to 8%.
                check(abs(d - path.feet) <= 1.0 + 0.08 * path.feet && d >= a.distance(to: b) - 0.5,
                             "\(name) floor \(f): walking distance \(d) vs path \(path.feet), \(plan.rooms[s].name) -> \(plan.rooms[g].name)")
                checked += 1
            }
        }
    }
}


/// A walker that does exactly what each direction says: turns the spoken amount,
/// walks the spoken steps (half a step is half a stride), then asks again. Told "right here" (no aim), it steps
/// forward once. Returns the directions it was given, with where each was said
/// and what it aimed at.
@discardableResult
func follow(_ e: Explorer, to goal: Int, onFloor f: Int, limit: Int = 20,
            each: (Explorer) -> Void = { _ in }) -> [(text: String, from: CGPoint, aim: CGPoint?)] {
    var given: [(text: String, from: CGPoint, aim: CGPoint?)] = []
    e.touchDown()
    for _ in 0..<limit {
        guard e.floorIndex != f || e.currentRoom != goal, let leg = Directions.leg(to: goal, onFloor: f, e) else { break }
        let from = e.position
        given.append((leg.text, from, leg.aim))
        var steps = 1
        if let aim = leg.aim {
            let angle = turnAngle(from: from, to: aim, heading: e.heading)
            let turn = (abs(angle) / 45).rounded() * 45 * (angle < 0 ? -1 : 1)
            e.faceHead(e.heading + turn * .pi / 180)
            steps = max(1, Int((from.distance(to: aim) / Explorer.stride).rounded()))
        }
        let feet = leg.text.contains("half a step") ? Explorer.stride / 2 : Double(steps) * Explorer.stride
        for _ in 0..<Int((feet / 0.05).rounded()) {
            e.drag(by: CGVector(dx: 0, dy: -0.05))
            each(e)
        }
    }
    return given
}

func walker(_ house: House, at p: CGPoint, floor f: Int) -> Explorer {
    let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: Speaker(), onRail: false)
    e.faceHead(0)
    e.teleport(to: p, floor: f, heading: 0)
    return e
}

func walkerArrives(_ name: String, _ house: House) {
    eachPair(house) { f, plan, s, g in
        guard !plan.rooms[s].isStairs, !plan.rooms[g].isStairs else { return }
        let e = walker(house, at: plan.target(ofRoom: s), floor: f)
        let given = follow(e, to: g, onFloor: f)
        let where_ = "\(name) floor \(f): \(plan.rooms[s].name) -> \(plan.rooms[g].name)"
        for leg in given {
            if let aim = leg.aim {
                check(plan.isClear(leg.from, aim), "Direction \"\(leg.text)\" aims through a wall: " + where_)
            }
        }
        check(e.currentRoom == g, "Walker didn't arrive (\(given.map(\.text))): " + where_)
    }
}

func otherFloorLeadsToStairs(_ name: String, _ house: House) {
    guard house.floors.count == 2 else { return }
    let upstairs = house.floors[1].rooms.firstIndex { !$0.isStairs }!
    let plan = house.floors[0]
    for (s, room) in plan.rooms.enumerated() where !room.isStairs {
        let e = walker(house, at: plan.target(ofRoom: s), floor: 0)
        guard let trip = Directions.trip(to: upstairs, onFloor: 1, e) else {
            fail("\(name): no way upstairs from \(room.name)")
        }
        if let aim = trip.aim {
            check(plan.isClear(e.position, aim), "\(name): the way upstairs from \(room.name) aims through a wall")
        }
    }
}


func guideSpeaksAtCorners() throws {
    let house = try load("waterville")
    let plan = house.floors[0]
    let s = plan.rooms.firstIndex { $0.name == "Family room" }!, g = plan.rooms.firstIndex { $0.name == "Living room" }!
    let speaker = Speaker()
    let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: speaker, onRail: false)
    e.faceHead(0)
    e.teleport(to: plan.target(ofRoom: s), floor: 0, heading: 0)
    let guide = Guide(explorer: e, speech: speaker, haptics: Haptics(), audio: SpatialAudio())
    speaker.said = []
    guide.start(room: g, onFloor: 0)
    var rooms = [e.currentRoom]   // the room each thing was said in
    follow(e, to: g, onFloor: 0) { e in
        guide.update()
        while rooms.count < speaker.said.count { rooms.append(e.currentRoom) }
    }
    check(e.currentRoom == g, "Guided walker didn't arrive: \(speaker.said)")
    check(zip(speaker.said, speaker.said.dropFirst()).allSatisfy { $0 != $1 }, "Guide repeated itself: \(speaker.said)")
    let directions = Array(zip(speaker.said, rooms).dropLast())   // the last is "You're there."
    check(zip(directions, directions.dropFirst()).contains { $0.1 == $1.1 }, "Guide never spoke at a corner inside a room: \(speaker.said)")
    print("PASS: guide speaks at corners")
}


/// The first move in a spoken line: degrees to turn (+ right) and feet to walk.
/// Nil for "right here" or when the line has no move.
func parseMove(_ text: String) -> (turn: Double, feet: Double)? {
    let t = text.lowercased()
    var turn: Double
    if t.contains("straight ahead") {
        turn = 0
    } else if let r = t.range(of: #"turn (\d+) degrees( (left|right))?"#, options: .regularExpression) {
        let words = t[r].split(separator: " ")
        turn = Double(words[1])! * (words.count > 3 && words[3] == "left" ? -1 : 1)
    } else {
        return nil
    }
    if t.contains("half a step") { return (turn, Explorer.stride / 2) }
    guard let r = t.range(of: #"(\d+) steps?"#, options: .regularExpression),
          let n = Double(t[r].split(separator: " ")[0]) else { return nil }
    return (turn, n * Explorer.stride)
}

/// Does what a spoken line says, with the step gesture for whole steps.
/// Returns how far the walker actually got.
@discardableResult
func walk(_ e: Explorer, saying text: String) -> Double {
    guard let move = parseMove(text) else { return 0 }
    return walk(e, turn: move.turn, feet: move.feet)
}

/// Turns `turn` degrees (+ right) and walks `feet`. Returns how far it got.
@discardableResult
func walk(_ e: Explorer, turn: Double, feet: Double) -> Double {
    let move = (turn: turn, feet: feet)
    let start = e.position
    e.faceHead(e.heading + move.turn * .pi / 180)
    if move.feet < Explorer.stride {
        // Half a step: a short drag.
        for _ in 0..<Int((move.feet / 0.05).rounded()) { e.drag(by: CGVector(dx: 0, dy: -0.05)) }
    } else {
        // Whole steps: the step gesture, one stride each.
        for _ in 0..<Int((move.feet / Explorer.stride).rounded()) { e.takeStep(forward: true) }
    }
    return start.distance(to: e.position)
}

func frontDoorReachable(_ name: String, _ house: House) {
    for (f, plan) in house.floors.enumerated() {
        for (s, room) in plan.rooms.enumerated() where !room.isStairs {
            let speaker = Speaker()
            let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: speaker, onRail: false)
            e.faceHead(0)
            e.teleport(to: plan.target(ofRoom: s), floor: f, heading: 0)
            e.touchDown()
            var heard: [String] = []
            for _ in 0..<20 {
                if f == house.frontDoor.floor, e.position.distance(to: house.frontDoor.point) < 1.5 { break }
                if f != house.frontDoor.floor, e.isOnStairs { break }
                e.wayToFrontDoor()
                guard let line = speaker.said.last else { break }
                heard.append(line)
                if walk(e, saying: line) == 0 { break }
            }
            let done = f == house.frontDoor.floor ? e.position.distance(to: house.frontDoor.point) < 1.5 : e.isOnStairs
            check(done, "\(name) floor \(f): following the way to the front door from \(room.name) didn't get there: \(heard)")
        }
    }
}

func doorPhrasesWalkable(_ name: String, _ house: House) {
    for (f, plan) in house.floors.enumerated() {
        for (s, room) in plan.rooms.enumerated() {
            for (i, d) in plan.doors.enumerated() where d.a == s || d.b == s {
                let e = walker(house, at: plan.target(ofRoom: s), floor: f)
                e.touchDown()
                let line = e.doorPhrase(i)
                guard let move = parseMove(line) else { continue }
                let got = walk(e, saying: line)
                check(got >= move.feet - 0.3, "\(name) floor \(f): \"\(line)\" from \(room.name) walks into a wall after \(got) of \(move.feet) ft")
            }
        }
    }
}


/// Coming back to the path from anywhere indoors lands on a path point you can
/// walk to, and not much farther than the nearest one.
func snapBackIsReachable(_ name: String, _ house: House) {
    guard let rail = Rail(tour: house.tour) else { return }
    for (f, plan) in house.floors.enumerated() {
        guard let run = rail.run(onFloor: f) else { continue }
        let samples = stride(from: 0.0, through: rail.length(of: run), by: 0.5).map { rail.point(run: run, at: $0) }
        var bad: [String] = []
        for y in 0..<Int(house.height) {
            for x in 0..<Int(house.width) {
                let spot = CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)
                guard plan.obstacle(at: spot) == nil, plan.roomIndex(at: spot) != nil else { continue }
                let reach = plan.walkingDistances(from: spot)
                guard let nearest = samples.compactMap({ reach($0) }).min() else { continue }
                let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: Speaker(), onRail: false)
                e.teleport(to: spot, floor: f, heading: 0)
                e.toggleRail()
                let walk = reach(e.position)
                if plan.path(from: spot, to: e.position) == nil || walk == nil || walk! > nearest + Rail.tie + 0.01 {
                    bad.append(String(format: "(%.1f,%.1f)->(%.1f,%.1f) %@ vs %.1f", spot.x, spot.y, e.position.x, e.position.y,
                                      walk.map { String(format: "%.1f", $0) } ?? "no walk", nearest))
                }
            }
        }
        check(bad.isEmpty, "\(name) floor \(f): \(bad.count) spots snap back to a path point they can't reasonably walk to, e.g. \(bad.prefix(3))")
    }
}


/// A person following only the guide: they do the move they were told in full,
/// then the newest line they heard. If nothing new was said they tap to hear
/// the direction again (a re-ask). Returns everything said and the re-asks.
func followGuide(_ house: House, floor f: Int, from s: Int, to g: Int) -> (arrived: Bool, said: [String], reasks: Int) {
    let plan = house.floors[f]
    let speaker = Speaker()
    let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: speaker, onRail: false)
    e.faceHead(0)
    e.teleport(to: plan.target(ofRoom: s), floor: f, heading: 0)
    let guide = Guide(explorer: e, speech: speaker, haptics: Haptics(), audio: SpatialAudio())
    e.onUpdate = { guide.update() }
    speaker.said = []
    guide.start(room: g, onFloor: f)
    e.touchDown()
    var reasks = 0
    for _ in 0..<30 {
        if e.currentRoom == g { break }
        guard let line = speaker.said.last else { break }
        let heard = speaker.said.count
        let sentence = line.components(separatedBy: ". ").last { parseMove($0) != nil }
        if let sentence { walk(e, saying: sentence) } else {
            // "Right here": stand still a moment, as a person would.
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        if e.currentRoom == g { break }
        if speaker.said.count == heard {
            reasks += 1
            guide.repeatLeg()
        }
    }
    return (e.currentRoom == g, speaker.said, reasks)
}

func guideCanBeFollowed(_ name: String, _ house: House) {
    var reasks = 0, trips = 0
    eachPair(house) { f, plan, s, g in
        guard !plan.rooms[s].isStairs, !plan.rooms[g].isStairs else { return }
        trips += 1
        let r = followGuide(house, floor: f, from: s, to: g)
        let trip = "\(name) floor \(f): \(plan.rooms[s].name) -> \(plan.rooms[g].name): \(r.said)"
        check(r.arrived, "Following the guide didn't arrive: \(trip)")
        var run = 1
        for (a, b) in zip(r.said, r.said.dropFirst()) {
            run = a == b ? run + 1 : 1
            check(run <= 2, "The guide said the same line \(run) times in a row: \(trip)")
        }
        reasks += r.reasks
    }
    check(reasks * 50 <= trips, "\(name): following the guide needed \(reasks) re-asks in \(trips) trips")
}


/// Directions come as few, sizeable moves: following the guide takes 10 or
/// more lines on at most 3% of trips, and a single step or half a step is at
/// most a quarter of the moves said.
func guideUsesFewMoves(_ name: String, _ house: House) {
    var trips = 0, long = 0, moves = 0, tiny = 0
    eachPair(house) { f, plan, s, g in
        guard !plan.rooms[s].isStairs, !plan.rooms[g].isStairs else { return }
        trips += 1
        let said = followGuide(house, floor: f, from: s, to: g).said
        if said.count >= 10 { long += 1 }
        for line in said {
            guard let sentence = line.components(separatedBy: ". ").last(where: { parseMove($0) != nil }),
                  let move = parseMove(sentence) else { continue }
            moves += 1
            if move.feet <= Explorer.stride { tiny += 1 }
        }
    }
    print("  \(name): \(long) of \(trips) trips take 10+ lines; \(tiny) of \(moves) moves are 1 step or less")
    check(long * 33 <= trips, "\(name): \(long) of \(trips) guided trips take 10 or more lines")
    check(tiny * 4 <= moves, "\(name): \(tiny) of \(moves) moves are a single step or half a step")
}


/// Doing exactly what's said walks close to the grid path's length: at most
/// 1.2 x its length to the room + 3 ft on 95% of trips, and Waterville's
/// Family room -> Living room, which used to zig-zag, within 1.15 x + 2 ft.
func directionsFollowThePath(_ name: String, _ house: House) {
    var trips = 0, off: [String] = []
    eachPair(house) { f, plan, s, g in
        guard !plan.rooms[s].isStairs, !plan.rooms[g].isStairs else { return }
        trips += 1
        let start = plan.target(ofRoom: s)
        guard let path = plan.path(from: start, to: plan.target(ofRoom: g)) else { return }
        let best = Directions.feet(along: path.points, toRoom: g, on: plan) ?? path.feet
        let said = follow(walker(house, at: start, floor: f), to: g, onFloor: f) { _ in }
        let walked = said.compactMap { parseMove($0.text)?.feet }.reduce(0, +)
        let trip = String(format: "%@ -> %@ walked %.1f ft for a %.1f ft path", plan.rooms[s].name, plan.rooms[g].name, walked, best)
        if walked > 1.2 * best + 3 { off.append(trip) }
        if name == "waterville", plan.rooms[s].name == "Family room", plan.rooms[g].name == "Living room" {
            check(walked <= 1.15 * best + 2, "Directions zig-zag off the path: \(trip): \(said.map(\.text))")
        }
    }
    print("  \(name): \(off.count) of \(trips) trips walk more than 1.2 x the path + 3 ft")
    check(off.count * 20 <= trips, "\(name): \(off.count) of \(trips) trips walk well past the path, e.g. \(off.prefix(3))")
}


/// Someone who doesn't follow the guide exactly: every third move turned 45
/// degrees the wrong way, other moves of 3 steps or more a step short or long.
/// Corrected back at a spot they've been before, they take more care and do
/// that move as said: nobody makes the same mistake at the same spot forever. After each move they
/// stand still, then follow the newest line. They get there from every room
/// without tapping once. Hearing "You're there" counts: a person stops there,
/// even if the step they were taking would have carried them on.
func guideCorrectsSloppyMoves(_ name: String, _ house: House) {
    var taps = 0, trips = 0
    eachPair(house) { f, plan, s, g in
        guard !plan.rooms[s].isStairs, !plan.rooms[g].isStairs else { return }
        trips += 1
        let speaker = Speaker()
        let e = Explorer(house: house, haptics: Haptics(), audio: SpatialAudio(), speech: speaker, onRail: false)
        e.faceHead(0)
        e.teleport(to: plan.target(ofRoom: s), floor: f, heading: 0)
        let guide = Guide(explorer: e, speech: speaker, haptics: Haptics(), audio: SpatialAudio())
        e.onUpdate = { guide.update() }
        speaker.said = []
        guide.start(room: g, onFloor: f)
        e.touchDown()
        var n = 0, been: [CGPoint] = []
        let there = { e.currentRoom == g || speaker.said.last?.hasSuffix("You're there.") == true }
        for _ in 0..<30 {
            if there() { break }
            guard let line = speaker.said.last else { break }
            let heard = speaker.said.count
            n += 1
            if let sentence = line.components(separatedBy: ". ").last(where: { parseMove($0) != nil }),
               let move = parseMove(sentence) {
                // Every third move turned wrong; the others, when 3 steps or
                // more, a step short or long. Shorter counts are hard to get wrong.
                let careful = been.contains { $0.distance(to: e.position) < 1 }
                been.append(e.position)
                let turn = move.turn + (!careful && n % 3 == 0 ? (n % 2 == 0 ? 45 : -45) : 0)
                let miscount = !careful && n % 3 != 0 && move.feet >= 3 * Explorer.stride
                let feet = miscount ? move.feet + (n % 2 == 0 ? Explorer.stride : -Explorer.stride) : move.feet
                walk(e, turn: turn, feet: feet)
            } else {
                // "Right here": stand still, and the app names the room.
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            }
            if there() { break }
            // Stand still a moment.
            guide.pauseCheck(at: Date().addingTimeInterval(Guide.pauseSeconds + 0.1))
            if speaker.said.count == heard {
                taps += 1
                guide.repeatLeg()
            }
        }
        check(there(), "\(name) floor \(f): a sloppy walker didn't get from \(plan.rooms[s].name) to \(plan.rooms[g].name): \(speaker.said)")
    }
    check(taps == 0, "\(name): a sloppy walker had to tap \(taps) times in \(trips) trips")
}

@main struct RouteRegression {
    static func main() throws {
        for name in ["house", "waterville"] {
            let house = try load(name)
            targetsAreInTheirRoom(name, house)
            pathsStayClear(name, house)
            startsNextToWalls(name, house)
            walkingDistanceAgrees(name, house)
            print("PASS: \(name) grid paths")
            walkerArrives(name, house)
            otherFloorLeadsToStairs(name, house)
            print("PASS: \(name) walker arrives everywhere")
            directionsFollowThePath(name, house)
            print("PASS: \(name) directions follow the path")
            frontDoorReachable(name, house)
            doorPhrasesWalkable(name, house)
            print("PASS: \(name) front door and door directions can be walked as spoken")
            snapBackIsReachable(name, house)
            print("PASS: \(name) snap back is reachable")
            guideCanBeFollowed(name, house)
            print("PASS: \(name) the guide alone gets you there")
            guideUsesFewMoves(name, house)
            print("PASS: \(name) the guide uses few moves")
            guideCorrectsSloppyMoves(name, house)
            print("PASS: \(name) the guide corrects sloppy moves")
        }
        try guideSpeaksAtCorners()
        let waterville = try load("waterville")
        let foyer = waterville.floors[0].rooms.firstIndex { $0.name == "Foyer" }!
        let t = waterville.floors[0].target(ofRoom: foyer)
        check(waterville.floors[0].roomIndex(at: t) == foyer, "Waterville foyer target isn't in the foyer")
    }
}
