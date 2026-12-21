# R1250 · Measure the deck while Music waits

On build 418, the longest A10X gaps came before the Music request. That build started opening audio on the main actor. See the [saved device traces](r1232-display-stages.md).

R1134 moved direct local opening to a worker. The current Mac path can start the request while the pending deck mounts. See the [source change and Mac test](r1134-source-handoff.md).

The Mac replay now accepts `TDJ_MIX_REPLAY_SOURCE_DELAY_MS` with scheduled layout. Zero measures the immediate reply. A positive value delays the reply from the test provider. The worker then passes the mix URL to the decoder. Both cases read the same private audio and keep the four-second loop on the other deck.

The replay records the request, source reply and pending-view mount on the same clock. It counts callbacks before the source reply. The longest reported interval ends at a callback. A separate field measures the time from the last callback to the reply.

## Retained mix replay

The Mac ran both browser states in both orders with the same binary. Each process made one first load and seven repeats. Each worker requested the source within 0.5 ms of selection. The longest held reply took 103.31 ms. All 32 held loads mounted the pending deck and reported the simulated headphone cue before the source reply.

| Worst time | Immediate first | Held first | Immediate repeat | Held repeat |
| --- | ---: | ---: | ---: | ---: |
| Pending mount | 14.39 ms | 11.67 ms | 10.37 ms | 11.72 ms |
| First queue callback | 18.98 ms | 16.20 ms | 17.97 ms | 20.32 ms |
| Queue gap through writes | 22.50 ms | 25.19 ms | 17.93 ms | 20.28 ms |
| Simulated cue response | 17.73 ms | 14.38 ms | 15.22 ms | 17.42 ms |

In the held mode, 21 of 28 repeats had a gap over 16.67 ms before the source reply. Each gap started at selection. The worst started with the browser closed. It took 20.28 ms and used 20.15 ms of main-thread CPU. The pending deck mounted at 11.31 ms on main thread 259. Worker 75779 returned the source at 102.45 ms and then started decoding.

In the immediate mode, two of 28 repeats had a gap over 16.67 ms through the final writes. Every first load in both modes had a gap over the limit during that full interval. The four held first loads stayed within the limit until the source reply.

Four focused tests and 68 private mix loads passed, including four with the original replay settings. The loads retained the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

The held source leaves a separate queue gap before decoding. Sample the repeat selection interval while the worker waits. The host used simulated input and an offscreen window. The reported 13-second freeze, visible presentation and physical A10X acceptance remain open.

`TestBuilds/r1250` holds the binary digest, source patch, settings, logs and `comparison.txt`.
