# R1382 Scope dock updates to each deck

The baseline dock reads both decks while it builds its controls. [R1219](r1219-deck-handoff.md) saw the playing deck rebuild its Play button when the incoming deck changed. [R1366](r1366-dock-loop-observation.md) tested a separate view for the Loop button. This trial gives each full deck column its own view.

The columns use the existing controls, loading rings, frames, labels and actions. The dock keeps the crossfader, scroll region and geometry. A focused observation check changes each deck in turn and counts updates to the dock and both columns.

The replay uses the private 64-minute mix and a four-second peer loop. Each process walks 448 catalogue steps, then runs one first load and three repeats. The cue falls due 5 ms after the deck request or 4 ms after selection. The existing 16.67 ms limit and 512-frame render buffer apply.

## Focused checks

Five focused Mac tests passed across ten cases. The observation test changed both deck identities in separate cases. The changed column received one observation update in each case. The other column and the dock layout received zero.

Three dock renders matched pixel for pixel across zero, one and two active loading rings. The pending waveform height and Reduce Motion checks also passed. The iOS SDK parsed the changed source.

## Cue due 5 ms after the deck request

Each cell lists the control followed by the trial. The headphone time starts at the cue deadline.

| Browser and run order | First deck request to transport | First changed headphone buffer | Worst repeat headphone buffer | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed, control first | 25.03 → 28.96 ms | 30.56 → 27.12 ms | 21.44 → 22.37 ms | 3/4 → 3/4 |
| Closed, trial first | 32.44 → 28.66 ms | 29.91 → 32.27 ms | 23.55 → 21.43 ms | 4/4 → 3/4 |
| Partly open, trial first | 21.22 → 20.90 ms | 25.64 → 26.97 ms | 20.31 → 15.61 ms | 2/4 → 1/4 |
| Partly open, control first | 21.11 → 19.24 ms | 20.33 → 19.50 ms | 15.96 → 15.04 ms | 1/4 → 1/4 |

All eight first cues missed the limit. Late repeats fell from six to four per 12. The two closed-browser first handoff times moved in opposite directions. The full waveform arrived 10.27 ms later in the first closed pair and 0.55 ms sooner in the reverse order.

## Cue due 4 ms after selection

| Browser and run order | First native cue | First changed headphone buffer | Worst repeat headphone buffer | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | 37.03 → 35.06 ms | 45.64 → 39.15 ms | 47.05 → 51.27 ms | 4/4 → 4/4 |
| Partly open, trial first | 31.50 → 37.77 ms | 43.03 → 45.56 ms | 43.82 → 50.66 ms | 4/4 → 4/4 |
| Closed, trial first | 21.21 → 22.42 ms | 31.79 → 30.54 ms | 34.37 → 30.37 ms | 4/4 → 4/4 |
| Closed, control first | 6.74 → 22.33 ms | 13.77 → 32.48 ms | 29.85 → 33.13 ms | 3/4 → 4/4 |

The first native cue reached the queue later in both closed pairs. Each partly open comparison also checked native submission on the slowest headphone repeat. Native submission took 1.54 and 7.44 ms longer on those repeats.

## Decision

Keep the existing dock. Separate observation cut two late repeat cues in the deck-request replay. With the selection deadline, the trial added one late first cue and delayed the worst repeat in both partly open pairs.

All 64 loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,323,136 stereo frames. The stream recorded zero read misses, missing frames and I/O errors. The reported freeze and physical A10X response remain open.

`TestBuilds/r1382` holds the patch, executable and fixture digests, rendered dock states, settings and replay logs.
