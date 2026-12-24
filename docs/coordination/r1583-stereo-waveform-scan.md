# R1583 · Read stereo channels directly during waveform preparation

[R1582](r1582-first-export-preparation.md) found the waveform decoder took about 2.1 seconds on a first Music export. Its channel-power scan accounted for 389 of 934 decode samples.

The stereo waveform pass now reads the left and right buffers directly to calculate their power and the power of the downmix. It uses the existing downmix threshold and checks for non-finite samples. If the downmix cancels most of the signal, the scan selects the louder channel. It selects the left channel when the powers match. This scan applies to waveform-only decoding of stereo recordings.

## First export replay

Both run orders use the authorised 64-minute R1235 mix. Each process starts without a registration for the incoming recording. The Mac probe measures the first load under the same conditions as [R1582](r1582-first-export-preparation.md).

| Run order | Waveform decoder, control to revised | Export release to Ready, control to revised |
| --- | ---: | ---: |
| Control first | 2,097.62 to 1,865.92 ms | 3,910.03 to 3,687.80 ms |
| Revised first | 2,138.20 to 1,878.24 ms | 3,933.57 to 3,667.45 ms |

Ready moved forward by 222 to 266 ms. Each run reopened the load event and all 388,437 saved bins. The four bin arrays matched byte for byte after export. The peer matched 1,048,576 stereo frames against an independent stream.

## Verification

Five Mac Release tests passed across 16 cases. They cover in-phase and phase-opposed channels, silence, a partial final buffer, early cancellation, waveform persistence and exact source verification. The iOS SDK parsed the changed Swift source.

Eight mounted loads with held and immediate replies restored 388,443 saved waveform bins, 168 sections and eight cues. The peer matched another 2,149,376 stereo frames with zero stream faults. The changed headphone buffers took 39.87 to 53.84 ms. All eight exceeded 16.67 ms.

`TestBuilds/r1583` holds the tested source patch, binary digests, waveform comparisons, replay settings and raw logs. Physical A10X response, the reported freeze and the eight-hour set remain open.
