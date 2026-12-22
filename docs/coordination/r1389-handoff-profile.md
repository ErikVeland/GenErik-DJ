# R1389 Profile the deck handoff at a shorter sample interval

[R1388](r1388-live-section-index.md) reduced the CPU cost of section readouts. Its first loads still waited 21.47 ms with the browser partly open and 28.59 ms with it closed before transport received the deck request. This capture checks which main-thread paths use that interval on the same Release executable from `5bdcb1f7`.

Each offline process walks 448 catalogue steps before it loads the private R1235 mix once and repeats the load three times. The peer deck plays its four-second loop. The headphone cue falls due 5 ms after the deck request. The existing 16.67 ms limit and 512-frame software buffers apply.

## SwiftUI template

The SwiftUI template warned that it captured no SwiftUI events. The completed partly open trace still contains running CPU samples at a nominal 100 µs interval and cue signposts. The analysis matches the signposts to the load log and omits 0.5 ms at both ends of each interval.

On main thread 7099678, the first deck-to-transport wait took 34.46 ms. Of 327 running samples, 167 included SwiftUI graph work, 82 included layout calls and 68 included Core Animation commit. A stack can count in more than one group. `cacheWaveform` appeared in 28 first-load samples and zero repeat samples. `refreshPlayback` appeared in 16 first-load samples and 16 to 20 samples on each repeat. There were 65 samples in the app's handoff calls. The capture identified work in each phase of the wait. Attribution to individual views remains open.

The first wait in this capture exceeded the unprofiled R1388 maximum by 12.99 ms. Keep the unprofiled comparison as the responsiveness baseline.

Both replays passed the exact source, 388,443 waveform bins, 168 sections and eight cues checks. The peer loop matched 2,036,736 stereo frames. There were no read misses, missing frames or I/O errors. The closed-browser replay passed before Instruments stopped while saving its trace. Low local disk space prevented a usable export of that capture. The compressed raw data is retained with its verified digest.

In one closed repeat, the native cue was accepted at 15.73 ms. The output first changed at 16.42 ms and crossed the audible threshold at 112.43 ms. The recorded reference crossed at 16.42 ms. These are separate measures. The cause of the interval between the first change and the audible threshold remains open.

## Time Profiler repeat

Time Profiler captured one process in each browser position at a nominal 1 ms interval. Both first pending views mounted at about 21.2 ms. The extra time in the partly open run followed that mount. Nine of 13 running samples in that interval included a Core Animation commit and four included host layout. With the browser closed, all four samples included a commit and three included host layout.

| First load measure | Browser closed | Browser partly open |
| --- | ---: | ---: |
| Selection to pending mount | 21.27 ms | 21.21 ms |
| Pending mount to first callback | 5.85 ms | 14.53 ms |
| Deck request to transport request | 22.88 ms | 20.30 ms |
| Main thread ID | 7112749 | 7115564 |

The deck-to-transport wait contained graph or layer work in 59 of 59 closed samples and 49 of 50 partly open samples across the eight loads. The lighter trace found no samples in `cacheWaveform` or `refreshPlayback` in that interval. The fast trace gives locations to check. The lighter trace supports the graph and layer attribution in both browser positions.

All eight loads kept the exact waveform, sections and cues. The peer loop matched another 1,910,784 stereo frames. Both first cues missed 16.67 ms. All six repeats met it. On all eight loads, the first signal change and the audible threshold occurred in the same buffer. The 112.43 ms result did not recur in these captures.

## Evidence and remaining work

`TestBuilds/r1389` holds the executable and fixture digests, traces, phase summaries and replay logs. It preserves the interrupted save, the resource lookup failure and the successful repeats. The local trace export succeeded after deduplication of verified build copies. The second SwiftUI trace payload stayed local.

The open layout work is to identify the deck or layer that adds work between pending mount and the callback when the browser is partly open. The wait between the deck and transport requests also persists with the browser closed. The reported 13-second freeze and physical A10X acceptance remain open.
