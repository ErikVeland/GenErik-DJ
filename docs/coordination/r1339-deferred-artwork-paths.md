# R1339 Resolve artwork paths on the worker

The [saved selection profile](r1329-selection-clocked-cue.md) sampled the browser detail header building its media path during the cue wait. A deck or browser row could also build the cover and managed audio URLs when it made its artwork source.

The trial stored the media directory URL when the workspace opened. Views described local artwork with that directory and the file names. The artwork worker resolved the cover or embedded audio URLs after it accepted the queued request. The loader checked the prepared cover first, then Music artwork, then the embedded cover sources.

## Verification

Eight focused Mac tests passed. They covered prepared cover paths, concurrent reuse, cache eviction, the embedded fallback and abandoned requests. The private embedded-cover case decoded a 4,082,017-byte cover. The saved-library check resolved 4,739 paths per pass across 6,036 tracks.

### Catalogue descriptor probe

The Release probe built and hashed 7,208 artwork sources from the private R1235 catalogue. Each fresh process made 16 measured passes. Two pairs ran in reverse order. The probe resolved the URLs after timing to compare both results.

| Build | Median descriptor time | Worst descriptor time |
| --- | ---: | ---: |
| Control | 16.62 ms | 17.62 ms |
| Deferred paths | 4.42 ms | 5.08 ms |

All 7,208 source descriptors resolved to matching Music identifiers and URLs. This includes 4,742 prepared cover paths and 45 managed audio fallback paths.

### Selection replay

The Mac loaded the private 64-minute mix while the four-second peer loop played. Each process scrolled the saved catalogue in 448 steps. It made one first load and three repeats. The pairs reversed version order for ordinary dismissal and dismissal with a catalogue refresh. Each condition ran with immediate Music replies and with replies held for 100 ms.

| Dismissal and reply | Worst first, control | Worst first, trial | Worst repeat, control | Worst repeat, trial |
| --- | ---: | ---: | ---: | ---: |
| Ordinary, immediate | 16.17 ms | 23.13 ms | 27.55 ms | 23.21 ms |
| Ordinary, held | 24.98 ms | 23.03 ms | 23.57 ms | 24.31 ms |
| Catalogue refresh, immediate | 27.49 ms | 29.02 ms | 26.10 ms | 24.88 ms |
| Catalogue refresh, held | 30.99 ms | 26.67 ms | 23.62 ms | 24.70 ms |

Late headphone buffers rose from 21 to 26 per 32 loads at the 16.67 ms limit. Both ordinary first cues with immediate replies met the limit on the control. One trial first cue missed it. During an immediate refresh, first native submission took longer in both pairs. It rose from 17.41 to 18.67 ms and from 18.02 to 19.09 ms.

All 64 completed loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 16,585,728 frames against the independent peer loop. The stream counters reported zero read misses, missing frames and I/O errors. The longest scheduled render interval was 13.32 ms.

One trial run stopped before selection when the post-scroll check received no transport snapshot. The same run passed on retry with the original assertions. The evidence in `TestBuilds/r1339` includes the failed run, the source patch, digests and paired timings.

## Decision

Set aside the artwork trial. The catalogue probe used less main-thread time. The replay produced more late cues and delayed both first native submissions during immediate refresh. The reported freeze, physical touch response and eight-hour A10X acceptance remain open.
