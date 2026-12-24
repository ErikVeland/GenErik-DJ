# R1555 · Place the tablet browser outside the deck stack

The two-deck workspace stacks the decks, browser handle and browser vertically. The browser keeps its settled content height when the panel closes. In the partly open case, the same stack still places the browser and resizes both decks together. [R1539](r1539-held-dismissal-layout-profile.md)

The trial puts the browser in a separate overlay on the same tablet workspace. It uses the same width, height and vertical position in both layouts. The overlay has the full workspace as its parent so the visible browser remains in the input area. The deck pair and handle stay in the vertical stack. Both paths keep the same browser instance through browsing and dismissal within each run.

## Verification method

Both routes use one Mac Release executable from `c6ff56a6` plus the placement patch. The control keeps the browser in the deck stack. The pixel check captures the two routes at the same browser stops and sizes in portrait and landscape.

Each mounted replay walks 448 catalogue steps and opens the same 208-entry playlist. The Load slider selects the authorised 64-minute R1235 mix once and repeats the load three times. The other deck keeps a four-second loop. Hot Cues stay enabled on the incoming deck.

The partly open browser starts at 346 points. Two run orders cover immediate Music replies and two cover 100 ms held replies. The early cue falls due 4 ms after selection. A separate immediate pair uses a fixed 48 ms cue. The expanded pair uses held replies and the early cue. Keep the 512-frame software audio buffers and the 16.67 ms cue limit.

## Mounted results

Each cell shows the trial minus the control in milliseconds. The first value is the first load. The second compares the slowest repeat in each run. Layout and waveform times start at selection. Cue time starts when the cue falls due.

| Cue and browser | First host layout | First changed cue buffer | Full waveform | Longest display gap |
| --- | ---: | ---: | ---: | ---: |
| Early, partial, immediate, control first | +12.00 / +10.65 | +13.54 / +11.06 | +15.79 / +14.90 | +17.69 / +12.14 |
| Early, partial, immediate, trial first | +3.83 / −0.79 | +4.28 / −4.00 | +3.33 / +1.11 | +6.37 / +3.29 |
| Early, partial, held, control first | −6.92 / +3.08 | −7.44 / +4.58 | −3.19 / +9.63 | −0.58 / −0.86 |
| Early, partial, held, trial first | +2.30 / +4.77 | +9.76 / +7.91 | −4.03 / −9.80 | +4.75 / +2.31 |
| Fixed 48 ms, partial, immediate | −9.51 / −2.84 | −2.91 / −0.87 | −6.02 / −6.38 | −15.37 / −4.96 |
| Early, expanded, held | +8.46 / −7.31 | +5.84 / −4.53 | −0.58 / +3.16 | +8.54 / −10.50 |

In both immediate early-cue comparisons, the first pending mount used an extra 3.49–11.38 ms of main-thread CPU. The first cue handler took 4.22–13.13 ms longer. The held pairs also showed later repeat cues before Music replied.

All 32 early cues from the partly open browser missed the first-buffer limit. At a fixed 48 ms, misses rose from one to two of four, while the slowest repeat buffer finished 0.87 ms sooner. From the expanded browser, misses fell from four to three of four. The first cue in that pair took 5.84 ms longer.

All 48 loads used the mounted Load slider and restored 388,443 waveform bins, 168 sections and eight cues. The looping deck matched 12,755,456 stereo frames with zero stream faults. The replay renders the direct Music stream offline. [Streamed fallback check](r1549-streamed-fallback-worker.md)

## Focused checks

All 22 workspace and waveform captures matched pixel for pixel. They cover the closed, expanded, partly open, resized, returned and dismissed states in both orientations. The playing deck kept its phase, generation and source frame in the capture fixture.

Six Mac Release tests passed across 19 cases. They check browser ownership, dismissal during a keyboard resize, deck control geometry, pending waveform height and peer audio. The iOS SDK parsed the changed view. The scoped test build restored the package manifest.

## Decision

Keep the browser in the deck stack on `main`. Archive the exact trial at `400ca31e`. The overlay preserved the visible layout. The first early cue took longer in both immediate comparisons. The slowest repeat early cue took longer in both held comparisons.

`TestBuilds/r1555` holds the exact patch, binary digests, the matched images, test logs and replay timings. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
