# R1134 · Open Music during deck layout

The [previous replay](r1133-mac-replay.md) recorded a median of 39 ms before the Music provider started. The request ran in a new main actor task. A controlled Mac test held the current turn after selection. The provider missed the one-second timeout on the original path.

For a direct local selection, the model publishes the pending deck first. A single task then validates the source, opens the decoder and reads the preview. The model checks cancellation and deck ownership before it applies the result. Replacing a load cancels the same task. The decoder takes responsibility for cleanup before its first cancellation check.

The iOS provider still checks permission, persistent ID, copy protection and local availability on its Music queue. Recall still resolves a stored reference first. A provider that needs the main actor retains its original path.

## Mac evidence

The base was `5ed7d8da5`. The offscreen window, local sources, opening fingerprint and loop matched R1133. The Mac test uses offline renders. It cannot measure the iPad Music service, visible feedback, touch response or audible continuity.

The sampled baseline covered 44 loads. The decoder started after the first layout in all 44. The worst selection took 691.67 ms. Of that interval, 518 ms elapsed between the transport request and commit. The profiler added load, so these measurements stand apart from the unprofiled runs.

The first patch passed the controlled test and all 20 replay loads. The decoder was ready within 1 ms on all 20. The first registration took 2,240 ms from the registration request to the playback load request. The transport committed at 2,312.31 ms. The second selection took 255.32 ms. The 18 repeats peaked at 94.95 ms. The trace does not isolate the wait for the library actor from work on the main actor.

The combined run ended early during a later ownership test. Its fixture was waiting for Core ML to compile a model. The three core tests completed separately. Keep this run marked incomplete.

## Final source

The 12 focused Mac tests passed. Replacing the selection cancelled its first task, released the temporary file and committed only the replacement. A further selection could not replace the playing deck.

| From selection, 44 loads | Median | 95th percentile | Worst |
| --- | ---: | ---: | ---: |
| Decoder ready | <1 ms | <1 ms | <1 ms |
| Opening preview ready | 7 ms | 8 ms | 9 ms |
| Pending view mounted | 7 ms | 10 ms | 11 ms |
| First layout complete | 27.64 ms | 31.37 ms | 36.26 ms |
| Main actor received opening | 40 ms | 45 ms | 47 ms |
| Transport committed | 93.52 ms | 101.68 ms | 119.39 ms |

The decoder was ready before the first layout on all 44 loads. The main actor received the preview a median of 32.5 ms after it was ready. The change removed the wait to start decoding. The replay gives no evidence of faster layout.

All 44 openings matched. The four-second peer loop kept its generation. The stream reported zero read misses, missing output frames and I/O errors. The 64 MiB allocation returned to zero. The isolated run did not reproduce the long registration delay.

See `TestBuilds/r1134` for `before.log`, `before.sample`, the initial compile and test failures, `first-pass.patch`, `green.log` and the compiler wait samples. The final run used `final.patch`. See `final.log`, `stages.py` and `final-stages.log`.

## Open checks

Measure the registration delay and main actor response separately. Keep device testing on hold until Erik returns. Repeat the load on the A10X with the same audio, cache and settings. Check both displays, visible touch feedback and external audio through the entire load.
