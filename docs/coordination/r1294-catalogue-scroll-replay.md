# R1294 · Measure row updates after browsing the Music catalogue

The saved A10X profiles show SwiftUI cancelling observations during a freeze. The 512-load Mac replay repeated one recording. This replay adds catalogue browsing before the first mix load to check whether offscreen song rows still respond to a change in selection. [A10X stack audit](r1267-observation-stack-audit.md), [Sustained Mac replay](r1260-sustained-mac-replay.md)

The Mac opens the real R1235 catalogue in the expanded browser with the four-second loop playing on the peer deck. Both modes use the same replay executable and render one 512-frame offline block per step. The scroll mode advances by four fifths of the viewport at each step, then returns to the original offset. The stationary mode stays at that offset. Both highlight the same 64-minute mix and use the detail pane's load command. Four pairs alternate process order across immediate and 100 ms source replies. Each process makes one first load and three repeats.

## Rows and queue timing

| Browse condition | Distinct row backgrounds during browsing | On highlight | During the first load |
| --- | ---: | ---: | ---: |
| Stationary | 10 | 10 | 10 |
| 16 scroll steps | 138 | 138 | 138 |
| 448 scroll steps | 3,594 | 148 | 140 |

Each of the four long scroll runs reached the same offset, 207,872 points from the top. All returned to zero before highlighting the mix. Scrolling kept more offscreen row backgrounds eligible for selection updates. The long walk visited 26 times as many rows as the short walk. The later highlight reevaluated only ten more backgrounds. This Mac workload shows a retained group of rows after scrolling.

| Worst time in the 448-step runs | Stationary | After scrolling |
| --- | ---: | ---: |
| Queue gap during browsing | 9.34 ms | 46.95 ms |
| Held source, first queue gap through saved writes | 23.08 ms | 25.27 ms |
| Held source, repeat queue gap through saved writes | 17.57 ms | 21.67 ms |
| Held source, first cue response | 7.87 ms | 9.95 ms |
| Immediate source, first queue gap through saved writes | 20.93 ms | 23.22 ms |
| Immediate source, first cue response | 21.28 ms | 24.16 ms |

All held and repeat cues met 16.67 ms. With immediate replies, two stationary first cues and one scrolled first cue exceeded it. The first queue gap grew in all four pairs. The kernel footprint fell from its startup value in both modes. At the end of browsing, the scrolled processes had a 51.89 to 55.06 MiB larger footprint than their paired stationary process. These are two snapshots at different elapsed times. Scrolling took about 16.1 seconds. The stationary wait took about 7.7 seconds.

All 32 paired loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Two short runs checked 32 further loads. Three focused Mac tests passed for selection and queue interval reporting.

## Time Profiler

A separate held-source pair reproduced the row counts under sampling. The stationary capture found Observation cancellation in seven of 2,444 running main-thread samples. The scroll capture found it in 11 of 13,102. Both captured zero instances of the full A10X watchdog stack with set copy, set removal and both Observation cancellation frames. The counts cover the full Mac captures, including browsing and loading.

The opt-in replay uses a debug hook on macOS to count row body evaluations. The reported freeze, iPad row retention, physical touch response and eight-hour A10X set remain open. `TestBuilds/r1294` holds the fixture and binary digests, run settings, phase timings, profiles and row counts.
