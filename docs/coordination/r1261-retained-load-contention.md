# R1261 · Load the retained mix while the library is busy

## Saved iPad reports

The build 409 report places the registration request at 874.54 ms and the deck load request at 16,232.69 ms. It records neither the start nor the end of registration. The deck committed at 16,401.79 ms. The worst display interval on that load was 174.44 ms. A separate profile shows history writes saving the full library during the replay. See the [post-sync comparison](r1111-post-sync.md) and [stage timings](r1232-display-stages.md).

The Mac merged four saved build 414 reports by selection time. All 24 loads reused registration across both Music entries. The slowest transport commit took 486.82 ms. The reports came from the earlier device run.

The archive check used the current matching code, the saved Music catalogue and the saved library. The local file passed the transfer checksum and matched the saved opening fingerprint. The decoder reported 171,300,286 playback frames. The saved revision matched one catalogue entry. The linked rule accepted the other entry and rejected it when the test changed the frame count. The check used the stored iPad URLs to calculate their revisions and the local file to decode the opening.

## Mac replay

The replay can hold the library service on the first load of a retained recording. Set `TDJ_MIX_REPLAY_HOLD_LIBRARY=1` with a windowed replay and a registered Music entry. The test waits for the hold to start, selects the mix and checks that the deck becomes ready before it releases the worker. A three-second limit on the worker protects a run that fails the check. The replay then waits for writes and checks the full waveform, saved grid, key, sections and cues.

The Mac used the private 64-minute recording and a four-second peer loop. Four pairs compared a worker held by the replay with a worker free to process requests. Each process loaded the mix eight times. Each condition ran first once with each browser state. All runs drained the peer's initial writes before selection. The gate simulates a busy library worker in the first load of each held run.

All four held loads reached transport before the test released the worker. All 64 loads reused the registration and retained the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Shutdown returned the stream buffer allocation to zero.

| Measure | First loads, free | First loads, held | Repeats, free runs | Repeats, held runs |
| --- | ---: | ---: | ---: | ---: |
| Worst selection to transport commit | 54.99 ms | 58.24 ms | 44.69 ms | 45.78 ms |
| Worst queue gap through saved writes | 24.64 ms | 22.13 ms | 16.94 ms | 17.22 ms |
| Worst simulated cue response | 15.12 ms | 17.36 ms | 14.39 ms | 14.79 ms |
| Cue responses over 16.67 ms | 0 of 4 | 1 of 4 | 0 of 28 | 0 of 28 |

The late cue fell due at 3.93 ms. Its handler ran at 17.55 ms in the queue interval that began at selection and ended at 18.04 ms. The deck load request came at 26.05 ms. The cue delay arose before the load request.

Five focused tests passed. They cover accepting Play while a new registration waits, retaining the pending preview until playback starts, starting a saved source during layout, checking linked revisions and finding the queue interval around a cue deadline.

## Evidence

The earlier [handoff comparison](r1170-pending-handoff.md) already tested moving the header and waveform updates to the transport request. Its saved-ID cues at 20 ms slowed down. The trial patch is preserved with this replay. The current change adds a test for the retained load while the library is busy.

`TestBuilds/r1261` holds the archive checks, trial diff, binary digests, environment settings and paired replay logs. The Mac replay uses a local file, simulated input and an offscreen window. The reported 13-second freeze and the sustained A10X set remain open. The iPad hold continues.
