# R1614 · Verify the browser dismissal trace before changing the preview

The [R1608 SwiftUI recording](r1608-load-trial-evidence.md) made the pending waveform setter look expensive. The archived call addresses point to a single assignment in `beginNativeMusicLoad`. That assignment publishes the prepared preview for the current selection.

Of the 46 samples through that setter, 45 ran inside `SwiftUITracingSupport` to format an observation key path. The other sample was a `Track` copy on the expanded path. The new Time Profiler recordings found zero samples in this setter and zero in key path formatting.

## Comparison on the same executable

Both trace templates used the Release executable from `a39cafcd`. Each recording loaded the authorised 64-minute R1235 mix four times with the peer playing its four-second loop. Each used the same playlist, a 100 ms Music reply hold and 512-frame audio blocks.

| Browser | Template | Synchronous dismissal | Close return to first layout | SwiftUI graph samples | Key path formatting samples |
| --- | --- | ---: | ---: | ---: | ---: |
| Partly open | SwiftUI | 3.81–4.68 ms | 17.84–21.11 ms | 720 / 744 | 83 / 744 |
| Expanded | SwiftUI | 3.75–4.99 ms | 10.15–15.35 ms | 473 / 492 | 21 / 492 |
| Partly open | Time Profiler | 0.09–0.10 ms | 20.58–23.89 ms | 85 / 86 | 0 / 86 |
| Expanded | Time Profiler | 0.08–0.09 ms | 14.97–16.78 ms | 58 / 62 | 0 / 62 |

The samples cover the interval between dismissal return and first host layout. Each end excludes 0.3 ms. The templates use different sample rates. The stage times come from the load markers.

The synchronous close with Time Profiler takes about the same time as the [unprofiled replay](r1608-load-trial-evidence.md). The wait before layout persists at both heights. Retain the pending waveform publication and use Time Profiler with Cue signposts to attribute that wait.

All eight Time Profiler loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 2,122,240 stereo frames with zero stream faults. The first changed Cue buffer arrived 35.39 to 48.63 ms after the cue was due. All eight exceeded the 16.67 ms limit.

`TestBuilds/r1614` holds the raw recordings, aligned sample checks and replay results. The reported freeze, physical A10X response and eight-hour set remain open.
