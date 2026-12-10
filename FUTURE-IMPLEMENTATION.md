# Future implementation

Walking is moving from swiping on the screen to the volume buttons (the
`reworking-swipe` branch): double tap the screen to start walking, then volume
up takes one step forward and volume down one step back; double tap again and
the buttons go back to controlling the volume. Swiping is removed entirely.

We tested swiping with a blind user, and they couldn't tell by feel how far to
swipe on smooth glass. A button click can be felt, so one press is one step.

The features below depended on a finger being on the screen. They are taken
out for now rather than half-ported, and are written down here so they can
come back properly designed for buttons.

## Stairs

**What it did.** Walking onto the stairs and holding your finger still for
about 1.2 seconds moved you to the other floor (`Explorer.checkStairsHold`,
which called `changeFloor(viaStairs: true)`). If that part of the stairs didn't
connect to the other floor, it said "Not here" and pointed you to the part
that did (`stairsGuide`). Directions, the guided tour and room names all said
"hold still on the stairs to climb."

**Why it's out.** "Hold still with your finger down" has no meaning with
buttons: you are always still between presses.

**Effect of removing it.** The upper floor can't be reached by walking.

**Ideas for bringing it back.**
- Press forward to take the stairs: once you stand on a connecting part of the
  stairs, the next volume-up press moves you to the other floor, and volume
  down steps back off. Deliberate, and it keeps "one press, one step."
- Pause on the stairs to take them: closest to the old behaviour, but someone
  who stops to think gets moved to another floor without meaning to.

## Half steps

**What it did.** Off the path, spoken directions could say "half a step"
(a 1.25 ft move) to line you up with a doorway (`Directions.swift`: the
`Explorer.stride / 2` move in `bestMove` and `planMoves`, and the "half a step"
phrase). With swiping you could do this with a short push.

**Why it's out.** A button press is always one whole step (2.5 ft).

**Ideas for bringing it back.**
- Plan routes with whole steps only, and widen what counts as lined up with a
  door so whole steps are enough.
- A different press for a small step, such as a quick double press of a volume
  button, if lining up with doors turns out to need it.

## Front door chime

**What it did.** An optional setting, "Front door chime while touching" (off
by default), played a repeating spatial chime placed at the front door while
your finger was on the screen, so you could hear which way the door was
(`Explorer.updateBeacon`, `SpatialAudio.setBeacon` and the beacon player).

The one-off chime when you actually walk through the front door is a separate
sound and stays.

**Why it's out.** It only played while touching, and without a finger on the
screen there's no natural moment for it to play.

**Ideas for bringing it back.**
- Play it while button walking is on, quieter, or only for a few seconds after
  each press.
- Play it on request, for example a voice question like "where's the front
  door?" that sounds the chime as well as answering.
