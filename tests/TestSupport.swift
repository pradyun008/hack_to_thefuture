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
            // Turn as far as the words say, as a person would.
            let turn = saidTurn(leg.text) ?? 0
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


/// The turn a spoken line asks for, in degrees (+ right): "straight ahead" 0,
/// "turn to 3 o'clock" 90, "turn to 10:30" -45, "turn around" 180. Nil when
/// the line has no turn.
func saidTurn(_ text: String) -> Double? {
    let t = text.lowercased()
    if t.contains("straight ahead") { return 0 }
    if t.contains("turn around") { return 180 }
    guard let r = t.range(of: #"turn to (\d+)(:30| o'clock)"#, options: .regularExpression) else { return nil }
    let parts = t[r].split(separator: " ")[2].split(separator: ":")
    let hour = Double(parts[0])! + (parts.count > 1 ? 0.5 : 0)
    return hour <= 6 ? hour * 30 : (hour - 12) * 30
}
