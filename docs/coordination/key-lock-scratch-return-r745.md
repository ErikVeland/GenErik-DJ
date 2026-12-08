# Key Lock timing on simultaneous scratch return

The native trace found two cold Key Lock rebuilds in one callback when both decks returned from scratch. Precomputed phase rotations, direct identity-bin reads and contiguous PCM staging reduced that work. The cost optimisations reproduced the baseline stress PCM checksum. They still missed deadlines in repeated paced runs.

The transport now admits one scratch-return rebuild at a time in callbacks of 128 frames or fewer. Both playheads continue at their normal rate. The waiting deck plays the current source for the short callback and blends back into Key Lock. This changes the pitch-correction handoff for simultaneous returns. The benchmark does not establish paired scratch-return sound fidelity.

## Zero-worker stress

Source `cc21f6aa5` passed three consecutive paced runs. Each run used 45 seconds, 128 frames at 48 kHz, two decks, six FX slots and scratch traffic. Each processed 16,875 callbacks and 42,704 commands.

| Run | Longest callback | Deadline misses |
| --- | ---: | ---: |
| 1 | 2.322 ms | 0 |
| 2 | 2.313 ms | 0 |
| 3 | 2.433 ms | 0 |

The deadline was 2.667 ms. All three runs reported zero rejected commands, queue exhaustion, invalid samples and clock errors. Native transport transitions passed at 44.1, 48 and 96 kHz. Logs and earlier failures remain in `TestBuilds/r745/`. No device testing ran.

## Weighted TDJ1 benchmark

The final run used TDJ1 1.6.8.67 and the original workflow weights. All 30 selected Swift tests and nine benchmark probes completed. The score confirms 38.60 match points, 14.20 difference points and 47.20 unverified points. The 38.60% to 85.80% interval includes the 72.95% baseline. The classifications remain as recorded in [R742](fidelity-benchmark-r742.md).

Earlier host runs include a waveform analysis stall and a failed stripe-pinch case. The final serial run passed. Paired sustained TDJ1 audio and device acceptance remain open.
