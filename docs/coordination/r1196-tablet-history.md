# R1196 · Replay the tablet recommendation history on the Mac

The [browser comparison](r1195-pending-layout.md) used the tablet panel policy. It still used the Mac history. The iPad stops the recommendation request when the browser closes. The Mac normally follows changes in playback while the browser is closed.

The regular app still chooses history by device type. The model now accepts the policy at initialisation in the replay. On the Mac, `TDJ_MIX_REPLAY_TABLET=1` selects the tablet panels and history. Set `TDJ_MIX_REPLAY_IPAD_HISTORY=0` to repeat the older comparison with Mac history. The log reports the actual choice.

## Verify the setting

The new test wrote one saved pairing to a temporary workspace. The model recovered the partner with tablet history. It found no partner with the default Mac settings. Neither case changed the file. All 18 focused tests passed.

## Compare the same load

The Mac replay kept 6,036 saved tracks, 7,208 Music entries and the four-second loop. It loaded the same 64-minute recording 24 times from each route. The other deck received a cue 4 ms after selection. The first playback update had a 17 ms delay. The test reversed the selection routes on the second tablet run.

| History | Loads | Median cue to SwiftUI in ms | Worst in ms | Cues above 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| Tablet, explicit | 48 | 16.23 | 24.95 | 21 |
| Mac, explicit | 48 | 15.77 | 23.03 | 19 |
| Tablet, from panel policy | 48 | 17.71 | 22.65 | 28 |

The delay occurred with both policies. Across the 96 tablet loads, 49 cues and 42 queue gaps exceeded 16.67 ms. The largest queue gap took 23.52 ms. Pending mount took up to 12 ms, opening up to 23 ms and transport commit up to 48.17 ms.

All 144 loads kept the other deck playing and retained 168 sections and eight cues. The offline renderer reported zero missing frames, read misses and I/O errors. All runs released their buffers.

The timed tests used a fresh recommendation history. The saved pairing test ran separately. These results cannot verify physical touch, both displays or audible continuity on the A10X. Isolate the detail pane during dismissal. Keep the iPad on hold.

## Evidence

The private Mac files in `TestBuilds/r1196` use `da45b2f1f` and the patches beside the logs. See `policy.log`, `verified.log`, `BaseTablet-segments.txt`, `BaseDesktop-segments.txt`, `AgainTablet-segments.txt`, `paired.py` and `tablet.txt`. Only the test for saved pairings changed between runs.
