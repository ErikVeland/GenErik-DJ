# R1563 · Check the clipped browser animation transaction

[R1562](r1562-tablet-load-spring-profile.md) found 27,810 host layout calls after cue entry with the tablet Load spring enabled. The same workload recorded 2,269 calls with the spring off. The spring still gives feedback when the browser remains visible.

This trial clears the browser subtree’s animation transaction when the tablet browser reaches its closed stop during playback. The browser retains its content and selection while the workspace clips it. The trial uses the same slider release and load handoff path as the control. It applies only to the clipped browser. [Earlier close-transaction comparison](r1347-live-dismissal-transaction.md) · [Earlier slider release comparison](r1559-clipped-loader-return.md)

## Verification setup

Both paths use the same Mac Release executable built from `8b5bde2b` with the trial source. The control sets `TDJ_MIX_REPLAY_CLIPPED_BROWSER_ANIMATION=1`. Both paths include the tablet Load spring. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The mounted Load slider loads the authorised R1235 mix once and repeats the load three times. The browser starts partly open at 346 points. The peer keeps playing its four-second loop.

The cue falls due 4 ms after the replay sends the Load release. The software audio block has 512 frames. The cue limit remains 16.67 ms. The comparison uses immediate Music replies and 100 ms held replies in both run orders.

Nine focused Mac Release tests passed across 25 cases for browser drag, close, reopen, selection ownership and slider contact. The changed view passed the iOS SDK parse check.

All 24 captures match byte for byte. The capture probe covers portrait and landscape, the closed, partly open and expanded stops, resize, close and reopen. The peer kept its phase, generation and playhead during the captures.

## Mounted replay results

Each timing cell gives the trial minus control for the first load and the slowest repeat, in milliseconds. Negative values mean an earlier event or a shorter interval. Cue time starts when the cue falls due. Full waveform time starts at selection. The display interval covers selection through transport commit.

| Reply and order | First host layout | Changed headphone buffer | Full waveform | Display interval | Layout calls after cue |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held, control first | +3.07 / +1.53 | +6.49 / +4.12 | −2.18 / +6.28 | +5.25 / +4.63 | 2,053 → 2,350 |
| Held, trial first | +10.25 / −6.20 | +8.41 / −6.33 | −0.01 / −3.03 | +13.34 / −8.03 | 2,193 → 2,651 |
| Immediate, trial first | −1.72 / +4.22 | +1.72 / −2.16 | −0.55 / +5.61 | −3.26 / +5.23 | 2,653 → 1,954 |
| Immediate, control first | −2.11 / +2.09 | −4.35 / −2.57 | +3.68 / +1.68 | −2.50 / −1.21 | 2,261 → 2,303 |

Each load recorded two host layouts before cue entry. After the cue handler, the control averaged 573 layouts per load and the trial averaged 579. The trial increased the count in three of four matched comparisons. Both held-reply comparisons delayed the first headphone cue. The slowest repeat full waveform arrived later in both immediate-reply comparisons.

All 32 loads opened the exact source and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,563,712 stereo frames with zero stream faults. Every early cue exceeded 16.67 ms.

## Decision

The trial is archived at local commit `2dd7b524`. The earlier trial reduced the later layout work when it suppressed the spring at release. The early cue wait still needs a separate investigation before the browser clips its content.

`TestBuilds/r1563` retains the patch, verified executable, replay settings, raw timing logs and capture comparison. The reported freeze, physical A10X response and eight-hour set remain open.
