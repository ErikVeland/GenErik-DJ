# R1247 · Profile the scheduled load handoff

The [scheduled-layout replay](r1246-scheduled-layout-replay.md) found a 24.24 ms queue gap near the audio return and transport request. This Mac profile put the two request times on the same clock as the main-thread samples.

Each process made one first load and three repeats. The replay used the private 64-minute mix and the four-second loop on deck B. It ran both browser orders with scheduled layout.

| Browser and order | Audio return to load request | Load request to transport request | Main samples with graph or layer work |
| --- | ---: | ---: | ---: |
| Closed first | 6.52 ms | 17.26 ms | 17 of 17 |
| Expanded second | 6.05 ms | 18.01 ms | 16 of 17 |
| Expanded first | 6.79 ms | 17.47 ms | 15 of 17 |
| Closed second | 6.74 ms | 17.50 ms | 17 of 17 |

The counts cover the second interval and exclude 0.5 ms at each endpoint. They count stacks that contain a view graph flush, host layout or Core Animation commit. The 12 repeats took about 7.76 to 10.16 ms between the requests. Graph or layer work appeared in 91 of 94 repeat samples.

The largest first queue gap ran from 16.91 to 41.25 ms after selection. The main thread used 24.17 ms of CPU. The audio returned at 16.94 ms, the load request followed at 23.68 ms and the transport request at 41.18 ms. Of 23 samples inside that queue gap, 13 included a graph flush and ten included a layer commit.

All 16 loads retained the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. These samples describe work in the Mac replay. The 13-second freeze and physical A10X acceptance remain open.

The temporary timing markers stayed in the trace patch. `TestBuilds/r1247` holds the binary digest, traces, aligned stacks and `summary.txt`.
