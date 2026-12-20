# R1140 · Selection and layout CPU time

The Mac replay records elapsed time and main thread CPU time separately for selection and the first layout. It also records the uptime at selection and CPU time across the test process. These measurements run only in the offscreen Mac test. An independent Mac process recorded the sampler launch and its own wake times.

Eight runs each selected the same two copies of the 64-minute mix ten times with the peer loop active. Each profile covered five seconds. The first series used no sampler, an early start, a late start and no sampler. The second series used a longer sampling interval, two more start times and no sampler.

| Sampling interval | Loads | Worst main queue gap | Worst layout time | Worst main thread CPU time in layout | Worst transport time |
| --- | ---: | ---: | ---: | ---: | ---: |
| No sampling | 60 | 40.98 ms | 28.59 ms | 28.22 ms | 101.44 ms |
| 10 ms | 20 | 52.03 ms | 35.93 ms | 27.80 ms | 117.43 ms |
| 1 ms | 80 | 92.81 ms | 65.87 ms | 34.01 ms | 229.19 ms |

The unprofiled selection handler took at most 0.39 ms. Median first layout CPU time ranged from 24.61 to 25.63 ms. With sampling every millisecond, elapsed layout time could approach twice its CPU time. The four runs with that setting had peak callback gaps between 90.38 and 92.81 ms. All openings matched. Each run kept the peer loop and released its stream allocation. The offline reader reported no errors, read misses or missing frames.

No run reproduced the [1,739 ms callback gap](r1138-waveform-margins.md) inside a load. One early profile had 2,032 ms between selections two and three. Ordinary runs peaked at 721 ms between selections. The interval includes deliberate waits, reopening the library and offline rendering. The callback timer covers selection through transport commit only. The longer interval cannot establish a display gap or explain the original incident.

Use unprofiled runs to compare response. The Mac window uses the Mac panel animation policy. Verify the live tablet path, both displays, physical controls and external audio on the A10X after the hold.

See `TestBuilds/r1140/source.txt`, `clocks.patch`, `warm.log`, `observe.py`, `second.py`, `read.py`, `summary.txt`, `second-summary.txt`, `intervals.txt` and the logs and samples for each run.
