# R1295 · Limit song highlight updates after browsing

The Music browser previously gave every mounted song background the same selection observer. After scrolling past 3,594 distinct row backgrounds and returning to the top, 148 backgrounds reevaluated on highlight and 140 reevaluated during load. The revised selection publishes the changed highlight to the previous and next recording. The detail pane and controller still observe the full selection ID. [Catalogue scrolling replay](r1294-catalogue-scroll-replay.md)

The comparison uses the same private R1235 library, 64-minute mix and four-second peer loop. Both versions take the same 448 scroll steps and return to the same top offset before selecting the mix. Both start with the browser expanded and use the same detail load command. Each process makes one first load and three repeats. The source replies immediately or after 100 ms. Runs alternate which binary goes first.

## Main Mac comparison

Both versions visited 3,594 distinct backgrounds in every run. The current version reevaluated 148 backgrounds on highlight and 140 during load. The revised version reevaluated zero backgrounds in both phases. The selected recording was outside the rows retained at the top of the list. Six focused Mac cases passed, including visible highlight changes, repeated selection of the same song, controller callbacks and rejection of stale overview touches. A focused observer check verified that 148 unrelated backgrounds received zero notifications.

| Worst measure | Shared selection | Per-recording highlight |
| --- | ---: | ---: |
| Queue gap during the catalogue walk | 33.01 ms | 37.26 ms |
| Held source, first transport commit | 151.88 ms | 142.89 ms |
| Held source, first queue gap through saved writes | 19.76 ms | 21.31 ms |
| Held source, repeat queue gap through saved writes | 21.19 ms | 18.73 ms |
| Held source, first cue response | 12.20 ms | 8.28 ms |
| Immediate source, first queue gap through saved writes | 23.38 ms | 22.84 ms |
| Immediate source, repeat queue gap through saved writes | 17.24 ms | 16.80 ms |
| Immediate source, first cue response | 22.89 ms | 24.55 ms |

Both first cues with a held source arrived sooner with the revision. All held cues and all repeat cues met 16.67 ms. Two revised first cues exceeded 16.67 ms with an immediate reply, up from one with the shared selection. Those revised cues reached the observer about 38 ms after transport commit. The paired difference in process footprint after scrolling ranged from 1.73 MiB lower to 2.45 MiB higher on the revision.

All 32 main comparison loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 386,560 stereo master frames against the peer loop control.

## Immediate-source repeat

Two more pairs repeated the same walk in alternating order. Each version had one first cue over 16.67 ms. The worst first cue rose from 22.85 to 26.21 ms. The worst first queue gap through saved writes rose from 22.71 to 23.65 ms. The worst repeat queue gap fell from 17.26 to 16.51 ms. Every revised process again recorded zero background evaluations for the offscreen selection and load. The 16 extra loads kept the waveform, cues, sections and peer audio.

Keep the per-recording highlight updates. They remove the shared row work after browsing, and the focused Mac checks preserve highlight, detail and controller behaviour. Across all immediate-source pairs, three of four revised first cues exceeded 16.67 ms, compared with two of four on the shared selection. The reported freeze, physical touch response and eight-hour A10X set remain open. The Mac uses an offscreen window, simulated input and offline audio.

`TestBuilds/r1295` holds the source patch, fixture and binary digests, focused checks, row counts and timing results.
