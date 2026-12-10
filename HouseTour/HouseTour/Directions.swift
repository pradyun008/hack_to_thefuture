import CoreGraphics
import Foundation

/// Spoken answers about the way to a room and what's around you. Every
/// direction is from where you stand, turned to the way you face right now, so
/// "turn to 3 o'clock" means your right. Kept short: the place, how far
/// to turn, how many steps.
enum Directions {
    /// Ends a line when the avatar is locked to the route, since walking the
    /// way you face needs you off it.
    static let leaveRail = "Triple tap to leave the path."

    /// "Family room, 22 steps. Formal dining room, turn to 10 o'clock, 3 steps."
    /// When the next door opens straight into the room, just that:
    /// "Kitchen, turn to 3 o'clock, 4 steps."
    static func stepsTo(room goal: Int, onFloor f: Int, _ e: Explorer) -> String {
        let name = e.house.floors[f].rooms[goal].name
        guard f != e.floorIndex || goal != e.currentRoom else { return "You're in the \(name)." }
        guard let trip = trip(to: goal, onFloor: f, e) else { return "\(name), no way there from here." }
        let next = trip.next.prefix(1).uppercased() + trip.next.dropFirst()
        let floorName = f == e.floorIndex ? "" : ", \(e.house.floors[f].name.lowercased())"
        // A door straight into the room already names it.
        let text = trip.firstDoorIsGoal ? next : "\(name)\(floorName), \(steps(trip.feet)). \(next)"
        return text + "." + (e.onRail ? " " + leaveRail : "")
    }

    /// The next leg only: "Kitchen, turn to 3 o'clock, 5 steps.", and the
    /// spot it points at. Nil once in the room. `from` works it out from
    /// another spot than where you stand: where the move you're finishing ends.
    static func leg(to goal: Int, onFloor f: Int, _ e: Explorer, from: CGPoint? = nil) -> (text: String, aim: CGPoint?)? {
        guard f != e.floorIndex || goal != e.currentRoom else { return nil }
        guard let trip = trip(to: goal, onFloor: f, e, from: from) else { return ("No way there from here.", nil) }
        return (trip.next.prefix(1).uppercased() + trip.next.dropFirst() + ".", trip.aim)
    }

    /// The whole walk's length and how to start it. The length stops where the
    /// route walks into the goal room, since walking in is when "You're there" is
    /// said. `next` is the next stretch of the route, named by the room it walks
    /// into ("kitchen, turn to 3 o'clock, 5 steps"), or the stairs when the
    /// goal is on the other floor. `way` is `next` without the room's name.
    /// `aim` is the corner `next` points at, nil when there's nothing to turn toward.
    static func trip(to goal: Int, onFloor f: Int, _ e: Explorer, from: CGPoint? = nil)
        -> (feet: Double, next: String, way: String, firstDoorIsGoal: Bool, aim: CGPoint?)? {
        let plan = e.floor
        guard f != e.floorIndex else {
            let target = plan.rooms[goal].isStairs ? e.house.stairLanding ?? plan.target(ofRoom: goal) : plan.target(ofRoom: goal)
            guard let w = way(to: target, goalRoom: goal, e, from: from) else { return nil }
            return (w.feetToRoom ?? w.feet, w.text, w.phrase, w.endsIn == goal, w.aim)
        }
        // The other floor: to the stairs here, then from the stairs there.
        let there = e.house.floors[f]
        guard let stairs = plan.stairsIndex, let landing = e.house.stairLanding,
              let down = there.path(from: landing, to: there.target(ofRoom: goal)) else { return nil }
        let rest = feet(along: down.points, toRoom: goal, on: there) ?? down.feet
        if room(at: from, e) == stairs {
            let next = f > e.floorIndex ? "hold still on the stairs to climb" : "hold still on the stairs to go down"
            return (rest, next, next, false, nil)
        }
        guard let up = way(to: landing, goalRoom: stairs, e, from: from) else { return nil }
        return (up.feet + rest, up.text, up.phrase, false, up.aim)
    }

    /// The next stretch of a walking route on the grid, from where you stand,
    /// turned to the way you face.
    struct Way {
        /// "Kitchen, turn to 3 o'clock, 5 steps", or without the room's name
        /// when the stretch stays in this room, or "right here".
        let text: String
        /// `text` without the room's name.
        let phrase: String
        /// The room's (or named door's) name `text` starts with, if any.
        let label: String?
        /// The corner the stretch ends at. Nil for "right here".
        let aim: CGPoint?
        /// The whole route.
        let feet: Double
        /// The route up to where it first walks into `goalRoom`, if one was given.
        let feetToRoom: Double?
        /// The room the stretch ends in, when that's not the room you're in.
        let endsIn: Int?
    }

    /// The way to `target` on this floor along the grid route, a corner at a time.
    /// Corners under 1.5 ft away are passed over when the next one is in plain
    /// view. Nil when there's no route.
    static func way(to target: CGPoint, goalRoom: Int?, _ e: Explorer, from: CGPoint? = nil) -> Way? {
        let p = from ?? e.position, plan = e.floor
        if p.distance(to: target) < 1.5, plan.isClear(p, target), goalRoom == nil || plan.roomIndex(at: p) == goalRoom {
            return Way(text: "right here", phrase: "right here", label: nil, aim: nil, feet: p.distance(to: target),
                       feetToRoom: 0, endsIn: nil)
        }
        guard let route = plan.path(from: p, to: target) else { return nil }
        // The plan checks each move in pieces as it lengthens it; the move said
        // must also pass the whole-line check, else the one-move pick stands in.
        let planned = planMoves(to: target, from: p, heading: e.heading, into: goalRoom, plan)?.first
        let corner = planned.flatMap { plan.isClear(p, $0) ? $0 : nil }
            ?? bestMove(to: target, from: p, heading: e.heading, into: goalRoom, plan) ?? route.points[1]
        let here = room(at: from, e)
        // The room the move ends in. A spot in a doorway between rooms has none.
        let ends = plan.roomIndex(at: corner)
        let endsIn = ends == here ? nil : ends
        let d = p.distance(to: corner)
        let phrase = abs(d - Explorer.stride / 2) < 0.01 ? turnPhrase(from: p, to: corner, heading: e.heading) + ", half a step"
            : d >= 1.5 ? place(from: p, to: corner, heading: e.heading)
            : turnPhrase(from: p, to: corner, heading: e.heading) + ", 1 step"
        let name = endsIn.map { room in doorName(into: room, from: here, between: p, corner, plan) ?? plan.rooms[room].name }
        return Way(text: name.map { "\($0), \(phrase)" } ?? phrase, phrase: phrase, label: name, aim: corner, feet: route.feet,
                   feetToRoom: goalRoom.flatMap { feet(along: route.points, toRoom: $0, on: plan) }, endsIn: endsIn)
    }

    /// The whole series of moves to the goal, each one sayable (a clock hour
    /// from the way you face, so 30 degree steps, then half a step or 1 to 12
    /// whole steps) with a clear walk: the series that's cheapest to follow,
    /// counting feet walked, `movePenalty` per move (`shortPenalty` more for a
    /// step or less) and `turnPenalty` per clock hour turned. The goal is settling in `room` (see `settles`) or, without a
    /// room, ending within 1.5 ft of `target` with a clear line to it. Returns
    /// where each move ends; nil when none is found within `planBudget` spots.
    static func planMoves(to target: CGPoint, from p: CGPoint, heading: Double, into room: Int?,
                          _ plan: Floor) -> [CGPoint]? {
        let left = room.map { plan.walkingDistances(toRoom: $0) } ?? plan.roughWalkingDistances(from: target)
        guard left(p) != nil else { return nil }
        struct Spot { let p: CGPoint; let dir: Int; let cost: Double; let parent: Int }
        var spots = [Spot(p: p, dir: 0, cost: 0, parent: -1)]
        var heap = Heap()
        var seen: [Int: Double] = [:]
        let key = { (q: CGPoint) in Int((q.x * 4).rounded()) &* 100_003 &+ Int((q.y * 4).rounded()) }
        // Never fewer feet than 0.9 x the grid distance (it runs up to 8% long),
        // and at least one more move.
        let estimate = { (q: CGPoint) in 0.9 * (left(q) ?? 0) + movePenalty }
        heap.push(0, estimate(p))
        seen[key(p)] = 0
        let lengths = [Explorer.stride / 2] + (1...12).map { Double($0) * Explorer.stride }
        while let i = heap.pop() {
            let at = spots[i]
            if at.dir < 0 {
                // A finished series, popped first, so the cheapest: its move ends.
                var ends: [CGPoint] = [], j = i
                while j > 0 { ends.append(spots[j].p); j = spots[j].parent }
                return ends.reversed()
            }
            if seen[key(at.p)].map({ $0 < at.cost - 1e-9 }) == true { continue }
            if spots.count > planBudget { return nil }
            for k in 0..<12 {
                let angle = heading + Double(k) * .pi / 6
                let turns = i == 0 ? min(k, 12 - k) : min((k - at.dir + 12) % 12, (at.dir - k + 12) % 12)
                var last = at.p
                for walk in lengths {
                    let end = CGPoint(x: at.p.x + sin(angle) * walk, y: at.p.y - cos(angle) * walk)
                    guard plan.isClear(last, end) else { break }
                    last = end
                    let cost = at.cost + walk + movePenalty + Double(turns) * turnPenalty
                        + (walk <= Explorer.stride ? shortPenalty : 0)
                    let done = room.map { settles(in: $0, from: at.p, to: end, plan) }
                        ?? (end.distance(to: target) < 1.5 && plan.isClear(end, target))
                    if done {
                        // Marked finished (dir < 0), it's returned when popped.
                        spots.append(Spot(p: end, dir: -1 - k, cost: cost, parent: i))
                        heap.push(spots.count - 1, cost)
                        continue
                    }
                    guard left(end) != nil, cost < seen[key(end)] ?? .infinity else { continue }
                    seen[key(end)] = cost
                    spots.append(Spot(p: end, dir: k, cost: cost, parent: i))
                    heap.push(spots.count - 1, cost + estimate(end))
                }
            }
        }
        return nil
    }

    /// Planning costs, in feet: each move to follow, and each clock hour (30
    /// degrees) turned, the same per degree as when moves were 45 degrees apart.
    static let movePenalty = 5.0
    static let turnPenalty = 0.25 * 30 / 45
    /// Extra for a move of a step or less: a string of them is hard to follow.
    static let shortPenalty = 1.5
    /// The most spots a plan may look at before giving up.
    static let planBudget = 20_000

    /// The next move to say: a turn to a clock hour (30 degree steps), then half a step or 1
    /// to 12 whole steps, with a clear walk, that leaves little walking
    /// distance to `target` (see `slack`). A move into `room` counts as
    /// arriving. Nil when no move gets at least half a foot closer.
    static func bestMove(to target: CGPoint, from p: CGPoint, heading: Double, into room: Int? = nil,
                         _ plan: Floor) -> CGPoint? {
        let remaining = plan.walkingDistances(from: target)
        guard let now = remaining(p) else { return nil }
        var moves: [(end: CGPoint, left: Double, turn: Int, walk: Double)] = []
        for k in -5...6 {
            let dir = heading + Double(k) * .pi / 6
            for walk in [Explorer.stride / 2] + (1...12).map({ Double($0) * Explorer.stride }) {
                let end = CGPoint(x: p.x + sin(dir) * walk, y: p.y - cos(dir) * walk)
                guard plan.isClear(p, end) else { break }
                // Walking into the goal room is as good as it gets.
                guard let reach = remaining(end) else { continue }
                let left = room.map { settles(in: $0, from: p, to: end, plan) } == true ? 0 : reach
                guard left < now - 0.5 else { continue }
                moves.append((end, left, k, walk))
            }
        }
        // Fewer, longer moves are easier to follow than a string of single
        // steps, so a move that leaves at most a foot more to walk than the
        // best one still counts; of those, the longest, then the smallest turn.
        guard let least = moves.map(\.left).min() else { return nil }
        return moves.filter { $0.left <= least + Self.slack }
            .min { ($0.walk, -abs($0.turn), -$0.left) > ($1.walk, -abs($1.turn), -$1.left) }?.end
    }

    /// How many feet more left to walk a longer move may leave than the best one.
    static let slack = 1.0

    /// The move from `a` to `b` ends more than 1 ft inside `room`, which is how
    /// far in the walker has to be before it counts as having walked in.
    private static func settles(in room: Int, from a: CGPoint, to b: CGPoint, _ plan: Floor) -> Bool {
        let d = a.distance(to: b), n = max(1, Int((d / 0.1).rounded(.up)))
        var inside = 0.0
        for k in (0...n).reversed() {
            let t = Double(k) / Double(n)
            guard plan.roomIndex(at: CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)) == room else { break }
            inside = d * (1 - t)
        }
        return inside > 1.1
    }

    /// The room you're in, or the room at `spot` when working from there.
    private static func room(at spot: CGPoint?, _ e: Explorer) -> Int? {
        spot.flatMap { e.floor.roomIndex(at: $0) } ?? e.currentRoom ?? e.floor.roomIndex(at: e.position)
    }

    /// The name of a named door ("Front door") the stretch from `a` to `b` walks
    /// through on its way into `room`, if there is one.
    private static func doorName(into room: Int, from here: Int?, between a: CGPoint, _ b: CGPoint, _ plan: Floor) -> String? {
        for (i, d) in plan.doors.enumerated() where d.name != nil && (d.a == room || d.b == room) && (d.a == here || d.b == here) {
            let (s, t) = plan.doorSpans[i]
            let n = max(1, Int((a.distance(to: b) / 0.25).rounded(.up)))
            for k in 0...n {
                let q = CGPoint(x: a.x + (b.x - a.x) * Double(k) / Double(n), y: a.y + (b.y - a.y) * Double(k) / Double(n))
                if distance(from: q, toSegment: s, t) < 0.75 { return d.name }
            }
        }
        return nil
    }

    private static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y, len2 = dx * dx + dy * dy
        let t = len2 > 0 ? max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2)) : 0
        return p.distance(to: CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }

    /// Feet along `points` until they first walk into `room`. Nil if they never do.
    static func feet(along points: [CGPoint], toRoom room: Int, on plan: Floor) -> Double? {
        var walked = 0.0
        for (a, b) in zip(points, points.dropFirst()) {
            let d = a.distance(to: b), n = max(1, Int((d / 0.25).rounded(.up)))
            for k in 0...n {
                let t = Double(k) / Double(n)
                if plan.roomIndex(at: CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)) == room { return walked + d * t }
            }
            walked += d
        }
        return nil
    }

    /// "kitchen, turn to 3 o'clock, 5 steps": the room door `i` leads into, and
    /// the first move of the walk to it.
    private static func doorLeg(_ i: Int, from here: Int, _ e: Explorer) -> String {
        let door = e.floor.doors[i]
        let other = door.a == here ? door.b : door.a
        let name = door.name ?? (other >= 0 ? e.floor.rooms[other].name : "Outside")
        return "\(name), " + e.gridPlace(to: door.point)
    }

    /// Every room on this floor, as on the map: rows from the top, each read
    /// left to right, one sentence per row. Closets are left out.
    /// "First floor. Screened porch. Formal dining room, Kitchen, Dining area, Family room. ..."
    static func listRooms(_ e: Explorer) -> String {
        let rooms = e.floor.rooms.filter { !$0.isCloset }.sorted { $0.rect.minY < $1.rect.minY }
        // A room joins the row above when it starts above that row's first
        // room's middle; otherwise it starts a new row.
        var rows: [[Room]] = []
        for room in rooms {
            if let first = rows.last?.first, room.rect.minY < first.rect.midY {
                rows[rows.count - 1].append(room)
            } else {
                rows.append([room])
            }
        }
        let lines = rows.map { $0.sorted { $0.rect.minX < $1.rect.minX }.map(\.name).joined(separator: ", ") }
        return ([e.floor.name] + lines).joined(separator: ". ") + "."
    }

    /// What's around you: the room, then up to four things in it or leading
    /// out of it, nearest first. Fixtures first, at most two, then doorways.
    /// "Kitchen. Island, straight ahead, 2 steps. Dining area, turn to 3 o'clock, 3 steps."
    static func aroundMe(_ e: Explorer) -> String {
        let p = e.position
        guard let here = e.currentRoom else { return "Outside the house." }
        let room = e.floor.rooms[here]
        let fixtures = e.floor.fixtures
            .filter { room.rect.contains(CGPoint(x: $0.cgRect.midX, y: $0.cgRect.midY)) }
            .map { f -> (String, Double) in
                let spot = CGPoint(x: f.cgRect.midX, y: f.cgRect.midY)
                return ("\(f.name), " + place(from: p, to: spot, heading: e.heading), p.distance(to: spot))
            }
            .sorted { $0.1 < $1.1 }
            .prefix(2)
        let doors = e.floor.doors.indices
            .filter { i in
                let d = e.floor.doors[i]
                guard d.a == here || d.b == here else { return false }
                let other = d.a == here ? d.b : d.a
                return other < 0 || !e.floor.rooms[other].isCloset
            }
            .sorted { e.floor.distance(toDoor: $0, from: p) < e.floor.distance(toDoor: $1, from: p) }
            .map { doorLeg($0, from: here, e) }
        let items = (fixtures.map(\.0) + doors).prefix(4)
        return ([room.name] + items).joined(separator: ". ") + "."
    }

    /// How far the nearest wall is ahead, left, right, and behind, measured
    /// straight out from the way you face. "Walls: ahead 6, left 1, right 8, behind 3 steps."
    static func walls(_ e: Explorer) -> String {
        let sides = [("ahead", 0.0), ("left", -Double.pi / 2), ("right", Double.pi / 2), ("behind", Double.pi)]
        let parts = sides.map { side, turn -> String in
            guard let feet = distanceToWall(e, facing: e.heading + turn) else { return "\(side) open" }
            return "\(side) \(max(1, Int((feet / Explorer.stride).rounded())))"
        }
        return "Walls: " + parts.joined(separator: ", ") + " steps."
    }

    /// Feet to the first thing that blocks walking, straight out at `angle`.
    /// Nil past 60 ft.
    static func distanceToWall(_ e: Explorer, facing angle: Double) -> Double? {
        let dx = sin(angle), dy = -cos(angle)
        var d = 0.25
        while d <= 60 {
            let q = CGPoint(x: e.position.x + dx * d, y: e.position.y + dy * d)
            if e.floor.obstacle(at: q) != nil { return d }
            d += 0.25
        }
        return nil
    }
}
