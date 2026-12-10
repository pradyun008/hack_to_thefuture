import SwiftUI

struct ContentView: View {
    @StateObject private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("didTutorial") private var didTutorial = false
    /// Has picked "Learn the controls" before, so it stops being the suggestion.
    @AppStorage("didTutorialChoice") private var didTutorialChoice = false
    @AppStorage(Setting.showMap.rawValue) private var showMap = Setting.showMap.defaultValue
    @AppStorage(DemoHouse.key) private var demoHouse = DemoHouse.current
    @State private var showingSettings = false
    @State private var launched = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.house.address).font(.headline)
                    Text("\(app.floorLabel) · \(app.explorer.roomName)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    // For whoever runs a demo. A blind user doesn't need it read out.
                    if let laptop = app.laptopStatus {
                        Text(laptop)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(laptop == "Laptop connected" ? Color.green : Color.indigo)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilitySortPriority(1)
                // Said as a sentence instead of "First floor dot Kitchen". While
                // the start choices are up, it's the VoiceOver welcome.
                .accessibilityLabel(app.choosingStart
                    ? "Welcome to \(app.house.address). Three choices fill the screen. The guided tour is at the top, exploring on your own is in the middle, and learning the controls is at the bottom. Touch one to hear it, then double tap to pick. Settings is in the top right corner."
                    : "\(app.house.address). \(app.floorLabel), \(app.explorer.roomName).")
                Button {
                    app.interrupt()
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape").font(.title2)
                }
                .accessibilityLabel("Settings")
                // Still findable by touch in the top right, but last when
                // swiping, so the first swipe after the welcome lands on the
                // first choice.
                .accessibilitySortPriority(-1)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            ZStack {
                VStack(spacing: 0) {
                    FloorMap(app: app, showMap: showMap)
                        .id(ObjectIdentifier(app.explorer))   // a new house gets a fresh touch surface
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    AskButton(listening: app.listening, onPress: { app.startListening() }, onRelease: { app.stopListening() })
                        .padding([.horizontal, .top])
                }
                // Covered by the start choices, so VoiceOver shouldn't land on it.
                .accessibilityHidden(app.choosingStart)
                if app.choosingStart {
                    StartChoices(recommended: didTutorialChoice ? .explore : .learn) { choice in
                        if choice == .learn { didTutorialChoice = true }
                        app.choose(choice)
                    }
                }
            }
        }
        // One container, so the sort priorities above order the top line,
        // the choices, and Settings against each other.
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $showingSettings) {
            SettingsView(calibrateForward: app.calibrateForward) {
                showingSettings = false
                app.runTutorial()
            }
        }
        .onChange(of: demoHouse) { _, demo in app.switchHouse(to: demo) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { app.headMotion.start() } else { app.headMotion.stop() }
        }
        .onDisappear { app.headMotion.stop() }
        .onAppear {
            app.headMotion.start()
            guard !launched else { return }
            launched = true
            let firstRun = !didTutorial
            didTutorial = true
            app.firstLaunch(tutorial: firstRun)
        }
    }
}

/// How to begin: three tall bands, top to bottom in the order they're spoken,
/// so the choice works by position without VoiceOver and as three buttons with
/// it. The suggested one (learn the controls until someone has, then explore)
/// is the only lit band.
struct StartChoices: View {
    let recommended: AppModel.StartChoice
    let choose: (AppModel.StartChoice) -> Void

    private let options: [(AppModel.StartChoice, String, String)] = [
        (.tour, "Take the tour", "A guide walks you room by room."),
        (.explore, "Explore on my own", "Push up to walk. Hold the bottom to ask."),
        (.learn, "Learn the controls", "About a minute of each vibration and sound."),
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(options, id: \.0) { choice, title, detail in
                let lit = choice == recommended
                Button { choose(choice) } label: {
                    VStack(spacing: 6) {
                        Text(title).font(.title2.weight(.semibold))
                        Text(detail).font(.subheadline).opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(lit ? AskButton.fill : Color(white: 0.14), in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityHint(detail)
            }
        }
        .padding([.horizontal, .top])
        .background(Color(white: 0.08))
    }
}
