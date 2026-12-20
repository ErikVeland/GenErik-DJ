# R1191 · Trace the early cue during selection

## Locate the wait

All five [slow cue responses on the revised views](r1190-cue-response.md) occurred with the cue due 4 ms after selection. A temporary Mac trace marked the first layout, cue handler, registration and SwiftUI change. The other deck played its four-second loop.

In six selections, the handler took 0.18 to 0.25 ms. The model reused the registration 0.04 to 0.06 ms after the handler returned. The deck header, waveform and controls then updated. SwiftUI reported the cue change 4.54 to 7.34 ms after the handler returned. The trace gives the order of events. It cannot assign the entire wait to a single view.

## Compare the deck views

The trial used direct model references in ten views that did not use projected bindings. It kept the gesture bindings and controls. The Mac removed the trace before the comparison. It ran the control, two trial batches and the control again. Each version covered 12 first loads and 72 repeats of the same 64-minute recording.

| Measure in ms | Original median | Trial median | Original worst | Trial worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 10.40 | 10.06 | 12.98 | 12.78 |
| Input to handler | 9.44 | 9.21 | 13.23 | 12.36 |
| Handler start to SwiftUI | 5.40 | 5.23 | 8.30 | 8.86 |
| Input to SwiftUI | 15.11 | 14.54 | 19.82 | 19.31 |
| Queue gap | 14.10 | 13.89 | 17.66 | 19.62 |
| Transport commit | 38.88 | 38.18 | 46.23 | 47.94 |

The trial had ten cue responses above 16.67 ms. The control had nine. Three loads per version had a queue gap above 16.67 ms. The app retains the original bindings. The next comparison should isolate work between registration and the SwiftUI cue update.

All 168 cues reached SwiftUI before commit. The offline renderer reported zero missing frames, read misses and I/O errors. All loads retained 168 sections and eight suggested cues. The trial and control both passed 35 focused checks. All 29 deck and waveform images matched. Only clock digits differed in the earlier browser comparison.

## Evidence

The Mac used `8ea3c5c5f` and the patches in `TestBuilds/r1191`. See `probe-intervals.txt`, `probe.patch`, `trial.patch`, `images.txt`, `clock-ocr.txt`, `totals.py` and `totals.txt`. The restored source matches the empty `again.patch`.

The iPad remains on hold. This test covers the early input on the Mac. Measure both displays, physical controls and audible output separately after the hold.
