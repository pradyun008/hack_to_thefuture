# Guide: next step whenever you stop

## Why
The guide says the next direction only once the spoken move is done exactly
(the spoken distance, along the spoken direction). People won't be exact: a
wrong turn, a step too few or too many, and the guide goes silent until a tap.

## Design (agreed in conversation)
- After a direction, once you've walked at least half a foot (or walked into
  a wall) and then stood still for 1 second, the guide plans again from where you actually are and
  the way you face, and says the next direction.
- Doing exactly what was said still gets the next direction straight away.
- Turning in place, or shuffling less than half a foot, doesn't trigger it.
  (Half a step was the first idea; moves cut short by a wall walked 1.0-1.2 ft
  and fell under it.)
- No language model: plain app logic. Planning from scratch costs 1-2 ms in
  a release build.

## Success
A walker who turns 45 degrees wrong on some moves and walks a step too few or
too many on others still arrives from every room, without a single tap.
