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
    check(roomNames(Rooms.find("is the laundry upstairs", in: h, from: 0, at: at), h) == ["Laundry room"], "a name's first word")
    check(Set(roomNames(Rooms.find("the dining room", in: h, from: 0, at: at), h)) == ["Formal dining room", "Dining area"],
          "a shared word is a choice")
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

func houseFacts() throws {
    let h = try load("house"), w = try load("waterville")
    let e = standing(h, in: "Family room")
    say(HouseFacts.route(from: ref(h, "Kitchen"), to: ref(h, "Garage"), e),
        "From the Kitchen, through the Foyer and Laundry room into the Garage, around 12 steps.")
    say(HouseFacts.route(from: ref(h, "Screened porch"), to: ref(h, "Laundry room"), e),
        "From the Screened porch, through the Family room, Dining area, Kitchen and 1 more room into the Laundry room, around 17 steps.")
    let up = HouseFacts.route(from: ref(h, "Kitchen"), to: ref(h, "Bedroom 2"), e)
    starts(up, "From the Kitchen, up the stairs to Bedroom 2, around "); check(up.hasSuffix(" steps."), up)
    say(HouseFacts.distance(from: ref(h, "Kitchen"), to: ref(h, "Garage"), e), "Around 12 steps.")
    say(HouseFacts.doorsOutside(h), "3 doors outside: Front door in the Foyer, Garage side door in the Garage, Garage door in the Garage.")
    starts(HouseFacts.stairs(e), "Stairs are off the Foyer.")
    say(HouseFacts.roomCount("bedroom", h), "4 bedrooms: Bedroom 2, Primary bedroom, Bedroom 3 and Bedroom 4.")
    say(HouseFacts.roomCount("bathroom", h), "2 full bathrooms and a half bath.")
    say(HouseFacts.roomFloor(ref(h, "Laundry room"), h), "Laundry room is on the first floor.")
    say(HouseFacts.connects(ref(h, "Kitchen"), h), "The Kitchen connects to the Formal dining room, Foyer, Storage nook and Dining area.")
    say(HouseFacts.aboutHouse(h), "2011 O'Donnell Dr, Champaign, IL 61821. 4 bedrooms, 2.5 baths, 2,487 square feet, built 1985.")
    say(HouseFacts.floors(h, detail: "upstairs", from: 0),
        "Upstairs: Bedroom 2, Primary bedroom, Primary bath, Hall bath, Upstairs hall, Bedroom 3 and Bedroom 4.")
    say(HouseFacts.floors(h, detail: nil, from: 0), "2 floors: First floor and Second floor.")
    say(HouseFacts.windows(ref(h, "Primary bedroom"), h), "Primary bedroom has 3 windows.")
    say(HouseFacts.windows(ref(h, "Bedroom 2"), h), "Bedroom 2 has 2 windows.")
    say(HouseFacts.windows(ref(h, "Garage"), h), "Garage has no windows.")
    say(HouseFacts.describe(ref(h, "Kitchen"), h),
        "Kitchen, first floor, 14 by 13 feet, tile floor, 1 window, 3 ways out: Formal dining room, Foyer and Dining area.")
    has(HouseFacts.describe(ref(h, "Family room"), h), "Has a fireplace.")
    say(HouseFacts.size(ref(h, "Kitchen"), h), "Kitchen is 14 by 13 feet.")
    say(HouseFacts.surface(ref(h, "Kitchen"), h), "The Kitchen has a tile floor.")
    say(HouseFacts.tellMore(ref(h, "Foyer"), h), "Foyer, just inside the front door. The stairs up start here.")
    say(HouseFacts.tellMore(ref(h, "Storage nook"), h), "That's all I know about the Storage nook.")
    say(HouseFacts.feature("fireplace", h), "The fireplace is in the Family room.")
    say(HouseFacts.feature("piano", h), "There's no piano on the map.")
    say(HouseFacts.roomType(ref(h, "Half bath"), h), "Half bath: a bathroom.")

    let ew = standing(w, in: "Family room")
    say(HouseFacts.doorsOutside(w),
        "3 doors outside: Sliding door to the backyard in the Breakfast nook, Front door in the Foyer, Garage door in the Garage.")
    say(HouseFacts.route(from: ref(w, "Kitchen"), to: ref(w, "Garage"), ew),
        "From the Kitchen, through the Breakfast nook and Laundry room into the Garage, around 9 steps.")
    starts(HouseFacts.stairs(ew), "Stairs are off the Foyer.")
    say(HouseFacts.roomCount("bathroom", w), "3 full bathrooms and a half bath.")
    say(HouseFacts.windows(ref(w, "Half bath"), w), "Half bath has 1 window.")
    say(HouseFacts.surface(ref(w, "Kitchen"), w), "The Kitchen's floor isn't known.")

    let sheet = HouseFacts.factSheet(h)
    has(sheet, HouseFacts.aboutHouse(h)); has(sheet, HouseFacts.roomCount("bathroom", h))
    for plan in h.floors { for r in plan.rooms where !r.isCloset { has(sheet, r.name) } }
    print("PASS: house facts")
}

func assistantRemembers() throws {
    let h = try load("house")
    let speech = Speaker()
    let e = Explorer(house: h, haptics: Haptics(), audio: SpatialAudio(), speech: speech, onRail: false)
    e.faceHead(0)
    let family = ref(h, "Family room"), kitchen = ref(h, "Kitchen")
    e.teleport(to: h.floors[0].target(ofRoom: family.index), floor: 0, heading: 0)
    let guide = Guide(explorer: e, speech: speech, haptics: Haptics(), audio: SpatialAudio())
    var tours = 0
    let a = Assistant(explorer: e, guide: guide, speech: speech, startTour: { tours += 1 }, stopTour: { false })
    let last = { speech.said.last ?? "" }

    a.handle(Intent(action: .mention, room: "kitchen"), heard: "kitchen please")
    has(last(), "Say take me there to be guided."); check(!guide.running, "a room alone doesn't guide")
    a.handle(Intent(action: .goTo), heard: "take me there")
    check(guide.running && a.destination == kitchen, "take me there goes to the room just mentioned")
    a.handle(Intent(action: .stop), heard: "hold on")
    check(!guide.running, "stop stops the guide"); say(last(), "Stopped. Say keep going to carry on to the Kitchen.")
    a.handle(Intent(action: .nextStep), heard: "now what")
    check(guide.running && a.destination == kitchen, "now what picks the paused trip back up")
    follow(e, to: kitchen.index, onFloor: 0, each: { _ in guide.update() })
    check(speech.said.contains { $0.hasSuffix("You're there.") }, "should arrive in the kitchen")
    check(a.destination == nil && a.arrivedIn == kitchen, "arriving clears the trip")
    a.handle(Intent(action: .nextStep), heard: "now what")
    say(last(), "You're in the Kitchen. Where to next?")
    a.handle(Intent(action: .takeBack), heard: "take me back")
    check(guide.running && a.destination == family, "take me back goes to where the trip started")

    a.handle(Intent(action: .goTo, room: "the bedroom"), heard: "take me to the bedroom")
    say(last(), "Which bedroom? Bedroom 2, Primary bedroom, Bedroom 3, or Bedroom 4?")
    check(a.destination == family, "asking which doesn't change the trip")
    a.handle(Intent(action: .unknown), heard: "bedroom 3")
    check(guide.running && a.destination == ref(h, "Bedroom 3"), "the answer to which picks the room")
    a.handle(Intent(action: .goTo, room: "the bedroom"), heard: "take me to the bedroom")
    a.handle(Intent(action: .whereAmI), heard: "where am I")
    check(a.pending == nil, "an unrelated question drops the which"); say(last(), e.whereAmIText())

    a.handle(Intent(action: .unknown), heard: "what's the weather")
    say(last(), "I don't know. You can ask me things like: where am I, what's around me, where's the kitchen, take me to the kitchen, or how many bedrooms are there.")
    a.handle(Intent(action: .tour), heard: "start the tour")
    check(tours == 1, "tour starts")
    e.teleport(to: CGPoint(x: 1, y: 1), floor: 0, heading: 0)
    a.handle(Intent(action: .describeRoom, room: "here"), heard: "what's this room like")
    say(last(), "You're outside the house.")
    print("PASS: assistant remembers")
}

func keywordsLabel() throws {
    let h = try load("house")
    let at = h.floors[0].target(ofRoom: ref(h, "Family room").index)
    let cases: [(String, Action, String?)] = [
        ("take me to the kitchen", .goTo, "Kitchen"), ("go to the kitchen", .goTo, "Kitchen"),
        ("how do I get to the garage", .goTo, "Garage"), ("walk me to bedroom 3", .goTo, "Bedroom 3"),
        ("head to the kitchen", .goTo, "Kitchen"), ("guide me to the foyer", .goTo, "Foyer"),
        ("kitchen please", .mention, "Kitchen"), ("I need the half bath", .mention, "Half bath"),
        ("where's the kitchen", .whereIs, "Kitchen"), ("which way is the garage", .whereIs, "Garage"),
        ("how far is the kitchen", .howFar, "Kitchen"),
        ("now what", .nextStep, nil), ("what next", .nextStep, nil), ("where now", .nextStep, nil), ("again", .nextStep, nil),
        ("keep going", .resume, nil), ("continue", .resume, nil), ("let's go", .resume, nil),
        ("stop", .stop, nil), ("hold on", .stop, nil), ("cancel", .stop, nil), ("never mind", .stop, nil),
        ("take me back", .takeBack, nil), ("go back to where I was", .takeBack, nil),
        ("take me there", .goTo, nil),
        ("where am I", .whereAmI, nil), ("what's around me", .aroundMe, nil), ("walls", .walls, nil),
        ("how do I get out of here", .waysOut, nil), ("way to the front door", .frontDoor, nil),
        ("list rooms", .listRooms, nil), ("start the tour", .tour, nil),
        ("what floor am I on", .whichFloor, nil), ("what's in front of me", .whatsAhead, nil),
        ("tell me about the kitchen", .describeRoom, "Kitchen"),
        ("how many bathrooms", .roomCount, nil),
        ("what's the weather", .unknown, nil),
    ]
    for (heard, action, room) in cases {
        let got = KeywordLabeller.label(heard, in: h)
        check(got.action == action, "\"\(heard)\" labelled \(got.action), wanted \(action)")
        if let room {
            let m = got.room.map { Rooms.find($0, in: h, from: 0, at: at) } ?? .none
            check(roomNames(m, h) == [room], "\"\(heard)\" found \(roomNames(m, h)), wanted \(room)")
        } else if action == .goTo {
            check(got.room == nil, "\"\(heard)\" should name no room")
        }
    }
    check(KeywordLabeller.label("how many bathrooms", in: h).detail == "bathroom", "count detail")
    print("PASS: keywords label")
}

func meaningLabels() throws {
    let h = try load("house")
    let going = ["take", "go", "get", "bring", "lead", "walk", "head", "guide", "navigate", "steer", "visit"]
    for (title, set, floor) in [("tuned", phrasings, 0.9), ("held out", heldOut, 0.75)] {
        var right = 0
        for (heard, want, _) in set {
            let got = MeaningLabeller.label(heard, in: h)
            check(got != nil, "sentence embedding unavailable")
            if got!.intent.action == want { right += 1 }
            if got!.intent.action == .goTo {
                let words = Set(Rooms.normalize(heard).split(separator: " ").map(String.init))
                check(!words.isDisjoint(with: going), "\"\(heard)\" guides without a verb of going")
            }
            let top = got!.candidates.first
            check(got!.candidates.count == 4 && (top == got!.intent.action || (top == .goTo && got!.intent.action == .mention)),
                  "four candidates, best first")
        }
        let share = Double(right) / Double(set.count)
        print(String(format: "  meaning labels, %@: %d of %d", title, right, set.count))
        check(share >= floor, "\(title) phrasings under \(Int(floor * 100))%")
    }
    // The app picks the rooms, side, kind and thing out of the words.
    let route = MeaningLabeller.intent(.routeBetween, for: "how do you get from the kitchen to the garage", in: h)
    check(route.room == "Garage" && route.otherRoom == "Kitchen", "route rooms: \(route)")
    let apart = MeaningLabeller.intent(.distanceBetween, for: "how far is the garage from the kitchen", in: h)
    check(apart.room == "Garage" && apart.otherRoom == "Kitchen", "distance rooms: \(apart)")
    check(MeaningLabeller.intent(.oneSide, for: "what's behind me", in: h).detail == "behind", "side")
    check(MeaningLabeller.intent(.roomCount, for: "how many bathrooms are there", in: h).detail == "bathroom", "kind")
    check(MeaningLabeller.intent(.everything, for: "which way are the bedrooms", in: h).detail == "bedroom", "everything kind")
    check(MeaningLabeller.intent(.feature, for: "is there a piano", in: h).detail == "piano", "thing")
    check(MeaningLabeller.intent(.feature, for: "is there a kitchen island", in: h).detail == "kitchen island", "thing")
    check(MeaningLabeller.intent(.goTo, for: "kitchen please", in: h).action == .mention, "no verb, no guide")
    let w = try load("waterville")
    say(HouseFacts.feature("island", w), "The kitchen island is in the Kitchen.")
    print("PASS: meaning labels")
}

/// Review findings: each was a wrong answer a user would hear.
func reviewFixes() throws {
    let h = try load("house"), w = try load("waterville")
    let speech = Speaker()
    let e = Explorer(house: h, haptics: Haptics(), audio: SpatialAudio(), speech: speech, onRail: false)
    e.faceHead(0)
    let put = { (name: String, f: Int) in e.teleport(to: h.floors[f].target(ofRoom: ref(h, name, floor: f).index), floor: f, heading: 0) }
    put("Family room", 0)
    let guide = Guide(explorer: e, speech: speech, haptics: Haptics(), audio: SpatialAudio())
    var touring = false, nexts = 0
    let a = Assistant(explorer: e, guide: guide, speech: speech, startTour: { touring = true },
                      stopTour: { let was = touring; touring = false; return was },
                      tourRunning: { touring }, tourNext: { nexts += 1 })
    let last = { speech.said.last ?? "" }
    let ask = { (said: String, action: Action) in a.handle(MeaningLabeller.intent(action, for: said, in: h), heard: said) }

    // 1. A question after "Which bedroom?" isn't a choice.
    for (said, action) in [("where's the nearest door", Action.nearestDoor), ("what's on the first floor", .floors),
                           ("what was the last thing you said", .unknown)] {
        ask("take me to the bedroom", .goTo)
        has(last(), "Which bedroom?")
        ask(said, action)
        check(!guide.running && a.destination == nil, "\"\(said)\" was taken as a choice of bedroom")
    }
    ask("take me to the bedroom", .goTo); ask("the closest bedroom", .unknown)
    check(guide.running, "\"the closest bedroom\" is a choice"); a.handle(Intent(action: .stop), heard: "stop")

    // 2. "It" and "the room" mean the room you're in, or the one just named.
    put("Kitchen", 0)
    ask("is it carpeted", .floorSurface); say(last(), "The Kitchen has a tile floor.")
    ask("how big is it", .roomSize); say(last(), "Kitchen is 14 by 13 feet.")
    ask("describe the room", .describeRoom); starts(last(), "Kitchen, first floor, ")
    ask("tell me more", .tellMore); say(last(), HouseFacts.tellMore(ref(h, "Kitchen"), h))
    ask("what kind of room is this", .roomType); say(last(), "Kitchen: a room.")
    put("Family room", 0)
    ask("kitchen please", .mention); ask("how far is it", .howFar); starts(last(), "Kitchen, around ")
    ask("is it upstairs", .roomFloor); say(last(), "Kitchen is on the first floor.")

    // 3. "This bedroom", and the room you're in, beat a choice.
    put("Bedroom 3", 1)
    ask("how big is this bedroom", .roomSize); starts(last(), "Bedroom 3 is ")
    ask("what's this bedroom like", .describeRoom); starts(last(), "Bedroom 3, second floor")
    ask("am I in the bedroom", .amIIn); say(last(), "Yes, Bedroom 3.")
    put("Kitchen", 0)
    ask("is this the bathroom", .amIIn); starts(last(), "No, you're in the Kitchen.")
    ask("is that a bathroom", .roomType); say(last(), "Kitchen: a room.")
    check(a.pending == nil, "nothing should be waiting on a choice")

    // 4. A floor named outright isn't up or down from here.
    starts(HouseFacts.floors(h, detail: MeaningLabeller.intent(.floors, for: "what's on the first floor", in: h).detail, from: 0), "First floor: ")
    starts(HouseFacts.floors(h, detail: MeaningLabeller.intent(.floors, for: "what's on the second floor", in: h).detail, from: 1), "Second floor: ")
    say(HouseFacts.floors(h, detail: MeaningLabeller.intent(.floors, for: "what's upstairs", in: h).detail, from: 0),
        HouseFacts.floors(h, detail: "upstairs", from: 0))

    // 5. Everyday words in a room's name don't name it.
    let at = w.floors[0].target(ofRoom: ref(w, "Kitchen").index)
    for said in ["walk me there", "take me in there", "tell me whats in the room"] {
        check(Rooms.find(said, in: w, from: 0, at: at) == .none, "\"\(said)\" found a room")
    }

    // 6. During the tour, "now what" and "keep going" are about the tour.
    put("Family room", 0)
    ask("take me to the kitchen", .goTo); a.handle(Intent(action: .stop), heard: "stop")
    a.handle(Intent(action: .tour), heard: "start the tour")
    check(touring && a.destination == nil, "the tour replaces the paused trip")
    ask("now what", .nextStep); ask("keep going", .resume)
    check(touring && nexts == 2 && !guide.running, "now what and keep going during the tour")
    print("PASS: review fixes")
}

@main struct VoiceRegression {
    static func main() throws {
        try roomsResolve()
        try answersAboutMe()
        try houseFacts()
        try assistantRemembers()
        try keywordsLabel()
        try meaningLabels()
        try reviewFixes()
    }
}
