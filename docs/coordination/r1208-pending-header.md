# R1208 · Keep the mix badge during loading

The compact header showed the artist twice while Music opened a recording. It also lost the mix badge until the deck received a track. Both decks failed both checks on the original code.

The header now reads the track once per update. It reuses the formatted key for the display and VoiceOver. The duration from Music determines the badge until the track arrives. The second line shows “Preparing audio…” while the deck waits.

Seven Mac tests passed. On both decks the 64-minute mix showed the badge and the 19-minute control did not. Changing the artist changed only the first line. The tests checked the header, section labels, controls and pending waveform height. Of 26 reference images outside loading, 16 matched exactly. Ten differed by at most two colour steps in 255.

## Compare the 64-minute load

The [same replay](r1205-row-highlights.md) opened hotcue pads on A and played a four-second loop on B. A headphone cue on B fell due 4 ms after selection. Each version used the same 192 combinations of command, selection, cue state and position in the run.

| Mac measure | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 13.07 ms | 12.21 ms | 20.38 ms | 19.70 ms |
| Cue due to SwiftUI callback | 13.07 ms | 11.95 ms | 20.91 ms | 20.13 ms |
| Main queue gap | 16.03 ms | 15.08 ms | 24.11 ms | 23.08 ms |
| Pending view mounted | 8 ms | 7 ms | 13 ms | 13 ms |
| Source open | 16 ms | 14 ms | 23 ms | 23 ms |
| Transport commit | 45.62 ms | 44.25 ms | 58.57 ms | 59.32 ms |

Cue responses over 16.67 ms fell from 30 to 17. Long queue gaps fell from 85 to 65. Of those 65 gaps, 60 began at selection. The worst commit took 0.75 ms longer.

The first 96 original loads had eight late cues. The last 96 had 22. The revised code ran between those groups. It had nine and eight in the corresponding groups. The change fixes the visible header errors. Run order limits the timing comparison.

Every load kept the loop, 168 sections and eight cue suggestions. The offline renderer reported zero missing frames, read misses and I/O errors. It released the stream buffers. Verify both displays, physical touch, first playable audio and audible continuity on the A10X after the gig hold.

Private evidence in `TestBuilds/r1208` uses `3ac699f9f` and the patch beside each log. See `before.log`, `again.log`, `final.log`, `controlViews.log`, the images, `pixels.txt`, `rendered.txt`, the eight replay logs and `Header-paired.txt`.
