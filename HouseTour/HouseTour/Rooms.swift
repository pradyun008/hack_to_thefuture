import CoreGraphics
import Foundation

struct RoomRef: Equatable, Hashable {
    let floor: Int
    let index: Int
}

/// What room words came to: one room, a choice to ask about, the room you're
/// in, or nothing.
enum RoomMatch: Equatable {
    case one(RoomRef)
    /// Several rooms of a kind: "the bedroom" with four bedrooms. `kind` is
    /// the word to ask with: "Which bedroom?"
    case several(kind: String, [RoomRef])
    case none
    case here
}

enum Rooms {
    /// Kinds of room said without a name, each with the word to ask "which"
    /// with and the rooms it means.
    private static let kinds: [(ask: String, words: Set<String>, fits: (Room) -> Bool)] = [
        ("bathroom", ["bathroom", "bathrooms", "restroom", "toilet", "washroom", "bath", "loo"], { $0.kind == "bath" }),
        ("stairs", ["stairs", "staircase", "upstairs", "downstairs", "stairway", "steps"], \.isStairs),
        ("bedroom", ["bedroom", "bedrooms"], { $0.name.lowercased().contains("bedroom") && !$0.isCloset }),
        ("closet", ["closet", "closets"], \.isCloset),
        ("hall", ["hall", "hallway"], { $0.name.lowercased().contains("hall") && $0.kind != "bath" }),
    ]

    private static let herePhrases = ["here", "this room", "this place", "current room", "room im in", "where i am"]

    /// The room in `words`. A full name wins ("bedroom 2"), the longest
    /// first, so "bedroom 2 closet" isn't taken for "bedroom 2". Then a kind
    /// ("bathroom"), then "here", then a room's last word on its own
    /// ("porch"), then any other word of a name ("laundry", "dining"). Rooms that share a name, like each floor's stairs, are one
    /// place: the nearest, this floor first.
    static func find(_ words: String, in house: House, from floor: Int, at p: CGPoint) -> RoomMatch {
        let text = " " + normalize(words) + " "
        let all = allRooms(house)
        let named = all.filter { text.contains(" " + normalize($0.room.name) + " ") }
            .max { normalize($0.room.name).count < normalize($1.room.name).count }
        if let named { return pick(all.filter { $0.room.name == named.room.name }, kind: named.room.name, floor, p) }
        let spoken = text.split(separator: " ").map(String.init)
        let said = Set(spoken)
        for kind in kinds where !kind.words.isDisjoint(with: said) {
            // "Is the laundry upstairs" is about the laundry: up and down
            // mean the stairs only when no other room is named.
            if kind.ask == "stairs", kind.words.intersection(said).isSubset(of: ["upstairs", "downstairs"]) {
                let other = byWord(spoken, all, floor, p)
                if other != .none { return other }
            }
            let m = pick(all.filter { kind.fits($0.room) }, kind: kind.ask, floor, p)
            if m != .none { return m }
        }
        if herePhrases.contains(where: { text.contains(" " + $0 + " ") }) { return .here }
        return byWord(spoken, all, floor, p)
    }

    /// A room's last word on its own ("porch"), then any other word of a name
    /// that only names rooms ("laundry", "dining").
    private static func byWord(_ spoken: [String], _ all: [(floor: Int, index: Int, room: Room)], _ floor: Int,
                               _ p: CGPoint) -> RoomMatch {
        let said = Set(spoken)
        let last = all.filter {
            guard let w = normalize($0.room.name).split(separator: " ").last.map(String.init) else { return false }
            return w != "room" && w != "area" && said.contains(w)
        }
        if !last.isEmpty {
            let word = normalize(last[0].room.name).split(separator: " ").last.map(String.init) ?? ""
            return pick(last, kind: word, floor, p)
        }
        // Any other word of a name that only names rooms: "laundry", "dining".
        let common: Set<String> = ["room", "area", "the", "small", "primary", "upstairs", "half", "under", "to"]
        for word in spoken where !common.contains(word) && Int(word) == nil {
            let fits = all.filter { normalize($0.room.name).split(separator: " ").contains { $0 == word } }
            if !fits.isEmpty { return pick(fits, kind: word, floor, p) }
        }
        return .none
    }

    /// The answer to "Which bedroom?": a name among the options, then an
    /// order ("the second one"), then the closest by walking. Nil when it
    /// isn't a choice at all, so it can be answered as a question instead.
    static func choose(_ heard: String, among options: [RoomRef], in house: House, _ e: Explorer) -> RoomRef? {
        let text = " " + normalize(heard) + " "
        let name = { (r: RoomRef) in normalize(house.floors[r.floor].rooms[r.index].name) }
        if let byName = options.filter({ text.contains(" " + name($0) + " ") }).max(by: { name($0).count < name($1).count }) {
            return byName
        }
        let said = text.split(separator: " ").map(String.init)
        let orders: [(Set<String>, Int)] = [(["first", "1st"], 0), (["second", "2nd"], 1), (["third", "3rd"], 2),
                                            (["fourth", "4th"], 3), (["fifth", "5th"], 4)]
        for (words, i) in orders where said.contains(where: words.contains) {
            return i < options.count ? options[i] : nil
        }
        if said.contains("last") { return options.last }
        if said.contains(where: ["closest", "nearest", "closer", "nearer"].contains) {
            return options.min { walk(to: $0, e) < walk(to: $1, e) }
        }
        return nil
    }

    /// Feet to walk into `r`; rooms on another floor count as farther than any here.
    private static func walk(to r: RoomRef, _ e: Explorer) -> Double {
        guard r.floor == e.floorIndex else { return 1_000_000 + Double(abs(r.floor - e.floorIndex)) }
        return e.floor.walkingDistances(toRoom: r.index)(e.position) ?? 100_000
    }

    private static func allRooms(_ house: House) -> [(floor: Int, index: Int, room: Room)] {
        house.floors.enumerated().flatMap { f, plan in plan.rooms.enumerated().map { (f, $0.offset, $0.element) } }
    }

    /// One room, a choice between differently named rooms, or none.
    private static func pick(_ rooms: [(floor: Int, index: Int, room: Room)], kind: String, _ floor: Int,
                             _ p: CGPoint) -> RoomMatch {
        guard !rooms.isEmpty else { return .none }
        if Set(rooms.map(\.room.name)).count > 1 {
            return .several(kind: kind, rooms.map { RoomRef(floor: $0.floor, index: $0.index) })
        }
        let near = rooms.min { a, b in
            if (a.floor == floor) != (b.floor == floor) { return a.floor == floor }
            let ca = CGPoint(x: a.room.rect.midX, y: a.room.rect.midY)
            let cb = CGPoint(x: b.room.rect.midX, y: b.room.rect.midY)
            return p.distance(to: ca) < p.distance(to: cb)
        }!
        return .one(RoomRef(floor: near.floor, index: near.index))
    }

    /// Lowercase words separated by single spaces, with number words as digits
    /// and "master" as "primary", so "Master bedroom two" finds "Primary bedroom 2".
    static func normalize(_ s: String) -> String {
        let swaps = ["one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "master": "primary"]
        return s.lowercased()
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map { swaps[$0] ?? $0 }
            .joined(separator: " ")
    }
}
