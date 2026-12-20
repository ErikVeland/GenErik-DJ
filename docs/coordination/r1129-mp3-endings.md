# R1129 · Verified MP3 endings

The [private Mac batch](r1125-local-recovery.md) found three more ways for an MP3 to miss the saved audio identity.

- Revolvania at 48 kHz needed 512 frames beyond the packet count. The audio starts at frame zero.
- Megalovania had no priming information. Its saved duration excluded one header packet.
- Best Day of My Life, One in a Million and Bye Bye Bye could end 529 frames early. The regular file reader and the packet converter both reproduced this short read.

The Mac reader tries the original decode and two bounded retries. On the final attempt, it can restore 529 silent frames. The 512-frame case also requires a 48 kHz stream and a start at frame zero. The preceding interval of the same length must contain only silence. The candidate stays in a private folder until the full file hash, sample rate, channel count and frame count match. A mismatch discards the entire candidate. The originals and live decoder stay unchanged.

## Mac verification

The previous reader matched 17 of 19 recordings. The first change matched 19, then missed one of 16 repeated reads of Revolvania. With the silence check, all 16 repetitions matched. The offline runner produced generation 14 results for all five recordings. Each archived revision matched the saved identity.

See `TestBuilds/r1129` for the original and repeat logs, decoder comparison, archive receipts and private tests. The saved build 411 audit is the reference for entry counts. The iPad and public pool have no new results from this run.

Five checks passed, including all 22 real files in `final.log`. A nonzero frame in the preceding interval blocked recovery. The wrong full hash also failed. The app reader then checked all 851 pages in `TestBuilds/r1125/replay-snap06.log`. All 580 recordings through this checkpoint matched, including the six earlier exceptions. With earlier private results, 743 rhythm records covered 752 of the original 1,574 registered entries. That left 822 registered entries and 1,120 unregistered entries to check. The app found 1,728 arrangements with usable cues. The batch resumed at recording 581 with the new reader.
