# R1541 · Keep three long mix waveforms in the index cache

The four-bin range tree needs 18.86 MiB to retain these three saved waveforms. The shared index cache allows 16 MiB. With that limit, selecting the three recordings in turn repeatedly rebuilds their indexes. The earlier cache change addressed alternating pairs. [R1179](r1179-waveform-cache.md)

The trial uses groups of eight bins. Range queries still read the original bins at partial group boundaries. Single-bin interpolation still reads both original values. The cache retains the same byte and entry limits.

## Three saved mixes

The Mac probe reopened three verified waveforms from the local R1456 workspace. The recordings last about 65, 60 and 58 minutes. They have 388,443, 359,907 and 350,230 bins. The probe copies the saved waveform files into a disposable workspace. It opens no audio.

Each run starts with an empty cache and makes 60 requests in rotation. Five runs per version used the same data. The probe compares the two versions of the range index with the existing cache logic in one Release executable.

| Measure | Four-bin index | Eight-bin index |
| --- | ---: | ---: |
| Bytes for all three indexes | 19,774,464 | 16,478,736 |
| Cache hits per sequence | 0 / 60 | 57 / 60 |
| Median request after the first three | 0.363 to 0.724 ms | 0.000375 ms |

The first request for each recording still builds its index. Later requests reused the complete indexes in all five trial sequences. All 480,384 checked columns matched bit for bit across overview, 45-second and 2.5-second views.

Median overview sampling rose from 37.00 to 38.79 µs across the three recordings to 40.42 to 41.67 µs. The 45-second view added at most 0.46 µs. Median 2.5-second sampling fell by 0.25 to 0.33 µs.

## Load path checks

Nine focused Mac Release tests passed. They cover exact range results, the cache budget and saved previews across three mixes. They also check index trimming and waveform handoff.

The mounted replay uses the same audio source and library on both builds. The control matches the app source on `main` at `36b97c8a`, before the manual-analysis change in build 432. Each run scrolls 448 catalogue steps and opens the same 208-entry playlist. The mounted Load slider loads the 64-minute private mix once and repeats it three times.

The browser starts at 346 points while the other deck plays a four-second loop. The replay schedules a cue with a 4 ms delay just before slider release. It measures both build orders with immediate Music replies and a 100 ms hold. The audio clock uses 512-frame blocks and the 16.67 ms cue limit.

Each cell gives the first load and the slowest repeat. Values show trial minus control in milliseconds.

| Music reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, control first | +1.56 / +1.74 | +6.24 / −1.58 | +3.99 / +8.07 | +2.70 / +3.24 |
| Immediate, trial first | +2.41 / +0.98 | +5.67 / +1.26 | −5.52 / +1.22 | +3.87 / +1.84 |
| Held, trial first | −1.13 / +3.93 | −6.49 / +3.52 | −5.73 / +0.80 | −0.08 / +0.08 |
| Held, control first | −4.59 / +0.87 | +4.59 / +3.59 | −6.34 / +1.80 | −3.04 / −0.70 |

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 8,522,752 stereo frames with zero stream faults. All early cues exceeded the limit.

## Recheck

The initial immediate pairs delayed the first cue. Both held pairs delayed the slowest repeat cue. The recheck repeats each condition in both orders.

| Music reply and run order | Main CPU to pending mount | Changed headphone signal | Display interval | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Immediate, trial first | −0.15 / +0.36 | −7.99 / −7.00 | −0.92 / +1.38 | −1.60 / −1.55 |
| Immediate, control first | +0.78 / +1.00 | −5.98 / −0.66 | +6.64 / +7.40 | −0.57 / +1.45 |
| Held, control first | −0.98 / −4.10 | −6.57 / −7.27 | −7.46 / −0.81 | −10.53 / −0.52 |
| Held, trial first | −3.66 / +0.20 | −5.39 / +1.05 | +1.45 / +1.33 | −1.85 / +2.28 |

The first immediate cue and full waveform arrived sooner in both rechecks. The rechecks restored the same preparation across 32 loads. The playing deck matched another 8,502,784 stereo frames with zero stream faults. All early cues exceeded the limit.

## Decision

Archive the eight-bin trial. The slowest repeat display interval grew by 1.22 to 8.07 ms in all four immediate comparisons. The four controls ranged from 44.35 to 48.87 ms on this measure. Three trial runs exceeded that range. The cache probe verifies the capacity gain. The mounted replays leave the cause of the display delay open.

`TestBuilds/r1541` retains the exact patch, executable digests, cache probe and replay logs. The repository check reports the same ten historical archive links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
