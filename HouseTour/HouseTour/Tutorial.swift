import Foundation

/// Plays each pattern with its name, so the vocabulary is learned in about a
/// minute instead of guessed at. Only teaches channels that are switched on.
/// Main actor: Speaker and Haptics aren't thread-safe.
@MainActor
struct Tutorial {
    let haptics: Haptics
    let audio: SpatialAudio
    let speech: Speaker

    func run() async {
        var lessons: [(String, () async -> Void)] = [
            ("Wear AirPods Pro and allow Motion access. Turn your head left or right to face that direction. \(Setting.flickSteps.isOn ? "Press anywhere, then push up to take one step forward, or down to take one step back. Come back to the middle for the next step." : "Press and hold anywhere, then push up to walk forward and down to walk backward. The further you push, the faster you go, and lifting stops you.") Sideways does nothing. On the fixed path, up follows the route. A short high pitched beep warns when you are within one foot of a virtual wall. You start inside the front door, facing in.", {}),
            ("Wall. A hard knock, repeating while you push.", { haptics.wall() }),
            ("Window. A glassy double tap.", { haptics.window() }),
            ("A railing, where the floor drops away.", { haptics.railing() }),
            ("Door. Two light taps, then its name.", { haptics.doorway() }),
            ("Opening between rooms. One soft tap.", { haptics.opening() }),
            ("The front door.", { haptics.frontDoor(); audio.chime() }),
        ]
        if Setting.stepTaps.isOn {
            lessons.append((Setting.flickSteps.isOn
                ? "A step. One firm tap. Each push up or down takes exactly one step, so count the taps."
                : "A step. One firm tap, the same in every room. Count them: four taps is four steps. A faint tick means you've started moving.",
                { await repeatTap() }))
        }
        if Setting.speakAhead.isOn {
            lessons.append(("When you stop, you'll hear what's straight ahead and how many steps away.", {}))
        }
        if Setting.textures.isOn {
            lessons += [
                ("Walking into a room, you feel its floor once. Carpet. A smooth swell.", { await repeatStep(.carpet) }),
                ("Concrete. A flat scrape.", { await repeatStep(.concrete) }),
                ("Tile. Two spaced pulses.", { await repeatStep(.tile) }),
                ("Hardwood. Three light ticks.", { await repeatStep(.hardwood) }),
                ("Deck. Long, then short.", { await repeatStep(.deck) }),
            ]
        }
        if Setting.wallHum.isOn {
            lessons.append(("Near a wall. A hum that grows as you get closer.", { await ramp() }))
        }
        lessons += [
            ("Something built in, like a fireplace.", { haptics.fixture() }),
            ("Stairs. Hold still on them, finger down, to change floors.", { haptics.stairs(up: true) }),
            ("With headphones, this chime comes from the front door's direction. The find front door button plays it.", { audio.chime() }),
            ("You walk a set path through the house, so you can't get lost. Push up to go along it, down to go back. You start off the path, free to walk anywhere. Triple tap to step onto it, and triple tap again to step off and feel a room yourself.", {}),
            ("Single tap says your room, and on the tour, the way to the next stop. Hold the bottom of the screen and ask where you are for the room, nearest wall, and nearest door. Settings can switch off any sound or vibration.", {}),
        ]
        for (line, demo) in lessons {
            guard !Task.isCancelled else { return }
            await speech.sayAndWait(line)
            guard !Task.isCancelled else { return }
            await demo()
            try? await Task.sleep(nanoseconds: 900_000_000)
        }
    }

    private func repeatStep(_ floor: FloorType) async {
        for _ in 0..<3 where !Task.isCancelled {
            haptics.texture(floor)
            try? await Task.sleep(nanoseconds: 600_000_000)
        }
    }

    private func repeatTap() async {
        haptics.startWalking()
        try? await Task.sleep(nanoseconds: 700_000_000)
        for _ in 0..<4 where !Task.isCancelled {
            haptics.step()
            try? await Task.sleep(nanoseconds: 800_000_000)
        }
    }

    private func ramp() async {
        for i in 0...15 {
            guard !Task.isCancelled else { return }  // stopTutorial already silenced the hum
            haptics.proximity(0.12 + 0.55 * Float(i) / 15)
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        haptics.proximity(0)
    }
}
