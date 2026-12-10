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
        guard let path = plan.path(from: a, to: b) else { preconditionFailure("No path: " + where_) }
        precondition(path.points.first == a && path.points.last == b, "Path doesn't start and end exactly: " + where_)
        var sum = 0.0
        for (p, q) in zip(path.points, path.points.dropFirst()) {
            precondition(plan.isClear(p, q), "Path crosses a wall at (\(p.x), \(p.y)) -> (\(q.x), \(q.y)): " + where_)
            sum += p.distance(to: q)
        }
        precondition(abs(sum - path.feet) < 0.01, "Path length is wrong: " + where_)
    }
}

func targetsAreInTheirRoom(_ name: String, _ house: House) {
    for (f, plan) in house.floors.enumerated() {
        for (i, room) in plan.rooms.enumerated() {
            let t = plan.target(ofRoom: i)
            precondition(plan.obstacle(at: t) == nil && plan.roomIndex(at: t) == i,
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
                precondition(found, "\(name) floor \(f): no path from (\(p.x), \(p.y)) by a wall of \(room.name)")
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
                    preconditionFailure("\(name) floor \(f): walking distance missing \(plan.rooms[s].name) -> \(plan.rooms[g].name)")
                }
                // An 8-way grid overstates a straight line by up to 8%.
                precondition(abs(d - path.feet) <= 1.0 + 0.08 * path.feet && d >= a.distance(to: b) - 0.5,
                             "\(name) floor \(f): walking distance \(d) vs path \(path.feet), \(plan.rooms[s].name) -> \(plan.rooms[g].name)")
                checked += 1
            }
        }
    }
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
        }
        let waterville = try load("waterville")
        let foyer = waterville.floors[0].rooms.firstIndex { $0.name == "Foyer" }!
        let t = waterville.floors[0].target(ofRoom: foyer)
        precondition(waterville.floors[0].roomIndex(at: t) == foyer, "Waterville foyer target isn't in the foyer")
    }
}
