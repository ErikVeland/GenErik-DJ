# R1418 Share the waveform bins with the range index

The range index copied every bin into its own buffer before it built the peak summaries. A long mix could keep both arrays in memory while the deck drew its overview.

The full index now retains the existing bin array and builds only the tree of four-bin summaries. Queries still read the exact bins at the ends of a range. A short detail window keeps only its own bins. The cache charges both the bin array and summary tree against the existing 16 MiB limit.

## Verification

The local Release benchmark uses the 388,443 saved bins from the private R1235 mix. It compares index construction, the overview and three detail views. It also compares every output column across both builds. The ordinary R1235 replay checks first and repeat loads, headphone cue timing and sample equality on the playing deck.

## Index benchmark

Three fresh processes per build each constructed 101 indexes. The benchmark confirmed that the revised index and the track share the same bin buffer. The separate index storage fell from 6,991,992 to 2,330,664 bytes. The cache charge stays about 6.99 MB because the index can keep the bins after a deck unloads the track.

| Index build time | Previous | Shared bins |
| --- | ---: | ---: |
| Slowest first build in the paired runs | 1.14 ms | 0.44 ms |
| Slowest build in the paired runs | 1.14 ms | 0.45 ms |
| Range of process medians | 0.548 to 0.549 ms | 0.335 to 0.338 ms |

All 5,621 output columns matched byte for byte across two overview widths and three detail views. The slowest wide overview query rose from 72 to 84 µs. The 920-column overview query peaked at 73 and 71 µs. These measurements time the index and column query in isolation.

Eleven focused Release cases passed. They include the range queries, signed extrema, window boundaries, cache trimming, pixel rendering and the native handoff. The iOS SDK syntax check passed.

## Private playback replay

Each Mac process walks 448 catalogue steps and loads the mix once before three repeats. Music replies immediately. The other deck holds a four-second loop. The cue falls due 4 ms after selection or 5 ms after the deck request. The 512-frame software buffers and the 16.67 ms limit apply.

The table gives the worst times across both run orders, including two extra partly open selection pairs. Headphone times start at the cue deadline.

| Browser and cue | Index | First full waveform | Repeat full waveform | First headphone buffer | Repeat headphone buffer | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, after selection | Previous | 77.10 ms | 59.56 ms | 42.84 ms | 48.34 ms | 16/16 |
| Partly open, after selection | Shared bins | 81.53 ms | 60.89 ms | 40.20 ms | 47.15 ms | 16/16 |
| Partly open, after deck request | Previous | 75.46 ms | 59.04 ms | 27.08 ms | 14.28 ms | 2/8 |
| Partly open, after deck request | Shared bins | 77.65 ms | 58.28 ms | 21.15 ms | 16.04 ms | 2/8 |
| Closed, after deck request | Previous | 73.07 ms | 48.82 ms | 33.54 ms | 25.79 ms | 8/8 |
| Closed, after deck request | Shared bins | 63.00 ms | 43.22 ms | 24.75 ms | 20.74 ms | 5/8 |

The first full waveform arrived 0.11 to 5.94 ms later in the four partly open selection pairs. The first headphone buffer arrived sooner in all four. Both closed pairs showed the full waveform sooner. The closed comparisons had three fewer late headphone buffers with the shared bins.

All 64 loads kept the exact opening, 388,443 bins, 168 sections and eight cues. The peer loop matched 15,343,616 stereo frames with zero read misses, missing frames or I/O errors. The longest software render callback gap was 13.32 ms.

Keep the shared bins for the isolated index build time and memory savings. The partly open handoff still misses early cue deadlines. The reported freeze and physical A10X response remain open. `TestBuilds/r1418` holds the source patch, fixture and executable digests, exact column outputs and all replay logs. The repository check found the same ten historical broken links.
