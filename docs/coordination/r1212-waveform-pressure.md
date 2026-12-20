# R1212 · Keep the waveform caches clear after a memory warning

A memory warning clears both caches. An index or band waveform that started earlier could put its result straight back. The Mac tests stopped each job before it finished and called the same trim functions as the warning handler.

| Cache | Test | Bytes retained before | Bytes retained after |
| --- | --- | ---: | ---: |
| Waveform index | 388,443 bins, two clears | 6,991,992 | 0 |
| Band waveform | Two readers waiting for playback to stop | 175,740 | 0 |

Each cache now counts clears. Each job checks that count before it stores its result. Both readers still received the full drawing. A fresh request could fill each cache again. The change limits what the caches retain. Decks can still hold references to a drawing.

Twelve focused Mac checks passed. These included cancelling one or all readers, waiting for playback, the cache budget and waveform continuity. The tests used private caches. They did not simulate system memory pressure.

## Check ordinary loads

The [Mac replay](r1211-selection-profile.md) ran cycles 0 and 2 without forced clears. All 96 loads kept the four-second loop, 168 sections and eight suggested cues. The offline renderer reported zero missing frames, read misses and I/O errors. It released the stream buffers.

| Mac measure | Median | Worst |
| --- | ---: | ---: |
| First layout CPU time | 12.47 ms | 20.08 ms |
| Cue due to SwiftUI callback | 12.12 ms | 20.83 ms |
| Main queue gap through commit | 15.32 ms | 23.63 ms |
| Pending view mounted | 7 ms | 14 ms |
| Source open | 15 ms | 23 ms |
| Transport commit | 44.11 ms | 60.51 ms |

Six cue responses and 35 queue gaps exceeded 16.67 ms through commit. Of these gaps, 33 began at selection. A further gap of 22.69 ms began 79.93 ms into the first load of cycle 0. Transport had committed at 60.51 ms. The refresh at 81.06 ms took 0.16 ms. The following callback took another 21.40 ms to arrive.

The tests establish a cache race. They cannot attribute the reported freeze to memory pressure. Check both screens, physical controls, audible output and memory use on A10X after the hold.

Private evidence in `TestBuilds/r1212` uses 5457ef1c8 with the patch beside each log. See `before.log`, `measure.log`, `final.log`, the two replay logs and `Verified-intervals.txt`.
