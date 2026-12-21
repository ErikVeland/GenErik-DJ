# R1274 · Test the retained browser at the closed stop

The tablet keeps the browser mounted at its last open size during playback. The trial made the clipped browser transparent at the closed stop. The gesture, layout and accessibility gates used their existing rules.

The hosted render check verified both deck headers after dismissal. It also checked that the search prompt disappeared at the closed stop and reappeared when the browser reopened. The peer deck kept its playback phase, generation and source frame.

## Mac replay

The Mac used the private 64-minute mix with the four-second peer loop. Both versions ran first once with the browser closed and once with it expanded. Each process made one first load and seven repeats. The scheduled cue fell due about 4 ms after selection, including the runs with a 100 ms source delay.

| Measure | Immediate control | Immediate trial | Held control | Held trial |
| --- | ---: | ---: | ---: | ---: |
| Worst first callback | 11.91 ms | 15.56 ms | 16.41 ms | 11.53 ms |
| Worst repeat callback | 17.61 ms | 17.86 ms | 19.28 ms | 20.05 ms |
| Worst queue gap through writes | 23.00 ms | 23.50 ms | 26.69 ms | 25.54 ms |
| Worst cue response | 14.83 ms | 15.34 ms | 16.74 ms | 17.27 ms |

Three of four immediate first loads took longer to reach the first callback. On the slower expanded pair, main thread CPU rose from 11.83 to 15.44 ms. The host layout calls before that callback used 1.45 and 1.59 ms respectively. These measurements leave most of the extra CPU outside the host layout calls.

The two expanded held pairs disagreed on the worst repeat callback. Both versions recorded one late cue with a held reply. All 128 timed loads kept the peer loop, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

### Highlighted song route

The Mac repeated the held reply with the expanded browser and a highlighted song. Both versions ran first once. Across the 32 loads, all file openings and peer loop checks passed. On repeats, the median time to the first callback rose from 18.86 to 19.43 ms. Late cues rose from 5/14 to 8/14. The worst response fell from 18.52 to 18.01 ms.

All six focused tests passed with the trial. Six cold overview jumps matched 387,072 stereo master frames against the peer loop control. The restored app passed three focused checks for browser dismissal, highlight clearing and the playing peer.

Keep the existing browser rendering. Making the clipped browser transparent gave mixed callback timing and more late cues on the highlighted route.

## Isolate the highlight

After restoration, the Mac ran 64 more loads on one binary. Every load used the expanded browser, a 100 ms source delay and the direct Music load path. The runs changed only whether the selected recording had a highlight when the load started. Both conditions ran first once.

| Repeat measure | Clear selection | Highlighted selection |
| --- | ---: | ---: |
| Median main thread CPU to first callback | 17.21 ms | 17.96 ms |
| Worst first callback | 20.59 ms | 20.46 ms |
| Queue gaps over 16.67 ms before reply | 20/30 | 25/30 |
| Median cue response | 14.42 ms | 15.28 ms |

Repeat cues over 16.67 ms rose from 4/30 to 5/30. The median first callback took longer with a highlight in both run orders. In these direct loads, the app cleared the highlight when it dismissed the browser. The timing comparison isolates the highlight state. The view work behind the increase remains open.

All 224 timed loads in this investigation kept the peer loop and reported zero audio read misses. The Mac used synthetic input in an offscreen window. The reported 13-second freeze and the eight-hour A10X set remain open. The iPad hold continues.

`TestBuilds/r1274` holds the trial patch, fixture and binary digests, and timing logs. The first highlighted-row launcher had an old path. The corrected launcher completed all four runs.
