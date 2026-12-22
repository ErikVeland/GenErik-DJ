# R1378 Keep cached waveforms with their Music recording

[R1377](r1377-native-waveform-index.md) checks the opening audio before the renderer reuses an index. The saved waveform file and the live deck cache also need to follow the recording. Music can keep a library ID and source revision when the file changes.

The storage test saves Music waveforms after two replacements of the same size. Both files keep the same modification date and source revision. The test reopens the earlier recording after the newer waveform saves. The deck test loads a replacement while the other deck still plays the earlier recording. It checks the peer waveform bins and the notification that redraws them.

The baseline used one filename for both recordings. The newer waveform replaced the earlier data on disk. In both live cases, the playing deck lost its full waveform and received a loading update.

The Music refresh configuration now includes the decoded opening fingerprint. The saved waveform name uses that configuration. The deck uses the recording identity, waveform configuration and saved reference to share reads and cached bins. A deck with the same recording can still share that work. The app discards abandoned reads when a load finishes, fails or ejects.

## Focused Mac checks

The baseline reported two storage failures and three failures in each live deck case. The revised code passed all 14 focused tests across 22 cases. The earlier waveform reopened with its own bins. Both live deck cases kept the earlier bins and reported zero peer waveform or loading notifications.

The checks also covered saved previews, failure recovery, colour waveforms, section ownership and queued playback. The iOS SDK parsed the two changed application files.

## Private mix replay

Both versions loaded the private R1235 64-minute mix. The other deck played a four-second loop. Each process walked 448 catalogue steps, then made one first load and three repeats. The browser started closed or dismissed at selection. Headphone cues fell due 4 or 36 ms after selection. The response limit remained 16.67 ms.

| Cue due after selection | Late cues, baseline | Late cues, revised | Worst response, baseline | Worst response, revised |
| --- | ---: | ---: | ---: | ---: |
| Browser closed, 4 ms | 8/8 | 8/8 | 32.85 ms | 29.52 ms |
| Dismissal, 4 ms | 4/4 | 4/4 | 30.46 ms | 29.29 ms |
| Dismissal, 36 ms | 2/8 | 3/8 | 29.27 ms | 30.17 ms |

The first full waveform took 1.25 and 4.48 ms longer in the two closed-browser pairs. It arrived sooner in the three dismissal pairs. The extra late cue at 36 ms occurred in the first run order. Both builds had one late cue in the reverse order.

All 40 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 9,528,832 stereo frames against the independent render. Both versions reported zero read misses, missing frames and I/O errors. Peak sampled PCM was 96 MiB.

Keep the cache changes for waveform correctness. The headphone cue deadline, reported freeze, physical A10X response and eight-hour acceptance remain open.

The evidence folder `TestBuilds/r1378` holds the baseline failures, source patches, binary digests, settings and replay logs.
