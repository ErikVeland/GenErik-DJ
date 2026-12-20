# R1128 · Playing deck redraws on library dismissal

The expanded library and the closed library can use the same deck sizes during playback. Both decks still rebuilt when the library closed. SwiftUI traced the updates to the library panel binding, even when the dimensions matched. The playing track and its waveform source did not change.

The workspace now observes the panel position. Each deck receives the library object and its own layout inputs. A deck reads the panel position when a control requests more space. It still reacts to changes in available height, focus, panel controls and the selected track.

## Mac comparison

The private test used the same 1112 × 774 window and the live tablet animation policy for both runs. It compared the source at `33c6c5570` with the new workspace. The test loaded two local copies of the 171,300,286-frame mix in turn. Both openings matched the saved fingerprint. Deck B played a four-second loop from Calling Africa in the offline renderer.

| Observation | Original | New workspace |
| --- | ---: | ---: |
| Playing deck body updates on 16 selections | 16 | 0 |
| Close only, median of seven layouts | 11.78 ms | 6.15 ms |
| Selection to first layout, median of last 12 | 17.40 ms | 15.17 ms |
| Selection to first layout, worst of last 12 | 19.97 ms | 15.54 ms |
| Pending view mount, worst of 14 repeat loads | 13 ms | 9 ms |
| Transport commit, worst of two new registrations | 79 ms | 68 ms |
| Transport commit, worst of 14 repeat loads | 69 ms | 66 ms |

Both runs had zero read misses, missing output frames and I/O errors. Both released the 64 MiB stream allocation on shutdown. The incoming deck still rebuilt twice on repeat loads. The two new registrations used local files that could already be in the Mac file cache.

The private logs are `TestBuilds/r1128/originalLive.log` and `object2.log`. The first attempt used a missing temporary file. The corrected manifest is `mix.json`. The temporary counters and tablet override are absent from the app.

## Verification limits

Set `TDJ_MIX_REPLAY_WINDOW=1` with the existing `TDJ_MIX_REPLAY_FIXTURE` to include an offscreen Mac window in `localMixWithLoopReplay`. This mode requires the saved opening fingerprint and frame count for every source. It uses the normal Mac animation policy.

Layout completion and pending mount precede actual display. After the hold, repeat the test on the A10X. Measure the worst display gap, visible response to selection and other touches, transport readiness and audible output separately. Check the full set duration.

Eleven of 12 checks passed in `final.log`, including eight loads with the normal Mac window policy. The separate deck rendering test reported 34 failures. It expected four text labels in each of eight images where the controls now use icons. It also missed two remaining-time readings. This test constructs `DeckView` directly. The source from that declaration to the end of the file matches the original byte for byte. The second run saved the images under `TestBuilds/r1128/render`. Check the icon positions and timers separately.

## Deck render checks

R1132 checked the original render failures. The images show the arrow, snowflake, flag, loop length and loop buttons. The test expected text labels from an earlier layout. Both missed timers were visible at the expected positions in the saved images.

The revised test compares each icon and the loop value with a rendered reference at the expected button centre. It allows one point of alignment variation. It checks that the glyphs disappear when the strip closes. The timer check uses at least two pixels per point. It still requires the original values and positions.

All 16 open and closed deck images passed at 726 and 1,004 points wide and 240 and 344 points high. The combined run passed 22 interface checks and three core checks. See `TestBuilds/r1132/symbols.log` and `combined.log`. The combined test included 16 mix loads with [stable panel limits](r1130-pending-width.md) and [independent file access](r1131-playback-access.md).
