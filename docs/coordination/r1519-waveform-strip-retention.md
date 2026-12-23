# R1519 · Reuse the waveform strip dictionary

[R1514](r1514-waveform-strip-cache-read.md) found strip dictionary cleanup before the first host layout. Reading SwiftUI state once left that cost in place. The strip cache also rebuilds its image dictionary when the new request keeps every image.

The trial scans the stored keys and filters only when a strip must leave the cache. The requested indices, draw order and 8 MiB previous-height budget stay the same. A late strip still needs the current configuration and a requested tile index.

Fourteen focused Mac Release tests passed. They cover same-window reuse, stale strips, exact-height restoration, loop motion and pending waveform handoff. The iOS SDK parsed the changed source. All 22 offscreen workspace and waveform captures matched.

## Private mix replay

Each Mac process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts partly open at 346 points. The mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop.

The cue is due 4 ms after the replay starts the Load gesture. The software buffer has 512 frames and the cue limit is 16.67 ms. The control uses the application and replay source at `f8f7ca30`, which match `5bd45b98`.

Each cell gives the first load and the worst repeat in milliseconds. Values are trial minus control. The display gap covers selection through transport commit.

| Reply and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | −8.06 / −5.96 | −12.19 / −6.35 | −13.53 / −10.42 | −3.58 / +1.38 |
| Held, trial first | +0.10 / −0.89 | +3.89 / −9.59 | −5.28 / −3.24 | −1.36 / −0.11 |
| Immediate, trial first | −3.91 / −1.04 | −9.16 / −0.46 | −4.19 / −0.90 | −3.88 / +0.46 |
| Immediate, control first | +2.03 / +2.51 | +4.82 / +9.31 | +5.07 / +10.06 | +10.78 / +10.54 |
| Immediate recheck, control first | −4.96 / +1.55 | −9.82 / +1.55 | −8.98 / −1.34 | −7.30 / −4.78 |
| Immediate recheck, trial first | +0.04 / +1.70 | +1.28 / −1.66 | +1.06 / −4.88 | −0.72 / +3.35 |

The worst repeat display gap fell in five of six pairs by 0.90 to 10.42 ms. The slowest repeat cue arrived 6.35 to 9.59 ms earlier with held replies and varied with immediate replies. The control-first immediate recheck reversed the first waveform delay. The trial-first immediate recheck repeated a smaller delay on the slowest repeat waveform.

All 48 cues exceeded 16.67 ms. Every load restored the same 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 12,733,440 stereo frames with zero stream faults.

## Held-reply profile

Time Profiler sampled another four loads on each build. The table counts running main-thread samples. The sample groups can overlap.

| Interval and stack | Control | Trial |
| --- | ---: | ---: |
| Selection to first host layout, SwiftUI graph updates | 730 / 777 | 948 / 1,011 |
| Selection to first host layout, strip dictionary cleanup | 18 / 777 | 22 / 1,011 |
| Layout return to cue handler, Core Animation commit | 155 / 155 | 196 / 196 |

All 40 strip dictionary cleanup samples passed through closure destructors. The `retain` method accounted for zero samples before layout. The next cache check should measure how long the bitmap dictionary lives across view updates.

The slowest profiled repeat cue arrived 13.75 ms later on the trial. The worst profiled repeat display gap grew by 13.36 ms. All eight cues exceeded the limit. The playing deck matched another 2,121,728 stereo frames with zero stream faults.

## Decision

Archive the trial. The ordinary runs showed shorter repeat display gaps in five pairs. The measured cleanup cost remained, and the repeat cue timing varied. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1519` holds the exact patch, test binary digest, captures, replay logs and traces.
