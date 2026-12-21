# R1281 · Count pending waveform updates during the transport handoff

The longest held-source gap in the browser dismissal trial began after the source replied. The pending detail waveform stays visible while the app updates the header and queues transport. The trial applied the overview's existing equality check to the pending detail waveform. It checked whether stable drawing inputs could skip a view update. [R1280](r1280-browser-dismissal-observation.md)

## Private mix replay

The Mac loaded the saved 64-minute mix from the expanded browser. The other deck played the four-second loop. A test switch selected the drawing path in the same executable. The test alternated which path ran first. The first load in each process could use the warm Mac file cache.

The source held its reply for 100 ms in four pairs. Each path ran four first loads and 60 repeats. The cue deadlines rotated through 106, 109, 112 and 115 ms after selection. With immediate replies, each path ran two first loads and 14 repeats. The cues were due 4 ms after selection.

| Mac measure | Control | Trial |
| --- | ---: | ---: |
| Pending detail view evaluations per load | 1 | 1 |
| Worst held first queue gap through writes | 24.69 ms | 25.99 ms |
| Held repeat gaps over 16.67 ms through writes | 36/60 | 47/60 |
| Held cues over 16.67 ms | 0/64 | 1/64 |
| Worst immediate first queue gap through writes | 21.65 ms | 25.01 ms |
| Worst immediate first selection to transport commit | 46.13 ms | 51.50 ms |

Sixteen preliminary loads also evaluated the pending detail body once per load. Their worst cues improved in both run orders. In the larger comparison, the first queue gap increased in all six pairs. The worst held repeat gap fell from 20.11 to 19.57 ms, while more repeats exceeded 16.67 ms. The one late held cue took 16.69 ms.

The 25.99 ms held gap began at 103.98 ms. The main thread used 23.85 ms of CPU during that interval. The opening returned at about 109 ms. The deck requested the load at 112.73 ms and the transport task started at 130.13 ms. Check the layout and layer updates during that handoff.

All 176 loads kept the opening identity, peer loop, full waveform, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. Each run released its stream reservations.

## Decision

Revert the equality wrapper. It removed no body evaluations and increased first-load gaps. Four focused Mac tests passed on the restored R1280 executable. They covered opening waveform bins, overview continuity, pending hotcue height and outgoing touch rejection.

The Mac test used simulated input in an offscreen window. The repository check reported the existing ten broken links in the historical TDJ1 references. The reported 13-second freeze and the eight-hour A10X acceptance remain open.

`TestBuilds/r1281` holds the trial patches, binary and fixture digests, preliminary and paired logs, and restored-source checks.
