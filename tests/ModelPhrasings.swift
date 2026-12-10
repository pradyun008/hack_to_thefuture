import Foundation
import CoreGraphics

// How well this Mac's on-device model labels many ways of asking. Needs
// Apple Intelligence, so it isn't part of run-regressions.sh.
@main struct ModelPhrasings {
    static func main() async throws {
        let house = try load("house")
        guard ModelLabeller.isAvailable else { fail("Apple's on-device model isn't available on this Mac") }
        ModelLabeller.prewarm()
        MeaningLabeller.prepare()
        _ = await ModelLabeller.choose("hello", among: [.stop, .resume])  // the first call loads the model
        let at = house.floors[0].target(ofRoom: house.floors[0].rooms.firstIndex { $0.name == "Family room" }!)
        for (title, set, floor) in [("tuned", phrasings, 0.9), ("held out", heldOut, 0.8)] {
            var right = 0, times: [Double] = [], badGoTo: [String] = [], invented: [String] = []
            for (heard, want, room) in set {
                let t = Date()
                let got = await Understanding.label(heard, in: house)
                times.append(Date().timeIntervalSince(t))
                let match = got.room.map { Rooms.find($0, in: house, from: 0, at: at) } ?? RoomMatch.none
                var ok = got.action == want
                if ok, let room {
                    if room == "here" { ok = match == .here || got.room == nil }
                    else if case let .one(r) = match { ok = house.floors[r.floor].rooms[r.index].name == room }
                    else if case let .several(_, refs) = match { ok = refs.contains { house.floors[$0.floor].rooms[$0.index].name == room } }
                    else { ok = false }
                }
                let words = Set(Rooms.normalize(heard).split(separator: " ").map(String.init))
                if got.action == .goTo, words.isDisjoint(with: MeaningLabeller.goingWords) { badGoTo.append(heard) }
                if room == "here", case .one = match { invented.append(heard) }
                if ok { right += 1 } else { print("MISS (\(title)) \(heard): got \(got.action) \(got.room ?? "-"), wanted \(want) \(room ?? "-")") }
            }
            let share = Double(right) / Double(set.count)
            print(String(format: "%@: %.0f%% (%d of %d), median %.3f s, slowest %.2f s", title, share * 100, right, set.count,
                         times.sorted()[times.count / 2], times.max() ?? 0))
            check(badGoTo.isEmpty, "guided without a verb of going: \(badGoTo)")
            check(invented.isEmpty, "named a room for 'here': \(invented)")
            check(share >= floor, "\(title) under \(Int(floor * 100))%")
        }
        print("PASS: model phrasings")
    }
}
