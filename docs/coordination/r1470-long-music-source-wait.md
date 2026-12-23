# R1470 · Replay a long Music source wait

This Mac replay uses the private 64-minute mix and delays the Music reply by 13.25 seconds. It keeps the real four-second peer loop and uses the mounted Load slider and headphone button.

The first attempt reached transport after 13.32 seconds. Its longest software display interval was 26.36 ms during the load. The test retained headphone buffer records through the entire wait and filled the cue capture. It could not score the cue.

The replay now closes the cue capture after it records the expected headphone signal and a settled buffer. It still checks the first render after native acceptance. The peer comparison continues through the entire load. The replay also reports the longest main-queue interval after the first callback that follows the pending view mount.

## Saved waveform reload source

The first matrix ran on application source `6dd9060f`. It walked 448 catalogue steps before each first load and three repeats. The cue fell due either 4 ms after selection or 500 ms after selection. The 512-frame buffer and the 16.67 ms deadline still apply.

Times are in milliseconds. The display columns show software intervals that overlap selection through transport commit. The headphone columns measure from cue due time through the first buffer with the expected output change.

| Browser and cue | First display gap | Worst repeat display gap | First headphone buffer | Worst repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Expanded, 4 ms | 25.34 | 27.71 | 26.34 | 33.08 | 4/4 |
| Expanded, 500 ms | 40.10 | 31.37 | 18.30 | 14.48 | 1/4 |
| Partly open, 4 ms | 46.30 | 52.12 | 42.69 | 54.07 | 4/4 |
| Partly open, 500 ms | 44.83 | 47.26 | 12.99 | 27.61 | 1/4 |

The Music worker received each request 1.75 to 5.08 ms after selection. The main queue ran 1,608 to 1,655 timer callbacks before each reply. Every tested cue changed the headphone signal before Music returned the source. Every cue reached the first available native render block.

In the slowest 500 ms case, native acceptance took 9.43 ms. The signal changed by 16.83 ms. The reference reached the audible threshold at 27.61 ms. The audio clock and main-queue timings capture separate parts of that result.

All 16 loads restored the exact recording, 388,443 bins, 168 sections and eight cues. The peer loop matched 14,168,576 stereo frames with zero streaming faults. Four ordinary loads also passed after the capture change.

## Combined browser source

The recheck uses application source `181e140e` with the newer browser and deck controls. Seven focused tests passed across 12 cases. They cover cue capture, browser dismissal, and the saved waveform through Music opening.

The private track swap still showed all 1,024 overview ranges before Music opened the audio. The peer loop matched all 393,216 stereo frames across those checks. All 17 recovered arrangements also passed the offline readback on this source. [Arrangement results](r1456-consolidated-rhythm.md)

The mounted replay repeated both browser heights with the long hold. It also ran four ordinary loads from the partly open browser. The timing rules and audio checks stayed the same.

| Browser and cue | First display gap | Worst repeat display gap | First headphone buffer | Worst repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, ordinary load, 4 ms | 41.24 | 50.36 | 47.07 | 54.34 | 4/4 |
| Expanded, 4 ms | 36.67 | 34.15 | 38.19 | 32.29 | 2/2 |
| Expanded, 500 ms | 25.33 | 18.27 | 10.04 | 17.46 | 1/2 |
| Partly open, 4 ms | 40.85 | 29.32 | 37.03 | 29.29 | 2/2 |
| Partly open, 500 ms | 43.58 | 44.91 | 17.51 | 12.84 | 1/2 |

All 12 loads restored the full saved waveform, 168 sections and eight cues. The peer loop matched 9,778,176 stereo frames with zero streaming faults. Every held load ran at least 1,564 main-queue callbacks before the reply. The longest interval after mount was 26.06 ms. All eight held cues reached headphones before Music returned and used the first available native render block.

After a cue became due, the early button handler took 19.51 to 33.69 ms. The 500 ms cue handler took 0.75 to 2.92 ms. Track selection and the first pending view remain the focus for the early delay. The long hold did not reproduce the reported freeze on the Mac. The physical A10X response and sustained performance test remain open.

The local replay logs and checks are in `TestBuilds/r1470`.
