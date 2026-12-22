# R1377 Give each Music opening its own waveform index

Music can return new audio with the same source revision. The deck checks the opening audio before it keeps a saved preview. [R1373](r1373-pending-music-waveform.md)

The waveform renderer also needs that distinction. Its index key identifies provisional bin data by the revision, sample rate, frame count and bin count.

The focused Mac check opens two same-length recordings at the same Music path. It holds registration so both displays use the opening bins. The check keeps the size and modification date the same. It verifies the view comparison and the first draw with an earlier index in memory.

The baseline reported three failures. The renderer treated both views as equal. It also assigned the same key to both openings and returned the earlier index for the replacement.

The preview now carries the fingerprint of the decoded opening. The renderer uses it to compare provisional views and to identify their indexes and raster tiles. Once the complete analysis is available, its decoded audio identity governs reuse.

## Focused Mac checks

The replacement drew all its own opening bins while the earlier index was still in memory. The same bins appeared after the renderer cached the replacement. The source then registered and became ready to play.

Eleven focused tests passed across 14 cases. They covered replacement sections, colour bands, raster pixels, opening zoom and exact saved index reuse. The iOS SDK parsed the five changed application files.

## Private mix replay

Both builds loaded the private R1235 64-minute mix. The other deck played a four-second loop. Each process walked 448 catalogue steps before one first load and three repeats. The browser started closed or dismissed at selection. Headphone cues fell due 4 or 36 ms after selection. The response limit stayed at 16.67 ms.

The first implementation added a fingerprint field to every key. Across 56 loads it preserved 388,443 waveform bins, 168 sections and eight cues. The peer audio matched 13,345,792 stereo frames. Both builds reported zero stream faults.

The baseline missed 18 of 28 cue deadlines. The first implementation missed 20 of 28. The first full waveform took 7.28 to 10.08 ms longer in three pairs with the browser closed. Each had a headphone cue due 4 ms after selection. The revision now uses the existing content field for provisional identity. The verified waveform key keeps its original fields and size.

## Revised key results

The first full waveform took 2.41 and 3.82 ms less time in the two closed-browser pairs. The pairs ran in opposite orders. The first full waveform also took less time in both dismissal pairs. Repeat timing varied.

| Cue due after selection | Late cues, baseline | Late cues, revised | Worst response, baseline | Worst response, revised |
| --- | ---: | ---: | ---: | ---: |
| Browser closed, 4 ms | 8/8 | 8/8 | 31.09 ms | 32.99 ms |
| Dismissal, 4 ms | 4/4 | 4/4 | 29.01 ms | 32.42 ms |
| Dismissal, 36 ms | 1/4 | 1/4 | 24.64 ms | 18.90 ms |

All 32 loads kept the exact opening, 388,443 bins, 168 sections and eight cues. The peer loop matched 7,622,144 stereo frames against the independent render. Both versions reported zero read misses, missing frames and I/O errors. Peak sampled PCM stayed at 96 MiB.

Keep the revised key for waveform correctness. The headphone cue deadline, reported freeze, physical A10X response and eight-hour acceptance remain open.

The evidence folder `TestBuilds/r1377` holds the baseline failure, both implementation patches, binary digests, run settings and replay logs.
