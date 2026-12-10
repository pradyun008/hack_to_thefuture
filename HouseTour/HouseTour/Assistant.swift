import CoreGraphics
import Foundation

/// Answers what was asked, and remembers the trip: where you're headed, the
/// room last talked about, where the trip started, where you just arrived,
/// and a "which one?" it's waiting on. The labeller decides what was asked;
/// everything said here is worked out from the map.
final class Assistant {
    private let explorer: Explorer
    private let guide: Guide
    private let speech: Speaker
    private let startTour: () -> Void
    /// Stops the tour if it's running; says whether it was.
    private let stopTour: () -> Bool
    /// Whether the tour is running, and the way to its next stop.
    private let tourRunning: () -> Bool
    private let tourNext: () -> Void

    /// Kept through "stop", so "keep going" works; cleared on arriving.
    private(set) var destination: RoomRef?
    /// So "take me there" works after asking about a room.
    private(set) var lastMentioned: RoomRef?
    /// The room the trip started in, for "take me back".
    private(set) var tripStart: RoomRef?
    private(set) var arrivedIn: RoomRef?
    /// "Which bedroom?" asked: the question it came from and the choices.
    private(set) var pending: (intent: Intent, options: [RoomRef])?

    init(explorer: Explorer, guide: Guide, speech: Speaker, startTour: @escaping () -> Void,
         stopTour: @escaping () -> Bool, tourRunning: @escaping () -> Bool = { false },
         tourNext: @escaping () -> Void = {}) {
        self.explorer = explorer
        self.guide = guide
        self.speech = speech
        self.startTour = startTour
        self.stopTour = stopTour
        self.tourRunning = tourRunning
        self.tourNext = tourNext
        guide.onArrive = { [weak self] room in
            self?.destination = nil
            self?.arrivedIn = room
        }
    }

    private var house: House { explorer.house }
    private var here: RoomRef? { explorer.currentRoom.map { RoomRef(floor: explorer.floorIndex, index: $0) } }

    /// `heard` is the words themselves: an answer to "Which bedroom?" is
    /// taken from them before the label, which may not know it was a choice.
    func handle(_ intent: Intent, heard: String) {
        lastHeard = heard.trimmingCharacters(in: .whitespaces)
        if let asked = pending {
            pending = nil
            if let pick = Rooms.choose(heard, among: asked.options, in: house, explorer) {
                return run(asked.intent, room: pick)
            }
        }
        run(intent, room: nil)
    }

    // MARK: Doing it

    private func run(_ intent: Intent, room chosen: RoomRef?) {
        let room = { (fallback: RoomRef?, ask: String) -> RoomRef? in
            chosen ?? self.resolve(intent.room, for: intent, fallback: fallback, ask: ask)
        }
        // During the tour, questions about the trip are about the tour.
        if tourRunning(), !guide.running,
           [.nextStep, .resume, .howMuchFurther, .whereGoing, .onTrack].contains(intent.action) {
            return tourNext()
        }
        switch intent.action {
        // Route, about me
        case .goTo:
            guard let r = room(lastMentioned, "Take you where? Say a room's name.") else { return }
            go(to: r, newTrip: true)
        case .mention:
            guard let r = room(nil, Self.whichRoom) else { return }
            tell(Answers.whereIs(r, explorer) + " Say take me there to be guided.")
        case .whereIs: if let r = room(lastMentioned, Self.whichRoom) { tell(Answers.whereIs(r, explorer)) }
        case .howFar: if let r = room(lastMentioned, Self.whichRoom) { tell(Answers.howFar(r, explorer)) }
        case .nearestDoor: tell(Answers.nearestDoor(explorer))
        case .waysOut: explorer.waysOut()
        case .frontDoor: explorer.wayToFrontDoor()
        case .nextStep:
            if guide.running { guide.repeatLeg() }
            else if let destination { go(to: destination, newTrip: false) }
            else if let arrivedIn { say("You're in the \(name(arrivedIn)). Where to next?") }
            else { say(Self.notHeaded) }
        case .resume:
            if guide.running { guide.repeatLeg() }
            else if let destination { go(to: destination, newTrip: false) }
            else { say(Self.notHeaded) }
        case .howMuchFurther, .whereGoing:
            guard let destination else { return say(Self.notHeaded) }
            let feet = Answers.feetTo(destination, explorer)
            tell("\(name(destination))" + (feet.map { ", around \(steps($0)) away." } ?? "."))
        case .onTrack:
            guard let destination else { return say(Self.notHeaded) }
            guard let leg = Directions.leg(to: destination.index, onFloor: destination.floor, explorer) else {
                return say("You're there.")
            }
            let straight = leg.aim.map { abs(turnAngle(from: explorer.position, to: $0, heading: explorer.heading)) <= 22.5 } ?? true
            tell((straight ? "Yes. " : "Not quite. ") + leg.text)
        case .stop:
            if guide.running, let destination {
                guide.stop(silently: true)
                say("Stopped. Say keep going to carry on to the \(name(destination)).")
            } else if !stopTour() {
                say("Nothing to stop.")
            }
        case .takeBack:
            guard let start = tripStart else { return say("There's nowhere to go back to yet.") }
            go(to: start, newTrip: true)
        // Landmark, about me
        case .whereAmI: explorer.whereAmI()
        case .amIIn: if let r = room(nil, Self.whichRoom) { tell(Answers.amIIn(r, explorer)) }
        case .aroundMe: tell(Directions.aroundMe(explorer))
        case .whatsAhead: tell(Answers.whatsAhead(explorer))
        case .walls: tell(Directions.walls(explorer))
        case .whichFloor: tell(Answers.whichFloor(explorer))
        // Survey, about me
        case .layout: tell(Answers.layout(explorer))
        case .oneSide:
            guard let side = Self.side(intent.detail) else { return tell(Answers.layout(explorer)) }
            tell(Answers.oneSide(side, explorer))
        case .everything:
            let match = intent.detail.map { Rooms.find($0, in: house, from: explorer.floorIndex, at: explorer.position) }
            switch match {
            case let .several(kind, refs)?: tell(Answers.everything(only: refs, kind: kind, explorer))
            case let .one(r)?: tell(Answers.whereIs(r, explorer))
            default: tell(Answers.everything(only: nil, kind: nil, explorer))
            }
        // About the house
        case .describeRoom: if let r = room(here, Self.whichRoom) { tell(HouseFacts.describe(r, house)) }
        case .tellMore: if let r = room(here ?? lastMentioned, Self.whichRoom) { tell(HouseFacts.tellMore(r, house)) }
        case .roomSize: if let r = room(here, Self.whichRoom) { tell(HouseFacts.size(r, house)) }
        case .floorSurface: if let r = room(here, Self.whichRoom) { tell(HouseFacts.surface(r, house)) }
        case .windows: if let r = room(here, Self.whichRoom) { tell(HouseFacts.windows(r, house)) }
        case .roomType: if let r = room(here, Self.whichRoom) { tell(HouseFacts.roomType(r, house)) }
        case .roomFloor: if let r = room(lastMentioned, Self.whichRoom) { tell(HouseFacts.roomFloor(r, house)) }
        case .connects: if let r = room(here, Self.whichRoom) { tell(HouseFacts.connects(r, house)) }
        case .routeBetween, .distanceBetween:
            guard let to = room(lastMentioned, Self.whichRoom) else { return }
            let from: RoomRef?
            if let words = intent.otherRoom {
                from = resolve(words, for: intent, fallback: here, ask: Self.whichRoom)
            } else {
                from = here
                if from == nil { return say("From which room? Say both rooms.") }
            }
            guard let from else { return }
            tell(intent.action == .routeBetween ? HouseFacts.route(from: from, to: to, explorer)
                 : HouseFacts.distance(from: from, to: to, explorer))
        case .doorsOutside: tell(HouseFacts.doorsOutside(house))
        case .stairs: tell(HouseFacts.stairs(explorer))
        case .aboutHouse: tell(HouseFacts.aboutHouse(house))
        case .floors: tell(HouseFacts.floors(house, detail: intent.detail, from: explorer.floorIndex))
        case .roomCount: tell(HouseFacts.roomCount(intent.detail ?? intent.room ?? "room", house))
        case .feature:
            guard let thing = intent.detail, !thing.isEmpty else { return dontKnow() }
            tell(HouseFacts.feature(thing, house))
        // Other
        case .tour:
            destination = nil
            startTour()
        case .listRooms: tell(Directions.listRooms(explorer))
        case .houseQuestion, .unknown: dontKnow()
        }
    }

    /// The words of the question being answered, for "I didn't catch that."
    private var lastHeard = ""

    /// Starts the guide. A new trip remembers the room you're leaving, for
    /// "take me back"; picking a paused trip back up keeps the old one.
    private func go(to r: RoomRef, newTrip: Bool) {
        _ = stopTour()
        let from = here
        guide.start(room: r.index, onFloor: r.floor)
        lastMentioned = r
        guard guide.running else { return }
        destination = r
        arrivedIn = nil
        if newTrip, let from { tripStart = from }
    }

    /// Room words to one room. Says why when it can't: a choice to make ("Which
    /// bedroom?"), no room named, or "here" when outside.
    private func resolve(_ words: String?, for intent: Intent, fallback: RoomRef?, ask: String) -> RoomRef? {
        guard let words, !words.trimmingCharacters(in: .whitespaces).isEmpty else {
            if let fallback { return remember(fallback) }
            if ask == Self.whichRoom, here == nil, fallback == nil, [.describeRoom, .roomSize, .floorSurface, .windows,
                                                                     .roomType, .connects].contains(intent.action) {
                say(Self.outside)
            } else {
                say(ask)
            }
            return nil
        }
        switch Rooms.find(words, in: house, from: explorer.floorIndex, at: explorer.position) {
        case let .one(r): return remember(r)
        case .here:
            guard let here else { say(Self.outside); return nil }
            return remember(here)
        case let .several(kind, options):
            // "Am I in the bedroom", "is that a bathroom": the room you're in answers it.
            if let here, [.amIIn, .roomType].contains(intent.action) {
                if options.contains(here) || intent.action == .roomType { return remember(here) }
                say("No, you're in the \(name(here)).")
                return nil
            }
            pending = (intent, options)
            let names = options.map(name)
            say("Which \(kind)? " + names.dropLast().joined(separator: ", ") + ", or " + names.last! + "?")
            return nil
        case .none:
            // "How big is it", "describe the room": no room named, so the one
            // you're in or the one just talked about.
            if let fallback { return remember(fallback) }
            say(ask)
            return nil
        }
    }

    private func remember(_ r: RoomRef) -> RoomRef {
        lastMentioned = r
        return r
    }

    private func dontKnow() {
        let example = house.floors.flatMap(\.rooms).first { $0.name == "Kitchen" }
            ?? explorer.floor.rooms.first { !$0.isCloset && !$0.isStairs }
        let room = example?.name.lowercased() ?? "kitchen"
        let lead = lastHeard.isEmpty ? "I didn't catch that." : "I don't know."
        say("\(lead) You can ask me things like: where am I, what's around me, where's the \(room), take me to the \(room), or how many bedrooms are there.")
    }

    private static func side(_ detail: String?) -> Answers.Side? {
        let words = Set(Rooms.normalize(detail ?? "").split(separator: " ").map(String.init))
        if words.contains("left") { return .left }
        if words.contains("right") { return .right }
        if !words.isDisjoint(with: ["behind", "back"]) { return .behind }
        if !words.isDisjoint(with: ["ahead", "front", "forward"]) { return .ahead }
        return nil
    }

    private func name(_ r: RoomRef) -> String { house.floors[r.floor].rooms[r.index].name }

    /// An answer: waits its turn behind whatever's playing, as answers always have.
    private func tell(_ text: String) { speech.request(text) }

    /// A reply to a command: said straight away.
    private func say(_ text: String) { speech.say(text, interrupt: true) }

    private static let whichRoom = "Which room? Say its name."
    private static let outside = "You're outside the house."
    private static let notHeaded = "You're not headed anywhere. Say take me to a room."
}
