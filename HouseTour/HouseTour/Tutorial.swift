import Foundation

/// Plays each pattern right after the sentence that names it, so the
/// vocabulary is learned in about a minute instead of guessed at. Only teaches channels that are switched on.
/// Main actor: Speaker and Haptics aren't thread-safe.
@MainActor
struct Tutorial {
    let haptics: Haptics
    let audio: SpatialAudio
    let speech: Speaker

    func run() async {
        // Written to be heard, the way a person would explain it beside you:
        // one idea per line, short sentences, and the vibration right after
        // the sentence that names it. Order follows a first walk: move, feel
        // steps, hit a wall, find a door, then the extras.
        let flick = Setting.flickSteps.isOn
        var lessons: [(String, () async -> Void)] = [
            ("Here's how it works. Put in your AirPods. Turn your head to look around the house.", {}),
            (flick
                ? "To take a step, press anywhere on the screen and flick up. Flick down to step back. Bring your finger back to the middle before your next step."
                : "To walk, press anywhere on the screen and slide your finger up. Slide further to go faster. Slide down to back up. Let go to stop.", {}),
            ("You're starting just inside the front door.", {}),
        ]
        if Setting.stepTaps.isOn {
            lessons.append(("Each step feels like a soft tap. It feels like this.", { await repeatTap() }))
            lessons.append(("So if you count four taps, you've walked four steps.", {}))
        }
        lessons.append(("If something's in your way, like a wall or a window, you'll feel one knock and a buzz. You've stopped. Move away to feel it again.", { haptics.wall() }))
        lessons.append(("You'll also hear this beep when you're about a foot from a wall.", { audio.wallWarning() }))
        lessons += [
            ("When you walk through a doorway, you'll hear where it goes.", {}),
            ("The front door also rings, like this.", { audio.chime() }),
        ]
        if Setting.speakAhead.isOn {
            lessons.append(("When you stop, you'll hear what's in front of you, and how many steps away it is.", {}))
        }
        lessons += [
            ("To go up or down the stairs, walk onto them, then hold still with your finger down.", {}),
            ("There's also a set path through the house, so you can't get lost. Triple tap to get on it. Then sliding up follows the path. Triple tap again to get off and walk around on your own.", {}),
            ("Tap once to hear what room you're in. To ask a question, like where am I, hold the bottom of the screen, ask, then let go.", {}),
            ("You can turn any sound or vibration off in Settings. That's everything.", {}),
        ]
        for (line, demo) in lessons {
            guard !Task.isCancelled else { return }
            await speech.sayAndWait(line)
            guard !Task.isCancelled else { return }
            await demo()
            try? await Task.sleep(nanoseconds: 900_000_000)
        }
    }

    private func repeatTap() async {
        for _ in 0..<4 where !Task.isCancelled {
            haptics.step()
            try? await Task.sleep(nanoseconds: 800_000_000)
        }
    }
}
