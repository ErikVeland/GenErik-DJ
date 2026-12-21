# R1275 · Observe browser highlights by recording

[R1274](r1274-hidden-browser-display.md) found more early queue gaps when a song had a highlight. The standard browser row backgrounds all observed the shared selection ID.

The trial uses one selection value. Standard row backgrounds observe their own recording. A selection change notifies the old and new rows. The controller still observes the full selection ID.

## Mac replay

The Mac loaded the private 64-minute mix while the four-second loop played on the other deck. The held-source runs used an expanded browser with a highlighted song. The source waited 100 ms before it replied. Immediate replies used both the expanded browser with a highlight and the closed browser with clear selection. Each pair used the same fixture and a cue due about 4 ms after selection. Both versions ran first in each browser state.

| Measure | Held control | Held trial | Immediate control | Immediate trial |
| --- | ---: | ---: | ---: | ---: |
| Worst first callback | 23.38 ms | 20.56 ms | 16.97 ms | 17.59 ms |
| Worst repeat callback | 21.43 ms | 21.05 ms | 18.32 ms | 17.53 ms |
| Worst first queue gap through writes | 26.03 ms | 25.29 ms | 24.22 ms | 20.77 ms |
| Worst repeat queue gap through writes | 21.42 ms | 23.30 ms | 18.28 ms | 17.49 ms |

Before the held source replied, queue gaps over 16.67 ms fell from 52 to 48 per 64 loads. Both versions recorded 22 late simulated cues. With immediate replies, the trial had one 16.69 ms cue response on the first expanded load. The cue fell due in a 17.54 ms queue gap at selection, before the deck load request. All 32 control cues met 16.67 ms.

All 192 timed loads kept the four-second peer loop, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six further cold overview jumps matched 386,048 stereo master frames against the peer loop control. Four jumps used their queued bar and two kept their target after late preparation.

Six focused tests passed. The selection test checked both row colours and the order of controller callbacks. The shared ID notified all 64 unrelated test observers. The trial notified none of the 64 unrelated row backgrounds.

## Count the mounted row updates

A single Mac test binary switched the row observer between the shared ID and the recording ID. The probe counted evaluations of the actual browser row backgrounds. It used an expanded browser with a highlighted song and ran both orders. All 64 held loads per mode evaluated ten row backgrounds with the shared ID and zero with the recording ID. The counts stayed the same from the first callback through saved writes.

The worst held repeat gap before the source reply grew from 20.70 to 23.21 ms. Repeat gaps over 16.67 ms rose from 44 to 49 per 60 loads. Both modes had 17 late cues, including their first loads.

With immediate replies, all 16 loads per mode had the same row counts as the held loads. The worst repeat gap through saved writes grew from 17.60 to 20.83 ms. Each mode had one late cue. All 160 probe loads kept the peer loop and reported zero read misses, missing frames and I/O errors.

## Decision

Keep the shared selection ID. The restored code passed the three focused tests for highlights, browser dismissal and the playing peer. The early queue gap persisted with zero row background updates. Check the other work that follows selection clearing. An [earlier component probe](r1225-selection-components.md) measured layout work in the detail header.

The Mac used an offscreen window and simulated input. The cause of the reported 13-second freeze and the eight-hour A10X set remain open. The iPad hold continues.

`TestBuilds/r1275` holds both trial patches, fixture and binary digests, and the paired logs. The `row-body-probe` folder holds the same-binary runs.
