# R1325 Follow the waveform index through a mix load

R1324 skipped index builds when the last caller cancelled. Its real mix replay recorded an extra late first cue with a held Music reply. This check follows the same index key from the pending overview to the loaded overview and detail. It records requests, cancellations, worker start and finish, and the index used by the Canvas.

## R1235 mix handoff

The Mac loaded the private 64-minute mix while the four-second peer loop played. Each process walked 448 catalogue steps before one first load and three repeats. Two processes used the ordinary index queue. Two delayed the first full build while keeping the source immediate or held for 100 ms. The index delay was a diagnostic hold.

| First load | First full index caller | Loaded detail received it from | Index ready relative to transport commit | Cue response |
| --- | --- | --- | ---: | ---: |
| Immediate source | Loaded overview | Same build | −2.33 ms | 18.63 ms |
| Held source | Pending overview | Cache | −92.30 ms | 17.36 ms |
| Immediate source, index held | Loaded overview | Same build | +221.82 ms | 13.76 ms |
| Held source, index held | Pending overview | Same build | +149.13 ms | 16.33 ms |

The ordinary full builds took 0.99 and 1.57 ms. No full index caller cancelled in 16 loads. The pending overview kept its request across the held-source handoff even while the index worker waited. Each process built one full index. Every repeat reused it.

The ordinary first cues fell due 20.33 and 110.30 ms after the index worker finished. Both exceeded 16.67 ms. Holding the index left the loaded views on the opening or earlier preview through those cues.

## Use an index that is already ready

The new drawing path reads a matching index from the existing cache without waiting for it. The drawing uses its existing preview if the cache is busy or the exact index is missing. The background task still prepares the full index and gives the view its own reference. The cache retains the 16 MiB and eight-entry limits.

The Mac compared both draw paths in the same binary. The immediate and held source cases each ran in both orders. Each simulated cue fell due 18 ms after the transport commit.

| Replay measure | Existing draw | Cache lookup |
| --- | ---: | ---: |
| Loaded-view opening draws while the full index was cached | 14 | 0 |
| First cues over 16.67 ms | 4/4 | 3/4 |
| Worst first cue, immediate source | 18.80 ms | 18.71 ms |
| Worst first cue, held source | 17.51 ms | 18.92 ms |
| Worst first queue interval, immediate source | 27.02 ms | 28.54 ms |
| Worst first queue interval, held source | 26.73 ms | 27.47 ms |

All 24 repeat cues met 16.67 ms. All 32 compared loads kept the peer loop, 388,443 visible bins, 168 sections and eight cues. The offline renderer recorded zero streaming misses. A separate worker hold produced six loaded-view opening draws during the first cache miss. The next three loads used the full index on their first draw.

Five focused Release tests checked exact index selection, preview fallback, cache trim and raster pixels. With the trace removed, another eight real mix loads reported zero streaming misses. Their immediate and held first cues took 18.56 and 17.60 ms. The offline audio test matched 1,270,784 stereo frames across two deliberate 13.23-second main actor pauses.

Keep the cached read to avoid the temporary loss of waveform detail. The queue and cue timings still vary between runs. Keep the original freeze and the physical eight-hour set open while the iPad hold is active.

`TestBuilds/r1325` holds the input and binary digests, trace patches, source comparison and results.
