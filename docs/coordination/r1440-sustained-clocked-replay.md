# R1440 · Repeat the Music handoff in one Mac process

The replay uses the private R1235 mix and the four-second peer loop. One Mac process walks 448 catalogue steps, then loads the saved mix 512 times. Each load starts with the tablet browser partly open and uses an immediate local Music reply. The process runs with network access denied.

The cue falls due 4 ms after selection. The existing 16.67 ms limit applies. The clocked software renderer compares each 512-frame stereo master buffer with an independent peer render. The waveform probe records when the pending view and full waveform reach the workspace. A separate process samples physical footprint and resident memory every two seconds.

The replay uses the Release binary from [R1439](r1439-offline-music-recovery.md). Its source patch matches `054e0e1f`. The earlier replay also ran 512 loads. It used an expanded browser, a held source reply and different cue and render schedules. [R1260](r1260-sustained-mac-replay.md)

## Audio and preparation

All 512 loads completed in 9 minutes 1 second. Each opened the exact mix and displayed 388,443 waveform bins, 168 sections and eight cues. The saved rhythm, grid and key matched on every load. The peer loop matched 25,914,880 stereo frames with zero read misses, missing frames or I/O errors.

The software consumer recorded a 24.69 ms maximum gap between render calls. The highest CPU time for a single render was 0.313 ms. Reserved PCM reached 96 MiB and returned to zero at shutdown. The session and playback controller deallocated.

## Cue and waveform timing

Cue times start at the deadline. Queue gaps cover selection through saved writes. Full waveform times start at selection. Each cell shows the median and worst times in milliseconds.

| Loads | Queue gap | Native cue acceptance | First changed headphone buffer | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| 1 | 35.69 / 35.69 | 31.59 / 31.59 | 40.94 / 40.94 | 75.11 / 75.11 |
| 2 to 128 | 37.91 / 50.41 | 33.76 / 46.27 | 39.05 / 48.78 | 54.55 / 67.72 |
| 129 to 256 | 33.63 / 61.36 | 29.44 / 54.20 | 34.43 / 57.13 | 48.27 / 86.75 |
| 257 to 384 | 33.74 / 46.52 | 29.61 / 42.44 | 35.77 / 50.45 | 48.28 / 68.07 |
| 385 to 512 | 35.94 / 49.11 | 31.80 / 44.91 | 37.58 / 55.41 | 50.78 / 69.61 |

The first changed headphone buffer missed 16.67 ms on every load. The native handler accepted the cue after that limit on 511 loads. A render completed before acceptance on every load. The first buffer that applied the cue also changed the signal on every load.

The median wait from worker wake to main-thread handler was 30.48 ms. The longest wait was 53.70 ms.

The audible-level check waited for a louder part of the peer loop on 27 loads. On load 12, the signal changed at 45.05 ms. The reference reached the audible threshold at 121.51 ms. The longest selection-to-transport interval was 121.89 ms on load 153. The 61.36 ms queue gap on that load contained 7.84 ms of main-thread CPU time.

## Memory and scope

The kernel recorded a 614.39 MiB peak physical footprint at startup. Across four equal windows after 20 seconds, the medians were 470.77, 462.36, 453.28 and 444.08 MiB. The sampler recorded 270 values. Median resident memory fell from 226.25 to 215.34 MiB across those windows.

The repeat medians show no steady increase in memory or handoff time during this run. The cue trace locates the recurring wait before native acceptance. The Mac used an offscreen tablet layout and a software audio clock. The reported 13-second freeze, physical A10X response and the eight-hour set remain open.

`TestBuilds/r1440` holds the source and binary digests, fixture checks, runner, sampler output and timing summary.
