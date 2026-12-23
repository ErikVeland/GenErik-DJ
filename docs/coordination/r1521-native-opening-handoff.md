# R1521 · Trace the native opening handoff

[R1520](r1520-waveform-strip-owner.md) located a delay after the decoder finished the preview. The first profile excluded waiting threads. This check enabled waiting-thread recording and used the same control and archived trial binary.

## Render surface wait

Both Mac runs use the private R1235 mix, the 346-point browser and 100 ms Music replies. Each run walks 448 catalogue steps and opens the same 208-entry playlist. It makes four loads beside a four-second loop.

The archived trial repeated the gap. The longest repeat took 11 ms from `previewReady` to `openingReturned` in the millisecond stage log. The control took 0 or 1 ms on all four loads.

After the preview was ready, three trial samples showed the main thread in `RB::SurfacePool::wait_image_queue`. The stack ran through `RBLayer` display and a Core Animation transaction flush. The thread was in `nanosleep` while the renderer waited for a surface. Two samples came from the 11 ms repeat and one from a 5 ms repeat. One first-load control sample showed the same stack.

These samples locate a render surface wait during the handoff. The owning view and its cost on A10X remain open. Both traces kept 2,113,024 peer stereo frames sample-exact. All eight early headphone cues exceeded 16.67 ms.

[R1449](r1449-display-phase-cadence.md) found synchronous RenderBox waits on first loads. This capture shows the wait on two repeats of the archived R1520 trial.

A separate Thread Activity trace recorded the archived trial again. One repeat spent 7.55 ms blocked in a 7.93 ms post-preview window. Four blocked intervals matched the surface queue wait stack at the context switch. Together they account for 6.75 ms of that window. This replay kept another 1,060,352 peer stereo frames sample-exact.

## Load report

The concurrent on-device Music load records `openingWorkerResumed` when its background task resumes after preview preparation. The main thread records `sourceResultReceived` before it merges the source stages into the load report. Existing `previewReady` and `openingReturned` stages bound the complete handoff.

Three focused Mac Release tests passed. They verify worker startup during layout, saved selection with a local copy and cancellation cleanup. The startup test checks thread ownership and the order of the four stages. The iOS SDK parsed the changed source.

The instrumented app ran one held and two immediate Mac replays against the application at `ffafc661`. The table gives ranges from the millisecond stage log. The held run covers four instrumented loads. The two immediate runs cover eight.

| Music reply | Selection to preview ready | Opening worker resumed to main receipt | Main receipt to opening return |
| --- | ---: | ---: | ---: |
| Held | 103–105 ms | 0 ms | 0 ms |
| Immediate | 3–4 ms | 27–43 ms | 0 ms |

With immediate replies, the worker resumed in the same millisecond that the preview was ready. Most of the elapsed time came before main-thread receipt. All 24 matched loads retained 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 6,347,776 stereo frames with zero stream faults.

The first immediate cue shifted by +12.48 ms and −13.71 ms across the two orders. The slowest repeat cue shifted by −1.11 ms and +10.56 ms. The held pair shifted the first and slowest repeat cue by +5.81 ms and −6.60 ms.

An earlier reverse-order pair overlapped a trace export. Exclude its timing from the comparison. Both runs still passed the functional and peer audio checks. Across all 44 loads, the playing deck matched 11,641,856 stereo frames. Every early cue exceeded 16.67 ms.

The diagnostics are ready for the next authorised test build. The reported freeze, early cue deadline and eight-hour set remain open. Local evidence under `TestBuilds/r1521` includes the exact source patch, binary digest, traces and replay logs.
