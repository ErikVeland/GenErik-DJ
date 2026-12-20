# R1200 · Let controls update before the Music load changes the header

## Separate the two SwiftUI events

The [previous comparison](r1199-command-order.md) timed the cue until SwiftUI reported the change. The Mac replay now records when the handler returns and when the view first reads the new value. It also records the deck load request and the later transport request with the same clock.

In the first 96 loads the handler took a median 0.20 ms. The view read the change 0.47 ms after the handler returned. SwiftUI took another 4.08 ms to report it. The deck load request fell between the handler return and the first read every time. The transport request came after the change callback.

## Give queued controls a turn

After Music opens the source, the loader yields once before updating the deck. It checks cancellation and load ownership again when it resumes. It keeps the pending waveform visible until the playback task starts. Session recall and loads without a direct opening keep their existing paths.

The scheduler decides what runs next. The change adds no timer and cannot guarantee a display deadline.

## Compare the same recording

Both versions used the same 64-minute recording, four-second loop, library, tablet panels and recommendation policy. The replay rotated both load commands and both selection states. It used 192 cues at 4 ms and 96 at four delays from 4 to 28 ms. It sent another 144 cues during the first three playback updates.

Each version ran 432 loads. The original code ran first for 96 loads. The revised code ran in the middle. The original code then ran the remaining cases in reverse order.

| Measure in ms | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Cue due to handler | 8.03 | 7.61 | 18.31 | 17.79 |
| Handler return to SwiftUI callback | 4.17 | 0.93 | 6.52 | 4.69 |
| Cue due to SwiftUI callback | 12.55 | 9.06 | 23.36 | 18.99 |
| Main queue gap | 14.86 | 14.67 | 22.48 | 21.92 |
| Pending view mounted | 7 | 7 | 13 | 12 |
| Audio opening returned | 14 | 14 | 22 | 21 |
| Transport request | 24.91 | 25.32 | 34.54 | 34.62 |
| Transport commit | 39.18 | 38.92 | 48.10 | 47.65 |

Cue callbacks above 16.67 ms fell from 82 to 13. The 95th percentile fell from 19.28 to 15.85 ms. Main queue gaps above 16.67 ms fell from 149 to 144.

The 216 early cues show where the change helped. The old loader started the deck update after the handler and before the callback every time. The revised loader started outside that interval every time. The median wait from the view read to the callback fell from 4.07 to 0.69 ms.

Early cues above 16.67 ms fell from 81 to 13. Both versions had 71 long queue gaps during these loads. The revised code still had three late handlers and six late view reads. The original had one and five respectively. The first layout needs more work.

The revised code kept all 216 later responses within 16.67 ms. One original response at 12 ms exceeded the limit. The offline renderer reported zero missing frames, read misses and I/O errors. Every load kept the playing loop, full waveform, 168 sections and eight suggested cues. The runs released their stream buffers.

## Evidence

The private Mac files in `TestBuilds/r1200` use `def32dfab` and the patches beside the logs. See `read.log`, `yield.log` and `control.log` for the three focused runs. They passed 19, 23 and four checks respectively. The worker sample covers a separate analysis test.

See `paired.txt`, `Base-times.txt`, `Yield-times.txt` and the 18 replay logs. The comparison checks each command, selected row, starting cue state and timing group. The offscreen Mac window cannot verify physical touch, either iPad display or audible output. Keep the iPad on hold.
