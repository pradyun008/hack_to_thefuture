import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's on-device model (iOS 26 on an Apple Intelligence iPhone). It
/// settles close calls between the few actions the meaning labeller found
/// nearest, and answers open questions about the house from its fact sheet.
/// It never works out a position, distance or turn. Nil whenever it can't
/// help: no model, an error, or more than `limit` seconds.
enum ModelLabeller {
    static let limit = 3.0

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    /// Loads the model ahead of the question, so the answer doesn't wait on it.
    static func prewarm() {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), isAvailable {
            LanguageModelSession(instructions: "").prewarm()
        }
        #endif
    }

    /// Which of `candidates` was meant, judged on each one's meaning.
    static func choose(_ heard: String, among candidates: [Action]) async -> Action? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), isAvailable, candidates.count > 1 {
            return await within(limit) {
                let lines = candidates.map { "- \($0.rawValue): \(meanings[$0] ?? "")" }.joined(separator: "\n")
                let instructions = "A blind person said something to an app that guides them around a house. "
                    + "Pick which of these they mean, by meaning, whatever the wording:\n" + lines
                return await pick("Said: \"\(heard)\"", instructions: instructions,
                                  choices: candidates.map(\.rawValue)).flatMap(Action.init(rawValue:))
            }
        }
        #endif
        return nil
    }

    /// An open question about the house, answered from `facts` only. Nil when
    /// the facts don't say, or the model can't answer.
    static func answer(_ question: String, facts: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), isAvailable {
            return await within(limit * 2) {
                let session = LanguageModelSession(instructions: """
                    You answer a blind visitor's question about a house, in one or two short sentences, using only \
                    these facts about it. Don't guess. If the facts don't say, reply exactly: I don't know.
                    Facts:
                    \(facts)
                    """)
                guard let reply = try? await session.respond(to: question, options: GenerationOptions(temperature: 0)).content
                else { return nil }
                let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty || text.lowercased().contains("i don't know") ? nil : text
            }
        }
        #endif
        return nil
    }

    /// The first of `work` and a `seconds` timer: nil if the timer wins.
    private static func within<T: Sendable>(_ seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await work() }
            group.addTask { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// What each action means, with examples, for telling close calls apart.
    static let meanings: [Action: String] = [
        .goTo: "asks to be taken or to go to a room, or how to get there from here. \"take me to the kitchen\", \"how do I get to the garage\"",
        .mention: "only names a room, with no verb of going and no question. \"kitchen please\", \"the garage\"",
        .whereIs: "where or which way a room is from them. \"where's the kitchen\", \"which way is the garage\"",
        .howFar: "how far a room is from them. \"how far is the kitchen\", \"how many steps to the garage\"",
        .nearestDoor: "the nearest door. \"where's the nearest door\"",
        .waysOut: "the ways out of the room they're in. \"how do I get out of here\"",
        .frontDoor: "the way to the front door. \"how do I leave the house\"",
        .nextStep: "what to do next on the trip, or say it again. \"now what\", \"repeat that\"",
        .howMuchFurther: "how far is left on the trip. \"am I close\"",
        .onTrack: "whether they're going the right way. \"am I going the right way\"",
        .whereGoing: "where the trip is headed. \"where was I going\"",
        .stop: "stop or pause. \"stop\", \"hold on\"",
        .resume: "carry on a paused trip. \"keep going\", \"continue\"",
        .takeBack: "back to where the trip started. \"take me back\", \"I want to go back\"",
        .whereAmI: "which room they're in. \"where am I\", \"what room is this\"",
        .amIIn: "whether they're in a certain room. \"am I in the kitchen\"",
        .aroundMe: "things near them. \"what's around me\"",
        .whatsAhead: "what's straight in front of them. \"what's in front of me\"",
        .walls: "how close the walls are. \"how close is the wall\"",
        .whichFloor: "which floor they're on. \"what floor am I on\"",
        .layout: "the whole room around them, all sides. \"describe the room around me\"",
        .oneSide: "one side of them: left, right, ahead or behind. \"what's on my left\"",
        .everything: "where all the rooms, or all rooms of a kind, are from them. \"which way are the bedrooms\"",
        .describeRoom: "what a named room, or this room, is like overall. \"tell me about the kitchen\"",
        .tellMore: "more about a room. \"tell me more about the foyer\"",
        .roomSize: "how big a room is. \"how big is the kitchen\"",
        .floorSurface: "what a room's floor is made of. \"is it carpeted\"",
        .windows: "a room's windows. \"does this room have windows\"",
        .feature: "whether the house has a thing like a fireplace, and where. \"is there a fireplace\"",
        .roomType: "what kind of room it is. \"is that a bathroom\"",
        .routeBetween: "the way between two named rooms. \"how do you get from the kitchen to the garage\"",
        .distanceBetween: "how far apart two named rooms are. \"how far is the garage from the kitchen\"",
        .doorsOutside: "doors to the outside. \"is there a back door\"",
        .stairs: "where the stairs are or how to change floors. \"how do I get upstairs\"",
        .aboutHouse: "the house's address, size and age, or an overview of it. \"what house is this\"",
        .floors: "the floors, or the rooms on one. \"what's upstairs\"",
        .roomCount: "how many rooms of a kind. \"how many bathrooms\"",
        .roomFloor: "which floor a room is on. \"is the laundry upstairs\"",
        .connects: "which rooms are next to a room. \"what's next to the kitchen\"",
        .houseQuestion: "an opinion or other question about the house. \"is it good for a family\"",
        .tour: "start the guided tour. \"show me around\"",
        .listRooms: "list the rooms on this floor. \"what rooms are there\"",
        .unknown: "not about the house or getting around it. \"what's the weather\"",
    ]
}

/// What was heard, labelled: by meaning on every phone, with the on-device
/// model settling close calls where there is one, and by keyword if the
/// meaning labeller can't run.
enum Understanding {
    static func label(_ heard: String, in house: House) async -> Intent {
        guard let meaning = MeaningLabeller.label(heard, in: house) else { return KeywordLabeller.label(heard, in: house) }
        guard !meaning.sure, let choice = await ModelLabeller.choose(heard, among: meaning.candidates) else { return meaning.intent }
        return MeaningLabeller.intent(choice, for: heard, in: house)
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
extension ModelLabeller {
    /// One of `choices`, as the model picks it.
    static func pick(_ prompt: String, instructions: String, choices: [String]) async -> String? {
        let property = DynamicGenerationSchema.Property(name: "action", schema: DynamicGenerationSchema(name: "Action", anyOf: choices))
        guard let schema = try? GenerationSchema(root: DynamicGenerationSchema(name: "Label", properties: [property]), dependencies: []),
              let content = try? await LanguageModelSession(instructions: instructions)
                .respond(to: prompt, schema: schema, options: GenerationOptions(temperature: 0)).content
        else { return nil }
        return try? content.value(String.self, forProperty: "action")
    }
}
#endif
