# R1142 · A full library save delays the next selection

The offscreen Mac replay can copy the saved workspace metadata and Music catalogue into an isolated test. It checks that the catalogue survives refresh. It uses two private files for the 64-minute mix. The peer plays a four-second loop in the offline renderer. The first selection of each file registers a new source. Ten selections reuse the registrations.

The first two runs with the saved workspace took 8,809 and 4,955 ms to commit the first mix. A private test of the library service then caught a mismatch in the peer opening. The file decoder and asset reader returned different samples for the same AAC file. The private test stopped on its identity check. With the peer excluded, saving the two new mix registrations took 6,405 and 7,394 ms. Subsequent history writes took less than 2 ms. There was no UI in this test.

The revised test checks the playback fingerprint of the peer as well as the asset reader. A private PCM copy of Calling Africa matched the saved opening with both readers. The mix matched the saved opening and frame count in both copies. The same three files ran in all comparisons below.

| Workspace | First mix preview | Registration requested | Library actor started | Transport committed |
| --- | ---: | ---: | ---: | ---: |
| Fresh | 6 ms | 36 ms | 36 ms | 98 ms |
| Saved, peer write in progress | 9 ms | 35 ms | 7,113 ms | 7,267 ms |
| Saved, peer write finished before selection | 7 ms | 43 ms | 43 ms | 188 ms |

The saved library had 6,036 tracks, 7,208 Music items and 69 playlists. The control waited 6,384 ms for the peer writes before opening the window. The previous load's history update held the library actor while it saved the full workspace. Removing the overlap eliminated the 7,078 ms queue wait. Waiting for the writes is a diagnostic control only.

The worst main queue callback gaps were 47.97 and 47.75 ms for the two saved runs. Each kept the loop, matched all openings and released its stream memory. No missing frames or read errors occurred. These results isolate a delay in readiness on the Mac. They do not establish the cause of a frozen iPad display.

Use `TDJ_MIX_REPLAY_LIBRARY` to specify a local folder with `library.json` and `catalog.json`. For the control, set `TDJ_MIX_REPLAY_WAIT_FOR_HISTORY=1`. The private fixture is `TestBuilds/r1142/mix.json`. See `matched.log`, `drain.log`, `matched-empty.log`, the corresponding source records and patches, `Registration.swift` and `verified.log`. Earlier runs are in `saved.log`, `repeat.log`, `empty.log`, `Initial.swift`, `actor.log` and `retry.log`.
