# R1496 · Defer deck expansion to the next display callback

[R1494](r1494-isolate-deck-resize.md) shortened the slowest repeat cue when both decks stayed at their partly open heights. This trial lets both decks expand on the next display callback after the workspace uses the held heights.

## Mac replay

Both modes use the same Release executable. The control resizes the decks on selection. The trial closes the browser on selection and holds both inner deck heights. The upper deck anchors to the top and the lower deck to the bottom. The outer slots and the performance dock use the closed layout.

The existing display frame driver releases the hold. A 34 ms timeout also requests release if the callback is late.

Each process walks 448 catalogue steps and loads the private 64-minute mix from the same 208-entry playlist. The browser starts partly open at 346 points. The mounted slider makes one first load and three repeats. The other deck plays a four-second loop.

The mounted headphone cue falls due 4 ms after selection. The software audio block is 512 frames and the cue limit is 16.67 ms. Two pairs hold the Music reply for 100 ms and two use an immediate reply. Each reply mode runs in both orders.

## Layout audit

One additional four-load replay records the waveform raster height at each host layout return. The first pass finds the browser closed and the playing waveform at 86 points in all four loads. The following pass finds the playing waveform at its full 259-point height. The two passes finish 19.24 to 21.41 ms apart. This measures host layout on the Mac.

Seven focused Release tests passed. They cover browser ownership, deferred expansion, reopening, timeout, waveform handoff and cue readback. The iOS SDK parsed the diagnostic source.

## Timing

Each cell shows the first load and slowest repeat in milliseconds. Time to layout and waveform time start at selection. Cue time starts when the cue falls due and ends at the first change in the headphone signal. The display gap covers selection through transport commit.

| Reply and order | Mode | Time to first host layout | Headphone cue | Display gap | Full waveform |
| --- | --- | ---: | ---: | ---: | ---: |
| Held A | Control | 29.41 / 27.78 | 40.62 / 42.75 | 47.41 / 43.00 | 126.20 / 116.69 |
| Held A | Trial | 21.96 / 22.33 | 37.53 / 43.54 | 33.86 / 40.92 | 121.26 / 117.14 |
| Held B | Trial | 29.48 / 29.53 | 41.76 / 49.95 | 49.39 / 50.85 | 121.27 / 123.30 |
| Held B | Control | 13.88 / 29.87 | 20.64 / 53.05 | 32.51 / 51.93 | 118.77 / 113.49 |
| Immediate A | Trial | 24.72 / 29.73 | 38.52 / 50.77 | 35.16 / 47.29 | 89.13 / 72.94 |
| Immediate A | Control | 23.93 / 28.85 | 37.01 / 52.75 | 34.50 / 49.53 | 75.08 / 63.14 |
| Immediate B | Control | 32.88 / 29.65 | 46.93 / 51.56 | 51.70 / 50.95 | 90.30 / 59.55 |
| Immediate B | Trial | 25.81 / 27.08 | 43.11 / 45.90 | 42.14 / 43.48 | 85.39 / 70.29 |

The largest repeat display gap fell by 1.08 to 7.47 ms in all four pairs. The slowest repeat cue improved in three pairs and took 0.79 ms longer in Held A. The first cue arrived sooner in two pairs and took longer in two. Held B added 21.12 ms to the first cue. The slowest repeat full waveform took 0.45 to 10.74 ms longer in all four pairs.

All 32 timed loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,504,832 stereo frames with zero streaming faults. All 32 cues exceeded 16.67 ms. The four audited loads matched another 1,061,376 frames and also exceeded the cue limit.

## Decision

Remove the trial. Moving the expansion into a second pass reduced repeat display gaps. The repeat waveform delay and first cue regressions make this split unsuitable for the live workspace. The first trial loads still spent 21.96 to 29.48 ms before the host layout started. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1496` contains the source patch, executable digest, focused test results, settings, layout audit and raw replay logs.
