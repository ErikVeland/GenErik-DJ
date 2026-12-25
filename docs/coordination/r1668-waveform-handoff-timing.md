# R1668 · Locate the wait after waveform mount

The saved Mac replays used the authorised R1235 mix while the other deck played a four-second loop. The app source at `eca024b5` matches the sources for the [192 immediate loads](r1647-sustained-mounted-playlist.md), [16 held loads with the current spring](r1665-load-return-layout.md) and [thread activity recordings](r1651-render-surface-handoff.md).

## Transport asset timing

The worker finished the transport asset before the full-waveform marker in all 208 loads. The main thread received it after that marker in 207 loads. The immediate first load received it 8.35 ms before the marker. The marker records the view receiving the full waveform data.

| Median on repeat loads | Immediate reply, partly open | Held reply, both heights |
| --- | ---: | ---: |
| Opening worker resume to main-thread receipt | 39.09 ms | 0.24 ms |
| Transport request to full waveform mount | 6.07 ms | 5.65 ms |
| Transport asset preparation | 2.06 ms | 2.02 ms |
| Transport asset completion to main-thread receipt | 10.24 ms | 9.73 ms |
| Full waveform mount to asset receipt | 6.21 ms | 6.10 ms |

The 12 expanded thread activity loads show where the last interval went. After the full-waveform marker, the main thread ran for a median of 5.97 ms and blocked for a median of 0.14 ms. The measured host layouts occupied 3.36–3.75 ms of that interval. The scheduler check omits 0.15 ms at each endpoint.

Core Animation commit appeared in 654 of 688 running samples in that interval. The [large-catalogue control](r1663-playlist-chooser-projection.md) showed the same pattern in 220 of 232 samples. The overview cue flag draw appeared in 75 and 21 samples. A duplicate draw would need evidence that the geometry and cues were the same. The source mounts those flags with the loaded stripe controls. Keep that handoff. [R1303](r1303-overview-cue-order.md) and [R1630](r1630-overview-cue-labels.md) already checked order and label caches. Both increased user-facing delays.

## Keep the gains that held up

The [R1667 layer return](r1667-load-knob-layer.md) reduced layout CPU after commit. In its two expanded first loads with a held reply, the waveform arrived 12.70 and 4.67 ms later after source resolution. The transport request to full mount accounted for 2.87 and 2.77 ms of that increase. Opening result delivery accounted for 8.40 ms in one order and was 0.19 ms faster in the other. Keep the current spring and the [verified waveform strip reuse](r1643-retained-reload-waveform-strips.md).

The main thread took 39.09 ms at the median to receive the opening result in the immediate repeat series. Start with that earlier browser dismissal interval if measuring another change for first Cue. Remove work only when the trace shows a specific repeated operation and the full Load confirms the gain at both browser heights.

## Verification

All 208 ordinary replays restored 388,443 waveform bins, 168 sections and eight cues. The peer matched all 16,035,328 stereo frames with zero stream faults. This report uses saved Mac logs and profiles. The 16.67 ms early Cue gate, physical TDJ1 comparison and eight-hour set remain open.

`TestBuilds/r1668` holds the phase extracts, scripts and input digests.
