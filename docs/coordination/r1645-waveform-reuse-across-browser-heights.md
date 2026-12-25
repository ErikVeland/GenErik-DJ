# R1645 · Check waveform reuse across browser heights

The [previous check](r1644-parked-waveform-height-reuse.md) held the browser at one height for each group of loads. A DJ can reopen it at a different height before the next Load. This check measures whether the parked deck can still reuse the exact closed-height waveform.

## Mac replay

One Release executable compares the parked-deck cache in `bf590877` with the earlier playing-deck rule in `33516834`. Both use the same deck-owned handoff. The replay selects the saved playlist row, sets the browser height and uses the mounted Load slider. The authorised 64-minute R1235 mix loads beside the four-second peer loop.

The immediate Music reply sequence uses 346 points, expanded, 260 points and 346 points. The 100 ms held-reply sequence uses expanded, 260, 346 and 260 points. The expanded browser is 692 points. Each sequence starts a new process.

The replay counts strip requests and measures the first mount with every visible exact strip. It also records the first changed headphone buffer, the longest display interval through transport commit and the full saved waveform mount. The Cue limit stays at 16.67 ms with 512-frame blocks.

## Results across both run orders

The parked deck reused every visible strip on all 12 repeat loads. The earlier rule requested 40 strips before exact mounts across its 12 repeats. Total repeat strip requests fell from 90 to 40, including work after mount. The parked deck used up to 234,240 bytes for the previous height.

The table gives the time with parked-deck reuse minus the time with the earlier rule. Each cell gives the first load and slowest repeat in milliseconds.

| Music reply and order | Exact raster mount | First changed Cue buffer | Display interval | Full saved waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate, earlier first | +1.37 / −20.99 | +7.84 / −11.62 | −6.24 / −9.22 | −0.01 / −8.40 | +1.07 / −7.13 |
| Immediate, parked first | +0.39 / −10.34 | −8.31 / +4.35 | −2.30 / +2.89 | −4.89 / +3.19 | −12.98 / −3.13 |
| Held, parked first | −3.11 / −6.55 | +12.63 / −4.96 | −1.27 / −0.19 | −3.34 / +4.31 | +1.86 / +4.47 |
| Held, earlier first | +0.55 / −13.88 | −6.66 / +11.15 | +1.28 / +2.72 | +1.32 / −3.18 | −0.74 / +1.23 |

The slowest repeat exact raster mounted 6.55–20.99 ms sooner in every pair. First and repeat Cue results changed direction with run order. All 32 Cue buffers missed the limit. The current cache's slowest Cue took 52.83 ms. The earlier rule's slowest Cue took 49.88 ms.

Keep the verified strip reuse for repeat loads. Use the [isolated browser close](r1639-isolated-browser-dismissal.md) to study the delay before the incoming deck starts.

## Verification

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. Each matched the saved rhythm, grid and corrected key. The peer matched 8,523,776 stereo frames with zero stream faults. All 771 headphone buffers checked after the fade matched the independent reference.

`TestBuilds/r1645` holds the temporary probe, source and executable digests, settings and replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.
