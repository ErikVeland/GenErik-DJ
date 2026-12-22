# R1351 Publish the prepared waveform after mount

[R1350](r1350-highlighted-mix-waveform.md) brought the full overview forward when the saved waveform was ready at selection. The first queue callback took longer in all four highlighted pairs. This trial separates the first pending view from the full waveform update.

## Trial

The browser can read the exact saved waveform during the existing highlight interval. A matching load stages the bins for the incoming deck. After the pending waveform mounts, the app queues their publication on the main queue. It checks the load owner again before publication. A replacement or cancelled selection discards the staged update.

The loader can take the staged waveform for the deck cache before the view publishes it. Audio opening and transport have no dependency on the mount callback.

The Mac compares the normal load path, staged publication and immediate publication in the same Release executable. It uses the private 64-minute mix, the saved catalogue and the four-second peer loop. The cue deadline stays 4 ms after selection.

## First loads

Each group used a fresh process for each mode. The Mac reversed the order for the second immediate and second held group. Each process ran one first load and three repeats. The table shows current, staged and immediate times in that order.

| Source reply | First callback (ms) | Full overview draw (ms) | First changed headphone buffer (ms) |
| --- | ---: | ---: | ---: |
| Immediate, first group | 17.57 / 20.58 / 28.58 | 54.67 / 48.91 / 21.97 | 20.49 / 17.25 / 26.89 |
| Held, first group | 28.36 / 25.24 / 31.34 | 42.97 / 36.43 / 23.20 | 28.31 / 28.83 / 36.36 |
| Immediate, reversed order | 16.57 / 27.59 / 32.11 | 54.88 / 56.77 / 23.78 | 21.18 / 27.08 / 34.00 |
| Held, reversed order | 27.06 / 30.94 / 29.12 | 43.42 / 44.00 / 21.33 | 32.01 / 33.31 / 27.86 |

Staged publication fell within 0.03 ms of the first queue callback. The full overview draw started 10.82 to 28.85 ms after that callback. With immediate publication, the full draw started 6.97 to 8.79 ms before it.

In the reversed immediate group, the staged callback took 11.03 ms longer than the current path. The main thread used 10.87 ms more CPU before the callback. The full overview draw happened after that interval. The extra work in the interval remains open.

## Decision

Set aside staged publication. It moved the full draw past the first callback. Three of four first callbacks still took longer than the current path. The worst first headphone buffer rose from 32.01 to 33.31 ms. The worst repeat improved from 29.43 to 26.17 ms.

All 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 12,062,720 peer frames. The stream reported zero read misses, missing frames and I/O errors. Three focused tests passed across seven cases. The iOS SDK syntax check passed.

`TestBuilds/r1351` holds the trial patches, binary digest, replay logs and Canvas timings. The reported freeze, physical A10X response and eight-hour set remain open.
