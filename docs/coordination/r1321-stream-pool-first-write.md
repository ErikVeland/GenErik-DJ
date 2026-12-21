# R1321 Initialise PCM blocks on the read-ahead worker

Opening a stream previously wrote zeros to the whole sample pool. The read-ahead worker then wrote the actual samples before it published a table. The stream now reserves the sample pool and lets the worker make the first write to each block. The renderer can read only blocks in its published table. The read-ahead worker validates decoded samples before it adds the blocks to that table.

The default stream still reserves 32 MiB against the 128 MiB global limit. A failed read leaves the slot unpublished. The final block exposes only frames within the recording. The focused native test checks both cases, including a decoder that writes a partial block before returning an error.

## Allocation measurements

The Mac launched 12 fresh processes for each version and alternated the order. Each process opened a stream with the same format and length as the R1235 mix. It measured the process footprint before any sample read and then prepared four blocks.

| Measure | Previous pool | Revised pool |
| --- | ---: | ---: |
| Median stream open | 4.35 ms | 2.09 ms |
| Worst stream open | 6.33 ms | 2.55 ms |
| Median added footprint at open | 33.36 MiB | 1.31 MiB |
| Median added footprint after four blocks | 33.38 MiB | 1.58 MiB |
| Median minor page faults during open | 2,141 | 91 |

This probe measures allocation and the first worker writes. It uses generated samples for the four blocks. The real mix tests use the private R1235 audio files.

## Real mix replay

Four Release pairs used the saved 64-minute mix and four-second peer loop. Each process walked 448 catalogue steps, refreshed the catalogue at selection and loaded the mix once followed by three repeats. Both build orders ran with an immediate reply and a 100 ms source hold. Each cue used the same deadline of 18 ms after transport commit.

| Worst first-load time | Immediate previous | Immediate revised | Held previous | Held revised |
| --- | ---: | ---: | ---: | ---: |
| Asset worker | 4.29 ms | 2.04 ms | 4.33 ms | 2.02 ms |
| Selection to transport commit | 59.21 ms | 60.37 ms | 132.26 ms | 130.35 ms |
| Main queue interval through saved writes | 23.59 ms | 24.78 ms | 29.43 ms | 27.26 ms |
| Cue deadline to observation | 20.45 ms | 19.27 ms | 18.28 ms | 19.62 ms |

The asset worker also took less time on repeats. The worst fell from 5.17 to 2.14 ms with an immediate reply and from 4.98 to 2.49 ms with a held reply. In all eight first loads, the longest queue interval ended before the asset worker started. All four first cue responses on each build exceeded 16.67 ms. All 24 repeat cue responses met that limit.

All 32 loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The stream counters reported zero source read misses, missing output frames and I/O errors. Each run released its stream buffers at shutdown.

## Verification scope

The revised [main actor pause replay](r1320-main-pause-replay.md) matched 1,270,784 stereo frames against the peer reference across the two 13.23-second holds. The stream counters stayed at zero for read misses, missing output frames and I/O errors. The native streaming suite passed both normally and with AddressSanitizer and UndefinedBehaviorSanitizer. The focused Mac Release mix-hint test also passed.

`TestBuilds/r1321` holds the binary and fixture digests, allocation samples and paired run logs. The original screen freeze, device memory and physical audio and touch acceptance remain open. The iPad hold continues.
