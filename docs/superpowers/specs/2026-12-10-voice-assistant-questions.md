# Voice assistant: what it should understand (draft)

Status: in discussion. Nothing built yet.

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

## Next
Go box by box and settle which questions each covers, starting with
Route / about me (take me there, now what, memory).
