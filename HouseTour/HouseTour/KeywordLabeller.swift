import CoreGraphics
import Foundation

/// Labels what was heard by keyword: offline, and the fallback on phones
/// without Apple's on-device model, or when it fails. Checked in order, so
/// "how do I get out of the kitchen" is a way out, not a trip, and "where am
/// I going" is about the trip, not where you are. The guide only starts with a
/// verb of going; a room on its own gets a one-time answer.
enum KeywordLabeller {
    /// Said on the Ask button as its hint.
    static let examples = "Ask where am I, what's around me, where's a room, take me to a room, now what, or start the tour."

    /// Phrases to bias the recognizer toward: the questions and every room name.
    static func hints(for house: House) -> [String] {
        ["where am I", "ways out", "front door", "take me to", "take me there", "take me back", "now what",
         "keep going", "how far is", "where's the", "what's around me", "what's in front of me", "walls",
         "stop", "start the tour", "how many"]
            + house.floors.flatMap { $0.rooms.map(\.name) }
    }

    private static let going = ["take me", "go to", "get to", "get me to", "bring me", "lead me", "walk me",
                                "head to", "head over", "guide me", "navigate", "go into", "go in the"]

    static func label(_ heard: String, in house: House) -> Intent {
        let norm = Rooms.normalize(heard)
        let text = " " + norm + " "
        let has = { (phrases: [String]) in phrases.contains { text.contains(" " + $0 + " ") } }
        let roomWords = Rooms.find(norm, in: house, from: 0, at: .zero)
        let namesRoom = roomWords != .none && roomWords != .here
        let room = Intent.init(action:room:otherRoom:detail:)

        if has(["stop", "cancel", "never mind", "nevermind", "hold on", "wait", "pause"]) { return Intent(action: .stop) }
        if has(["tour", "show me around", "show me the house"]) { return Intent(action: .tour) }
        if has(["take me back", "go back", "bring me back", "back to where"]) { return Intent(action: .takeBack) }
        if has(["keep going", "continue", "carry on", "lets go", "resume"]) { return Intent(action: .resume) }
        if has(["now what", "what now", "what next", "whats next", "where now", "again", "next step", "what do i do"]) {
            return Intent(action: .nextStep)
        }
        if has(["where am i going", "where was i going", "where was i headed", "where am i headed", "where are we going"]) {
            return Intent(action: .whereGoing)
        }
        if has(["right way", "on track", "going the right"]) { return Intent(action: .onTrack) }
        if has(["front door", "main door", "entrance", "out of the house", "leave the house", "outside"]) {
            return Intent(action: .frontDoor)
        }
        if has(["nearest door", "closest door"]) { return Intent(action: .nearestDoor) }
        if has(["way out", "ways out", "exit", "get out", "leave"]) { return Intent(action: .waysOut) }
        if has(going) || has(["how do i get", "how do i go", "how can i get"]) {
            return room(.goTo, namesRoom ? norm : nil, nil, nil)
        }
        if has(["wall", "walls"]) { return Intent(action: .walls) }
        if let range = text.range(of: " how many ") {
            let word = text[range.upperBound...].split(separator: " ").first.map(String.init) ?? "room"
            if word == "rooms" || word == "room" { return Intent(action: .listRooms) }
            if word == "floors" || word == "floor" || word == "stories" { return Intent(action: .floors) }
            return room(.roomCount, nil, nil, word.hasSuffix("s") ? String(word.dropLast()) : word)
        }
        if has(["list", "all rooms", "all the rooms", "every room", "what rooms", "which rooms", "rooms are there",
                "rooms on this floor"]) {
            return Intent(action: .listRooms)
        }
        if has(["around", "nearby", "near me", "landmark", "next to me", "close to me", "surround"]) {
            return Intent(action: .aroundMe)
        }
        if has(["what floor", "which floor", "am i upstairs", "am i downstairs"]) { return Intent(action: .whichFloor) }
        if has(["in front of me", "ahead of me", "whats ahead", "facing"]) { return Intent(action: .whatsAhead) }
        if has(["tell me about", "describe", "like"]), namesRoom || roomWords == .here {
            return room(.describeRoom, norm, nil, nil)
        }
        if has(["how far"]) { return namesRoom ? room(.howFar, norm, nil, nil) : Intent(action: .howMuchFurther) }
        if has(["am i close", "almost there", "how much further", "how much farther"]) { return Intent(action: .howMuchFurther) }
        if has(["where am i", "what room", "which room", "my location"]) { return Intent(action: .whereAmI) }
        if namesRoom {
            return room(has(["where", "which way", "where is", "wheres"]) ? .whereIs : .mention, norm, nil, nil)
        }
        if has(["where"]) { return Intent(action: .whereAmI) }
        return Intent(action: .unknown)
    }
}
