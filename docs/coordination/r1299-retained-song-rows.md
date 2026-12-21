# R1299 · Check reuse of retained song rows

R1298 sampled song row construction while the two-deck tablet browser was clipped. The injected catalogue refresh delayed the first callback to 36.42 ms after browsing. The row background counter reported zero during the load. [First selection profile](r1298-first-selection-profile.md)

The trial gives each live song row a view that can reuse its content when its inputs match. The inputs include the published projection, row identity, key notation, layout, edit mark and playlist load targets. A new projection refreshes the row even when its recording ID stays the same. The trial keeps the lazy list and the playlist scroll identity.

The private Mac replay compares inline and retained row construction in one executable. The first comparison uses 448 steps at 44 ms intervals with the four-second peer loop playing. Each process returns to the top, loads the real 64-minute mix and repeats the load three times. The stress case republishes the saved catalogue immediately after selection. The test counts row constructions through saved writes and checks the new catalogue revision after reopening.

## Unprofiled comparison

Both orders used a 100 ms source hold. The four processes visited 3,594 row backgrounds each. All 16 loads recorded zero song row constructions in the measured load window. Both modes kept the verified file opening, peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

| Worst measure | Inline | Retained |
| --- | ---: | ---: |
| First callback after selection | 19.86 ms | 24.96 ms |
| First queue gap through saved writes | 25.09 ms | 27.59 ms |
| Repeat queue gap through saved writes | 19.25 ms | 21.14 ms |
| First cue response | 24.74 ms | 25.81 ms |

Each mode had one first cue response over 16.67 ms. All repeat cues met that limit. With reuse, the first callback came 5.10 ms later in one pair and 2.00 ms earlier in the other.

## Time Profiler comparison

The inline path built 148 song rows during the first load. The retained path built zero. The first queue gap fell from 40.51 to 23.88 ms. The pending deck mounted at 24.20 and 16.40 ms respectively. The first host layout used 13.52 and 5.18 ms of main-thread CPU. All eight loads passed the replay checks and all simulated cue responses met 16.67 ms. A fresh capture of the archived R1298 executable recorded a first queue gap of 35.07 ms.

## Original scroll cadence

The original R1297 replay waited 16 ms after each scroll step. The four unprofiled processes at this cadence took about 16 seconds to visit 3,594 row backgrounds each. Both inline first loads built 148 rows and both retained first loads built zero. No row builds occurred during the repeats. All 16 loads preserved the peer loop, source identity and saved preparation.

| Worst held-source measure | Inline | Retained |
| --- | ---: | ---: |
| First callback after selection | 37.37 ms | 22.94 ms |
| First queue gap through saved writes | 37.30 ms | 29.57 ms |
| Repeat queue gap through saved writes | 19.37 ms | 18.85 ms |
| First transport commit | 143.51 ms | 147.45 ms |
| First cue response after commit | 10.24 ms | 27.06 ms |

The slow retained cue became due in a 19.92 ms queue interval after transport committed. The other first cue and all repeat cues met 16.67 ms.

In a separate held-source pair, the first simulated cue fell due about 4 ms after selection. Its response took 36.27 ms with inline rows and 18.05 ms with retained rows. The first load again built 148 inline rows and zero retained rows. Both first cues missed 16.67 ms.

## Immediate source replies

The first inline run built zero rows during load and reached its first callback at 16.73 ms. The retained run reached it at 23.42 ms. In reverse order, the inline run built 148 rows and reached its first callback at 37.49 ms. The retained run built zero and reached it at 23.07 ms. The worst first queue gap fell from 37.43 to 23.39 ms. One inline first cue exceeded 16.67 ms. The slowest retained first cue took 4.22 ms.

## Functional checks

Keep the retained row content. It removed 148 row builds on each affected first load after scrolling. All 64 same-binary loads kept the peer loop and verified preparation. The offline renderer reported zero read misses, missing frames and I/O errors.

Four focused Mac tests passed for catalogue reopening, song highlight, deck header restoration and search. Six cold waveform jumps matched 387,072 stereo master frames against the peer loop reference. The Mac replay used an offscreen window, simulated input and offline audio. Early and later first cue delays, the reported screen freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1299` holds the source patch, fixture and binary digests, paired timings, profiles and cold jump results.
