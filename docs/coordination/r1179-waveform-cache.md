# R1179 · Keep two long waveforms in the cache

The 64-minute and 55-minute indexes needed 17,315,352 bytes together. The cache allows 16,777,216 bytes. Alternating those recordings evicted the previous index on every request.

The binary tree now stores the minimum, maximum and loudest RMS for each group of four bins. Each partial group reads its exact bins. Interpolation still reads single bins directly. The cache keeps its existing byte and entry limits.

## Alternate three recordings on the Mac

The three waveform files came from *GenErik in the Open Air II*, *The Wedding DJ* and *GenErik Dances In September*. The test loaded the cache actor with their waveform bins, audio hashes and frame counts. It used fixed analysis settings. Each sequence started with an empty cache and ran 60 requests.

| Recordings in minutes | Earlier hits | New hits | Earlier median in ms | New median in ms |
| --- | ---: | ---: | ---: | ---: |
| 64 and 55 | 0 | 58 | 2.133 | 0.010 |
| 64 and 60 | 0 | 58 | 2.484 | 0.011 |
| 55 and 60 | 58 | 58 | 0.011 | 0.012 |
| 64, 55 and 60 | 0 | 0 | 2.245 | 1.533 |

The 64-minute index fell from 9,322,632 to 6,991,992 bytes. The largest pair used 13,513,392 bytes. All three still exceed the limit. Each request includes the wait for the background worker on a miss. These times exclude deck layout.

A four-way tree also fitted the cache. Its median 64-minute overview took 0.0423 ms versus 0.0303 ms before the change. The selected version took 0.0293 ms. Median construction fell from 0.639 to 0.400 ms over 30 repetitions. Close views fell from 0.0155 to 0.0138 ms.

## Check drawing and playback

The earlier code failed the two-mix capacity test. All 16 focused checks passed after the change. The range tests cover partial groups, silent padding, RMS and empty ranges. The optimised comparison matched 4,650 column checksums across five views.

All seven images from the current renderer matched [the earlier 64-minute images](r1177-prepared-mix.md) in three runs. In the first run the historical drawing helper differed by one level in three bytes with three sections. Two repeats per binary matched every image.

The Mac then repeated 48 loads per route with the other deck looping. All 96 showed 168 sections and eight usable cues. All scheduled cue changes reached SwiftUI before commit. The worst cue response took 16.80 ms. The longest queue gap took 19.36 ms.

The slowest pending mount took 8 ms. The slowest source opening returned in 16 ms. The slowest commit took 48.63 ms. The offline renderer reported no missing frames, read misses or I/O errors. Both runs released their streams.

The alternating cache test isolates a background cost. The playback runs repeated one prepared recording. Verify alternating loads, touch response, display gaps and audible playback on the A10X after the hold.

## Evidence

The controls used `05e01c922`. The private directory `TestBuilds/r1179` contains `before.log`, `focused.patch`, `focused.log`, `Base.swift`, `Padded.swift`, the benchmark logs and source signatures. See `Base-cache.log`, `Padded-cache.log`, `check.log` and `timing.txt`. The other index trials remain in the same directory.
