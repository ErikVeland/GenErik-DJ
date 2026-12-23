# R1512 · Preserve the waveform cache actor during strip preparation

[R1511](r1511-waveform-strip-preparation.md) matched the full-index waveform pixels with smaller bin windows. The held replay delayed the first headphone cue and the full waveform. That trial also replaced the cache actor call with a synchronous lookup on the main actor.

This trial keeps the R1511 strip windows and checks for missing bitmaps first. The renderer asks the existing cache actor for an exact full index. A miss returns without starting a full build. The raster worker then indexes only the bins for the missing strip. The overview can still request the full index.

The trial restores the cache actor call and lock behaviour from `41a14690`. A separate replay of the archived R1511 binary helps compare the two cache paths.

## Exact strip checks

The private Mac probe held the full-index worker until the strip source returned. The source used the raw bins while the full build remained pending. The full index then completed after the probe released the worker.

In a separate empty cache, all 241 private-mix bitmaps matched the full-index renderer. The largest window in the timed batches used 2,258 of the 388,443 saved bins. The probe left the shared cache empty.

Ten focused Mac Release tests passed. They cover raster alignment, loop lookahead, exact-height reuse, the pending waveform and browser ownership. The iOS SDK parsed the three changed source files. All 22 offscreen workspace and waveform captures matched main.

## Mounted replay

Each Mac process walks 448 catalogue steps and opens the same 208-entry playlist. A mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop. The partly open browser starts at 346 points.

The mounted headphone cue falls due 4 ms after selection. The replay keeps the 512-frame buffer and 16.67 ms cue limit. It tests immediate replies and 100 ms Music holds.

The values are trial minus main in milliseconds. Each cell reports the first load and the slowest repeat. Negative values mean an earlier event or a shorter gap. The display gap covers selection through transport commit.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, main first | −5.09 / +3.82 | −10.77 / +4.55 | −1.81 / +4.21 |
| Held, trial first | −1.93 / +3.12 | −0.02 / −5.12 | +0.78 / +6.52 |
| Immediate, trial first | −0.57 / −4.13 | −0.43 / −8.28 | −1.61 / +3.69 |
| Immediate, main first | +10.16 / +6.87 | +12.62 / +4.92 | +8.49 / +2.99 |

Each held run order used the archived R1511 build second. The trial brought the first cue forward by 4.95 and 7.62 ms against R1511. It delayed the slowest repeat cue by 4.66 and 12.85 ms. The slowest full waveform took longer than main in all four pairs.

All 40 early cues exceeded the limit. The playing deck matched 10,610,688 stereo frames.

## Recheck

The two comparisons with the largest cue delays ran again in the same order.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, main first | −13.72 / −3.90 | −14.51 / −3.48 | −4.35 / −10.61 |
| Immediate, main first | +5.23 / +1.90 | +5.42 / +4.86 | +9.75 / +7.61 |

The held recheck brought both cues and full waveform draws forward. The immediate recheck again delayed the first cue and full waveform. The first host layout started 7.01 ms later in that pair. All 16 early cues exceeded the limit. The playing deck matched another 4,240,896 stereo frames.

## Decision

Archive the trial. Restoring the cache actor call improved some held-reply timings. The immediate recheck repeated the first cue and waveform delays.

All 56 loads across the three builds reopened the same mix. Each load restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 14,851,584 stereo frames with zero stream faults. The early cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1512` holds the tested patch, binary digests, exact strip probe, capture results and replay logs.
