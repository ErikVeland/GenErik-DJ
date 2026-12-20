# R1205 · Keep the original song highlight

The [earlier replay with hotcue pads open](r1203-hotcue-height.md) found a highlighted row in 17 of 23 slow responses. A Mac test observed ten row backgrounds. Selecting, changing and clearing a song each notified all ten. Selecting the same song again sent no updates.

The trial gave each row its own observation key. The detail pane and controllers still observed the full selection. The test counted one update for selection, two for a change and one when the browser closed. The rendered highlights and controller updates passed. All 13 focused tests passed on the trial code.

## Compare the response on the other deck

Each version loaded the 64-minute recording 192 times with pads open on A and a four-second loop on B. The scheduled headphone cue on B was due at 4 ms. The original app ran first and last. Each comparison matched the command, selection, previous cue state and order within the process.

| Mac measure | Original | Trial |
| --- | ---: | ---: |
| Median cue to SwiftUI callback | 12.54 ms | 13.12 ms |
| 95th percentile cue response | 18.29 ms | 16.88 ms |
| Worst cue response | 20.54 ms | 20.65 ms |
| Cue responses above 16.67 ms | 20 | 12 |
| Loads with a queue gap above 16.67 ms | 77 | 92 |

Median CPU time for the first layout rose from 12.65 to 13.31 ms. The worst queue gap fell from 23.96 to 23.47 ms.

Highlighted selections had 16 late responses in the original app and eight in the trial. Both versions had four late responses without a selection. Long gaps increased in both groups. Of the 77 long gaps on the original version, 70 began at selection. Six began later during loading. One began 8.37 ms after transport commit.

Every load kept 168 sections, eight suggested cues and the playing loop. The renderer reported zero missing frames, read misses and I/O errors. The replay released the stream buffers.

The trial improved the 95th percentile. It increased median response time and the frequency of long gaps. The app keeps the original browser. The next check covers the time that background analysis takes to stop. The iPad remains on hold.

## Evidence

The private Mac files in `TestBuilds/r1205` use `09c4cd745` with the patches beside the logs. See `before.log` for the failed notification test. See `checked.log`, `restore.log`, `Trial-paired.txt`, `Trial-intervals.txt` and the eight replay logs. The two worker samples came from separate fixture tests. The original app and test sources match the empty `final.patch`.
