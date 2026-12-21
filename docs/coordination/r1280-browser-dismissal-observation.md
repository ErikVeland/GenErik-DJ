# R1280 · Limit tablet browser updates during load dismissal

The closed tablet browser keeps its last layout while the playing deck stays visible. The detail header still shows the dismissed song information. The workspace passed the closed-stop flag through the whole browser. A live load changed that flag when it clipped the browser. [R1276](r1276-retained-detail-metadata.md)

The workspace now gives the browser the same panel reference throughout playback. The detail pane checks the closed stop when it has dismissed song information to show. It uses the current selection for the load slider and prep button. The workspace still applies the same clipping and input rules.

## Paired Mac replay

The replay opened the actual song detail drawer and used the same test binary for both modes. It loaded the private 64-minute mix with the four-second loop playing on the other deck. It scheduled a simulated cue 4 ms after selection. The runs alternated which mode went first. The Mac file cache could stay warm between first loads.

The held source waited 100 ms. Each mode ran four first loads and 60 repeats.

| Held-source measure | Control | Trial |
| --- | ---: | ---: |
| Browser body evaluations during loading | 64 | 0 |
| Worst first main queue gap before source reply | 20.91 ms | 18.10 ms |
| Worst repeat main queue gap before source reply | 26.79 ms | 21.18 ms |
| Repeat gaps over 16.67 ms before source reply | 57/60 | 46/60 |
| Simulated cue responses over 16.67 ms | 46/64 | 15/64 |
| Worst repeat cue response | 24.37 ms | 18.74 ms |
| Worst first selection to transport commit | 140.87 ms | 144.46 ms |

The trial removed one workspace browser and one browser body evaluation per load. Each pair had a shorter worst repeat gap before the source replied. Two first cues missed 16.67 ms in each mode. In one pair, the first response rose from 11.88 to 17.08 ms.

The worst first gap through writes fell from 24.92 to 24.69 ms. The trial gap began after the source replied.

With immediate replies, each mode ran two first loads and 14 repeats. Late cues fell from 1 of 16 to 0 of 16. The worst repeat gap through writes fell from 19.81 to 17.87 ms. The worst first cue rose from 12.43 to 14.86 ms. The slowest first selection to transport commit rose from 46.52 to 49.46 ms.

All 160 timed loads kept the song information in the clipped header and cleared the load selection. All kept the source opening identity, peer loop, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors.

## Decision

Keep the scoped observation to shorten repeat cue delay. The final code passed five focused Mac tests without the measurement hooks. Six cold overview jumps matched 386,048 stereo master frames against the peer loop control. Four jumped on the queued bar. Two kept their target after late preparation. The repository check reported the same ten broken links in the historical TDJ1 references.

The Mac replay used an offscreen window and simulated input. The reported 13-second freeze and the eight-hour A10X set remain open.

`TestBuilds/r1280` holds the source patches, fixture and binary digests, paired timings and final checks.
