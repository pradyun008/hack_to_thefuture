import CoreGraphics
import Foundation

extension Floor {
    /// The middle of each window of room `r`: a connected run of window cells
    /// with a cell of the room right beside it.
    func windowSpots(inRoom r: Int) -> [CGPoint] {
        let c = cellSize
        let at = { (col: Int, row: Int) in CGPoint(x: (Double(col) + 0.5) * c, y: (Double(row) + 0.5) * c) }
        var seen = Set<Int>()
        var spots: [CGPoint] = []
        for row in 0..<rows {
            for col in 0..<cols where !seen.contains(row * cols + col) && kind(at: at(col, row)) == .window {
                var stack = [(col, row)]
                seen.insert(row * cols + col)
                var cells: [(Int, Int)] = []
                var touches = false
                while let (x, y) = stack.popLast() {
                    cells.append((x, y))
                    for dy in -1...1 {
                        for dx in -1...1 where dx != 0 || dy != 0 {
                            let nx = x + dx, ny = y + dy
                            guard nx >= 0, ny >= 0, nx < cols, ny < rows else { continue }
                            let q = at(nx, ny)
                            if kind(at: q) == .window {
                                if seen.insert(ny * cols + nx).inserted { stack.append((nx, ny)) }
                            } else if dx == 0 || dy == 0, roomIndex(at: q) == r {
                                touches = true
                            }
                        }
                    }
                }
                guard touches else { continue }
                let n = Double(cells.count)
                spots.append(CGPoint(x: cells.map { (Double($0.0) + 0.5) * c }.reduce(0, +) / n,
                                     y: cells.map { (Double($0.1) + 0.5) * c }.reduce(0, +) / n))
            }
        }
        return spots
    }
}

/// Spoken facts about the house: true wherever you stand. Names and numbers
/// come from the map; when the listing's summary disagrees, the map wins.
enum HouseFacts {
    // MARK: Rooms

    /// "Kitchen, first floor, 14 by 13 feet, tile floor, 1 window, 3 ways
    /// out: Formal dining room, Foyer and Dining area." Then its features.
    static func describe(_ r: RoomRef, _ h: House) -> String {
        let plan = h.floors[r.floor], room = plan.rooms[r.index]
        var parts = [room.name, plan.name.lowercased(), dimensions(room)]
        if room.floor != .unknown { parts.append("\(room.floor.rawValue) floor") }
        parts.append(count(plan.windowSpots(inRoom: r.index).count, "window"))
        let ways = neighbours(r, h, closets: false)
        parts.append(ways.isEmpty ? "no ways out" : "\(count(ways.count, "way")) out: \(Answers.list(ways))")
        var text = parts.joined(separator: ", ") + "."
        let features = fixtures(in: r, h).map { article($0.lowercased()) }
        if !features.isEmpty { text += " Has \(Answers.list(features))." }
        return text
    }

    /// The tour's words about the room, if it has any.
    static func tellMore(_ r: RoomRef, _ h: House) -> String {
        let room = h.floors[r.floor].rooms[r.index]
        let note = h.tour.first { $0.floor == r.floor && room.rect.contains($0.point) && $0.say != nil }?.say
        return note ?? "That's all I know about the \(room.name)."
    }

    static func size(_ r: RoomRef, _ h: House) -> String {
        let room = h.floors[r.floor].rooms[r.index]
        return "\(room.name) is \(dimensions(room))."
    }

    static func surface(_ r: RoomRef, _ h: House) -> String {
        let room = h.floors[r.floor].rooms[r.index]
        return room.floor == .unknown ? "The \(room.name)'s floor isn't known." : "The \(room.name) has a \(room.floor.rawValue) floor."
    }

    static func windows(_ r: RoomRef, _ h: House) -> String {
        let n = h.floors[r.floor].windowSpots(inRoom: r.index).count
        return "\(h.floors[r.floor].rooms[r.index].name) has \(n == 0 ? "no windows" : count(n, "window"))."
    }

    static func roomType(_ r: RoomRef, _ h: House) -> String {
        let room = h.floors[r.floor].rooms[r.index]
        let what = room.kind == "bath" ? "a bathroom" : room.isCloset ? "a closet" : room.isStairs ? "the stairs" : "a room"
        return "\(room.name): \(what)."
    }

    static func roomFloor(_ r: RoomRef, _ h: House) -> String {
        "\(h.floors[r.floor].rooms[r.index].name) is on the \(h.floors[r.floor].name.lowercased())."
    }

    /// "The Kitchen connects to the Formal dining room, Foyer, Storage nook and Dining area."
    static func connects(_ r: RoomRef, _ h: House) -> String {
        let name = h.floors[r.floor].rooms[r.index].name
        let next = neighbours(r, h, closets: true)
        return next.isEmpty ? "The \(name) has no doors." : "The \(name) connects to the \(Answers.list(next))."
    }

    /// "The fireplace is in the Family room." Matched loosely, so "island"
    /// finds the kitchen island.
    static func feature(_ thing: String, _ h: House) -> String {
        let want = Rooms.normalize(thing)
        var found: [(name: String, room: String)] = []
        for plan in h.floors {
            for f in plan.fixtures {
                let have = Rooms.normalize(f.name)
                guard !want.isEmpty, have.contains(want) || want.contains(have) else { continue }
                let mid = CGPoint(x: f.cgRect.midX, y: f.cgRect.midY)
                let room = plan.rooms.first { $0.rect.contains(mid) && !$0.isCloset }?.name ?? plan.name
                found.append((f.name, room))
            }
        }
        guard let first = found.first else { return "There's no \(thing.lowercased()) on the map." }
        if found.count == 1 { return "The \(first.name.lowercased()) is in the \(first.room)." }
        return "There are \(found.count) \(first.name.lowercased())s: in the \(Answers.list(found.map(\.room)))."
    }

    // MARK: Routes

    /// "From the Kitchen, through the Foyer and Laundry room into the Garage,
    /// around 12 steps." At most three rooms passed are named.
    static func route(from a: RoomRef, to b: RoomRef, _ e: Explorer) -> String {
        let h = e.house
        let an = Answers.roomName(a, h), bn = Answers.roomName(b, h)
        if a == b { return "That's the same room." }
        guard let walk = walk(from: a, to: b, h) else { return "There's no way from the \(an) to the \(bn)." }
        if a.floor != b.floor {
            return "From the \(an), \(b.floor > a.floor ? "up" : "down") the stairs to \(bn), around \(steps(walk.feet))."
        }
        guard !walk.via.isEmpty else { return "From the \(an) into the \(bn), around \(steps(walk.feet))." }
        let via = walk.via.count <= 3 ? Answers.list(walk.via)
            : walk.via.prefix(3).joined(separator: ", ") + " and \(count(walk.via.count - 3, "more room"))"
        return "From the \(an), through the \(via) into the \(bn), around \(steps(walk.feet))."
    }

    static func distance(from a: RoomRef, to b: RoomRef, _ e: Explorer) -> String {
        if a == b { return "That's the same room." }
        guard let walk = walk(from: a, to: b, e.house) else { return "There's no way between them." }
        return "Around \(steps(walk.feet))."
    }

    /// "3 doors outside: Front door in the Foyer, Garage door in the Garage, ..."
    static func doorsOutside(_ h: House) -> String {
        var outs: [String] = []
        for (f, plan) in h.floors.enumerated() {
            for d in plan.doors where d.a < 0 || d.b < 0 {
                let room = plan.rooms[d.a >= 0 ? d.a : d.b].name
                let floor = f == 0 ? "" : " (\(plan.name.lowercased()))"
                outs.append("\(d.name ?? "Door") in the \(room)\(floor)")
            }
        }
        guard !outs.isEmpty else { return "No doors outside on the map." }
        return "\(count(outs.count, "door")) outside: \(outs.joined(separator: ", "))."
    }

    /// "Stairs are off the Foyer. They're ahead on your left, around 6 steps."
    static func stairs(_ e: Explorer) -> String {
        if e.isOnStairs { return "You're on the stairs." }
        guard let s = e.floor.stairsIndex else { return "There are no stairs on this floor." }
        let here = RoomRef(floor: e.floorIndex, index: s)
        let off = stairsRoom(e.floorIndex, e.house).map { "Stairs are off the \($0)." } ?? "Stairs."
        let spot = e.house.stairLanding ?? e.floor.target(ofRoom: s)
        guard let feet = Answers.feetTo(here, e) else { return off }
        return "\(off) They're \(Answers.side(of: spot, e)), around \(steps(feet))."
    }

    // MARK: The whole house

    static func aboutHouse(_ h: House) -> String { "\(h.address). \(h.summary)" }

    /// "2 floors: First floor and Second floor." With "upstairs" or
    /// "downstairs", or a floor named ("the first floor"), the rooms there.
    static func floors(_ h: House, detail: String?, from floor: Int) -> String {
        let d = detail.map(Rooms.normalize) ?? ""
        let words = d.split(separator: " ").map(String.init)
        let named: [(Set<String>, Int)] = [(["first", "1st", "ground", "main"], 0), (["second", "2nd"], 1), (["third", "3rd"], 2)]
        if !Set(words).isDisjoint(with: ["floor", "level", "storey", "story"]),
           let f = named.first(where: { !$0.0.isDisjoint(with: words) })?.1 {
            guard h.floors.indices.contains(f) else { return "There's no \(words.first { w in named.contains { $0.0.contains(w) } } ?? "such") floor." }
            let names = h.floors[f].rooms.filter { !$0.isCloset && !$0.isStairs }.map(\.name)
            return "\(h.floors[f].name): \(Answers.list(names))."
        }
        let other = words.contains(where: { $0.hasPrefix("up") }) ? floor + 1
            : words.contains(where: { $0.hasPrefix("down") }) ? floor - 1 : nil
        guard let other else { return "\(count(h.floors.count, "floor")): \(Answers.list(h.floors.map(\.name)))." }
        let word = other > floor ? "Upstairs" : "Downstairs"
        guard h.floors.indices.contains(other) else { return "There's no \(word.lowercased())." }
        let names = h.floors[other].rooms.filter { !$0.isCloset && !$0.isStairs }.map(\.name)
        return "\(word): \(Answers.list(names))."
    }

    /// "4 bedrooms: Bedroom 2, ...". Bathrooms are counted full and half:
    /// "2 full bathrooms and a half bath."
    static func roomCount(_ kind: String, _ h: House) -> String {
        let word = Rooms.normalize(kind)
        let rooms = h.floors.flatMap(\.rooms)
        if ["bath", "bathroom", "bathrooms", "baths", "restroom", "restrooms", "toilet", "toilets", "washroom"].contains(word) {
            let baths = rooms.filter { $0.kind == "bath" }
            let half = baths.filter { $0.name.lowercased().contains("half") }.count
            let full = baths.count - half
            var parts: [String] = []
            if full > 0 { parts.append("\(count(full, "full bathroom"))") }
            if half > 0 { parts.append(half == 1 ? "a half bath" : "\(half) half baths") }
            return parts.isEmpty ? "There are no bathrooms on the map." : Answers.list(parts) + "."
        }
        let single = word.hasSuffix("s") ? String(word.dropLast()) : word
        let fits = rooms.filter {
            let n = $0.name.lowercased()
            return single == "bedroom" ? n.contains("bedroom") && !$0.isCloset : n.contains(single)
        }
        let names = Array(Set(fits.map(\.name))).sorted { a, b in
            (rooms.firstIndex { $0.name == a } ?? 0) < (rooms.firstIndex { $0.name == b } ?? 0)
        }
        guard !names.isEmpty else { return "There are no \(single)s on the map." }
        return "\(count(names.count, single)): \(Answers.list(names))."
    }

    /// Everything above, for the model to answer open questions from and
    /// nothing else.
    static func factSheet(_ h: House) -> String {
        var lines = [aboutHouse(h), floors(h, detail: nil, from: 0)]
        for plan in h.floors {
            lines.append("\(plan.name): \(Answers.list(plan.rooms.filter { !$0.isCloset }.map(\.name))).")
        }
        lines += [roomCount("bedroom", h), roomCount("bathroom", h), doorsOutside(h)]
        if let s = stairsRoom(0, h) { lines.append("Stairs are off the \(s).") }
        for (f, plan) in h.floors.enumerated() {
            for i in plan.rooms.indices where !plan.rooms[i].isCloset {
                lines.append(describe(RoomRef(floor: f, index: i), h))
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Helpers

    /// "1 window", "3 windows".
    static func count(_ n: Int, _ word: String) -> String { n == 1 ? "1 \(word)" : "\(n) \(word)s" }

    private static func article(_ s: String) -> String {
        ("aeiou".contains(s.first ?? "x") ? "an " : "a ") + s
    }

    private static func dimensions(_ room: Room) -> String {
        let w = room.size?[0] ?? room.rect.width, l = room.size?[1] ?? room.rect.height
        return "\(Int(w.rounded())) by \(Int(l.rounded())) feet"
    }

    /// The rooms door by door from `r`, in map order, without repeats.
    /// Outside is the door's name.
    private static func neighbours(_ r: RoomRef, _ h: House, closets: Bool) -> [String] {
        let plan = h.floors[r.floor]
        var names: [String] = []
        for d in plan.doors where d.a == r.index || d.b == r.index {
            let other = d.a == r.index ? d.b : d.a
            if other >= 0, !closets, plan.rooms[other].isCloset { continue }
            let name = other >= 0 ? plan.rooms[other].name : (d.name ?? "outside")
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    private static func fixtures(in r: RoomRef, _ h: House) -> [String] {
        let plan = h.floors[r.floor], rect = plan.rooms[r.index].rect
        return plan.fixtures.filter { rect.contains(CGPoint(x: $0.cgRect.midX, y: $0.cgRect.midY)) }.map(\.name)
    }

    /// The room the stairs open into, closets skipped.
    private static func stairsRoom(_ f: Int, _ h: House) -> String? {
        let plan = h.floors[f]
        guard let s = plan.stairsIndex else { return nil }
        return plan.doors.filter { $0.a == s || $0.b == s }.map { $0.a == s ? $0.b : $0.a }
            .first { $0 >= 0 && !plan.rooms[$0].isCloset }.map { plan.rooms[$0].name }
    }

    /// Walking feet from room `a` into room `b`, and the rooms passed on the
    /// way when both are on one floor.
    private static func walk(from a: RoomRef, to b: RoomRef, _ h: House) -> (feet: Double, via: [String])? {
        let pa = h.floors[a.floor], pb = h.floors[b.floor]
        guard a.floor == b.floor else {
            guard let landing = h.stairLanding,
                  let up = pa.path(from: pa.target(ofRoom: a.index), to: landing),
                  let on = pb.path(from: landing, to: pb.target(ofRoom: b.index)) else { return nil }
            return (up.feet + (Directions.feet(along: on.points, toRoom: b.index, on: pb) ?? on.feet), [])
        }
        guard let path = pa.path(from: pa.target(ofRoom: a.index), to: pa.target(ofRoom: b.index)) else { return nil }
        var passed: [Int] = []
        for (p, q) in zip(path.points, path.points.dropFirst()) {
            let n = max(1, Int((p.distance(to: q) / 0.25).rounded(.up)))
            for k in 0...n {
                let t = Double(k) / Double(n)
                if let r = pa.roomIndex(at: CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)), passed.last != r {
                    passed.append(r)
                }
            }
        }
        let via = passed.filter { $0 != a.index && $0 != b.index }.map { pa.rooms[$0].name }
        var unique: [String] = []
        for v in via where !unique.contains(v) { unique.append(v) }
        return (Directions.feet(along: path.points, toRoom: b.index, on: pa) ?? path.feet, unique)
    }
}
