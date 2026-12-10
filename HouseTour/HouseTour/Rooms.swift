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

    /// Words too common to name a room on their own.
    private static let stopWords: Set<String> = [
        "the", "and", "for", "with", "from", "into", "onto", "out", "off", "over", "under", "near", "next", "there",
        "here", "this", "that", "these", "those", "what", "whats", "where", "wheres", "which", "how", "who", "why",
        "when", "tell", "show", "say", "said", "is", "are", "was", "its", "can", "could", "would", "should", "will",
        "you", "your", "me", "my", "mine", "him", "her", "our", "they", "them", "take", "go", "going", "get", "bring",
        "lead", "walk", "head", "guide", "navigate", "steer", "visit", "please", "room", "rooms", "area", "small",
        "primary", "upstairs", "downstairs", "half", "full", "big", "little", "main", "front", "back", "side", "up",
        "down", "all", "any", "some", "one", "two", "now", "then", "like", "much", "many", "far", "way", "again",
        "have", "has", "had", "does", "did", "not", "but", "about", "around", "left", "right", "ahead", "behind",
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
        // "This bedroom", "this bathroom": the one you're in.
        let thisKind = spoken.indices.dropLast().contains { i in
            spoken[i] == "this" && kinds.contains { $0.words.contains(spoken[i + 1]) }
        }
        if thisKind { return .here }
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
        // Everyday words are left out, so "walk me there" isn't the Walk-in closet.
        for word in spoken where word.count >= 3 && !stopWords.contains(word) && Int(word) == nil {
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
        // Past a name, only a reply that is nothing but a choice: "the second
        // one", "the closest bedroom". "Where's the nearest door" is a question.
        let optionWords = Set(options.flatMap { name($0).split(separator: " ").map(String.init) })
        let choiceWords: Set<String> = ["the", "one", "please", "uh", "um", "ok", "okay", "that", "i", "guess", "mean",
                                        "want", "first", "1st", "second", "2nd", "third", "3rd", "fourth", "4th", "fifth",
                                        "5th", "last", "closest", "nearest", "closer", "nearer", "number", "1", "2", "3",
                                        "4", "5", "bedroom", "bedrooms", "bathroom", "closet", "hall", "room", "s"]
        guard said.allSatisfy({ choiceWords.contains($0) || optionWords.contains($0) }) else { return nil }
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
