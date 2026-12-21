# R1327 Compare per-deck waveform marker observation

The parked detail waveform read the full playback snapshot for its cursor and queued lead-in. Each playback refresh could invalidate that read when only the peer deck moved. The overview already used a small marker record for each deck.

The trial used the overview record for the detail waveform and added the queued lead-in to that record. The record required a matching load generation. The trial kept stopped stripe previews and the native display clock for the moving iPad waveform.

## Replay scope

The matched Release comparison used the private R1235 mix and the four-second peer loop. Each fresh process walked 448 catalogue steps and loaded the mix four times. The peer cue fell due 18 ms after each commit. Both versions used the control tick readback from R1326. Run order reversed for the immediate reply and for the reply held for 100 ms.

| Replay measure | Current path | Per-deck trial |
| --- | ---: | ---: |
| Worst first headphone buffer, immediate reply | 21.17 ms | 23.90 ms |
| Worst first headphone buffer, held reply | 12.52 ms | 12.00 ms |
| First headphone buffers over 16.67 ms | 1/4 | 2/4 |
| Worst first SwiftUI cue report, immediate reply | 26.48 ms | 30.75 ms |
| Worst first SwiftUI cue report, held reply | 25.77 ms | 21.35 ms |
| Repeat SwiftUI cue reports over 16.67 ms | 1/12 | 3/12 |
| Worst first queue interval before commit | 26.82 ms | 28.03 ms |
| Worst repeat queue interval ending after commit | 13.81 ms | 18.03 ms |

The first headphone buffer arrived later in both immediate-source pairs. The native command also arrived later in both pairs. Both versions met 16.67 ms for every repeat headphone buffer. All eight runs matched 8,502,272 stereo master frames with zero streaming misses or I/O errors. All 32 loads kept the source opening, 388,443 bins, 168 sections and eight cues.

## Verification

The observation test recorded one invalidation through the full snapshot and zero through the parked deck's markers when only its peer moved. The Freeze checks matched the playhead and lead-in to the native snapshot through entry and release. An initial test expected the lead-in to clear at entry. In all four Freeze cases the native transport still supplied it. The corrected test compares the marker with the native value at each stage. Seven focused waveform tests and three replay tests passed.

The current waveform path stays in the app. The Mac replay measures software buffers and SwiftUI reports. The physical cue response, original freeze and eight-hour A10X test remain open.

`TestBuilds/r1327` holds the exact trial patch, source and binary digests, fixture digests and results, including the first Freeze check.
