# R1188 · Reduce the first cue layout delay

## Isolate the views

The [second playback update](r1186-playback-timing.md) published the section header, ending cue and waveform markers together. The Mac recorded SwiftUI view updates and forced layout after playback refresh. The view counters stayed at zero for the browser, workspace and deck containers at that point.

The diagnostic omitted one update at a time. Median layout CPU time on the first selection fell from 11.80 ms to 7.14 ms without the header. It took 8.78 ms without the ending cue and 2.63 ms without all three updates. Each median covers four first selections.

The last two marker trials briefly overlapped. Exclude their times. The app keeps all three updates and contains no diagnostic switches.

## Keep the cues visible

The header builds one next cue. The current section takes the remaining width if the label fits. The ending row keeps its stack when the cue changes. The waveform draws its symbols directly after the visibility checks.

The earlier header test failed on the original source. The test now supplies a grid and refreshes playback before reading the label. It checks both labels at 320 points, the upcoming cue at 144 points and the mixing hints switch. All 29 reference images matched the control in the same setup. These included both decks in normal, effects and freeze modes. Two earlier screenshots from R1185 differed by at most one colour step in 255.

## Compare the same recording

The Mac used the [saved tablet fixture](r1186-playback-timing.md). It contained 6,036 library tracks, 7,208 Music items and 69 playlists. It selected the same 64-minute recording from the highlighted row and by saved ID. Deck B kept its four-second loop.

Initial playback delays were 9, 17 and 33 ms. The cue on deck B was due at 4 ms in paired runs. Four-load runs used 4, 12, 20 and 28 ms.

The separate immediate layout runs covered six first loads and six repeats per version. Median layout CPU time on the second update fell from 10.51 to 7.88 ms on first loads. It fell from 2.79 to 2.64 ms on repeats.

The normal runs used 24 first loads and 48 repeats per version. The original app ran first and last. All times are in milliseconds. A long gap exceeded 16.67 ms between main queue samples. Each count describes loads with at least one such gap.

| Measure | Original | Revised |
| --- | ---: | ---: |
| Long gap anywhere | 14 | 6 |
| Long gap ending after transport commit | 13 | 2 |
| Worst gap ending after commit | 21.46 | 18.29 |
| Worst gap anywhere | 21.46 | 22.28 |
| Median CPU time from second update to callback on first loads | 13.28 | 10.47 |
| Median CPU time on repeats | 3.64 | 3.70 |
| Worst pending mount | 8 | 9 |
| Worst return from opening | 16 | 17 |
| Worst cue to handler | 11.24 | 11.19 |
| Worst cue to SwiftUI | 19.58 | 19.38 |
| Worst first cue to SwiftUI | 17.27 | 19.38 |
| Median transport commit | 39.87 | 38.56 |
| Worst transport commit | 47.67 | 51.03 |

The longest gap started at selection. The pending view mounted at 4 ms. The cue reached its handler 4.98 ms after it was due. SwiftUI read the change after 11.54 ms. Both events occurred before the first timer callback. Trace that interval and the slowest transport handoffs separately.

All 144 normal loads retained 168 sections and eight usable cues. All scheduled cue changes reached SwiftUI before commit. The offline renderer reported zero missing frames, read misses and I/O errors. Each run released its stream buffers.

## Evidence and limits

The Mac used `5d96b1975` with the patches beside each log in `TestBuilds/r1188`. See `isolate.patch`, `isolated-only.txt`, `omitted.txt`, `clean.log`, `fixture.log`, `control.log`, `ending.log` and `ending-images.txt`. See `original.txt` and `new.txt` for the layout comparison. See `before.txt` and `revised.txt` for normal timing. Fourteen cue tests and 20 focused Swift tests passed.

The iPad remains on hold. These measurements cannot establish the cause of the old 13-second freeze. They cannot verify actual display gaps, physical touch response, audible output or an eight-hour set. Check both displays and the other deck on the A10X after the hold.
