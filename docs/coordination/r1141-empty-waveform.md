# R1141 · Empty waveform during loading

The pending overview sometimes receives a saved track with progress information before any waveform bins arrive. It drew three empty layers and requested an empty range index. The view now skips that work. It keeps progress shading, the beat grid, the playhead and the time readout. Prepared frequency bands still take precedence. The cache for populated waveforms is unchanged.

## Comparison on the Mac

The private replay used the tablet panel policy in an offscreen Mac window. Each run selected the same two copies of the 64-minute mix ten times. The peer deck played a four-second loop in the offline renderer. The probe counted calls to the fallback drawing code and requests to the waveform index.

| Run | Empty drawings | Empty index requests | Median worst callback gap per load | Worst gap | Worst transport time |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 18 | 18 | 18.82 ms | 21.17 ms | 51.39 ms |
| Skip index for all short partial waveforms | 18 | 0 | 20.05 ms | 21.80 ms | 51.91 ms |
| Skip index for short pending waveforms | 18 | 0 | 18.85 ms | 23.63 ms | 52.38 ms |
| Skip overview only without progress | 18 | 18 | 18.75 ms | 20.26 ms | 48.42 ms |
| Skip empty layers and index, first run | 0 | 0 | 18.52 ms | 22.13 ms | 51.39 ms |
| Skip empty layers and index, repeat | 0 | 0 | 18.39 ms | 21.36 ms | 54.06 ms |

The first experiment also removed the peer's cache. The second retained it but still drew all 143 populated incoming waveforms. The third never met its condition. None of those changes remain in the source.

The first run of the final change had a 50-bin peer opening. The repeat and original both had 74 bins on the peer and 50 on the incoming deck. Both drew the populated incoming waveform 143 times and the peer 64 times. Both requested 44 populated incoming indexes and two peer indexes. The change removes redundant work. The timings show no clear improvement in the worst gap.

The image test checks the progress shading, a beat and the playhead with zero bins. It passed. The comparison preserved all openings and the playing loop. There were no missing frames, read misses or I/O errors. The stream allocation returned to zero.

## Regular Mac checks

All 26 focused tests passed without the probes. All 24 deck images matched the R1126 reference files byte for byte. During 44 selections, the pending view mounted within 9 ms and the preview was ready within 8 ms. The longest interval between main queue callbacks was 38.23 ms. Transport committed within 101.80 ms for new registrations and 87.06 ms for repeat loads. Both groups kept the loop and matched each opening. The offline audio counters stayed clear. See `result.patch`, `result.log` and `verification.log`.

The [earlier profiled stall](r1140-mac-layout-timing.md) remains unexplained. After the device hold, verify both displays, physical touch, time to playable and external audio on the A10X.

The source for the original comparison was `b0f4342b`. The probes, patches, original sources and all trial logs are in `TestBuilds/r1141`. See `before.log`, `after.log`, `pending.log`, `empty.log`, `layers.log`, `layers-repeat.log` and `attempts.log`. The regular Mac run uses the original Mac panel policy without probes.
