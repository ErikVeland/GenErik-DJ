# Exact MP3 matching on the Mac

The [saved 411 audit](r1112-analysis-readback.md) listed 1,574 registered Music entries without deep rhythm analysis. The saved Music URLs identify 1,567 of these as MP3 files. The [first comparison](r1113-shared-analysis.md) found only two in the original seed. The new comparison explains a reproducible cause of misses even when the music sounds the same.

## The 64-minute mix

The app identifies an analysis by the complete preparation file hash, sample rate, channel count and frame count. Playback checks a separate fingerprint from the first half-second.

For the same local mix, the Mac preparation had 171,300,815 frames. The saved iPad preparation had 171,303,025. The MP3 specified 528 priming frames and 2,738 trailing frames. The saved playback opening matched the Mac decode at frame 528. With the leading metadata removed from a private copy, the opening matched at frame 1,056. Starting there and retaining the full saved length reproduced the exact preparation hash. The original files stayed intact.

The offline Mac library and arrangement tools now try this recovery after the usual MP3 attempts fail. They use the packet description and the saved dimensions. They read the actual number of samples returned after a seek. If a decode lacks exactly 529 frames, they can retry twice with an explicit end time. A candidate must match all four identity fields before it can replace the temporary output. No changes apply to the live player or the public approval rules.

## Mac checks on 20 December

Five focused tests passed. Sixteen real MP3s matched, including the 64-minute mix. The tests rejected a different hash and preserved an existing destination. A generated stereo file reproduced an initial short read of 32,736 frames for a request of 32,768. Earlier runs failed on short reads and on variable decoder tails. See `TestBuilds/r1122/recovery1.log` through `recovery6.log` and `timing.log`.

The current analysis tool completed the mix and a short reference track. The existing offline runner from `057475342a` processed the 58 remaining crate candidates after identity verification. Its executable matched the recorded campaign checksum. All 60 generation 14 archives passed the local integrity check. The app's catalogue reader accepted all 60 during an offline replay of 851 pages. The first 26 new arrangements in that replay supplied usable cue suggestions. Section checks continue separately.

| Saved crate | Music entries | Registered | Current deep rhythm | Grid | Key |
| --- | ---: | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 | 47 | 47 | 39 |
| FNAF 00 Floor Run | 68 | 52 | 52 | 51 | 49 |
| FNAF Priority Requests | 25 | 10 | 10 | 10 | 10 |
| Distinct entries | 138 | 99 | 99 | 98 | 88 |

These are local results for the saved library. Of 99 registered entries, 19 already had deep results, 22 matched earlier archives and 58 matched in this pass. Only one new rhythm result changed an active grid. The 39 unregistered entries still need a device identity. See `TestBuilds/r1122/Crate coverage.csv`, `archive`, `reports.json` and `replay2.log`. No new analysis was published or delivered.

## Playback comparison

Two private CAF copies used the verified opening and the playback trace's length of 171,300,286 frames. The Mac alternated them for 240 loads with Calling Africa looping on the other deck. Every opening matched. Initial transport times were 26.7 and 23.9 ms. Repeat loads had a median of 20.6 ms and a maximum of 42.0 ms. The peer values stayed stable. The stream recorded zero missing frames, read misses and I/O errors. Shutdown released the 64 MiB buffer. See `opening.log` and `exactmix.log` in the same folder.

This replay used local files and offline rendering while the Mac processed arrangements. It cannot measure the iPad Music path, touch response, visible frames or audible output. After the hold, compare cold and warm selections on the A10X. Run the device audit separately. Check section adoption, manual grids and cues before the eight-hour test.
