import CoreGraphics
import Foundation

/// "Take me to the family room": directions one room at a time. It says the
/// first leg, then the next one each time you walk into a new room, turned to
/// the way you face then. Wandering off the shortest way isn't an error; the
/// next leg is simply worked out from wherever you are.
///
/// Each leg says how far to turn, to the nearest 45 degrees. Turning your head
/// until you face the leg's door gives a tick and "Facing it", so you know
/// when to stop turning. Until then a soft tick repeats in the ear on the side
/// to turn toward.
final class Guide {
    private let explorer: Explorer
    private let speech: Speaker
    private let haptics: Haptics
    private let audio: SpatialAudio
    private var goal: (floor: Int, room: Int)?
    private var lastRoom: (floor: Int, room: Int?)?
    /// Where the leg just spoken points: a door, the stairs, or the room itself.
    private var aim: CGPoint?
    /// Where you stood when it was spoken.
    private var legStart: CGPoint?
    /// Feet walked since the last direction, where you last were, and when you
    /// last moved: a stop after walking gets the next direction.
    private var walked = 0.0
    private var lastPosition: CGPoint?
    private var lastMoved = Date()
    /// When the current direction was given.
    private var spokenAt = Date()
    private var pauseTimer: Timer?
    /// Whether facing `aim` should tick. Off once it has, back on after
    /// turning well away, so wobbling at the edge doesn't tick over and over.
    private var facingArmed = false
    private var heading: Double
    /// Repeats the turn tick until you face the aim or give up turning.
    private var tickTimer: Timer?
    private var ticksLeft = 0

    /// Within this many degrees of the aim counts as facing it. Turning past
    /// `rearmDegrees` away arms the tick again.
    static let facingDegrees = 10.0
    static let rearmDegrees = 25.0
    /// Seconds between turn ticks, and how many before they stop on their own.
    static let tickInterval = 0.9
    /// Having walked the spoken distance along the move, less this many feet,
    /// counts as having done it: a turn is never exact, so the spot it pointed
    /// at can be missed to the side, and walls stop you a little short. Less
    /// than the step gesture's 0.25 ft pieces, so it never fires mid-step.
    static let cornerReach = 0.2
    /// Within this many feet of where a move ends, the next one is worked out
    /// from there, since you're still finishing it. Farther off (a turn that
    /// wasn't exact), from where you are.
    static let endReach = 0.5
    static let maxTicks = 15

    var running: Bool { goal != nil }
    /// Called on reaching the goal, after "You're there."
    var onArrive: ((RoomRef) -> Void)?

    init(explorer: Explorer, speech: Speaker, haptics: Haptics, audio: SpatialAudio) {
        self.explorer = explorer
        self.speech = speech
        self.haptics = haptics
        self.audio = audio
        heading = explorer.heading
    }

    /// "Guiding to Family room, 22 steps. Formal dining room, turn 45 degrees left, 3 steps."
    /// When the first door is the goal's, one number, not two for the same
    /// place: "Guiding to Half bath, turn 45 degrees right, 5 steps."
    func start(room: Int, onFloor f: Int) {
        let name = explorer.house.floors[f].rooms[room].name
        guard f != explorer.floorIndex || room != explorer.currentRoom else {
            speech.say("You're in the \(name).", interrupt: true)
            return
        }
        goal = (f, room)
        lastRoom = (explorer.floorIndex, explorer.currentRoom)
        lastPosition = explorer.position
        startPauseTimer()
        guard let trip = Directions.trip(to: room, onFloor: f, explorer) else {
            goal = nil
            speech.say("\(name), no way there from here.", interrupt: true)
            return
        }
        aimAt(trip.aim)
        let next = trip.next.prefix(1).uppercased() + trip.next.dropFirst()
        let rail = explorer.onRail ? " " + Directions.leaveRail : ""
        let way = trip.firstDoorIsGoal ? "\(trip.way)." : "\(steps(trip.feet)). \(next)."
        speech.say("Guiding to \(name), \(way)\(rail)", interrupt: true)
    }

    func stop(silently: Bool = false) {
        guard running else { return }
        goal = nil
        stopPauseTimer()
        aimAt(nil)
        if !silently { speech.say("Guide stopped.", interrupt: true) }
    }

    /// The current leg again, from the way you face now: on a single tap, which
    /// cuts off whatever's playing, and after stepping off the path, which
    /// waits behind "Off the path".
    func repeatLeg(interrupt: Bool = true) {
        guard let goal, let leg = Directions.leg(to: goal.room, onFloor: goal.floor, explorer) else { return }
        aimAt(leg.aim)
        speech.say(leg.text, interrupt: interrupt)
    }

    /// Having walked at least `tryFeet` since the last direction, or walked
    /// into a wall, and then stood still for `pauseSeconds`, you get the next
    /// direction, worked out afresh from where you are and the way you face. Whatever you did, right
    /// or wrong, short or long, the next step starts from there. Called by a
    /// timer while guiding.
    func pauseCheck(at now: Date = Date()) {
        let tried = walked >= Self.tryFeet || explorer.lastBump > spokenAt
        let still = now.timeIntervalSince(max(lastMoved, explorer.lastBump)) >= Self.pauseSeconds
        guard let goal, tried, still,
              explorer.floorIndex == goal.floor || !explorer.isOnStairs,
              let leg = Directions.leg(to: goal.room, onFloor: goal.floor, explorer) else { return }
        aimAt(leg.aim)
        speech.say(leg.text)
    }

    /// How long standing still after walking counts as a stop, and how far
    /// counts as having walked rather than shuffled.
    static let pauseSeconds = 1.0
    static let tryFeet = 0.5
    static let pauseCheckInterval = 0.25

    private func startPauseTimer() {
        stopPauseTimer()
        pauseTimer = Timer.scheduledTimer(withTimeInterval: Self.pauseCheckInterval, repeats: true) { [weak self] _ in
            self?.pauseCheck()
        }
    }

    private func stopPauseTimer() {
        pauseTimer?.invalidate()
        pauseTimer = nil
    }

    /// Called on every head turn. Ticks once when you come to face the leg's
    /// aim. Off the path only: on it, walking follows the path whichever way
    /// you face.
    func headingChanged(to heading: Double) {
        self.heading = heading
        guard let aim, !explorer.onRail, explorer.position.distance(to: aim) >= 1.5 else { return }
        let off = abs(turnAngle(from: explorer.position, to: aim, heading: heading))
        if off > Self.rearmDegrees {
            facingArmed = true
        } else if off <= Self.facingDegrees, facingArmed {
            facingArmed = false
            stopTicks()
            speech.request("Facing it.")
        }
    }

    /// Whether you've walked the move from `start` toward `aim` as far as it
    /// said, measured along the move: overshooting the last move a little, or
    /// drifting to the side, neither helps nor hurts.
    private func progress(from start: CGPoint, to aim: CGPoint) -> Bool {
        let len = start.distance(to: aim)
        guard len > 0 else { return true }
        let p = explorer.position
        let along = ((p.x - start.x) * (aim.x - start.x) + (p.y - start.y) * (aim.y - start.y)) / len
        return along >= len - Self.cornerReach
    }

    /// Points the facing tick at a new leg. Already facing it means no tick
    /// until you've turned away.
    private func aimAt(_ point: CGPoint?, from start: CGPoint? = nil) {
        aim = point
        legStart = start ?? explorer.position
        walked = 0
        spokenAt = Date()
        stopTicks()
        guard let point else { return }
        facingArmed = abs(turnAngle(from: explorer.position, to: point, heading: heading)) > Self.facingDegrees
        if facingArmed, Setting.turnTicks.isOn, !explorer.onRail { startTicks() }
    }

    /// Ticks in the ear to turn toward, from the way you face at each tick,
    /// so turning past the aim moves the tick to the other ear.
    private func startTicks() {
        ticksLeft = Self.maxTicks
        tickTimer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            // Within reach the voice says "right here" and the angle swings
            // with every inch, so there's nothing to turn toward.
            guard let self, let aim, ticksLeft > 0, !explorer.onRail,
                  explorer.position.distance(to: aim) >= 1.5 else { self?.stopTicks(); return }
            let off = turnAngle(from: explorer.position, to: aim, heading: heading)
            guard abs(off) > Self.facingDegrees else { return }
            ticksLeft -= 1
            audio.turnTick(right: off > 0)
        }
    }

    private func stopTicks() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    /// The explorer calls this after every move, room change, and floor change.
    /// Reaching the spot the last direction pointed at says the next one, so
    /// there's one direction per move. Reaching the goal or a new floor speaks too.
    func update() {
        guard let goal else { return }
        if let last = lastPosition, explorer.position.distance(to: last) > 0.001 {
            walked += explorer.position.distance(to: last)
            lastMoved = Date()
        }
        lastPosition = explorer.position
        let now = (floor: explorer.floorIndex, room: explorer.currentRoom)
        let newRoom = now.floor != lastRoom?.floor || now.room != lastRoom?.room
        let atCorner = aim.flatMap { aim in legStart.map { start in progress(from: start, to: aim) } } ?? false
        // Walking into a room on the way is part of the move you're doing; the
        // next direction comes where it ends. The goal, a new floor, or a move
        // with nowhere to aim speak straight away.
        let arrived = now.floor == goal.floor && now.room == goal.room
        guard atCorner || (newRoom && (arrived || aim == nil || now.floor != lastRoom?.floor)) else { return }
        lastRoom = now
        if now.floor == goal.floor, now.room == goal.room {
            self.goal = nil
            stopPauseTimer()
            aimAt(nil)
            // Walking in already says the room's name, unless that's switched off.
            let name = explorer.house.floors[goal.floor].rooms[goal.room].name
            speech.say(Setting.speakRooms.isOn ? "You're there." : "\(name). You're there.")
            onArrive?(RoomRef(floor: goal.floor, index: goal.room))
            return
        }
        // At a corner you're finishing the move, so the next one is worked out
        // from where it ends, unless you've ended up well away from there.
        let from = atCorner ? aim.flatMap { explorer.position.distance(to: $0) <= Self.endReach ? $0 : nil } : nil
        guard let leg = Directions.leg(to: goal.room, onFloor: goal.floor, explorer, from: from) else { return }
        aimAt(leg.aim, from: from)
        speech.say(leg.text)
    }
}
