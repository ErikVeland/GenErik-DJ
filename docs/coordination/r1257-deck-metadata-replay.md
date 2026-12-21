# R1257 · Test deck metadata without waveform cache updates

The deck layout and title header use the loaded track for its labels, artwork source and control availability. They also observe the waveform cache through that read. The trial used the same track metadata without observing waveform cache updates. The waveforms continued to use the cache. The header still showed the pending title and switched to the loaded track at the same point in the load.

The Mac replay used the private 64-minute mix and the four-second loop on deck B. Each process made one first load and seven repeats. The comparison used scheduled layout, both browser states and both version orders. The two source settings replied immediately or held the source for 100 ms.

## Immediate source

| Measure | Current code | Trial |
| --- | ---: | ---: |
| Worst first queue gap through transport commit | 17.40 ms | 18.69 ms |
| Worst first queue gap through saved writes | 22.78 ms | 20.99 ms |
| Worst repeat gap through saved writes | 16.49 ms | 17.45 ms |
| Repeat gaps over 16.67 ms through saved writes | 0 of 28 | 3 of 28 |
| Worst simulated cue response | 13.56 ms | 18.24 ms |

The first wait from the load request to the transport request grew in all four pairs. The median rose from 17.25 to 17.61 ms. On the slowest cue, the trial spent 18.60 ms of main-thread CPU time in a queue gap that began at selection. The cue reached the display observer about 22.18 ms after selection. The load request followed at 26.68 ms. This delay occurred before the header handoff.

## Held source

| Measure | Current code | Trial |
| --- | ---: | ---: |
| Median first queue gap through transport commit | 17.31 ms | 24.69 ms |
| Worst first queue gap through transport commit | 28.61 ms | 25.55 ms |
| Worst first queue gap through saved writes | 61.08 ms | 25.55 ms |
| Repeat gaps over 16.67 ms before the source reply | 12 of 28 | 13 of 28 |
| Repeat gaps over 16.67 ms through saved writes | 16 of 28 | 16 of 28 |
| Worst simulated cue response | 16.83 ms | 17.06 ms |

Three of four trial pairs had a longer first gap through transport commit. Those three trial gaps began 104.35 to 104.88 ms after selection. The source had replied. The audio opening then returned and transport was requested near the end of each gap. The wait from load request to transport changed by less than 0.46 ms in those pairs. The fourth control had a similar gap before transport and a separate 61.08 ms gap after commit. Its main thread used 31.91 ms of CPU in the later gap. Both gaps remain in the comparison.

## Keep the current header

The longer held first gaps and the late cue rule out this version. The app uses its original deck metadata read.

All 128 loads kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Each process released its stream reservations at shutdown. The Mac test used simulated input and an offscreen window. The reported 13-second freeze and the physical A10X acceptance checks remain open.

`TestBuilds/r1257` holds the patches, binary digests, settings and paired logs. The sandboxed runs failed to open the mix and an import fixture. With local media access, both binaries passed the browser dismissal and waveform hydration checks. The trial observation test also passed. Hydration notified waveform readers while the metadata observer stayed quiet. Renaming the track notified the metadata observer.
