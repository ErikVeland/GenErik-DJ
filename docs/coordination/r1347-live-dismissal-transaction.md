# R1347 Check the live tablet dismissal transaction

An earlier trace sampled a SwiftUI animation transaction during a repeat Music load. [R1346](r1346-replay-thread-states.md#repeat-selection)

The live tablet policy already uses an immediate close when a deck is active. This trial checks whether a child view adds animation work during that close.

The trial sets `disablesAnimations` on the transaction that closes the panel after a load. The pre-existing playback and tablet checks select this path. It uses the same closure event and keeps the existing presentation ownership check. This transaction flag prevents view modifiers from inserting animations. [SwiftUI transaction documentation](https://developer.apple.com/documentation/swiftui/transaction/disablesanimations)

## Mac verification

The hosted view check observed `disablesAnimations` during the trial close. Both paths restored the deck headers and kept the FX controls in place. The playing deck kept its generation, playback state and expected playhead. Four focused tests passed across five cases. An iOS SDK syntax check passed.

The Mac comparison uses one Release executable for both dismissal paths. Each process walks 448 catalogue steps and makes one first load and three repeat loads. The four-second peer loop plays throughout. The headphone cue is due 4 ms after selection. The first playback display refresh is due 17 ms after selection.

The expanded browser uses a highlighted song. The closed-browser route uses a direct Music selection and bypasses the dismissal transaction. The latter shows how much timing varies when both settings take the same path. The replay delivers the Music reply immediately or holds it for 100 ms.

## Paired results

The expanded-browser route tested each reply delay in both orders. The closed-browser route used one pair per reply delay. The table gives the worst expanded-browser times in each group. Cue times start at the request deadline. The callback and waveform times start at selection.

| Measure | Current first | Trial first | Current repeat | Trial repeat |
| --- | ---: | ---: | ---: | ---: |
| First queue callback | 27.94 ms | 31.06 ms | 29.04 ms | 34.97 ms |
| Native cue submission | 23.72 ms | 26.87 ms | 24.84 ms | 30.76 ms |
| First changed headphone buffer | 30.36 ms | 34.45 ms | 34.60 ms | 38.73 ms |
| Full waveform bins in the view | 139.98 ms | 152.87 ms | 138.01 ms | 146.20 ms |

The first callback took longer in three of four expanded-browser pairs. All eight first headphone buffers exceeded 16.67 ms. Late repeat buffers fell from 12 of 12 to 10 of 12. The worst first and repeat times increased. With the browser already closed, the first callback varied by 1.17 to 1.49 ms between settings.

The 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The full bins reached the view before transport commit in every load. The stereo master matched 11,838,976 frames against the independent peer loop. The stream reported zero read misses, missing frames and I/O errors.

Set aside the transaction change. The app and test sources match `d399a572` after removing the trial. The reported freeze, physical display and touch timing, and eight-hour A10X acceptance remain open.

`TestBuilds/r1347` holds the trial patches, executable digest, replay settings and timing logs. The repository check reported the same ten historical broken links.
