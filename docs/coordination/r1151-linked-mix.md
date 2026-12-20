# R1151 · Keep the opening visible during the first waveform read

The first deck load lost its preview. The decoder had 50 bins ready after 8 ms. The transport committed after 46 ms. At 182 ms the drawing view still had zero bins. The next 119 selections had the full 388,443 bins.

## Why the opening disappeared

The pending view showed the decoder's opening. The loaded view then read the saved track. The saved track had a reference to the full waveform and no bins in memory. Passing the opening to the file reader would skip the full read because the reader treats a nonempty waveform as ready.

The deck and stripe now use a display copy tied to the current load. They can use the opening after the direct or linked Music identity matches. The full waveform takes precedence as soon as it arrives. The display copy cannot replace the saved analysis or enter the full waveform cache.

## Matched Music sources

The Mac used the [saved catalogue and workspace](r1142-library-replay.md). Both Music IDs for the 64-minute mix pointed to one saved track. A private test fixture used the two saved logical URLs to reproduce the revision IDs from build 418. It opened local files only. The file opening, sample rate and playback length had to match. The full waveform came from the separate verified preparation of 171,303,025 frames. Playback used 171,300,286 frames. The peer played Calling Africa with a four-second loop.

Each run used the tablet panel policy and [scheduled cues](r1147-cue-response.md). In the first comparison, 120 selections with the change showed 50 bins on the first read and all bins on the other 119 reads. The worst cue response rose from 25.55 to 36.09 ms. The first layout also took longer. Other Mac work differed between runs.

## Idle comparison

With analysis idle, one executable ran four groups of 30 selections. The first and last groups disabled the handoff. The middle groups enabled it. All cues reached SwiftUI before transport commit. All groups kept the peer loop and released the stream buffers. The offline stream reported zero missing frames, read misses and I/O errors.

| Mac measure in ms | Handoff disabled | Handoff enabled |
| --- | ---: | ---: |
| Median first layout | 19.63 | 19.64 |
| Worst pending mount | 16 | 18 |
| Median scheduled cue to SwiftUI | 28.01 | 28.24 |
| Worst scheduled cue to SwiftUI | 31.36 | 36.97 |
| Worst callback gap through commit | 28.65 | 33.56 |
| Worst interval ending after commit | 17.13 | 18.38 |
| Worst transport commit | 53.62 | 59.56 |
| First full waveform, run 1 | 244.99 | 543.16 |
| First full waveform, run 2 | 296.86 | 459.63 |

The first check had zero bins in both controls and 50 bins in both changed runs. The later 29 checks in each run had the full waveform. The first full read took longer in both changed runs. Check whether the loaded deck repeats work from the pending view. The largest gap began at selection in 119 of 120 loads.

The model tests failed on the missing opening and its duration before the change. All 11 focused tests passed after removing the private fixture. The Mac measurements do not establish physical touch latency, display gaps or audible output. Repeat on the A10X after the hold.

See `TestBuilds/r1151` for the base revision, per-run patches, fixture scripts, `first-failure.log`, `restored-checks.log`, `hydrate.log`, `linked120.txt`, `preview120.txt`, `cold-comparison.txt`, `BaseCombined.txt` and `WithCombined.txt`. The private source substitutions applied only to the replay.
