import CoreGraphics
import Foundation

/// Spoken answers about where you are: they change as you move or turn.
/// Directions are straight lines from you, turned to the way you face;
/// distances are rough walking steps ("around 8 steps"). The floor is named
/// only when a room is on another one.
enum Answers {
    enum Side: String, CaseIterable { case ahead, left, right, behind }

    // MARK: Route

    /// "Kitchen is on your right, around 8 steps. To walk there: turn 45
    /// degrees right, 1 step." The straight-line direction builds the mental
    /// map; the walk can start another way when there's a wall between.
    static func whereIs(_ r: RoomRef, _ e: Explorer) -> String {
        let name = roomName(r, e.house)
        if isHere(r, e) { return "You're in the \(name)." }
        let leg = Directions.leg(to: r.index, onFloor: r.floor, e)?.text
        let walk = leg.map { " To walk there: " + lowerTurn($0) } ?? ""
        guard r.floor == e.floorIndex else {
            let way = r.floor > e.floorIndex ? "upstairs" : "downstairs"
            if e.isOnStairs { return "\(name) is \(way).\(leg.map { " " + $0 } ?? "")" }
            guard let s = e.floor.stairsIndex, let feet = Directions.trip(to: s, onFloor: e.floorIndex, e)?.feet else {
                return "\(name) is \(way)."
            }
            return "\(name) is \(way). The stairs are around \(steps(feet)) away.\(walk)"
        }
        let side = side(of: e.floor.target(ofRoom: r.index), e)
        guard let feet = feetTo(r, e) else { return "\(name) is \(side). There's no way there from here." }
        return "\(name) is \(side), around \(steps(feet)).\(walk)"
    }

    /// "Kitchen, around 8 steps." "Bedroom 2, upstairs, around 26 steps."
    static func howFar(_ r: RoomRef, _ e: Explorer) -> String {
        let name = roomName(r, e.house)
        if isHere(r, e) { return "You're in the \(name)." }
        guard let feet = feetTo(r, e) else { return "\(name), no way there from here." }
        let floor = r.floor == e.floorIndex ? "" : (r.floor > e.floorIndex ? ", upstairs" : ", downstairs")
        return "\(name)\(floor), around \(steps(feet))."
    }

    /// Walking feet until you're in room `r`: to its doorway on this floor, by
    /// way of the stairs on another. Nil when there's no way there.
    static func feetTo(_ r: RoomRef, _ e: Explorer) -> Double? {
        guard r.floor == e.floorIndex else { return Directions.trip(to: r.index, onFloor: r.floor, e)?.feet }
        let plan = e.floor
        guard let path = plan.path(from: e.position, to: plan.target(ofRoom: r.index)) else { return nil }
        return Directions.feet(along: path.points, toRoom: r.index, on: plan) ?? path.feet
    }

    /// "Nearest door: Opening to Dining area, turn 90 degrees right, 2 steps."
    /// Closets only when there's nothing else.
    static func nearestDoor(_ e: Explorer) -> String {
        guard let here = e.currentRoom else { return "You're outside the house." }
        let plan = e.floor
        let doors = plan.doors.indices.filter { plan.doors[$0].a == here || plan.doors[$0].b == here }
        let open = doors.filter { !e.leadsToCloset($0, from: here) }
        guard let i = (open.isEmpty ? doors : open).min(by: {
            plan.distance(toDoor: $0, from: e.position) < plan.distance(toDoor: $1, from: e.position)
        }) else { return "No doors out of the \(plan.rooms[here].name)." }
        return "Nearest door: \(e.doorPhrase(i))."
    }

    // MARK: Landmark

    /// "Yes, Kitchen." / "No, you're in the Foyer. Kitchen is ahead, around 4 steps. ..."
    static func amIIn(_ r: RoomRef, _ e: Explorer) -> String {
        if isHere(r, e) { return "Yes, \(roomName(r, e.house))." }
        let now = e.currentRoom.map { "No, you're in the \(e.floor.rooms[$0].name)." } ?? "No, you're outside the house."
        return now + " " + whereIs(r, e)
    }

    static func whichFloor(_ e: Explorer) -> String {
        e.isOnStairs ? "On the stairs, \(e.floor.name.lowercased())." : "\(e.floor.name)."
    }

    static func whatsAhead(_ e: Explorer) -> String {
        e.whatsAhead() ?? "Nothing ahead for 60 feet."
    }

    // MARK: Survey

    /// The room around you: where you are in it, then its doors, windows and
    /// features, nearest first. "You're in the Kitchen, middle of the room.
    /// Opening to Dining area, ahead, 2 steps. Window, on your left, 3 steps."
    static func layout(_ e: Explorer) -> String {
        guard let here = e.currentRoom else { return "You're outside the house." }
        let room = e.floor.rooms[here]
        let hint = e.wallHint(e.position, in: room.rect)
        let items = things(around: e).prefix(6).map { "\($0.name), \(side(of: $0.spot, e)), \(steps($0.feet))" }
        return (["You're in the \(room.name), \(hint.prefix(1).lowercased() + hint.dropFirst())"] + items)
            .joined(separator: ". ") + "."
    }

    /// One side of you: what's there, nearest first, then the wall.
    /// "On your left: Window, 3 steps, then the wall, 5 steps."
    static func oneSide(_ side: Side, _ e: Explorer) -> String {
        let lead: String
        let turn: Double
        switch side {
        case .ahead: (lead, turn) = ("Ahead", 0)
        case .left: (lead, turn) = ("On your left", -Double.pi / 2)
        case .right: (lead, turn) = ("On your right", Double.pi / 2)
        case .behind: (lead, turn) = ("Behind you", Double.pi)
        }
        let items = things(around: e).filter { quadrant(of: $0.spot, e) == side }
        var parts = items.map { "\($0.name), \(steps($0.feet))" }
        let wall = Directions.distanceToWall(e, facing: e.heading + turn)
        if let wall {
            if wall > (items.last?.feet ?? 0) + 0.5 { parts.append((parts.isEmpty ? "" : "then ") + "the wall, \(steps(wall))") }
        } else {
            parts.append("nothing else within 60 feet")
        }
        return "\(lead): " + parts.joined(separator: ", ") + "."
    }

    /// Where the rest of the house is from you, in straight lines: "Ahead:
    /// Living room and Foyer. On your left: Kitchen. Upstairs: 7 more rooms."
    /// `only` narrows it to some rooms, such as the bedrooms, called `kind`:
    /// "Bedrooms are upstairs."
    static func everything(only: [RoomRef]?, kind: String?, _ e: Explorer) -> String {
        let house = e.house
        let rooms = only ?? house.floors.indices.flatMap { f in
            house.floors[f].rooms.indices.filter { !house.floors[f].rooms[$0].isCloset }.map { RoomRef(floor: f, index: $0) }
        }
        let others = rooms.filter { !isHere($0, e) }
        let here = others.filter { $0.floor == e.floorIndex }
        let away = others.filter { $0.floor != e.floorIndex }
        let way = { (r: RoomRef) in r.floor > e.floorIndex ? "Upstairs" : "Downstairs" }
        if only != nil, here.isEmpty, let first = away.first, away.allSatisfy({ way($0) == way(first) }) {
            let word = kind.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "They"
            return "\(word.hasSuffix("s") ? word : word + "s") are \(way(first).lowercased())."
        }
        var parts: [String] = []
        let order: [(Side, String)] = [(.ahead, "Ahead"), (.right, "On your right"), (.behind, "Behind you"), (.left, "On your left")]
        for (side, lead) in order {
            let names = here.filter { quadrant(of: e.floor.target(ofRoom: $0.index), e) == side }.map { roomName($0, house) }
            if !names.isEmpty { parts.append("\(lead): \(list(names))") }
        }
        for lead in ["Upstairs", "Downstairs"] {
            let there = away.filter { way($0) == lead }
            guard !there.isEmpty else { continue }
            parts.append(only == nil ? "\(lead): \(there.count) more rooms" : "\(lead): \(list(there.map { roomName($0, house) }))")
        }
        return parts.isEmpty ? "Nothing else on this floor." : parts.joined(separator: ". ") + "."
    }

    // MARK: Helpers

    /// "ahead", "ahead on your left", "on your left", "behind you on your
    /// left", "behind you": the straight line to `target`.
    static func side(of target: CGPoint, _ e: Explorer) -> String {
        let a = turnAngle(from: e.position, to: target, heading: e.heading)
        let s = a < 0 ? "left" : "right"
        switch abs(a) {
        case ...22.5: return "ahead"
        case ...67.5: return "ahead on your \(s)"
        case ...112.5: return "on your \(s)"
        case ...157.5: return "behind you on your \(s)"
        default: return "behind you"
        }
    }

    static func quadrant(of target: CGPoint, _ e: Explorer) -> Side {
        let a = turnAngle(from: e.position, to: target, heading: e.heading)
        if abs(a) <= 45 { return .ahead }
        if abs(a) > 135 { return .behind }
        return a > 0 ? .right : .left
    }

    /// "A", "A and B", "A, B and C".
    static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + items.last!
    }

    static func roomName(_ r: RoomRef, _ h: House) -> String { h.floors[r.floor].rooms[r.index].name }

    static func isHere(_ r: RoomRef, _ e: Explorer) -> Bool {
        r.floor == e.floorIndex && r.index == e.currentRoom
    }

    /// "Turn 45 degrees right, 1 step." follows "To walk there:" in lowercase;
    /// a room's name keeps its capital.
    static func lowerTurn(_ s: String) -> String {
        let first = s.split(separator: " ").first.map { $0.lowercased() } ?? ""
        return ["turn", "straight", "half", "hold", "right"].contains(first) ? s.prefix(1).lowercased() + s.dropFirst() : s
    }

    /// The doors, windows and features of the room you're in, nearest first.
    private static func things(around e: Explorer) -> [(name: String, spot: CGPoint, feet: Double)] {
        guard let here = e.currentRoom else { return [] }
        let plan = e.floor, p = e.position
        let room = plan.rooms[here]
        var items: [(name: String, spot: CGPoint, feet: Double)] = []
        for i in plan.doors.indices where (plan.doors[i].a == here || plan.doors[i].b == here) && !e.leadsToCloset(i, from: here) {
            let spot = plan.nearestPoint(onDoor: i, from: p)
            items.append((e.doorName(plan.doors[i], from: here), spot, p.distance(to: spot)))
        }
        for f in plan.fixtures where room.rect.contains(CGPoint(x: f.cgRect.midX, y: f.cgRect.midY)) {
            let spot = CGPoint(x: f.cgRect.midX, y: f.cgRect.midY)
            items.append((f.name, spot, p.distance(to: spot)))
        }
        for spot in plan.windowSpots(inRoom: here) { items.append(("Window", spot, p.distance(to: spot))) }
        return items.sorted { $0.feet < $1.feet }
    }
}
