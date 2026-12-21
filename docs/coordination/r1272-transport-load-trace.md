# R1272 · Trace native transport preparation and submission

The native load report used one interval from the transport request to the observed commit. It now records when the asset worker starts and finishes. It also records when the main thread receives the asset and requests read-ahead. The final stages mark read-ahead readiness and command submission.

The worker records its own timestamps. Read-ahead timing includes the wait for the main thread to see readiness. The controller records commit when it sees the acknowledgement. The first sample at the output needs a separate audio measurement.

## Mac replay

The Mac used the private 64-minute mix, the saved waveform and arrangement, and the four-second peer loop. Each process made one first load and seven repeats. The comparison used both browser states, direct and held source replies, and both version orders.

### Transport timing

The trace recorded all stages in order on the 64 revised loads. It recorded asset creation on a worker and the surrounding stages on the main thread. Each cell gives the worst time in milliseconds observed for that stage.

| Stage | Immediate first | Immediate repeat | Held first | Held repeat |
| --- | ---: | ---: | ---: | ---: |
| Deck load request to transport task | 17.58 | 10.61 | 17.20 | 13.50 |
| Create the asset on the worker | 2.62 | 4.85 | 2.59 | 4.92 |
| Worker finish to main thread receipt | 5.96 | 5.16 | 3.90 | 10.18 |
| Read-ahead request to observed readiness | 5.61 | 10.44 | 10.75 | 12.19 |

The first load spent a median of about 17 ms between the deck load request and transport task start. Asset creation itself took a median of 2.57 ms on those loads. The longest read-ahead and worker return waits came on held repeats. The recorded readiness delay includes polling and scheduling. Exact read completion needs a timestamp on the read-ahead worker.

Submission to observed commit took up to 0.03 ms on first loads and 0.07 ms overall.

### Cue and audio checks

| Measure | Immediate control | Immediate trace | Held control | Held trace |
| --- | ---: | ---: | ---: | ---: |
| Worst first gap through saved writes | 23.40 ms | 23.15 ms | 21.89 ms | 24.74 ms |
| Worst repeat gap through saved writes | 17.25 ms | 17.28 ms | 19.12 ms | 19.06 ms |
| Simulated cues over 16.67 ms | 1/32 | 0/32 | 0/32 | 1/32 |
| Worst simulated cue response | 19.62 ms | 15.03 ms | 14.88 ms | 16.79 ms |

The late control cue fell in a queue gap that began at selection. The late revised cue fell in a gap that began before the deck load request. Its handler ran as the asset worker started. Both load gaps still need investigation.

All 128 loads kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold jumps matched all 386,048 compared stereo master frames against the peer loop control. Four jumps met their queued bar. Two landed in the first block after late preparation.

All five focused tests passed on both binaries with local media access. The initial sandbox run failed two checks for analysis and managed import.

`TestBuilds/r1272` keeps both test runs, the binary and fixture digests, and the paired replay logs.

The trace is ready for a future A10X load. The Mac used simulated input, an offscreen window and offline audio. The reported 13-second freeze and the eight-hour device test remain open. The iPad hold continues.
