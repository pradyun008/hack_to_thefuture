import CoreHaptics

/// The haptic vocabulary. Everything the avatar touches is felt here; audio
/// only carries direction, distance, and words. Patterns differ in rhythm, not
/// just intensity, because small sharpness changes are hard to tell apart.
final class Haptics {
    private var engine: CHHapticEngine?
    /// Every pattern played, by name and peak strength, for the laptop viewer's
    /// haptic panel. Called even where nothing can vibrate, like the simulator.
    var onPlay: ((String, Float) -> Void)?
    private var hum: CHHapticAdvancedPatternPlayer?
    private var humOn = false
    private var lastHumUpdate = Date.distantPast

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            // The engine stops when the app backgrounds or audio is interrupted.
            // Handlers arrive on an internal queue; all other access is on main.
            engine.resetHandler = { [weak self] in DispatchQueue.main.async { self?.restart() } }
            engine.stoppedHandler = { [weak self] _ in
                DispatchQueue.main.async {
                    self?.hum = nil
                    self?.humOn = false
                }
            }
            try engine.start()
            self.engine = engine
            makeHum()
        } catch {
            print("Haptics unavailable: \(error)")
        }
    }

    private func restart() {
        do {
            try engine?.start()
            makeHum()
        } catch {
            print("Haptic restart failed: \(error)")
        }
    }

    // MARK: Vocabulary

    /// Three patterns and a hum, so the whole set is learned in seconds: a
    /// step, something in the way, a way through. What kind of wall or door
    /// it is comes from speech, not from a different vibration, because a
    /// dozen near-identical buzzes were more to learn than they told you.

    /// Hard knock that runs on into a short rumble: anything you can't walk
    /// through. Wall, window, porch screen, railing, and the edge of a drop all
    /// feel the same. A lone tap, however crisp, read as one more step; the
    /// rumble is the only continuous vibration in the set, so it can't. It
    /// repeats while you push, which feels like a buzzing stop, not a pace.
    func wall() { play([tap(0, 1.0, 1.0), buzz(0.01, 0.14, 1.0, 0.8, release: 0.04)]) }

    func blocked(_ kind: CellKind) {
        if kind != .open { wall() }
    }

    /// Two strong taps, da-dum: a way through. Every door, opening, and the
    /// front door (which also chimes). Stronger than a step and spaced wide
    /// enough to count as two; at 0.55 and 90 ms apart it was fainter than
    /// the steps around it and only noticed by watching the map.
    func doorway() { play([tap(0, 0.95, 0.7), tap(0.16, 0.95, 0.7)]) }

    /// One step taken: a single firm, dull tap, the same in every room, so
    /// counting taps counts steps ("4 steps" is four of these). Dull (low
    /// sharpness) so it can't pass for the wall's crisp knock, and single so
    /// it can't pass for a doorway.
    func step() { play([tap(0, 0.8, 0.3)]) }

    /// Continuous hum that rises as the avatar nears a wall. 0 turns it off.
    func proximity(_ level: Float) {
        guard engine != nil else { return }
        if hum == nil { makeHum() }
        guard let hum else { return }
        do {
            if level <= 0.01 {
                if humOn {
                    try hum.stop(atTime: CHHapticTimeImmediate)
                    humOn = false
                }
                return
            }
            if !humOn {
                try hum.start(atTime: CHHapticTimeImmediate)
                humOn = true
            }
            // Parameter updates faster than ~30 Hz just queue up.
            guard Date().timeIntervalSince(lastHumUpdate) > 0.03 else { return }
            lastHumUpdate = Date()
            let p = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: level, relativeTime: 0)
            try hum.sendParameters([p], atTime: CHHapticTimeImmediate)
        } catch {
            humOn = false
            restart()
        }
    }

    /// "wall()" to "Wall knock": the caller's name, as the viewer shows it.
    private static func label(_ caller: String) -> String {
        let base = String(caller.prefix { $0 != "(" })
        let names = ["wall": "Wall knock", "doorway": "Doorway", "step": "Step"]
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

    private func makeHum() {
        guard let engine else { return }
        do {
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
            ], relativeTime: 0, duration: 30)
            let player = try engine.makeAdvancedPlayer(with: CHHapticPattern(events: [event], parameters: []))
            player.loopEnabled = true
            hum = player
            humOn = false
        } catch {
            print("Hum player failed: \(error)")
        }
    }
}
