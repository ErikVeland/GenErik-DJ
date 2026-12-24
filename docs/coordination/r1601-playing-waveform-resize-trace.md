# R1601 · Trace exact waveform reuse during a live loop

[R1460](r1460-exact-height-waveform-reuse.md) verified exact strip reuse with a fixed playhead. This check traces the same cache while Deck B plays its four-second loop. The mounted Load slider puts the authorised 64-minute R1235 mix on Deck A.

One Mac Release executable uses `7425c353` and a temporary trace patch. Each process walks 448 catalogue steps and opens the same 208-entry playlist. It then makes one first load and three repeats. The held replies run with the partly open browser first. The immediate replies run with the expanded browser first. Music holds replies for 100 ms in the held cases. The software buffer has 512 frames, and Cue is due 4 ms after release.

The trace buffers events until after each load. It reports which waveform branch the playing deck evaluated, its cache coverage and its requested height. Host layout and Cue entry use the same clock. These events time view evaluation and layout. Visible pixels on the A10X need a separate check.

## Results

The partly open browser changes the playing waveform from 86 to 259 points on close. The expanded browser starts with the 259-point waveform clipped under the browser.

| Browser and Music reply | First tall waveform evaluation | First host layout after selection | First changed buffer after Cue was due |
| --- | --- | ---: | ---: |
| Partly open, held | Three exact cache hits and one Canvas preview | 22.76 to 27.80 ms | 43.16 to 50.52 ms |
| Partly open, immediate | Three exact cache hits and one Canvas preview | 13.46 to 30.80 ms | 34.93 to 56.61 ms |
| Expanded, held | No playing-deck raster evaluation before layout | 17.20 to 20.52 ms | 36.62 to 43.53 ms |
| Expanded, immediate | No playing-deck raster evaluation before layout | 14.28 to 21.39 ms | 28.84 to 46.73 ms |

On the six hits, the previous-height cache supplied all three visible strips before the first layout. The cache then restored those same strips to its current window and SwiftUI evaluated the waveform again. The cache retention call took 0.015 to 0.045 ms across the eight partly open closes.

On the third load in each partly open run, the loop wrapped while the browser was open. The smaller waveform already had full coverage at the loop start. The previous-height cache still matched the requested 259-point geometry, but it had zero strips for the new viewport. The first full-height raster evaluation followed the Canvas preview by 41.26 ms with Music held and 52.97 ms with an immediate reply.

On the two fallback loads, the first changed buffer arrived 50.52 and 45.66 ms after Cue was due. With all three strips ready, the slowest response took 56.61 ms. All eight expanded loads exceeded 16.67 ms with their raster path already prepared. Use the partly open cache hits to trace the remaining shared wait before first layout. Investigate loop-wrap fallback separately when measuring waveform continuity.

## Verification

Three focused Mac Release tests passed for exact height reuse, neighbouring strips and the previous-height memory limit. All 16 mounted loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 4,283,904 stereo frames with zero stream faults.

The first build stopped at debug-symbol generation. A retry finished with the same patch. The first replay launch failed to start the nested sandbox. The retry applied the network-denied profile. `TestBuilds/r1601` holds the source patch, binary digest, original failures and complete replay logs. The reported freeze, physical A10X response and eight-hour set remain open.
