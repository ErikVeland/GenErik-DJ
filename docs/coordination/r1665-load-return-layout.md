# R1665 · Separate the Load spring cost from the early Cue delay

The [192-load replay](r1647-sustained-mounted-playlist.md) recorded 137,288 AppKit host layouts from selection through write completion. Each load used the authorised R1235 mix and an immediate Music reply. The peer played its four-second emergency loop.

## Where the layout work occurs

| Phase | Layout calls across 192 loads | Median layout CPU per repeat |
| --- | ---: | ---: |
| Selection to Cue handler | 384 | 7.54 ms |
| Cue handler to transport commit | 4,935 | 10.56 ms |
| Transport commit through write completion | 131,969 | 126.45 ms |

96.13% of the layout calls came after transport commit. The early Cue still exceeded 16.67 ms in every load.

The [R1663 full-projection profile](r1663-playlist-chooser-projection.md) also shows repeated layout before a held Music reply. In four expanded loads, 546 layout calls ended between Cue entry and the 100 ms mark. All 1,139 running main-thread samples in those calls were in the window display cycle. The stacks showed no forced replay layout call. SwiftUI graph updates appeared in 1,114 samples.

[R1254](r1254-loading-ring-layer.md) removed a similar layout storm by moving the dock ring animation onto its layer. [R1562](r1562-tablet-load-spring-profile.md) linked the later layout work to the Load knob spring. The two layout passes before Cue still ran with the spring off.

## Check on current main

The saved Mac Release executable matches the current `Replica` source. The test used the normal native playlist and mounted Load slider with a 100 ms Music hold. It ran both browser heights, both run orders and both spring settings with the peer playing. The display-layer timer stayed off.

The spring switch also changes the knob travel during the drag. Use it to attribute the later layout work. The replays use the same loop and preparation, with independent release positions.

| Layout phase across 16 loads per setting | Spring on | Spring off |
| --- | ---: | ---: |
| Calls before Cue entry | 32 | 32 |
| Calls from Cue entry to the held Music reply | 2,432 | 182 |
| Calls after transport commit | 7,575 | 442 |
| Median repeat layout CPU after transport commit | 91.57 ms | 9.43 ms |

Each cell below gives spring-off minus spring-on timing in milliseconds for the first Load and the slowest repeat. The last column measures the longest display callback gap that overlapped transport commit through write completion.

| Browser and run order | First changed Cue buffer | Longest display gap through commit | Full waveform | Transport commit | Display gap after commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, spring on first | −3.63 / +3.80 | −3.31 / +1.59 | +4.12 / +4.68 | +3.28 / +9.37 | −8.06 / −9.30 |
| Partly open, spring off first | −1.35 / −7.56 | −1.33 / −7.27 | +15.52 / +6.80 | +4.60 / +15.83 | −1.81 / −4.62 |
| Expanded, spring off first | +0.85 / −7.85 | +3.52 / +0.71 | +1.28 / −1.28 | +4.28 / +1.37 | −9.70 / −4.68 |
| Expanded, spring on first | −0.20 / +3.66 | +14.06 / +5.96 | −0.48 / +5.03 | −0.59 / +9.66 | −12.27 / −3.09 |

With the spring off, the worst repeat display gap after commit fell by 3.09–9.30 ms in all four comparisons. The slowest repeat transport commit took 1.37–15.83 ms longer in all four. Both partly open pairs also delayed the first and slowest repeat full waveform. Every Cue buffer still exceeded 16.67 ms.

Keep the current release and waveform handoff. A change to the hidden knob return needs to reduce the after-commit gap while preserving the earlier timings, visible feedback and reopen behaviour. The early Cue delay remains a separate target.

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,495,616 stereo frames with zero stream faults. All 776 checked headphone buffers matched after the fade. `TestBuilds/r1665` holds the binary and fixture checks, replay settings, profiles and results. The reported freeze, physical A10X response and eight-hour set remain open.
