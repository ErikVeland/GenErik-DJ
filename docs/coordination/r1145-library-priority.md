# R1145 · Library scheduling during playback

The library service forced each job to run at background priority. This also applied when the DJ chose a track. The serial executor now gives user-initiated and higher priority jobs utility priority. This change applies to all such jobs on the library service. Lower priority jobs still run at background priority. The service keeps the order of its queue.

The Mac test sampled the actual service class on the library actor. The user-initiated case failed on `acaa4d63c`. All 13 focused checks passed after the change. They included a background request after a selection, Play during registration, cancellation, journal recovery and an interrupted write.

## Saved catalogue replay

Each run used the [same saved workspace, verified mix and peer loop](r1142-library-replay.md). The offscreen Mac window used its normal panel animation. Both runs selected two new sources and repeated the selection 238 times. A new registration can use files in the Mac file cache.

| Time in ms | Background only | Utility for user requests |
| --- | ---: | ---: |
| First two registrations inside the service | 849, 419 | 15, 16 |
| First two transport commits from selection | 925.91, 523.00 | 132.93, 128.65 |
| Worst repeat transport commit | 111.77 | 110.47 |
| Worst pending view mount | 11 | 11 |
| Worst first layout | 34.64 | 33.09 |
| Median longest main queue interval per load | 42.39 | 41.99 |
| 95th percentile of those intervals | 46.18 | 46.59 |
| Worst main queue interval | 49.03 | 48.81 |
| Longest wait for outstanding writes after offline rendering | 1,595.21 | 33.54 |

The last measurement includes any remaining work when the test calls `flushWrites()`. It cannot isolate the duration of a file write. The offline audio counters reported no read misses, missing frames or I/O errors. Each opening matched. The peer loop stayed active. Stream memory returned to zero after shutdown.

The longest interval in every load started at selection in both runs. The new scheduling reduced time to transport on the first two selections. It made little difference to main queue response. The pending view mounted within 11 ms. Mounting precedes presentation. Check both displays, physical touch, time to playable and external audio on the A10X after the hold.

## Storage checks

Separate runs registered 32 new source IDs and repeated each one. Median registration time fell from 52.18 to 15.72 ms. Median time to record the first event fell from 53.27 to 15.63 ms.

Another run registered 240 synthetic IDs using the two verified mix files. It repeated each registration and saved all 480 events. The longest new registration took 20.69 ms. The longest event write took 24.05 ms. Median repeat write time rose from 0.65 ms in the first eight pairs to 3.99 ms in the last eight. The journal reached 467,122 bytes. The main file stayed at 34,771,859 bytes. Reopening recovered the same 6,276 track IDs, 677 event IDs and revision 9,304. Check growth over a full set and observe the [downgrade precaution](r1143-load-journal.md).

The original replay is in `TestBuilds/r1144/sustained.log`. The other evidence is in `TestBuilds/r1145`. See `red.log`, `green.log`, `sustained-qos.log`, `comparison.log`, `Registration.swift`, `pair.txt`, `long-actor.log` and `long-actor.txt`. The folder includes the source revision, patches and executable checksums.
