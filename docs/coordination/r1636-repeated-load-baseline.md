# R1636 · Measure the first Cue across repeated loads

Two Mac Release runs each load the authorised 64-minute R1235 mix 48 times. The four-second peer loop plays throughout each run. The native playlist starts partly open in the first process and expanded in the second. Each process walks 448 catalogue steps before its first load.

The test uses the archived executable from `9ccf8b05`, which matches `e212688b` under `Replica`. The mounted Load gesture schedules Cue with a 4 ms delay. Music holds each reply for 100 ms. The renderer uses 512-frame blocks. The response limit stays at 16.67 ms.

## Where Cue misses its deadline

| Measure | Partly open | Expanded |
| --- | ---: | ---: |
| Budget expired before first host layout | 35 of 48 | 9 of 48 |
| Budget expired before the Cue handler | 48 of 48 | 38 of 48 |
| Budget expired before native acceptance | 48 of 48 | 40 of 48 |
| First changed headphone buffer outside budget | 48 of 48 | 47 of 48 |
| Median and maximum time to first changed buffer | 42.70 / 55.34 ms | 34.90 / 46.12 ms |
| Longest display gap during handoff | 54.53 ms | 42.79 ms |

The Cue signal changed before Music replied in all 96 loads. On the slowest Cue, 28.82 of the 29.11 ms before the pending deck mounted was main-thread CPU time. Across all loads, no more than 0.31 ms before mount elapsed off CPU. This measure covers the interval from selection to pending mount.

The only Cue within budget came on expanded load six. It used 7.10 ms of main-thread CPU before pending mount. Native acceptance took 14.33 ms, and the changed buffer arrived at 14.41 ms. On seven other expanded loads, the command arrived within budget and the changed buffer arrived after it.

In the first and last 12 loads, the worst partly open Cue took 55.34 and 54.58 ms. The worst expanded Cue took 43.42 and 46.12 ms. The medians changed from 40.17 to 41.81 ms and from 35.74 to 32.58 ms. The runs did not show a common deterioration over 48 loads. The browser heights ran in one order, so their times do not measure the effect of changing height.

One partly open load reached the headphone signal threshold at 140.52 ms. Its first change arrived at 44.74 ms, and all 23 buffers checked after the fade matched the reference. The reference reached the threshold in the same post-fade block. Keep the first signal change and the threshold as distinct measures. [Cue signal timing](r1331-cue-signal-timing.md)

## Which transaction runs before layout

The archived [R1628 captures](r1628-pre-dismissal-graph.md) show two places where SwiftUI runs. All 224 running samples from release to close include the preparing flag notification. After close, 1,344 of 1,353 running samples before pending mount include a graph flush from `NSHostingView.beginTransaction`. Those samples are outside the synchronous load call. Both list renderers and the run with the Load spring off show the scheduled transaction.

The larger block of work runs in that scheduled transaction. Measure a specific operation there before making another view change. The [verified load path](r1600-verified-load-work.md) provides the control. The 16.67 ms gate must cover the change in the headphone signal as well as handler entry.

## Verification

All 96 loads recovered 388,443 visible waveform bins, 168 sections and eight cues. The authorised peer matched 7,117,824 stereo frames against the independent transport. All 2,278 buffers checked after the fade matched. Both runs recorded zero streaming faults.

Reserved PCM was 96 MiB at every load sample and returned to zero at both shutdowns. This measures native PCM reservations. Process memory, thermal behaviour, physical A10X response, the reported freeze and the eight-hour set remain open.

`TestBuilds/r1636` holds the settings, logs, phase tables and archived stack audit.
