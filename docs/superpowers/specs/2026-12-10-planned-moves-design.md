# Planned moves: directions that follow the efficient path

## Why
Directions are picked one move at a time (`Directions.bestMove`): the sayable
move that leaves the least walking from where it ends. It never looks ahead,
so where the grid path runs at an angle that isn't a multiple of 45 degrees
(Waterville, Family room -> Living room: east, 12 degrees up, past a door
frame) the moves zig-zag away from the path: 60 ft of moves for a 42 ft path.
Someone following them doesn't walk the efficient path.

## Approaches
1. **Plan every move to the goal at once (chosen by the user).** Search over
   sayable moves for the cheapest series; keep the phrasing and wall checks.
2. Finer turns ("turn 15 degrees right") so moves match the path exactly. Not
   chosen: it relies on precise turning, the drift problem fixed earlier.

## Design
- A search over sayable moves: from a spot, any of 8 compass directions
  (45 degree turns from the way you face) and half a step or 1-12 steps, only
  where the walk is clear. Cost of a series: feet walked, plus a fixed cost per
  move (fewer lines to follow), plus a small cost per 45 degrees of turn.
  Done when the walk settles in the goal room (more than 1.1 ft inside, as
  today), or, with no goal room, ends within 1.5 ft of the target.
- The first move of the cheapest series is the direction said.
- "Keep the plan if you're close": the guide already works out the next
  direction from where the current move ends when you're within 0.5 ft of it.
  Planning again from there gives the rest of the same plan, so no plan is
  stored. Farther off, it plans again from where you are.
- If the search finds nothing within its budget, today's one-move-at-a-time
  pick is the fallback.

## Success
- Following the directions walks close to the grid path's length (test).
- Everything that passes today still passes: arrival from every room, the
  guide alone gets you there, few moves, spoken moves clear of walls.

## My calls (correct me)
- Costs: 5 ft per move, 1.5 ft more for a move of a step or less, 0.25 ft
  per 45 degrees of turn. (Tuned on both houses: 3 ft per move lined up long
  moves with many single steps; 8 ft wandered off the path.)
- Search budget: 20,000 spots; spots closer than 0.25 ft count as the same.
