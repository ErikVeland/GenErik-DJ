# R1371 Overlap native asset preparation with the deck update

[R1370](r1370-pending-deck-handoff.md) moved the pending header and waveform update to the start of the transport task. It added seven late repeat cues at 36 ms. This check samples the wait after the transport request.

## Mac capture

Four Time Profiler runs used the two R1370 binaries, with opposite run orders. Each process loaded the private 64-minute mix once and repeated the load three times. The browser was closed, Music replied immediately, and the peer deck played its four-second loop. Each headphone cue fell due 36 ms after selection.

| Longest interval | R1369 (ms) | Combined update (ms) |
| --- | ---: | ---: |
| Asset creation on the worker | 2.56 | 2.92 |
| Asset completion to main-thread receipt | 10.77 | 17.90 |
| Read-ahead request to worker readiness | 0.08 | 0.12 |
| Worker readiness to main-thread receipt | 9.17 | 8.30 |

During the asset return, the main-thread profile recorded 56 running samples on R1369 and 118 on the combined update. Graph updates appeared in 30 and 63 samples. Core Animation commits appeared in 33 and 66. These categories can overlap.

All 16 loads retained the exact source opening, waveform, sections and cues. The software master matched 3,816,448 peer frames. The focused capture places the long wait after asset creation.

## Early allocation trial

The trial starts the existing asset worker when the deck load is queued. It starts early only for a direct native selection with no other deck load in preparation. The pending view keeps its existing handoff.

The transport task takes the completed asset if the output frame limit still matches. Otherwise it uses the normal allocation path. Read-ahead uses the current loop, grid and transport settings. The renderer still accepts the prepared source before the deck takes ownership.

Eight focused Mac tests passed across 11 cases. One case changed the output limit from 512 to 1,024 frames while the deck was queued. The load discarded the earlier asset and used the new limit. The iOS SDK parsed the two changed Swift files.

The first trial finished the asset before the transport request. The main thread still took 9.79 ms to get it after the request. In a separate Swift probe, a queued job ran before the helper without an actor restriction in all 64 reads. The main-actor helper returned before the queued job in all 64 reads. The revised trial reads the result on the main actor.

## Browser and headphone replay

The paired Mac runs scrolled the saved catalogue before selection. Each run opened the 64-minute track once and repeated the load three times while the peer deck played its four-second loop. The runs used immediate Music replies, a 512-frame render block, cues due at 4 or 36 ms after selection, and the existing 16.67 ms cue limit. The second pair in each condition reversed the run order.

With the browser already closed, the first 36 ms cue took 24.14 and 14.61 ms on R1369. It took 29.18 and 19.44 ms with early allocation. Native submission took 2.71 and 10.15 ms longer. In both trials, submission followed the transport request by less than 0.15 ms and the asset was already ready. The full waveform also arrived later in both closed-browser trials, by 6.30 and 17.95 ms.

The first expanded-browser cue at 36 ms improved in both orders, from 26.41 to 7.95 ms and from 29.03 to 23.10 ms. One repeat cue missed the limit in the reversed trial. Every 4 ms cue was late and reached the native queue before the transport request. The first 4 ms cue took longer with early allocation in both browser states and both orders.

| Cues over 16.67 ms | R1369 first / repeat | Early allocation first / repeat |
| --- | ---: | ---: |
| Browser closed, 4 ms | 2/2 and 6/6 | 2/2 and 6/6 |
| Browser closed, 36 ms | 1/2 and 1/6 | 2/2 and 1/6 |
| Browser expanded, 4 ms | 2/2 and 6/6 | 2/2 and 6/6 |
| Browser expanded, 36 ms | 2/2 and 0/6 | 1/2 and 1/6 |
| Total | 20/32 | 21/32 |

The trial finished allocation before the request on all 32 loads. The transport task received the asset within 0.05 ms, compared with 5.96 to 12.50 ms on R1369. All 64 loads kept the source opening, the 388,443 waveform bins, 168 sections and eight cues. The peer loop matched across 15,246,336 stereo frames. Peak sampled PCM was 96 MiB on each version. Both versions reported zero streaming errors, read misses or missing frames.

## First incoming audio

A separate Mac replay queued Play at selection and measured the first incoming headphone signal. It skipped the catalogue walk and ran one first load and one repeat per process. Both run orders produced the same direction of change.

| Time from Play | R1369 (ms) | Early allocation (ms) |
| --- | ---: | ---: |
| Browser closed, first load | 129.13 to 129.21 | 117.84 to 118.51 |
| Browser closed, repeat | 128.73 to 129.20 | 118.17 to 118.53 |
| Browser expanded, first load | 139.85 to 139.90 | 118.56 to 118.62 |
| Browser expanded, repeat | 128.60 to 129.20 | 118.38 to 118.53 |

All 16 loads matched the peer signal across 365,568 stereo frames. Neither version reported a streaming fault. These timing ranges describe the Mac test buffers. Physical headphone and touch response still need an iPad test.

## Decision

Keep the current allocation path. The trial improved queued Play response while delaying the closed-browser first cue in both 36 ms run orders. It also delayed the full waveform in both of those runs. Keep the profiles, original and revised trial binaries, source patches, test settings and logs in `TestBuilds/r1371`.

After source restoration, three focused Mac tests passed across four cases. They covered pending preview, long-mix handoff with a playing peer, and source ownership of the colour waveform. The repository check reported the same ten historical absolute links as R1370.

The 4 ms results place the early cue delay before the transport request. The closed-browser 36 ms results place cue submission at or after that request, with the trial asset already ready. In the second closed-browser pair, the load request itself took 12.05 ms longer before early allocation could start. The profiles still need to account for the time from pending presentation to the transport request. The reported freeze and A10X acceptance remain open.
