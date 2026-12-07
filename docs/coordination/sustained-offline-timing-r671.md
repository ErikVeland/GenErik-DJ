# Sustained offline timing

## Causes

The previous 100-second check reached the control deadline 21.473 ms after its scheduled time in batch 4,146. The timer event was 20.148 ms late. Control work took 0.471 ms. The CPU-only analysis job reached the end of the control window without a completion. The older runner waited for background cancellation before it finished recording.

The native 128-frame tests ran on a normal host thread. In one run, the longest render took 3.811 ms elapsed and 1.401 ms on the render thread. Five elapsed-time misses exceeded the 2.667 ms budget. Zero render-thread CPU times exceeded that budget.

## Changes

The paced native runner requests a Mach time-constraint policy and waits for absolute render deadlines. The policy applies only to the test thread. The runner keeps both the elapsed-time and CPU-time measurements. It still fails if a render exceeds its elapsed-time budget.

The Release host validator runs controls directly in the main timer event. It reserves 2 ms of preemptible CPU time per 20 ms on its control thread. Standard scheduling and the async timer remain available for diagnosis. The control deadline remains 20 ms. The production callback limit remains 10.667 ms at 512 frames and 48 kHz.

The validator prepares its fixture before playback. The host validator runs full analysis and search at utility priority during playback. On supported Macs the analyser uses the existing Neural Engine model. The original background priority and CPU-only paths remain available for comparison. The report records the requested and effective compute units, stage time, and cancellation result. The default host profile uses a 16-second analysis fixture so the analysis workload can stay constant as the streaming fixture grows. The full-source mode retains the earlier long analysis workload. The recorder finishes before the validator waits for background cancellation. Song search skips playlist lookup tables and checks for cancellation during filtering and sorting.

Key Lock reuses the vectorised read path for contiguous resident audio. Its input loop skips the remainder calculation when the offset is already in bounds. The replay checksum matched for all 8,640,000 master and cue samples before and after the change.

## Offline verification

The 45-second native tests used 128-frame buffers at 48 kHz and scratch traffic. Both ran 16,875 blocks and processed 42,704 commands. Both reported zero deadline misses, rejected commands, invalid samples, and clock errors.

| Native workload | Wall maximum | CPU maximum | Deadline misses |
| --- | ---: | ---: | ---: |
| Two CPU workers | 1.755 ms | 1.754 ms | 0 |
| No CPU workers | 2.325 ms | 2.325 ms | 0 |

The streaming and transition checks also passed, including cold recall, scratch release, Key Lock reset and backing storage failures. All checks ran on the Mac host.

The timed profiles used the frozen application source at `602334bd1` with the committed SDK cast at `c59ef514b` and Key Lock change at `f4902f905`. Each Release run checks its input and binary hashes.

The final 100-second Release run passed with the original 241-second analysis source. The build and run manifests agree. Audio met all 9,413 callback deadlines. The slowest callback took 2.841 ms of the 10.667 ms budget. There were no timestamp gaps or missing source frames.

All 5,000 control batches met the 20 ms limit. The longest completion took 3.023 ms. The analyser completed 18 full imports with zero failures. The search worker completed 10 projections over the 115,219-track catalogue.

Streaming read 78,512,128 bytes through a 67,108,864-byte PCM pool. The recorder and WAV both had 4,814,848 frames. There were zero dropped frames or rejected commands.

The run outputs and prior failures are in `TestBuilds/sustained-timing-2026-12-08/`.
