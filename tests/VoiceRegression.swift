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

func say(_ got: String, _ want: String) {
    check(got == want, "said \"\(got)\", wanted \"\(want)\"")
}

func starts(_ got: String, _ prefix: String) {
    check(got.hasPrefix(prefix), "said \"\(got)\", wanted it to start \"\(prefix)\"")
}

func has(_ got: String, _ part: String) {
    check(got.contains(part), "said \"\(got)\", wanted it to contain \"\(part)\"")
}

func standing(_ h: House, in name: String, floor f: Int = 0) -> Explorer {
    walker(h, at: h.floors[f].target(ofRoom: ref(h, name, floor: f).index), floor: f)
}

func answersAboutMe() throws {
    let h = try load("house"), w = try load("waterville")
    let ew = standing(w, in: "Family room")
    say(Answers.whereIs(ref(w, "Kitchen"), ew), "Kitchen is on your right, around 8 steps. To walk there: turn 45 degrees right, 1 step.")

    let e = standing(h, in: "Family room")
    say(Answers.whereIs(ref(h, "Laundry room"), e),
        "Laundry room is behind you on your left, around 14 steps. To walk there: Kitchen, turn 90 degrees left, 8 steps.")
    say(Answers.whereIs(ref(h, "Bedroom 2"), e),
        "Bedroom 2 is upstairs. The stairs are around 15 steps away. To walk there: Kitchen, turn 90 degrees left, 8 steps.")
    let far = Answers.howFar(ref(h, "Kitchen"), e)
    starts(far, "Kitchen, around "); check(far.hasSuffix(" steps."), "how far: \(far)")
    say(Answers.amIIn(ref(h, "Family room"), e), "Yes, Family room.")
    starts(Answers.amIIn(ref(h, "Kitchen"), e), "No, you're in the Family room. Kitchen is ")
    say(Answers.whereIs(ref(h, "Family room"), e), "You're in the Family room.")
    say(Answers.whichFloor(e), "First floor.")
    check(!e.whereAmIText().contains("carpet floor"), "where am I still says the surface: \(e.whereAmIText())")
    starts(Answers.nearestDoor(e), "Nearest door: Door to Screened porch")
    let layout = Answers.layout(e)
    starts(layout, "You're in the Family room, middle of the room.")
    has(layout, "Fireplace, on your right"); has(layout, "Door to Screened porch, ahead")
    let right = Answers.oneSide(.right, e)
    starts(right, "On your right: Fireplace"); has(right, ", then the wall, ")
    let all = Answers.everything(only: nil, kind: nil, e)
    has(all, "Upstairs: ")
    for r in h.floors[0].rooms where r.isCloset { check(!all.contains(r.name), "everything lists closet \(r.name)") }
    let beds = ["Bedroom 2", "Primary bedroom", "Bedroom 3", "Bedroom 4"].map { ref(h, $0) }
    say(Answers.everything(only: beds, kind: "bedroom", e), "Bedrooms are upstairs.")

    let out = walker(h, at: CGPoint(x: 1, y: 1), floor: 0)
    check(out.currentRoom == nil, "(1, 1) should be outside")
    say(Answers.layout(out), "You're outside the house.")
    starts(Answers.whereIs(ref(h, "Kitchen"), out), "Kitchen is ")
    starts(Answers.amIIn(ref(h, "Kitchen"), out), "No, you're outside the house.")
    print("PASS: answers about me")
}

@main struct VoiceRegression {
    static func main() throws {
        try roomsResolve()
        try answersAboutMe()
    }
}
