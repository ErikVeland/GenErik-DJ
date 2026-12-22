# R1420 Retain the contents height of closed drawers

The tablet keeps its FX and EQ drawers mounted when they close. When the browser moves, each closed drawer receives the new deck height. This trial keeps the last height for the contents of each closed drawer. The outer frame follows the deck height. A drawer receives the live height when it opens or has a visible width.

## Checks

One Release Mac executable compared both modes in both run orders. Each run captured nine states at landscape and portrait sizes. The captures used the short `clock-a-120.wav` fixture and held deck B at the same playing frame. Eight focused tests passed for browser release, Music load during a resize, and drawer input. The iOS SDK syntax check passed.

## Results

In each trial run, 14 closed drawer evaluations kept an earlier height at each screen size. All visible drawer evaluations received the current deck height. Browser heights matched across all 36 capture pairs. The closed, expanded, partly open, dragged and dismissed states matched pixel for pixel in both orders and sizes. Reopening the browser with FX visible also matched in all four pairs.

At the FX-to-EQ switch, the capture taken after 150 ms showed the EQ drawer higher in the landscape trial. The FX and EQ controls also differed in portrait. Both run orders showed differences for this switch at each size. Repeat captures within each mode showed some variation during drawer motion. The two modes differed more than the repeat captures for all four FX-to-EQ pairs. These checks measure the transition and give no result for the settled EQ layout.

## Decision

Keep the current drawer layout. The different drawer transition ended the trial before the private R1235 timing comparison. The reported freeze and A10X response remain open.

`TestBuilds/r1420` holds the patch against `bceacd65`, executable and fixture digests, captures and comparison logs.
