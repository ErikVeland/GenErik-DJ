# R1538 · Reuse a complete scrolling waveform window

The scrolling renderer retains the strips it needs for the visible waveform, lookahead and loop return. A height change can restore exact bitmaps from the previous height. The renderer previously requested the waveform range index even when every required strip was present.

The trial checks the complete preparation window after retention. It skips source preparation when every strip matches the current configuration. A missing strip still uses the existing source and raster path. A cancelled task returns before changing the cache.

## Cache probe

The Mac Release probe opened the saved R1235 waveform with 388,443 bins and 168 sections. At a fixed playhead, it changed the height from 259 to 112 points and back. At 1× scale it restored all five original bitmap objects. At 2× scale the memory limit kept the three visible strips, and the window still needed preparation.

With five strips present, the probe alternated the two decision paths for ten pairs. Each run started with an empty range index cache. The median time from window retention to task completion fell from 1.13 ms to 1.75 µs. The old path added 6,991,980 bytes to the index cache each time. The trial added zero bytes.

Moving forward one tile kept the visible waveform and exposed one missing lookahead strip. The probe prepared the index and filled that strip. Six focused Mac Release tests passed. They cover the exact height, the byte limit, neighbour coverage, index trimming and both source opening paths. The iOS SDK parsed the changed Swift files.

## Mounted replay

The control matches `main` at `2faf08db`. Both Mac Release builds scroll 448 catalogue steps. They load the same 64-minute private mix from its 208-entry playlist. The other deck plays a four-second loop. Each run loads once and repeats three times from a partly open browser at 346 points.

The replay runs immediate Music replies and a 100 ms hold in both build orders. It schedules the headphone cue just before the slider release with a 4 ms delay. The audio clock uses 512-frame blocks and keeps the 16.67 ms cue limit.

Each cell gives the first load and the slowest repeat. Values show trial minus control in milliseconds. The display interval spans selection through transport commit.

| Music reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, control first | +2.46 / −3.56 | +8.52 / −4.42 | +9.25 / −8.53 | +8.46 / −9.45 |
| Immediate, trial first | −2.18 / −0.23 | −4.50 / −1.77 | −2.73 / −10.13 | −5.53 / −8.02 |
| Held, trial first | −6.66 / +5.30 | −8.87 / +8.24 | −7.95 / +6.51 | +0.02 / −11.62 |
| Held, control first | +18.97 / +2.91 | +31.11 / +0.69 | +21.20 / −0.14 | +0.11 / −1.24 |

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,475,648 stereo frames with zero stream faults. All 32 early cues exceeded the limit.

## Held-reply recheck

One first cue took 31.11 ms longer. CPU time before the pending mount rose from 10.60 to 29.56 ms in that pair. Both cues changed the signal before Music returned. One slowest repeat cue took 8.24 ms longer.

The same-build check recorded held-reply differences up to 11.59 ms for the first cue. Differences reached 2.07 ms for the slowest repeat cue. The recheck repeats both build orders. [Same-build check](r1536-replay-repeatability.md)

| Run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Control first | +11.89 / +2.96 | +11.54 / +1.56 | +6.52 / −4.39 | +1.12 / −3.03 |
| Trial first | +3.39 / −0.41 | +2.56 / −3.00 | +9.78 / +1.35 | +0.02 / −12.26 |

The rechecks restored the same preparation in all 16 loads. The playing deck matched 4,248,064 stereo frames with zero stream faults. All 16 early cues exceeded the limit.

## Decision

Archive the trial. The slowest repeat full waveform arrived 1.24 to 12.26 ms sooner across all six comparisons. The first held display interval grew in three of four comparisons, including both rechecks. Keep the current preparation path to protect first-load response. The measurements leave the cause of the first-load cost open.

`TestBuilds/r1538` holds the exact patch, executable digests, probe source and replay logs. The repository check reports the same ten historical archive links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
