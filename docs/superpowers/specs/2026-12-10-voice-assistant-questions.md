# Voice assistant: what it should understand (draft)

Status: built on the voice-assistant branch (plan: docs/superpowers/plans/2026-12-10-voice-assistant.md).

## Approach (decided)
- Apple's on-device model (Foundation Models) only works out **what you want**:
  an action, and a room or detail. It never calculates.
- The app does all calculating (position, distances, turns, steps), as today.
- Fixed sentences speak the result. House facts may be answered by the model,
  only from a fact sheet the app gives it.
- Memory lives in the app: your destination and whether you're mid-trip, told
  to the model each time, so "now what" and "keep going" always work.
- Any wording counts, not set phrases: example sentences are hints, and a test
  list of many alternate phrasings per action checks they land right.
- Phones without Apple's model (needs iOS 26 and an Apple Intelligence iPhone)
  keep today's keyword matching.

## How understanding works (changed while building, 2026-12-10)
Apple's on-device model alone labelled only about 67% of 153 test phrasings
right, at about 2 s each: 43 actions is too many choices for it. What works:
1. **Meaning matching** (Apple's NaturalLanguage sentence embedding): what was
   heard, with room names swapped for "room", is matched to the nearest of a
   bank of example sentences. Every iPhone on iOS 17, offline, ~3 ms.
2. **The on-device model settles close calls**: when the two nearest actions
   are close, it picks among the 4 nearest. Only on phones that have it.
3. **The app picks out rooms, side, kind and thing** from the words; the model
   never names rooms.
4. **Keywords** only if the sentence embedding isn't available.
5. Open questions about the house: the model answers from the fact sheet.

Measured on this Mac: 95% of the 153 tuned phrasings and 81% of 64 fresh ones
the bank was never tuned on. Median 3 ms; close calls about 0.5 s.

## The grid
Two ideas from orientation & mobility:
- Frame of reference: **about me** (egocentric: depends on where you stand and
  face) or **about the house** (allocentric: true wherever you are).
- Spatial knowledge (Siegel & White): **landmark** (what is it, what's here),
  **route** (how to get there), **survey** (how it's laid out).

| | Landmark | Route | Survey |
|---|---|---|---|
| **About me** | Where am I (B1), what's around me (B2), walls (B6), which floor (B7) | Take me there / now what / stop (B8), which way (B5), how far (B4), nearest door (B3) | Open: e.g. "the door is behind you, the window on your left" |
| **About the house** | Room size (A5), floor surface (A6), features (A9), windows (A10), descriptions (A11) | Doors to outside (A8) | Address and summary (A1), floors (A2), rooms and counts (A3), which floor a room is on (A4), what connects to what (A7) |

## Facts and what the map can back up
| # | Question | Example | Map has it? |
|---|---|---|---|
| A1 | Address, summary | "how big is the house?" | Yes |
| A2 | Floors | "what's upstairs?" | Yes |
| A3 | Rooms, counts | "how many bathrooms?" | Yes |
| A4 | Room's floor | "is the laundry upstairs?" | Yes |
| A5 | Room size | "how big is the kitchen?" | Yes |
| A6 | Floor surface | "is it carpeted?" | O'Donnell only |
| A7 | What connects | "what's next to the kitchen?" | Yes (doors) |
| A8 | Doors outside | "is there a back door?" | Yes |
| A9 | Features | "is there a fireplace?" | Barely (fireplace, kitchen island) |
| A10 | Windows | "does the bedroom have windows?" | In the grid, not read yet |
| A11 | Descriptions | "tell me about the foyer" | Partly (tour notes) |
| B1-B8 | About me | where am I, around me, nearest door, how far, which way, walls, which floor, take me there | App calculates |

Not on the map, so the answer is "I don't know": furniture, appliances (but the
island), switches, ceiling height, whether a door is open.

## Route / about me (agreed)

| Action | Example phrasings | What happens |
|---|---|---|
| Go to | "take me to the kitchen", "how do I get to the kitchen", "walk me to the kitchen" | Starts the guide |
| Next step | "now what", "what next", "where now", "again" | Next step from where you are |
| How much further | "how far left", "am I close?" | Remaining steps to the destination |
| Am I on track | "am I going the right way?" | "Yes", or the correction from where you are |
| Where am I going | "where was I headed?" | "Kitchen, 6 steps away" |
| Change destination | "actually, the bathroom instead" | Guide switches to the new room |
| Stop / pause | "stop", "hold on", "cancel" | Guide goes quiet, destination kept |
| Resume | "keep going", "continue", "let's go" | Trip picks up from where you are |
| Take me back | "take me back", "go back to where I was" | Guides to the room the trip started in |
| Where is / which way | "where's the kitchen?", "which way is the kitchen?" | One answer: straight-line direction, rough walking distance, then how to start: "Kitchen is ahead on your left, around 8 steps. To walk there: turn 90 degrees right, 3 steps." On another floor, the floor instead of a direction: "Laundry room is downstairs. Stairs are 6 steps ahead." |
| How far | "how far is the kitchen?" | One answer: walking distance in steps |
| Nearest door | "where's the nearest door?", "how do I get out?" | One answer: nearest door, turn and steps |

**The guide only starts with a verb of going** (take, go, get to, bring, lead,
walk, head, guide, and the like, by meaning). A room alone, or a question
without one, gets a one-time answer:
- "Which way / how far / where's the kitchen?": one answer.
- "I need the bathroom": one answer.
- "Kitchen, please": one answer plus a hint: "Kitchen, 6 steps ahead. Say
  *take me there* to be guided."
- "How do I get to the kitchen?" counts as going: starts the guide.
- "Ok, take me there" after asking about a room: guides to that room.

**Memory (kept by the app):**
1. Destination: until you arrive or start a new trip. "Stop" pauses, keeps it.
2. Last room mentioned: so "take me there" works after a question.
3. Starting room of each trip: for "take me back".
4. After arriving, "now what": "You're in the kitchen. Where to next?"

## Which box: the test
Does the answer change if you move or turn inside the room? Yes: **about me**
(egocentric). No: **about the house** (allocentric). "This room" only picks
which room; facts about it are house facts.

## How a question is handled
1. **Labelling, every question:** the model fills a small form: action
   (e.g. goTo, whereAmI, whatsAhead, roomSize, houseFact), room, detail.
   Each action belongs to one box, so no separate box label.
2. **Answering:**
   - About me (Landmark and Route): the app calculates and fills a fixed
     sentence. The model never sees the numbers.
   - About the house, common facts (size, floor, counts, windows, what
     connects): the app looks them up and fills a fixed sentence.
   - About the house, open-ended ("what's the house like?"): a second model
     call writes a short answer from the fact sheet only, or "I don't know".

## Landmark / about me (agreed)

| Action | Example phrasings | Answer | Today |
|---|---|---|---|
| Where am I | "where am I?", "what room is this?" | "First floor, Kitchen. Wall on your left. Opening to Dining area, turn 90 right, 2 steps." (floor surface dropped: a house fact) | Yes |
| Am I in X | "am I in the kitchen?", "is this the bathroom?" | "Yes, Kitchen." / "No, you're in the Foyer. The kitchen is 4 steps ahead." | New |
| What's around me | "what's near me?", "what's in here?" | Room, then up to 4 nearby features and doorways, nearest first, with turn and steps | Yes |
| What's ahead | "what's in front of me?", "what am I facing?" | "Wall, 2 steps" / "Doorway to Hall, 3 steps" | New |
| Walls | "how close is the wall?" | "Walls: ahead 6, left 1, right 8, behind 3 steps." | Yes |
| Which floor | "am I upstairs?", "what floor is this?" | "First floor." | New on its own |

"Describe this room" moved to Landmark / about the house.

## Survey / about me (agreed)
All "which way" answers are egocentric. Two kinds of direction:
- **Walking** (Route): the first move of the walk; can point away from the
  room when the way goes around a wall.
- **Straight line** (Survey): where the room really is from you; points
  through walls. Builds a mental map.

| Action | Example phrasings | Answer |
|---|---|---|
| Lay out this room around me | "describe the room around me", "how is this room laid out?" | "You're in the Kitchen, near the middle. Opening to Dining area ahead. Door to Hall behind you. Window on your left. Island 2 steps to your right." |
| One side | "what's on my left?", "what's behind me?" | "On your left: window, 3 steps, then wall." |
| Where everything is | "where's everything from here?", "which way are the bedrooms?" | Straight line only: "Bedrooms are upstairs. Living room ahead, Garage behind you, Kitchen on your left." |

## Landmark / about the house (agreed)
All answered by the app with fixed sentences; the model only labels.

| Action | Example phrasings | Answer | Data |
|---|---|---|---|
| Describe a room | "tell me about the kitchen", "what's this room like?" | "Kitchen, first floor, 12 by 14 feet, tile floor, 2 windows, 3 ways out: Dining area, Foyer, Hall. Has a kitchen island." In that order. | Yes |
| Tell me more | "tell me more about the kitchen" | The tour's note, if there is one | Some rooms |
| Room size | "how big is the bedroom?" | "Kitchen is 12 by 14 feet." | Yes |
| Floor surface | "is it carpeted?" | "Tile." | O'Donnell only; Waterville: "not known" |
| Windows | "how many windows in the bedroom?" | "Bedroom 2 has 2 windows." | In the grid, needs reading |
| Features | "is there a fireplace?", "which room has the island?" | "The fireplace is in the Family room." | Fireplace and kitchen island only |
| Room type | "is that a bathroom?" | "Half bath: a bathroom." | Yes |

**Distance wording:** wherever a direction gets a distance, it's rough walking
steps: "around 8 steps". Not feet, and not the floor unless it's another floor.

## Route / about the house (agreed)
Examples below are real: names and numbers from the app's map and grid paths
(probe run 2026-12-10); only the sentence wording is new.

| Action | Example phrasings | Answer (real example) |
|---|---|---|
| Route between rooms | "how do you get from the kitchen to the garage?" | "From the Kitchen, through the Foyer and Laundry room into the Garage, around 12 steps." (O'Donnell) |
| Distance between rooms | "how far is the garage from the kitchen?" | "Around 9 steps." (Waterville) |
| Doors outside | "is there a back door?", "how many ways out of the house?" | "3 doors outside: Sliding door to the backyard in the Breakfast nook, Front door in the Foyer, Garage door in the Garage." (Waterville) |
| Between floors | "how do I get upstairs?" | "Stairs are off the Foyer." Plus, on the stairs' floor, where they are from you. |

## Wording fixes found in the real run
1. Upstairs rooms: "Bedroom 2 is upstairs. The stairs are around 15 steps
   away. To walk there: Kitchen, turn 90 degrees left, 8 steps." (not
   "Stairs, 15 steps. Kitchen, ...")
2. Routes through many rooms: name at most 3.
3. "Where am I" drops the floor surface ("carpet floor").
4. Lowercase after "To walk there:".
5. The room next to the stairs skips closets.

## Survey / about the house (agreed)
Real examples from the app's map (probe run 2026-12-10).

| Action | Example phrasings | Answer (real example) |
|---|---|---|
| About the house | "what house is this?", "how big is it?" | "2011 O'Donnell Dr, Champaign. 4 bedrooms, 2.5 baths, 2,487 square feet, built 1985." |
| Floors | "how many floors?", "what's upstairs?" | "2 floors. Upstairs: Bedroom 2, Primary bedroom, Primary bath, Hall bath, Upstairs hall, Bedroom 3, Bedroom 4." |
| Room counts | "how many bathrooms?" | From the map, full and half: "2 full bathrooms and a half bath." |
| Which floor a room is on | "is the laundry upstairs?" | "Laundry room is on the first floor." |
| What connects | "what's next to the kitchen?" | "The Kitchen connects to the Formal dining room, Foyer, Storage nook and Dining area." |
| Open-ended | "what's the house like?" | The model, from the fact sheet only, or "I don't know" |

When the summary and the map disagree, the map wins. Data fix for later:
Waterville's "Shower room" is counted as a fourth bathroom; it's probably part
of the primary bath.

## Several rooms match: ask which (agreed)
"Take me to the bedroom" -> "Which bedroom? Bedroom 2, Bedroom 3, Bedroom 4, or
the Primary bedroom?" The next answer completes the request ("Bedroom 3", "the
second one", "the closest one"); the app remembers it asked. Anything
unrelated drops the question.

## Can't answer (agreed)
"I don't know. You can ask me things like: where am I, what's around me,
where's the kitchen, take me to the kitchen, or how many bedrooms are there."
About five examples, using rooms from the house you're in. Never guess.

## Next
Design complete. Then: an implementation plan.
