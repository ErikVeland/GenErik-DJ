# Waveform motion during playback

The saved build 414 trace contains 2,394 main thread samples in the waveform surface update. Of these, 2,092 show a Core Animation commit inside the update. During steady playback from 35 to 100 seconds the counts were 1,542 and 1,345. Neither selection showed a surface update in the first 160 ms. This work cannot explain that initial delay.

The display clock now moves a single parent layer. The five strip layers keep their positions until the artwork or layout changes. New images, offsets and positions use the same display transaction. The layers suppress implicit animations during jumps and resizes. The frame rate, crop, tile width and audio clock stay the same.

## Mac evidence

The comparison used the R1121 source and the previous surface update from `e3a7910f`. The local harness supplied the same five strips, image, positions and outer transaction to both versions. It replaced the view with detached layers. One timeline repeated after 3,884 seconds. The other looped every four seconds.

| Accelerated test | Previous | R1121 |
| --- | ---: | ---: |
| Median time for 864,000 updates over four runs | 256.6 ms | 227.5 ms |
| Deck updates for eight hours at 120 Hz | 6,912,000 | 6,912,000 |
| Updates that checked strip layout | 6,912,000 | 64,808 |
| Strip positions checked | 34,560,000 | 34,560,000 |
| Maximum position error in points | < 0.0001 | < 0.0001 |

Both versions kept five layers per deck. Peak memory footprint was 4.69 MB before and 4.77 MB after. The first timing run overlapped compilation. The table uses the second run. The harness does not measure screen delivery, physical input, UIKit or the time to render a complete scene.

All 32 focused Mac tests passed twice. The first shell wrapper failed after the tests completed because it used a reserved variable. The second completed normally. The iOS view passed a syntax check only. The offline audio test loaded two local mixes 240 times with the peer loop active. Initial transport times were 56.5 and 49.5 ms. Repeat loads had a median of 21.6 ms and a maximum of 33.4 ms. Audio counters showed zero read misses, missing frames or I/O errors. Shutdown released the 64 MiB buffer. Neither mix matched the saved opening fingerprint.

Local evidence includes `TestBuilds/r1120/samples.log` and `TestBuilds/r1121` with the harness, both check logs, both timing logs and `mix.log`.

After the hold, compare the same A10X workload with build 418. Check the display at strip changes, loop wraps, rapid seeks and resizes. Record control latency, selection to pending display, time to playable and the worst display gap separately. Confirm audio continuity at the output and repeat with physical input. The eight-hour live test remains open.
