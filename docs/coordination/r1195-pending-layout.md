# R1195 · Read saved sections when the grid editor replaces the label

The [early cue replay](r1194-refresh-cost.md) identified the first layout as the longest wait. A private Mac comparison omitted one part of the view at a time.

| View omitted | Loads | Median first layout CPU in ms | Median early cue to SwiftUI in ms |
| --- | ---: | ---: | ---: |
| None, first control | 16 | 11.67 | 16.11 |
| Browser | 16 | 8.89 | 12.75 |
| Overview | 16 | 11.60 | 15.87 |
| Scrolling waveform after handoff | 16 | 14.79 | 18.90 |
| Closed panels | 16 | 10.45 | 14.00 |
| Time display | 16 | 12.91 | 16.44 |
| Action pane | 16 | 11.64 | 15.49 |
| None, second control | 16 | 11.44 | 15.79 |

Each row includes eight highlighted selections and eight selections by saved ID in reverse order. The Mac used the tablet panel policy and the Mac recommendation history. The browser needs a separate test with iPad history. The comparison cannot predict how much time a change would save on the A10X.

## Fix the missing cues

The header trial failed all eight highlighted loads. The waveform appeared but all 168 sections and eight suggested cues disappeared. The test stopped before the saved ID run for that trial.

The section label started the read. The grid editor replaces that label. A separate test mounted a real deck during playback on the other deck. It passed with the label and failed in grid editing mode. The manual cue survived in both cases.

The deck now starts the task independently of the header. The request includes the track, load identity, waveform availability and waveform cache identity. The reader checks the load again after the file read. A change of track or load cancels the earlier task. The app retains all seven views.

Both editor states now recover the saved arrangement and the suggested cue. The manual cue stays in slot 3. The playing deck retains its generation and playback state. The two overlapping test groups passed 14 and 24 checks.

Of 31 images, 27 matched exactly. The two browser differences were in the clock digits. Two waveform images differed by at most one colour step in 255.

## Check the full interface

All 64 loads of the 64-minute recording retained the loop, 168 sections and eight suggested cues. The Mac reported zero missing frames, read misses and I/O errors. Both runs released the stream buffers.

The slowest cue took 19.80 ms to reach the handler and 25.47 ms to reach SwiftUI. Of 64 responses, 31 exceeded 16.67 ms. The longest queue gap took 23.46 ms. Pending mount took up to 12 ms, opening up to 23 ms and transport commit up to 49.18 ms. These results do not establish a speed improvement.

## Evidence

The Mac used `17a530c4c` and the patches beside the logs in `TestBuilds/r1195`. See `isolate.patch`, `Study-table.txt` and `runStudyHeaderearlyDetail17.log` for the diagnostic runs. See `before.log`, `moved.log`, `images.log`, `images-positions.txt`, `images-clock.txt`, `waveform-delta.txt` and `Cache-segments.txt` for the regular source.

The iPad remains on hold. Check the editor during a real load and measure physical input, both displays and sound after the hold.
