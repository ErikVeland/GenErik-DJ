# R1380 Test separate section-editor observation during deck resize

[R1379](r1379-browser-start-geometry.md) found a longer main-thread wait after dismissal from a partly open browser. The deck height changes during that dismissal. Each deck updates its section-editor geometry even when it has no editor session. With a value stored in SwiftUI state, that write can invalidate a view that reads the session.

The trial keeps the same editor state and transitions in an observable reference. A view that reads only the session can ignore writes to the editor dimensions. An active editor still observes its available height. The focused check covers a resize before opening, a resize during editing and a changed load identity.

The replay uses the private R1235 mix and a four-second loop on the peer deck. Each process walks 448 catalogue steps. It makes one first load and three repeats from the partly open browser. The control is the R1379 binary. Only the trial adds the editor observation change and its focused test.

## Cue due 4 ms after selection

Each cell shows the control followed by the trial. The callback and waveform times start at selection. The headphone time starts at the cue deadline. The response limit stays at 16.67 ms, with a 512-frame render buffer.

| Run order | First callback | First full waveform | First changed headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Control then trial | 41.09 → 39.06 ms | 80.81 → 74.22 ms | 44.86 → 45.64 ms | 50.96 → 43.26 ms |
| Trial then control | 39.80 → 38.55 ms | 75.12 → 78.67 ms | 41.37 → 42.17 ms | 49.13 → 47.90 ms |

Main-thread CPU before the first callback fell by 1.97 and 1.07 ms. The native cue entered the playback queue 2.02 and 1.22 ms sooner. The first changed headphone buffer still took about 0.8 ms longer in both pairs. All 16 cues exceeded the limit.

## Cue due 36 ms after selection

The four pairs reduced late cues from four of 16 to two of 16. Late repeat cues fell from four to one. The worst repeat headphone buffer fell from 21.61 to 20.87 ms. The trial added one late first cue at 21.65 ms. All four first control cues met the limit.

One control first load reached the first callback at 20.99 ms. Its paired trial took 38.42 ms. A separate trial first load reached the callback at 27.37 ms. Both fast loads started with a confirmed 346-point browser and deck area.

The trial with the 27.37 ms callback produced the late first cue. After the first callback, a 23.56 ms main-queue gap spanned the cue deadline. The deck request started at 30.20 ms and the transport request at 50.88 ms. The waveform mounted at 54.37 ms. Native cue submission took 14.98 ms from the deadline. The first changed headphone buffer arrived at 21.65 ms from the deadline.

## Closed and expanded browser

The first closed-browser pair reduced the early cue from 24.69 to 15.38 ms. In the reverse order it rose from 25.20 to 26.50 ms. With the browser expanded, the first cue fell from 26.11 to 23.13 ms in one order. It rose from 19.62 to 26.31 ms in the other. The full waveform arrived later in both reversed pairs.

Across all 80 loads, late cues fell from 28 of 40 to 25 of 40. All loads kept the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 19,154,944 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Focused checks

Four focused Mac tests passed across seven cases. They cover editor observation, pending waveform height, hotcue visibility and reduced-motion loading. The iOS SDK parsed the changed source. Both executables hit macOS Vision error 13 in the hosted layout checks. The OCR checks still need a successful run.

## Decision

Keep the current editor state. The trial reduced repeat cue failures. It added a late first cue at 36 ms and delayed both early first headphone buffers from the partly open browser. The results identify another interval to isolate between the deck and transport requests. The reported freeze, physical A10X response and eight-hour acceptance remain open.

`TestBuilds/r1380` holds the trial patch, executable and fixture digests, run settings, failed OCR checks and replay logs.
