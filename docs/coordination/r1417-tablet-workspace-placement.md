# R1417 Compare direct placement of the tablet workspace

[R1416](r1416-pending-detail-reuse.md) found a wait of up to 20.51 ms after the pending waveform mounted. This trial replaces the two-deck tablet’s vertical stack with a layout that places three views at their calculated positions. The deck pair, handle and browser use the existing widths, heights and clipping. Their input and accessibility rules stay in place.

## Checks

One Release Mac executable compares both layouts. The hosted render captures landscape and portrait at the closed, expanded, partly open, dragging, dismissed and reopened positions. The capture keeps deck B playing and checks its generation and source frame.

All 12 render pairs matched pixel for pixel. Thirteen focused Mac cases passed. They covered browser drag and dismissal ownership, resize during a Music load and the incoming deck clock. The iOS SDK syntax check passed.

The private R1235 replay walks 448 catalogue steps, then runs one first load and three repeats. The peer deck stays in its four-second loop. Each order runs with immediate Music replies and 512-frame software buffers. The cue falls due 4 ms after selection or 5 ms after the deck request. The 16.67 ms limit applies in both cases.

## Results

The table gives the worst times in each load group across both run orders. The pending interval starts when the pending view mounts and ends at the first queue callback.

| Browser and cue | Layout | First callback | First pending interval | Repeat pending interval | First full waveform | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Partly open, after selection | Stack | 39.66 ms | 16.18 ms | 20.54 ms | 78.36 ms | 8/8 |
| Partly open, after selection | Direct | 40.38 ms | 15.62 ms | 19.99 ms | 78.94 ms | 8/8 |
| Partly open, after deck request | Stack | 42.90 ms | 15.68 ms | 20.44 ms | 78.14 ms | 2/8 |
| Partly open, after deck request | Direct | 35.90 ms | 13.78 ms | 19.23 ms | 70.29 ms | 3/8 |
| Closed, after deck request | Stack | 26.99 ms | 7.41 ms | 12.29 ms | 72.12 ms | 3/8 |
| Closed, after deck request | Direct | 26.18 ms | 6.87 ms | 11.51 ms | 71.85 ms | 4/8 |

In both selection pairs, the direct layout reached the first callback later. The delays were 0.72 and 1.10 ms. The partly open deck-request pairs showed the first full waveform sooner with direct placement. Each deck-request schedule added one late repeat cue.

All 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,508,736 stereo frames with zero read misses, missing frames or I/O errors. One direct run recorded a 19.77 ms gap between software render callbacks.

## Decision

Keep the current tablet stack. Direct placement shortened some layout intervals. It delayed both early selection callbacks and added late cues in the deck-request comparisons. The reported freeze and physical A10X response remain open.

`TestBuilds/r1417` holds the trial patch, executable and fixture digests, images and replay logs. The first compile failed at a layout argument label. The first deck-request attempt inherited a selection cue setting and stopped before the loads. Separate shell environments let both schedules finish. The local Mac build recovered 795 MiB by clearing regenerable compiler modules. The repository check found the same ten historical broken links.
