# R1564 · Time the browser close during a Music load

[R1563](r1563-clipped-browser-transaction.md) tested animation changes after the browser closed. The first cue still waited through the transition. The existing load report recorded selection, pending deck mount and the first display callback. It recorded no separate timings for the browser close and search focus release.

An accepted native Music load now records four stages on its existing load trace.

| Stage | Boundary |
| --- | --- |
| `browserDismissalStarted` | The app accepts the dismissal for the current browser presentation. |
| `browserPanelClosed` | The retained panel reaches its closed stop in model state. |
| `browserSearchReleaseStarted` | The app starts the search focus and keyboard release callbacks. |
| `browserDismissalReturned` | The synchronous dismissal path returns from those callbacks. |

The trace records the stage times and thread identities. It uses the existing load owner and skips a stale browser presentation. The closed stop describes panel state. The existing display callback markers measure later delivery, and physical presentation needs its own check.

## Verification

Seven Mac Release tests passed across 14 cases. They include a stale browser presentation, duplicate close attempts, a simulated keyboard viewport change and export after a simulated 13.23-second gap. The two changed application files passed the iOS SDK parse check. The first Mac build stopped at a test macro error. The retry corrected the assertion.

The paired replays use `82cca7cf` application source and the four new timing markers. Each process walks 448 catalogue steps, opens the same 208-entry playlist and loads the authorised 64-minute mix four times through the mounted tablet Load slider. The peer plays a four-second loop. Both executables use the tablet Load spring and 512-frame software buffers. The cue falls due 4 ms after release and keeps the 16.67 ms limit.

## Where the first cue waits

All four dismissal stages ran on main thread 259 in all 20 instrumented loads. The Mac replay used the mounted playlist and had no UIKit keyboard on screen. The held source remained unavailable when the cue handler started.

| Replay | Loads | Longest dismissal | Shortest return to first host layout | Longest return to cue entry |
| --- | ---: | ---: | ---: | ---: |
| Partly open, Music held | 8 | 0.104 ms | 11.70 ms | 44.40 ms |
| Partly open, immediate Music reply | 4 | 0.105 ms | 13.16 ms | 44.51 ms |
| Expanded, Music held | 8 | 0.102 ms | 11.68 ms | 34.80 ms |

Music resolved the source within 4 ms in the four immediate runs. The early cue delay followed the browser’s synchronous return in every instrumented load. The results place the delay in the window where [R1562](r1562-tablet-load-spring-profile.md) observed graph updates, layout and Core Animation commits.

## Paired replays

The table gives the first load and slowest repeat in milliseconds. Cue time starts at the cue deadline. The display interval covers selection through transport commit.

| Browser and order | Control cue | Instrumented cue | Control display interval | Instrumented display interval |
| --- | ---: | ---: | ---: | ---: |
| Partly open, held, control first | 37.79 / 52.26 | 38.19 / 57.68 | 29.19 / 52.18 | 38.35 / 48.93 |
| Partly open, held, instrumented first | 46.74 / 42.88 | 42.09 / 48.35 | 42.05 / 39.44 | 32.70 / 45.84 |
| Partly open, immediate, instrumented first | 45.88 / 57.16 | 28.50 / 50.42 | 46.89 / 50.71 | 25.15 / 49.32 |
| Expanded, held, control first | 37.45 / 36.31 | 35.45 / 47.54 | 40.30 / 26.86 | 35.80 / 45.27 |
| Expanded, held, instrumented first | 34.70 / 32.99 | 28.60 / 33.58 | 28.30 / 33.71 | 29.52 / 32.50 |

Each instrumented run had a slower repeat cue maximum with the source held. The immediate comparison improved the first and slowest repeat cues. Every early cue exceeded 16.67 ms. All 40 loads restored the exact recording, 388,443 waveform bins, 168 sections and eight cues. The peer matched 10,680,320 stereo frames with zero stream faults.

The results give the next A10X report boundaries for browser state and keyboard release. The reported freeze, physical display and touch response, and eight-hour set remain open. `TestBuilds/r1564` retains both executables’ digests, the source patches, replay settings, raw logs and scripts.
