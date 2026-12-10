import CoreHaptics

/// The haptic vocabulary: two patterns, a step and a wall. Everything else
/// (doors, rooms, what you bumped) comes from sound and speech.
final class Haptics {
    private var engine: CHHapticEngine?
    /// Every pattern played, by name and peak strength, for the laptop viewer's
    /// haptic panel. Called even where nothing can vibrate, like the simulator.
    var onPlay: ((String, Float) -> Void)?

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            // The engine stops when the app backgrounds or audio is interrupted.
            // Handlers arrive on an internal queue; all other access is on main.
            engine.resetHandler = { [weak self] in DispatchQueue.main.async { self?.restart() } }
            try engine.start()
            self.engine = engine
        } catch {
            print("Haptics unavailable: \(error)")
        }
    }

    private func restart() {
        do {
            try engine?.start()
        } catch {
            print("Haptic restart failed: \(error)")
        }
    }

    // MARK: Vocabulary

    /// Two patterns, so the whole set is learned in seconds: a step, and
    /// something in the way. Doors, the wall hum, and a dozen near-identical
    /// buzzes were cut because they were more to learn than they told you.

    /// Hard knock that runs on into a short rumble: anything you can't walk
    /// through. Wall, window, porch screen, railing, and the edge of a drop all
    /// feel the same. A lone tap, however crisp, read as one more step; the
    /// rumble is the only continuous vibration in the set, so it can't. It
    /// repeats while you push, which feels like a buzzing stop, not a pace.
    func wall() { play([tap(0, 1.0, 1.0), buzz(0.01, 0.14, 1.0, 0.8, release: 0.04)]) }

    func blocked(_ kind: CellKind) {
        if kind != .open { wall() }
    }

    /// One step taken: a single firm, dull tap, the same in every room, so
    /// counting taps counts steps ("4 steps" is four of these). Dull (low
    /// sharpness) and with no rumble, so it can't pass for the wall.
    func step() { play([tap(0, 0.5, 0.3)]) }

    /// "wall()" to "Wall knock": the caller's name, as the viewer shows it.
    private static func label(_ caller: String) -> String {
        let base = String(caller.prefix { $0 != "(" })
        let names = ["wall": "Wall knock", "step": "Step"]
        return names[base] ?? base
    }

    // MARK: Building blocks

    private func tap(_ time: Double, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private func buzz(_ time: Double, _ duration: Double, _ intensity: Float, _ sharpness: Float,
                      release: Float = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            CHHapticEventParameter(parameterID: .releaseTime, value: release),
        ], relativeTime: time, duration: duration)
    }

    private func play(name: String = #function, _ events: [CHHapticEvent]) {
        let peak = events.compactMap { $0.eventParameters.first { $0.parameterID == .hapticIntensity }?.value }.max() ?? 0
        onPlay?(Self.label(name), min(peak, 1))
        guard let engine else { return }
        do {
            let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Most often the engine was stopped by the system. Restart and drop this one.
            restart()
        }
    }
}
