# R1357 Profile the first callback after a rapid browser dismissal

The R1356 ranking trial removed a recommendation restart from each highlight. In its rapid tests, the first callback took 5.11 to 8.14 ms longer. This comparison profiles the same executable to identify where that time went. [Rapid-load comparison](r1356-recommendation-highlight.md)

The Mac uses the private 64-minute mix and the four-second peer loop. Each process walks 448 catalogue steps before its first load and three repeats. The replay highlights the song, waits 25 ms after the layout call, then loads it. Music holds the source for 100 ms. The headphone cue falls due 4 ms after selection.

Two Instruments pairs use the current ranking request and the trial. The second pair reverses the order. The capture uses Time Profiler, Thread Activity and the replay signposts. It compares the last 25 ms before selection with the work before and after the pending view mounts.

The test still requires the exact audio opening, full waveform, sections and cues. It compares the playing deck with an independent reference renderer.

## Before and after selection

| Profiled first load | Main CPU in the prior 25 ms | Pending view (ms) | First callback (ms) | Main CPU to callback (ms) | First changed headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current, first pair | 12.29 | 8.37 | 12.63 | 12.62 | 13.54 |
| Trial, first pair | 0.90 | 8.85 | 13.20 | 13.18 | 10.74 |
| Current, reversed pair | 12.24 | 8.07 | 12.49 | 12.46 | 11.33 |
| Trial, reversed pair | 0.49 | 12.01 | 18.15 | 18.13 | 17.87 |

Pending view and callback times start at selection. The headphone buffer starts at the cue deadline. The first callback grew by 0.57 ms and 5.67 ms. Main CPU from the start of the prior window through the callback fell by 10.83 and 6.08 ms.

The current path used 10.35 to 13.37 ms of main CPU in the prior window across its eight loads. The trial used 0.23 to 0.90 ms. The current path had graph flushes in 51 of its 88 prior-window samples and layer commits in 39. Ranking appeared on a worker before both current first loads. The sample interval does not identify the full ranking duration.

Across all 16 profiled loads, all 107 samples between selection and pending mount contained graph work. Core Animation commits appeared in 69 of the 74 samples between mount and the callback. The analysis excludes 0.5 ms at each end of a sampling window. The scheduler recorded at most 0.008 ms of preemption and 0.017 ms blocked in a first callback interval.

Running and interrupted time matched the replay CPU timer within 0.002 ms across all 16 loads. In the reversed first pair, host layout CPU rose from 2.66 to 4.12 ms before the callback. The capture identifies the timing of graph and layer work. It leaves the cause of the added layout work open.

## Direct launcher

The Mac repeated both run orders with the same test helper, executable and settings outside Instruments. The first callback rose from 11.57 to 18.97 ms and from 11.77 to 19.15 ms. The pending view appeared 5.19 and 5.93 ms later. Late headphone buffers rose from two to seven per eight loads.

All 32 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The master matched 7,939,584 peer frames. The stream reported zero read misses, missing frames and I/O errors.

The captures use an offscreen Mac window and software audio buffers. The reported freeze, physical touch response and eight-hour A10X test remain open. `TestBuilds/r1357` holds the executable and fixture digests, traces and scheduler exports. The repository check reported the same ten historical broken links.
