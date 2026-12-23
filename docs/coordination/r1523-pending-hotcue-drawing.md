# R1523 · Skip hotcue label drawing during a pending load

[R1516](r1516-dismissal-layer-activity.md) found 16 hidden label layers marked for display on partly open browser repeats. Keeping the hidden row at its previous height left those marks in place. The earlier [SwiftUI template runs](r1479-swiftui-handoff-profile.md) captured CPU samples and signposts. They left the view-update and cause tables empty.

The trial omits the pad numbers, names and symbols during Music preparation. The row, backgrounds, hit regions and eight touch surfaces stay mounted. The existing input gate cancels held contacts and blocks new contacts while the row is hidden.

Four focused Mac Release tests passed across ten cases. The mounted row kept eight registered surfaces in both states. The held pad contact cancelled on both decks and the saved cues remained intact. The iOS SDK parsed both changed views.

The Mac replay starts with the browser 346 points open. It walks 448 catalogue steps and opens the same 208-entry playlist. The mounted slider loads the private R1235 mix once, then repeats three times beside a four-second loop. The replay sends a cue 4 ms after the start of the Load gesture. The software buffer has 512 frames and the cue limit is 16.67 ms.

The control uses the application and replay source at `8ca765c3`, which match `5eb808bd`. Separate inventory runs sample the layers after host layout. Ordinary replays supply the timing comparison.

## Layer inventory and appearance

The control marked 16 hidden label layers for display at first layout on each of the three repeats. The trial marked zero on all three. Each first load marked zero on both builds. The other drawing-layer counts at first layout matched. These counts describe layer marks for display.

After the full waveform mounted, the trial added 16 upper-deck drawing layers marked for display on every repeat. In the first repeat, the added layers occupied the same number and label bands as the outgoing pads.

All eight inventory loads kept the playing deck sample-exact across 2,119,680 stereo frames. All 22 offscreen workspace and waveform captures matched.

## Cue and waveform timing

Each cell gives the first load and the worst repeat in milliseconds. Values are trial minus control. The display gap overlaps selection through transport commit.

| Reply and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −0.48 / +0.11 | +11.24 / +1.11 | −0.40 / −5.70 | +5.99 / +4.05 |
| Held, trial first | +5.69 / +1.54 | +5.92 / +5.38 | +1.55 / −6.17 | +7.75 / +14.66 |
| Immediate, trial first | −0.61 / +1.60 | −1.49 / −2.39 | −1.87 / +0.44 | −4.70 / +8.18 |
| Immediate, control first | +1.32 / −4.53 | +6.43 / +1.36 | −5.22 / −8.83 | +0.41 / −2.65 |
| Held recheck, control first | +10.82 / +3.70 | +16.43 / −2.02 | +16.57 / +1.56 | +1.36 / +1.36 |
| Held recheck, trial first | −6.31 / +2.75 | −9.28 / +0.44 | −5.73 / +2.06 | +1.31 / +3.35 |

With held replies, the first and slowest repeat full waveform arrived later in all four pairs. On those slowest repeats, the time from opening return to full waveform grew by 2.35 to 5.11 ms. The first cue arrived later in three of the four held comparisons.

Across the ordinary and inventory runs, all 56 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 14,877,184 stereo frames with zero stream faults. Every early cue exceeded 16.67 ms.

## Held-reply profile

Time Profiler sampled four more loads on each build. The first headphone cue arrived 8.02 ms later on the trial. The first full waveform arrived 3.70 ms earlier and the slowest repeat arrived 2.90 ms later. The playing deck matched another 2,128,384 stereo frames. All eight cues exceeded 16.67 ms.

| Main-thread samples | Control | Trial |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph work | 991 / 1,056 | 1,029 / 1,094 |
| Layout return to cue handler, text-related stacks | 20 / 191 | 14 / 170 |
| Opening return to full waveform, text-related stacks | 11 / 431 | 34 / 500 |
| Opening return to full waveform, hotcue row stacks | 11 / 431 | 17 / 500 |

The later text-related samples include Core Text and drawing-layer stacks. The profile measures that work across the deck and browser views.

## Decision

Archive the trial. The hidden pad draw marks moved to a later phase and the full waveform took longer with held replies. The cue deadline, reported freeze and physical A10X acceptance remain open.

Local evidence under `TestBuilds/r1523` includes the exact patch, binary digest, captures, layer inventories, replay logs and profiles.
