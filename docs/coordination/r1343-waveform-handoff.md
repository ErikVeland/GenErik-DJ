# R1343 Trace the loaded waveform handoff

The [R1342 closed-browser profile](r1342-selection-layout-isolation.md#main-thread-profiles) sampled work on the grid button accessibility label during the cue wait. The header reads the pending selection when it builds the title, beat jump, Sync and grid controls.

## Header layout trial

The trial gave the title and artist their own view. The controls observed track availability and transport state. The header checked the pending selection when the grid editor was active or the header displayed artwork. The controls retained their layout, labels and actions.

Five focused Mac tests passed across 13 cases. They checked the pending artist and mix badge on both decks, waveform height with and without pads, control placement, saved sections and browser dismissal. An iOS SDK syntax check passed.

Each Release process walked 448 catalogue scroll steps. The browser started either already closed with a direct Music selection or expanded with a highlighted song. The control and trial ran in both orders with the browser closed. Each browser state ran with immediate Music replies and replies held for 100 ms.

| Selection route and source reply | Worst first callback, control | Worst first callback, trial | Worst first native cue, control | Worst first native cue, trial |
| --- | ---: | ---: | ---: | ---: |
| Already closed, immediate | 18.37 ms | 22.66 ms | 14.20 ms | 18.49 ms |
| Already closed, held | 17.81 ms | 21.54 ms | 13.60 ms | 17.34 ms |
| Highlighted song, immediate | 18.41 ms | 19.89 ms | 14.26 ms | 15.74 ms |
| Highlighted song, held | 18.75 ms | 19.31 ms | 14.57 ms | 15.13 ms |

The first native cue took longer in all six pairs. Late headphone buffers rose from 15 of 24 loads to 20 of 24. All 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 11,985,920 frames against the independent peer loop. The stream recorded zero read misses, missing frames and I/O errors. Set aside the header trial.

## Record the loaded waveform

The iPad scrolling waveform already reports when it mounts. The Mac stationary waveform now reports when the loaded view first receives the current load and when it receives the full bins. The recorder keeps the load owner after an opening preview. It checks the identity again when the full waveform arrives. The Mac markers time view updates. Physical display timing still needs the A10X.

## Release replay

Four focused tests passed. They covered display and load ownership, browser dismissal and the playing deck. An iOS SDK syntax check passed. Each Mac replay process walked 448 catalogue steps before the first load and three repeats. The highlighted-row route includes the row action and dismissal. The closed-browser route uses the direct Music command.

Each time starts at selection. The table shows the first load in each process, except for the worst repeat callback.

| Selection route and source reply | Pending view | First callback | Worst repeat callback | Loaded view | Full bins | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Already closed, immediate | 12.17 ms | 17.17 ms | 19.39 ms | 46.18 ms | 54.02 ms | 69.59 ms |
| Highlighted song, immediate | 11.95 ms | 16.52 ms | 20.65 ms | 44.76 ms | 51.88 ms | 58.91 ms |
| Already closed, held | 7.73 ms | 11.19 ms | 15.53 ms | 127.44 ms | 127.45 ms | 140.63 ms |
| Highlighted song, held | 11.72 ms | 16.84 ms | 18.75 ms | 127.56 ms | 127.56 ms | 140.39 ms |

With a held reply, all four highlighted-row loads took longer to reach the first callback than their closed-browser counterparts. With immediate replies, the first callback was earlier for the highlighted row and the worst repeat was later. This comparison includes the input route as well as the dismissal.

The two first loads with immediate replies received the full bins 7.12 and 7.84 ms after the loaded waveform mounted. The other 14 loads received them on the first loaded update. In all 16 loads, the full bins arrived 7.03 to 20.52 ms before transport committed. All three waveform stages ran on the main thread, in order.

The exact opening, 388,443 waveform bins, 168 sections and eight saved cues matched in all 16 loads. The stereo master matched 4,034,048 peer frames. The stream recorded zero read misses, missing frames and I/O errors. The first changed headphone buffer exceeded 16.67 ms in 15 of 16 loads, including all four first loads.

Keep the waveform trace and use the two selection routes to examine the first callback and the handoff. The original freeze and the eight-hour A10X set remain open. `TestBuilds/r1343` holds the source patches, binary and fixture digests, and replay logs.
