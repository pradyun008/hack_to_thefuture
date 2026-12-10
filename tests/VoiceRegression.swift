import Foundation
import CoreGraphics

// The voice assistant: room words to rooms, the answers, memory and labels.

func roomNames(_ m: RoomMatch, _ h: House) -> [String] {
    switch m {
    case let .several(_, refs): return refs.map { h.floors[$0.floor].rooms[$0.index].name }
    case let .one(r): return [h.floors[r.floor].rooms[r.index].name]
    default: return []
    }
}

func ref(_ h: House, _ name: String, floor f: Int? = nil) -> RoomRef {
    for (i, plan) in h.floors.enumerated() where f == nil || f == i {
        if let r = plan.rooms.firstIndex(where: { $0.name == name }) { return RoomRef(floor: i, index: r) }
    }
    fail("no room \(name)")
}

func roomsResolve() throws {
    let h = try load("house"), w = try load("waterville")
    let at = CGPoint(x: 30, y: 30)
    check(Set(roomNames(Rooms.find("take me to the bedroom", in: h, from: 0, at: at), h)) ==
          ["Bedroom 2", "Primary bedroom", "Bedroom 3", "Bedroom 4"], "bedroom should be a choice of four")
    if case let .several(kind, _) = Rooms.find("the bedroom", in: h, from: 0, at: at) {
        check(kind == "bedroom", "kind word, got \(kind)")
    } else { fail("bedroom should be several") }
    check(roomNames(Rooms.find("bedroom 3", in: h, from: 0, at: at), h) == ["Bedroom 3"], "full name wins")
    check(roomNames(Rooms.find("master bedroom", in: h, from: 0, at: at), h) == ["Primary bedroom"], "master = primary")
    check(roomNames(Rooms.find("bedroom 2 closet", in: h, from: 0, at: at), h) == ["Bedroom 2 closet"], "longest name wins")
    if case let .one(r) = Rooms.find("the stairs", in: h, from: 1, at: at) {
        check(r.floor == 1, "stairs: this floor's")
    } else { fail("stairs should be one") }
    check(roomNames(Rooms.find("a bathroom", in: w, from: 0, at: at), w).count == 4, "Waterville has four bath rooms")
    check(Rooms.find("here", in: h, from: 0, at: at) == .here, "here")
    check(Rooms.find("this room", in: h, from: 0, at: at) == .here, "this room")
    check(Rooms.find("the moon", in: h, from: 0, at: at) == .none, "no room")
    // Choosing after "Which bedroom?"
    let beds = ["Bedroom 2", "Primary bedroom", "Bedroom 3", "Bedroom 4"].map { ref(h, $0, floor: 1) }
    let e = walker(h, at: h.floors[1].target(ofRoom: beds[2].index), floor: 1)
    check(Rooms.choose("bedroom 3", among: beds, in: h, e) == beds[2], "by name")
    check(Rooms.choose("the second one", among: beds, in: h, e) == beds[1], "by order")
    check(Rooms.choose("the closest one", among: beds, in: h, e) == beds[2], "nearest by walking")
    check(Rooms.choose("what's around me", among: beds, in: h, e) == nil, "unrelated isn't a choice")
    print("PASS: rooms resolve")
}

@main struct VoiceRegression {
    static func main() throws {
        try roomsResolve()
    }
}
