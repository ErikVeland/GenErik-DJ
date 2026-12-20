# R1139 · Two extra MP3 packets

The Mac rejected *YOU CAN FEEL IT* before it could check the saved audio hash. The MP3 had no valid duration table. Its 14,338 packets represented 2,304 more frames than the saved length of 16,515,072. A private decode reproduced the exact saved hash from frame zero. The decoder left 2,833 frames after the saved interval, including its 529 final frames.

On the Mac, the reader now tries the saved interval when the packet count includes one or two extra packets. Three extra packets still block this attempt. The file must match the complete hash, frame count, sample rate and channel count. The original file stays unchanged.

The old reader failed the real recording on `3ace0ca9`. All six checks passed after the change. The reader matched all 31 real files, including the 64-minute mix. It rejected the incorrect hash and left no output. A separate run checked the recovered recording against the saved identity and verified the generation 14 analysis in the private archive.

## Local catalogue replay

The batch verified its first 1,114 recordings, including all 11 earlier exceptions. The local replay included downloads outside playlists. It applied 1,277 distinct rhythm records in 865 pages. The replay also accepted 1,774 arrangements with usable cues. These counts overlap.

| Deep rhythm status for the saved build 411 catalogue | Music entries |
| --- | ---: |
| Present at the audit | 4,514 |
| Missing at the audit, exact result now on the Mac | 1,295 |
| Pending Mac match | 277 |
| No Mac candidate | 2 |
| No saved audio identity | 1,120 |
| Total | 7,208 |

These results measure local recovery and lookup. They do not establish public availability, full analysis or adoption on the iPad. Keep the device hold in force.

The private evidence includes `TestBuilds/r1138/first.log`, `TestBuilds/r1139/initial-source.txt`, `replay.patch`, `before.log`, `final.log`, `checksums`, `TestBuilds/r1125/jobs/r1139-rejected-checked.json`, `replay-snap12.log` and `snap12 Music coverage.csv`.
