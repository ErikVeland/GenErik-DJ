# R1138 · Waveform margins during a load

The waveform at the start of a file has an empty left margin. The old path drew both edges across that margin. The new path keeps one zero point beside each outer hit. It preserves the original slopes, every interior gap and every nonzero height. A silent band needs no path.

At 2,732 columns the median time to build a path with an empty first half fell from 35.52 to 15.89 µs. For a silent band it fell from 36.25 to 0.92 µs. A dense band took 35.59 and 34.90 µs respectively. The paired Mac test compared 128 raster outputs. All matched. All 24 deck images matched the R1126 reference files byte for byte.

The first test run reported eight failures in the coordinate checks. The reference pixels matched. A separate vertex check confirmed both limits at all four scales. The test now compares two `CGFloat` values directly with no tolerance.

## Mac replay

The Mac selected the same 64-minute recording with a loop running on the other deck. Each run used a new registration for the first two selections and reused it on subsequent selections. The test forces layout and uses an 8 ms main queue timer.

| Run | Loads | Median worst gap per load | Worst gap | Median time to transport commit | Worst time to transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| [R1137](r1137-response.md) | 44 | 39.62 ms | 44.33 ms | 90.30 ms | 109.93 ms |
| R1138 | 44 | 37.66 ms | 41.65 ms | 81.33 ms | 99.12 ms |
| R1138 extended | 240 | 36.62 ms | 43.66 ms | 78.54 ms | 102.38 ms |

In the extended run the pending view mounted within 10 ms. The decoder was ready within 1 ms. The preview was ready within 9 ms. Return to the main actor took up to another 36 ms. The three largest callback gaps started at selection. The first two transport commits took at most 102.38 ms. The 238 repeat loads took at most 91.72 ms.

All 23 focused tests passed. Every opening matched and the peer loop stayed intact. The offline stream reported zero missing frames, read misses and I/O errors. The 64 MiB allocation returned to zero. The first and last 30 repeat loads had median transport times of 79.61 and 74.89 ms.

## Separate profile

An initial attempt to sample the Mac test process missed the helper. That run completed 44 loads without a profile. Its worst callback gap was 40.76 ms. The next run attached the sampler for 15 seconds. **The second selection stalled for 1,739.21 ms.** Reading finished at 14 ms. The preview finished at 1,666 ms and the pending view mounted at 1,668 ms. Registration only started at 1,739 ms. Transport committed at 1,886.10 ms. Both the worker and the main actor took longer than usual. This differs from the earlier delay during registration. The offline audio checks passed despite the response failure.

The mirrored waveform appeared in 414 of 4,994 main thread samples, compared with 914 of 5,341 before this change. These samples cover the whole interval. They cannot locate the pause. Compare clock times at profiler attachment and main thread CPU time during layout before attributing the stall.

The measurements include other work on the Mac. They cannot isolate the whole timing difference to this change or establish physical response. After the hold, measure both A10X displays, touch response, time to playable and external sound during the same load.

See `TestBuilds/r1138/stress-source.txt`, `stress.patch`, `stress.log`, `stress-rss.txt`, `report.log`, `paths.log`, `check.log`, `edge.log`, `render.log`, `sampled.log`, `trace.log`, `trace.sample` and `trace-result.log`.
