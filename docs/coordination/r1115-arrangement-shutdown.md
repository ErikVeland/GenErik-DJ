# R1115 · Arrangement preparation and shutdown, 19 December 2026

## Cause

The [long mix replay](r1114-load-display.md) on 9be7b948e kept 64 MiB of audio buffers after two seconds in two separate runs. The Mac memory graph showed a task from `updateArrangementScheduling` holding the model. Stop refreshed the playback state and restarted section preparation. The task could wait 30 seconds for a complete audio cache. Shutdown left the task running.

Three checks failed before the change. The model calculated missing sections during playback. Shutdown left an existing task active. A late request could still calculate sections after shutdown.

## Change

Shutdown closes Music and cancels the section tasks before the first wait. It waits for those tasks to finish. A normal stop still resumes preparation.

The app can display saved sections during playback. It estimates missing sections on a worker while the decks are idle. The worker checks for playback and cancellation every 4,096 bins. It keeps cumulative loudness at two-second intervals. The last audible bin still sets the estimated musical end. A new load invalidates a pending cache read.

## Mac results

The same offline transport played a four-second loop on deck B. Deck A alternated the two local mix files. Each session reused every repeat registration. Neither run changed the loop, its generation or the monitored deck B values. Both recorded zero read misses, missing output frames and I/O errors.

| Loads | Median repeat to transport | Longest repeat | Sampled PCM | PCM after shutdown |
| ---: | ---: | ---: | ---: | ---: |
| 120 | 19.4 ms | 23.7 ms | 64 MiB | 0 |
| 240 | 19.1 ms | 24.3 ms | 64 MiB | 0 |

Both sessions released the model and playback controller. The focused run passed nine core tests and 43 Swift Testing checks. Two separate Music provider tests also passed. These include cancellation, partial final windows, normal Stop, cached cues and catalogue lookup.

The private evidence is in `TestBuilds/r1114/stack.memgraph`, `stack-tree.txt`, `actual4.log`, `retained60.log` and `TestBuilds/r1115/{before,focused1,replay1,replay2,owners}.log`. The Mac mix openings differ from the saved iPad fingerprint. These checks do not measure the display, physical controls or real-time output. Repeat the [device checks](r1114-load-display.md#remaining-acceptance) when Erik returns.
