# R1638 · Check stereo waveform power once per block

The first unregistered Music export decodes the full recording to build its waveform. The stereo scan checks the two channel powers after each block of up to 1,024 frames. The existing cancellation checks still run before each block.

A non-finite sample makes its channel power non-finite. Finite Float32 samples fit in the Double power sums for a full decoder buffer. The scan adds samples in the original order and keeps the same channel choice, including ties.

## Private 64-minute mix

The isolated scan matched all three power sums in all 5,228 decoder buffers. It took 32–35 ms less scan time across four run orders.

The full Mac Release replay used fresh Music export registrations for all seven runs. Both executables used the same interface. The control used the core from `9ccf8b05`, which matches `8d3b0717` under `Replica`. Each run loaded the export while the other deck played a four-second loop. An independent renderer supplied the reference.

The table gives revised minus control in milliseconds. Each row compares adjacent runs. The bracket compares the third revised run with the controls on either side.

| Run order | Waveform decode | Source hash | Full waveform | Ready |
| --- | ---: | ---: | ---: | ---: |
| Control first | −438.00 | +33.85 | −429.21 | −418.99 |
| Revised first | −276.90 | +105.68 | −152.89 | −163.16 |
| Bracket, preceding control | −239.73 | +228.14 | −2.48 | −12.37 |
| Bracket, following control | −321.01 | +92.76 | −227.41 | −227.41 |

Keep the change. Waveform decode took 240–438 ms less in the full replay. Ready arrived 12–419 ms sooner. Each load hashed the source once. The time to hash the source accounted for much of the variation in Ready. All 388,437 saved bins matched byte for byte, including the saved R1584 reference.

## Verification

Eight focused Mac Release tests passed across 22 cases. They cover stereo channel choice, partial bins, cancellation, invalid audio, export integrity, queued Play and peer audio. The invalid audio test checks infinity at the end of a block and NaN in the final partial decoder buffer. The iOS SDK parsed the changed source.

All seven first exports reused their verified source check and removed the temporary export. The load history reopened and the peer matched 1,835,008 stereo frames across seven loop wraps.

Eight mounted loads of the registered mix restored 388,443 visible bins, 168 sections and eight cues. The peer matched 2,125,824 stereo frames with zero stream faults. All 188 headphone buffers checked after the fade matched. Early Cue took 32.84–52.82 ms against the 16.67 ms limit.

`TestBuilds/r1638` holds the tested patch, binary digests, exact waveform digests and replay logs. The first Cue after dismissal, reported freeze and physical A10X acceptance remain open.
