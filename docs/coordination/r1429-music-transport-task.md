# R1429 · Start transport from the Music selection task

[R1428](r1428-registration-handoff-profile.md) found SwiftUI and Core Animation work in the wait between the deck request and the transport request. This trial starts transport in the task that owns the direct Music selection. A completion task keeps loads in order. Fallback loads and deck recall use their existing path.

## Checks

Twelve focused Mac Release tests passed. They cover queued Play, browser resize during a load, waveform continuity during source preparation, replacement, recall and cancellation. The new cancellation check holds the first deck at decode and verifies that the next request waits for the cancelled load to finish.

The private R1235 replay uses the 64-minute mix while the other deck plays a four-second loop. The first-registration runs use an immediate or held registration reply. The saved-library runs walk 448 catalogue steps before loading the mix. They use a closed or partly open browser, with a cue due 4 ms after selection or 5 ms after the deck request.

## Results

In the saved-library runs, the wait from deck request to transport request fell from 10.25–27.39 ms to 0.28–0.67 ms. The wait from the end of asset work to its return on the main thread grew from 3.93–7.74 ms to 11.46–28.94 ms.

Both builds ran first once for the cue tied to the deck request. Full waveform times start at selection. A headphone buffer is late when it ends more than 16.67 ms after the cue deadline.

| Browser | Cue due after | First full waveform, current | First full waveform, trial | Late buffers, current | Late buffers, trial |
| --- | --- | ---: | ---: | ---: | ---: |
| Closed | Deck request | 62.43–73.65 ms | 74.00–75.31 ms | 4/8 | 8/8 |
| Partly open | Deck request | 74.93–77.33 ms | 61.34–74.43 ms | 2/8 | 4/8 |
| Closed | Selection | 72.45 ms | 77.05 ms | 4/4 | 4/4 |
| Partly open | Selection | 76.34 ms | 79.56 ms | 4/4 | 4/4 |

After the controlled 13.25-second registration hold, the longest main-queue gap grew from 27.38 to 32.68 ms. All 64 loads passed the audio and source checks. The peer loop matched 13,146,624 stereo frames across both builds. Streaming reported zero read misses, missing frames and I/O errors.

## Decision

Keep the current task order. With the browser closed, all six trial repeat cues tied to the deck request missed their deadline. Two of six were late in the current build.

The replay uses an offscreen window, the software headphone bus and simulated input. Visible presentation, physical touch, audible headphones and the reported A10X freeze remain open.

`TestBuilds/r1429` holds the trial patch against `b4d2a163`, executable and fixture digests, and replay logs. The production source returns to that baseline.
