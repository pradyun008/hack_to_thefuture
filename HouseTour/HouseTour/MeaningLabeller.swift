import Foundation
import NaturalLanguage

/// Labels what was heard by meaning, on every iPhone: Apple's sentence
/// embedding turns it into numbers that capture what it means, and the
/// nearest of a bank of example sentences gives the action. Fast (a few
/// milliseconds) and offline. When the two nearest actions are close calls,
/// `sure` is false and the on-device model, where there is one, picks among
/// `candidates`. Room names are swapped for "room" first, so the wording
/// decides, not the room; the app then picks rooms, side, kind and thing out
/// of the words itself.
enum MeaningLabeller {
    /// Below this gap between the two nearest actions, it's a close call.
    static let sureMargin = 0.08

    /// Builds the bank's vectors ahead of the first question.
    static func prepare() { _ = vectors }

    static func label(_ heard: String, in house: House) -> (intent: Intent, candidates: [Action], sure: Bool)? {
        guard let embedding, let vectors, let v = embedding.vector(for: plain(heard, house)).map(unit) else { return nil }
        var best: [Action: Double] = [:]
        for (action, w) in vectors { best[action] = max(best[action] ?? -2, dot(v, w)) }
        let ranked = best.sorted { $0.value > $1.value }
        guard ranked.count > 1 else { return nil }
        let sure = ranked[0].value - ranked[1].value >= sureMargin
        return (intent(ranked[0].key, for: heard, in: house), ranked.prefix(4).map(\.key), sure)
    }

    /// The intent for `action`, with the rooms, side, kind or thing it needs
    /// picked out of the words. A trip needs a verb of going; without one it's
    /// just a room named.
    static func intent(_ action: Action, for heard: String, in house: House) -> Intent {
        let norm = Rooms.normalize(heard)
        let words = norm.split(separator: " ").map(String.init)
        switch action {
        case .goTo where Set(words).isDisjoint(with: goingWords):
            return Intent(action: .mention, room: roomWords(norm, house))
        case .routeBetween, .distanceBetween:
            let named = roomsNamed(in: norm, house)
            guard named.count > 1 else { return Intent(action: action, room: named.first?.name ?? norm) }
            let fromIndex = named.firstIndex { r in
                let before = norm[..<r.at].split(separator: " ").map(String.init).last { !["the", "a", "my"].contains($0) } ?? ""
                return ["from", "between", "at", "leaving"].contains(before)
            } ?? 0
            let from = named[fromIndex], to = named[fromIndex == 0 ? 1 : 0]
            return Intent(action: action, room: to.name, otherRoom: from.name)
        case .oneSide:
            let side = words.contains("left") ? "left" : words.contains("right") ? "right"
                : !Set(words).isDisjoint(with: ["behind", "back"]) ? "behind" : "ahead"
            return Intent(action: action, detail: side)
        case .roomCount, .everything:
            return Intent(action: action, room: roomWords(norm, house), detail: kind(in: words))
        case .floors:
            // The words themselves: a floor named outright ("the first floor") or up or down from here.
            return Intent(action: action, detail: norm)
        case .roomFloor:
            // "Is it upstairs" asks about a room, not the stairs.
            let asked = words.filter { $0 != "upstairs" && $0 != "downstairs" }.joined(separator: " ")
            return Intent(action: action, room: roomWords(asked, house))
        case .feature:
            return Intent(action: action, detail: thing(in: heard))
        default:
            return Intent(action: action, room: roomWords(norm, house))
        }
    }

    /// The words, when they name a room (or "here"); nil when they don't, so
    /// "how big is it" means the room you're in or the one just talked about.
    private static func roomWords(_ text: String, _ house: House) -> String? {
        Rooms.find(text, in: house, from: 0, at: .zero) == .none ? nil : text
    }

    static let goingWords: Set<String> = ["take", "go", "get", "bring", "lead", "walk", "head", "guide", "navigate",
                                          "steer", "visit", "goto"]

    static let bank: [Action: [String]] = [
        .goTo: ["take me to the room", "bring me to the room", "lead me to the room", "I want to go to the room", "navigate to the room",
                "help me get to the room", "go to the room", "take me there", "walk me to the room", "how do I get to the room",
                "get me to the room", "I'd like to go to the room", "head over to the room", "guide me there"],
        .mention: ["the room", "room please", "room", "I need the room", "uh the room", "the room?", "room I guess"],
        .whereIs: ["where is the room", "which way is the room", "where's the room from here", "point me toward the room",
                   "what direction is the room", "where can I find the room", "where did the room go", "in which direction is the room"],
        .howFar: ["how far is the room", "how many steps is it to the room", "how far away is the room", "is the room a long walk",
                  "how far to the room from me", "distance to the room", "is the room far from here"],
        .nearestDoor: ["where is the nearest door", "closest door", "which door is closest to me", "find me a door"],
        .waysOut: ["how do I get out of this room", "what are the exits here", "ways out of this room", "how do I leave this room"],
        .frontDoor: ["where is the front door", "take me to the entrance", "how do I leave the house", "way to the front door"],
        .nextStep: ["now what", "what do I do next", "next instruction", "repeat that", "what's my next move", "and then",
                    "what now", "where to now", "say it again", "next step please", "what next"],
        .howMuchFurther: ["how much further", "am I almost there", "how many steps left", "are we close", "how much longer"],
        .onTrack: ["am I going the right way", "is this the right direction", "am I on track", "am I heading right"],
        .whereGoing: ["where was I going", "what's my destination", "where are we headed", "remind me where I'm going"],
        .stop: ["stop", "pause", "hold on", "cancel", "wait", "quiet please", "never mind", "hang on", "wait a moment",
                "cancel it", "stop guiding me", "stop the directions"],
        .resume: ["keep going", "continue", "carry on", "resume", "let's keep going", "go on", "ok I'm ready", "let's continue the trip"],
        .takeBack: ["take me back", "go back to where I started", "return to the previous room", "back to where I was",
                    "bring me back to the start", "return me to where I came from"],
        .whereAmI: ["where am I", "what room am I in", "which room is this", "where am I standing", "where did I end up",
                    "my location", "what's my current location", "tell me where I am"],
        .amIIn: ["am I in the room", "is this the room", "am I in the room now", "is this room the room", "did I reach the room",
                 "have I made it to the room"],
        .aroundMe: ["what's around me", "what's near me", "what is close to me", "what's nearby", "what's here",
                    "anything close", "what can I find near me", "what's in my area"],
        .whatsAhead: ["what's in front of me", "what am I facing", "what's ahead", "what's straight ahead of me",
                      "what will I bump into if I walk forward", "is anything ahead of me"],
        .walls: ["how close is the wall", "where are the walls", "how far are the walls", "am I near a wall",
                 "how far are the walls around me", "distance to the walls"],
        .whichFloor: ["what floor am I on", "am I upstairs", "which floor is this", "am I downstairs", "what level am I on",
                      "am I on the first floor", "which storey is this"],
        .layout: ["describe the room around me", "how is this room laid out", "what's the layout around me",
                  "describe my surroundings on all sides", "lay out this room", "walk me through this room's layout",
                  "where are the doors and windows around me"],
        .oneSide: ["what's on my left", "what's on my right", "what's behind me", "what is to my left side",
                   "what's at my back", "anything to my right", "what's on my left side"],
        .everything: ["where is everything from here", "which way are the bedrooms", "where are all the rooms",
                      "give me an overview of the rooms around me", "which way are the bathrooms from here",
                      "where is everything", "what direction are the other rooms", "give me a sense of the rooms around me"],
        .describeRoom: ["tell me about the room", "what is this room like", "describe the room", "what's in this room",
                        "tell me about this room", "what's the room like"],
        .tellMore: ["tell me more about the room", "anything else about this room", "more details about the room"],
        .roomSize: ["how big is the room", "how large is this room", "what are the dimensions of the room",
                    "how many square feet is the room", "what size is the room", "is the room big", "is the room spacious"],
        .floorSurface: ["is the floor carpeted", "what is the floor made of", "is this room tiled", "what kind of floor is in the room"],
        .windows: ["does this room have windows", "how many windows are in the room", "are there windows in the room",
                   "any windows in here", "does the room have a window", "where are the windows"],
        .feature: ["is there a fireplace", "where is the fireplace", "is there a kitchen island", "does the house have a pool",
                   "is there a piano", "where can I find the island"],
        .roomType: ["what kind of room is this", "is that a bathroom", "what type of room is the room", "what's the room used for"],
        .routeBetween: ["how do you get from the room to the room", "what's the route from the room to the room",
                        "how do I walk from the room to the room", "the way between the room and the room",
                        "starting at the room how do I reach the room"],
        .distanceBetween: ["how far is the room from the room", "distance between the room and the room",
                           "how many steps from the room to the room"],
        .doorsOutside: ["is there a back door", "what doors lead outside", "how many doors to the outside",
                        "how many exits does the house have", "which doors go outdoors", "doors to the yard"],
        .stairs: ["where are the stairs", "how do I get upstairs", "how do I go downstairs", "where is the staircase",
                  "how do I go up a level", "how do I change floors"],
        .aboutHouse: ["what house is this", "what is the address", "how big is the house", "when was the house built",
                      "give me an overview of the house", "summarize the house", "how old is the house"],
        .floors: ["how many floors are there", "what's upstairs", "what's on the second floor", "what is downstairs",
                  "how many levels does the house have"],
        .roomCount: ["how many bathrooms are there", "how many bedrooms", "number of closets", "count the bathrooms",
                     "how many closets are there", "how many rooms of each kind"],
        .roomFloor: ["is the room upstairs", "what floor is the room on", "which floor is the room on", "is the room downstairs",
                     "is the room on the second floor", "which level has the room"],
        .connects: ["what's next to the room", "what rooms connect to the room", "what is beside the room",
                    "which rooms are next to this room", "what opens off the room", "what's adjacent to the room"],
        .houseQuestion: ["what's the house like", "is this a good house for a family", "would you recommend this house",
                         "is the house accessible", "what's special about the house", "is it a nice house", "who would like this house"],
        .tour: ["start the tour", "show me around", "give me a tour of the house"],
        .listRooms: ["list the rooms", "what rooms are on this floor", "name all the rooms"],
        .unknown: ["what's the weather", "play music", "set a timer", "what time is it", "tell me a joke", "send a message",
                   "call someone", "what's the news", "turn on the lights"],
    ]

    // MARK: Workings

    private static let embedding = NLEmbedding.sentenceEmbedding(for: .english)

    private static let vectors: [(Action, [Double])]? = {
        guard let embedding else { return nil }
        return bank.flatMap { action, examples in
            examples.compactMap { embedding.vector(for: $0).map { (action, unit($0)) } }
        }
    }()

    /// Room words that aren't in this house's names but are said anyway.
    private static let roomWords = ["kitchen", "garage", "bathroom", "bedroom", "dining room", "living room", "office",
                                    "foyer", "hall", "toilet", "laundry room", "family room", "half bath", "closet",
                                    "laundry", "dining", "den", "bath"]

    /// The words with every room name, and room words, as "room".
    static func plain(_ heard: String, _ house: House) -> String {
        var text = " " + Rooms.normalize(heard) + " "
        let skip: Set<String> = ["room", "area", "2", "3", "4", "5"]
        var names = roomWords
        for room in house.floors.flatMap(\.rooms) {
            let name = Rooms.normalize(room.name)
            names.append(name)
            if let last = name.split(separator: " ").last.map(String.init), !skip.contains(last) { names.append(last) }
        }
        for name in Set(names).sorted(by: { $0.count > $1.count }) {
            text = text.replacingOccurrences(of: " " + name + " ", with: " room ")
        }
        for n in ["2", "3", "4", "5"] { text = text.replacingOccurrences(of: " room " + n + " ", with: " room ") }
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The house's rooms named in `text`, in the order said, longest names first
    /// where they overlap.
    private static func roomsNamed(in text: String, _ house: House) -> [(name: String, at: String.Index)] {
        var found: [(name: String, at: String.Index, end: String.Index)] = []
        let names = Set(house.floors.flatMap(\.rooms).map(\.name)).sorted { $0.count > $1.count }
        let padded = " " + text + " "
        for name in names {
            var from = padded.startIndex
            while let r = padded.range(of: " " + Rooms.normalize(name) + " ", range: from..<padded.endIndex) {
                if !found.contains(where: { r.lowerBound < $0.end && $0.at < r.upperBound }) {
                    found.append((name, r.lowerBound, r.upperBound))
                }
                from = padded.index(before: r.upperBound)
            }
        }
        // Back to positions in `text`, which has no leading space.
        return found.sorted { $0.at < $1.at }.map { ($0.name, text.index(text.startIndex, offsetBy: padded.distance(from: padded.startIndex, to: $0.at))) }
    }

    /// "bathroom", "bedroom" or "closet" when said; otherwise the word after
    /// "how many" or "number of", without its plural.
    private static func kind(in words: [String]) -> String? {
        let kinds: [(Set<String>, String)] = [(["bathroom", "bathrooms", "bath", "baths", "restroom", "restrooms", "toilet", "toilets"], "bathroom"),
                                              (["bedroom", "bedrooms"], "bedroom"), (["closet", "closets"], "closet")]
        for (said, kind) in kinds where !said.isDisjoint(with: words) { return kind }
        for lead in [["how", "many"], ["number", "of"]] {
            for i in words.indices.dropLast(2) where Array(words[i..<i + 2]) == lead {
                let w = words[i + 2]
                return w.hasSuffix("s") ? String(w.dropLast()) : w
            }
        }
        return nil
    }

    /// The thing asked about: the last run of nouns, leaving out the house
    /// itself. "is there a kitchen island" -> "kitchen island".
    private static func thing(in heard: String) -> String? {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        let text = heard.lowercased()
        tagger.string = text
        var runs: [[String]] = [[]]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            let word = String(text[range])
            if tag == .noun, !["house", "place", "home", "room", "thing", "anything", "something"].contains(word) {
                runs[runs.count - 1].append(word)
            } else if !(runs.last?.isEmpty ?? true) {
                runs.append([])
            }
            return true
        }
        return runs.last(where: { !$0.isEmpty })?.joined(separator: " ")
    }

    private static func dot(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } }
    private static func unit(_ v: [Double]) -> [Double] { let n = dot(v, v).squareRoot(); return n > 0 ? v.map { $0 / n } : v }
}
