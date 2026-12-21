# R1258 · Test a main-queue turn before the deck handoff

The [earlier trial](r1257-deck-metadata-replay.md) found first-load gaps that began near the audio opening and extended to transport. The loader already yields before it changes the header so queued controls can update. This trial queued the resume on the main dispatch queue. Both paths checked cancellation and load ownership before they changed the deck. See the [original cue handoff comparison](r1200-cue-handoff.md).

The Mac used the private 64-minute mix and four-second loop on deck B. Each process made one first load and seven repeats. The paired runs used the same test binary, both browser states and both version orders. Immediate replies used the existing 4 ms cue delay. For replies held for 100 ms, the cue was due at 106, 109, 112 or 115 ms after selection.

## Cues near the held reply

| Measure | Existing yield | Main-queue resume |
| --- | ---: | ---: |
| Worst first queue gap before the source reply | 11.49 ms | 18.22 ms |
| Worst first queue gap through transport commit | 21.53 ms | 25.77 ms |
| Worst repeat queue gap through transport commit | 20.49 ms | 19.58 ms |
| Worst first wait from load request to transport request | 18.04 ms | 18.30 ms |
| Worst simulated cue response | 15.55 ms | 15.60 ms |
| Cue responses over 16.67 ms | 0 of 32 | 0 of 32 |

All 64 held cues met the limit. Two trial first loads had a gap over 16.67 ms before the provider replied. The candidate branch runs after the audio opening. These earlier gaps measure variation elsewhere in the load. In the slowest trial, the 25.77 ms gap began at 120.92 ms. Transport was requested at 146.77 ms. The separate wait from the load request to the transport request was 18.30 ms.

## Immediate replies

| Measure | Existing yield | Main-queue resume |
| --- | ---: | ---: |
| Worst first queue gap through transport commit | 19.10 ms | 23.43 ms |
| First queue gaps that span the load request | 0 of 4 | 3 of 4 |
| Repeat queue gaps that span the load request | 0 of 28 | 4 of 28 |
| Worst first wait from load request to transport request | 19.47 ms | 17.64 ms |
| Worst simulated cue response | 14.09 ms | 16.64 ms |
| Cue responses over 16.67 ms | 0 of 32 | 0 of 32 |

For each load, the crossing count uses its longest queue gap through transport commit. All four trial first gaps grew. The longest gaps crossed the header handoff more often even as the longest isolated wait after the load request fell. The app keeps the existing yield.

## Profile the held-source handoff

Four Time Profiler captures repeated the held comparison with one first load and three repeats per process. The profiles matched the queue gaps to the recorded stage times. Across the four first loads, the preview update after the audio opening took 0.036 to 0.069 ms. Starting waveform preparation took 0.020 to 0.022 ms.

| First-load interval | Existing yield | Main-queue resume |
| --- | ---: | ---: |
| Control yield to resume | 2.97 to 3.23 ms | 3.82 to 4.05 ms |
| Header update to transport request | 16.27 to 16.49 ms | 16.11 to 16.52 ms |
| First-load samples with graph or layer work after the header update | 31 of 31 | 30 of 30 |

Core Animation commits appeared in nine of ten first-load samples between the yield and resume. After the header update, 41 of 61 samples included a graph flush. Stack sizing appeared in 16 samples, eight in each version. The counts can overlap. The profiles exclude 0.5 ms at each end of the sampling interval. The results point to graph and layer work on both sides of the handoff.

## Retain the replay schedule

The Mac replay accepts `TDJ_MIX_REPLAY_CUE=heldHandoff` with `TDJ_MIX_REPLAY_SOURCE_DELAY_MS=100`. The four deadlines use the selection clock. The first load uses 106 ms. Repeat loads rotate through all four deadlines. The schedule lets a later change test controls while the source opening and transport handoff finish.

Seven focused tests and 16 more private loads passed with the retained schedule and the existing yield. The worst cue response in the final replay was 15.66 ms.

The 128 timed loads and the 16 profiled loads kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. `TestBuilds/r1258` holds the diagnostic patch, binary digests, settings, raw logs and trace summaries. The iPad hold continues. The reported 13-second freeze, physical touch and eight-hour A10X acceptance remain open.
