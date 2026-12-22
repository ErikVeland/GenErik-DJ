# R1428 · Profile the first load after Music registration

The Mac replay compares the current registration path with the [R1427 trial](r1427-registration-lookup.md). Both use the saved R1235 64-minute mix and a four-second loop on the peer deck. The R1427 lookup change stays in the comparison build.

Snapshot adoption took at most 0.22 ms. In the closed-browser comparison, the wait between the deck request and the transport request grew from 15.04 to 22.04 ms. SwiftUI graph or Core Animation layer work appeared in 20 of the 21 running main-thread samples in the longer wait.

Each process loads an unregistered Music ID and then repeats it. The library worker waits for 13.25 seconds before the new registration. The browser starts either closed or expanded. The operating system can retain the audio in its file cache.

## Recording method

Set `TDJ_MIX_REPLAY_TRACE_HANDOFF=1` for the first-headphone replay. After the timed load and audio check, the test writes the existing load stages and their thread IDs. A signpost links the application clock to the profiler clock.

Time Profiler samples the running main thread at approximately 1 ms intervals. The phase counts omit 0.5 ms at each boundary. Stack groups can overlap. The earlier unprofiled [R1427 replay](r1427-registration-lookup.md) remains the timing baseline.

## First registration after the hold

| Case | Return to adoption | Adoption to deck request | Deck to transport request | Graph or layer samples during that wait | Longest main-queue gap |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current, closed | 0.10 ms | 1.49 ms | 15.04 ms | 14/14 | 18.05 ms |
| R1427 trial, closed | 0.19 ms | 2.89 ms | 22.04 ms | 20/21 | 27.69 ms |
| Current, expanded | 0.22 ms | 5.26 ms | 18.70 ms | 18/18 | 19.31 ms |
| R1427 trial, expanded | 0.15 ms | 3.53 ms | 18.59 ms | 16/18 | 24.11 ms |

Both trial gaps included the entire wait between deck and transport requests. The current expanded run had its longest gap at selection. The post-request wait on that run was still 18.70 ms. Graph or layer work appeared in 49 of 50 samples in the same phase on the four repeat loads.

The samples show SwiftUI updates and layer commits across the wait. The responsible view and the state change that triggers the graph update remain open.

## Verification and scope

The focused queued Play test passed on both Release builds. All eight profiled loads matched 2,729,984 stereo master frames against the independent peer loop. Both transports reported zero read misses, missing frames and I/O errors. Every incoming mix reached the offline headphone bus.

`TestBuilds/r1428` holds the source patches, fixture checks, test logs, compressed profile tables and timing summaries. The raw captures stay on the T5. The opt-in trace remains in the Mac test.

The test uses an offscreen window and simulated commands. Visible presentation, physical touch, actual audible output and the reported 13-second freeze on A10X remain open.
