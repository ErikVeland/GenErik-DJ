# R1652 · Identify the slow drawing layer on the playing deck

[R1651](r1651-render-surface-handoff.md) located repeated slow draws in the playing deck's detail waveform area. This check uses the same layer probe on the app source at `94ed7ffe`.

One Mac Release executable uses three paint settings. The control keeps all paint. The second setting omits the loop Canvas paint on deck B. The third omits the beat grid paint on deck B. The emergency loop, saved timing, waveform strips and transport use the same source data in every setting. Deck A keeps all its drawing.

Each offline process walks 448 catalogue steps on the 103,277-row fixture and selects the same row in the 208-entry playlist. It loads the 64-minute R1235 mix 12 times using the mounted slider with the browser expanded. Music holds the reply for 100 ms. The render stays at 512-frame blocks with the 16.67 ms Cue limit.

The layer probe records draws of at least 1 ms. The analysis selects layers at y=465 points with a height of 259 points, in the playing deck's detail area. The paint changes are diagnostic and run in the offscreen Mac host.

## The loop Canvas owns the slow draws

| Run order and paint | Recorded draws in that layer | Draws over 4 ms | Longest draw | Longest repeat worker-to-main wait |
| --- | ---: | ---: | ---: | ---: |
| First, full paint | 67 | 9 | 12.93 ms | 1.36 ms |
| Second, without loop paint | 0 | 0 | 0 ms | 0.25 ms |
| Third, without grid paint | 63 | 46 | 15.04 ms | 3.87 ms |
| Fourth, full paint | 49 | 21 | 10.62 ms | 10.72 ms |

Omitting the loop Canvas draw calls removed the measured layer family. With grid paint omitted, the layer still drew in the same 738–1,328-point bounds. In the final control, a loop-layer draw overlapped 10.49 ms of a 10.72 ms wait for the main actor after the source worker resumed.

None of this layer's measured draws overlapped the early Cue handler waits. The worst changed headphone buffer took 45.05 ms with loop paint omitted. The full-paint controls reached 43.75 and 41.90 ms. All 48 loads missed the 16.67 ms Cue limit.

All loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 7,104,000 stereo frames with zero stream faults. All 1,105 checked post-fade buffers matched. Two focused Release timing tests passed.

Keep the existing overlay on `main`. [R1450](r1450-scrolling-loop-overlay.md) changed pixels at fractional and clipped loop edges and increased the first display gap in three of four pairs. Any replacement must preserve the fill, inner border and clip edges while it removes the repeated surface draws. Measure that change with the loop marks visible and check early Cue separately.

`TestBuilds/r1652` holds the test-only patch, executable and fixture digests, four settings-bound logs and the layer comparisons. The reported A10X freeze, device response and eight-hour set remain open.
