# R1263 · Keep overview marker updates on their own deck

The overview marker read the shared playback snapshot and the dictionary of both waveform positions. On the Mac, changing the playing deck's viewport notified the parked deck's marker. Advancing the playing deck's clock also notified that marker even though its values stayed the same. The new regression test failed both checks on the original source.

The model publishes the playhead and two return markers for each deck. The overview uses that deck's [existing waveform viewport](r1228-section-header.md) and checks playback ownership against the current load. The parked marker stayed quiet for both peer changes and still updated when its own viewport moved. Nine focused tests passed. They include overview scrub, both Flux return markers, Freeze and rejection of stale touches during Music selection.

## Compare the retained mix

The Mac used the private 64-minute recording, the saved library and the four-second peer loop. Each process made one first load and seven repeats. Both versions ran first once with the browser expanded and once with it closed. Immediate source runs scheduled the cue 4 ms after selection. Held source runs delayed the provider by 100 ms and scheduled the cue at 106, 109, 112 or 115 ms.

| Measure | Immediate control | Immediate revised | Held control | Held revised |
| --- | ---: | ---: | ---: | ---: |
| Worst first queue gap through saved writes | 22.60 ms | 23.17 ms | 21.70 ms | 24.08 ms |
| Worst repeat queue gap through saved writes | 17.68 ms | 18.11 ms | 19.18 ms | 19.61 ms |
| Repeat gaps over 16.67 ms through saved writes | 1 of 28 | 2 of 28 | 14 of 28 | 9 of 28 |
| Worst first transport commit | 53.15 ms | 52.38 ms | 148.47 ms | 144.61 ms |
| Worst repeat transport commit | 46.98 ms | 44.81 ms | 143.58 ms | 146.12 ms |
| Worst simulated cue response | 15.01 ms | 15.42 ms | 19.17 ms | 16.44 ms |
| Cue responses over 16.67 ms | 0 of 32 | 0 of 32 | 1 of 32 | 0 of 32 |

The revised held run's 24.08 ms first gap began 152.51 ms after selection, after transport committed. The main thread used 22.62 ms of CPU during that interval. The revised repeat refresh used a median of 0.325 ms of CPU with immediate replies and 0.337 ms with held replies. The corresponding control values were 0.312 and 0.340 ms.

All 128 loads kept the full waveform, 168 sections, eight cues and the peer loop. The offline renderer reported zero read misses, missing frames and I/O errors. The replay released its stream buffers on shutdown.

Keep the per-deck marker observation. The Mac replay uses an offscreen window and simulated cues. The post-commit gaps, reported 13-second freeze and eight-hour A10X acceptance remain open. The iPad hold continues.

`TestBuilds/r1263` holds the failing control, passing focused run, binary digests, paired timing logs and comparison scripts.
