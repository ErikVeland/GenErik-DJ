# R1589 · Scope search focus release during browser close

[R1588](r1588-browser-observation-reads.md) verified that the search bar reads browser visibility to release focus. A small Mac check kept the focus release callback while moving the visibility read into a view modifier. This trial moves the same read into a modifier in the production search bar. Load dismissal still releases focus through its existing event after the panel closes.

## Mac method

The control matches the app and test source at `7c504624`. A separate AppKit check gives the mounted search field focus, closes the browser, and checks that the field editor releases focus. It covers ordinary close, load dismissal and ordinary close after a reopen.

The performance replay uses the authorised 64-minute R1235 mix. Each run loads it four times beside the sample-exact peer loop. The mounted slider uses the partly open or expanded browser. Music holds the source reply for 100 ms so the early cue measures dismissal and layout. Both heights run the control and trial in both orders. The cue is due 4 ms after Load release and the response limit stays at 16.67 ms.

## Results

Each cell gives the trial's change in milliseconds for the first load and the slowest of the three repeats. A positive value means a later event. Layout, waveform and commit start at selection. The headphone timing starts when the cue is due.

| Browser and order | First host layout | First changed headphone buffer | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | +1.55 / −2.65 | −3.94 / −1.79 | +5.64 / −3.28 | +9.87 / −4.64 |
| Partly open, trial first | +5.82 / +9.50 | +17.34 / +13.22 | −4.37 / +4.39 | −1.99 / −6.60 |
| Expanded, trial first | +0.09 / −0.27 | +0.41 / +8.32 | −0.46 / +1.29 | +0.80 / +3.51 |
| Expanded, control first | +1.18 / +0.58 | +5.78 / +3.12 | −9.35 / −6.80 | −10.34 / −6.46 |

The first host layout started later in every pair. The first and slowest repeat changed headphone buffers arrived later in three of four pairs. The threshold-audible repeat times also varied between orders. All 32 cues exceeded 16.67 ms. The full waveform and transport timings varied between pairs.

The AppKit search field released focus on ordinary close, load dismissal and ordinary close after reopen on both builds. Five focused Mac Release tests passed across 12 cases. These cover keyboard resize order, load ownership, retained selection, playlist detail and playing-deck protection. The iOS SDK parsed the changed file.

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,545,792 stereo frames with zero stream faults.

## Decision

Archive the trial and keep the existing focus observer on `main`. The held-reply comparisons already show a cue regression, so the trial stopped before immediate-reply qualification. The local evidence in `TestBuilds/r1589` includes the exact source patch, executable digests, keyboard checks and raw timing results. The reported freeze, early cue deadline, physical A10X response and eight-hour set remain open.
