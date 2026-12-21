# R1237 · Compare the closed and expanded browser during a mix load

The private R1235 package is now available on the second Mac. Both checksum manifests passed. Setup reproduced the two pool tables, the 911 identity pairs and the 98 opening inputs. The iPad and campaign holds continue.

## Restore the retained mix

The first replay matched the audio openings and frame counts. It still registered the mix again because the playback revision includes the file URL, size and modification date. The transfer changed the URL. The run showed 50 opening bins and no usable cues at the check. The failed logs remain in `TestBuilds/r1237`.

The local fixture helper checked the full audio file against the transfer manifest. It also checked the opening digest, playback frame count, sample rate and channel count. It then used the current app code to calculate the revision for this file. The helper replaced only `nativePlaybackIdentity` in a disposable library copy. A field comparison confirmed that every other field matched. The test kept its original identity and preparation checks.

The rebound copy retains 6,036 tracks, 7,208 catalogue entries and 69 playlists. The file has 171,300,286 playback frames. Its original analysis covers 171,303,025 frames.

## Mac measurement

The 48-load phased replay passed on application source `51d34d40`. All 48 loads kept 388,443 visible waveform bins, 168 sections and eight cues. The offline renderer kept the four-second loop on deck B. It reported zero read misses, missing frames and I/O errors, and released the stream buffers.

The provider started within the first millisecond on all 48 selections. The longest main queue gap reached 19.27 ms. The slowest scheduled cue took 16.52 ms to reach the SwiftUI observer. The longest gap began at selection on 43 loads. The Mac queues the local provider concurrently with the first layout.

## Isolate browser dismissal

Set `TDJ_MIX_REPLAY_BROWSER` to `expanded` or `closed` in the windowed replay. Both cases open and settle the expanded browser first. The closed case dismisses it before selection. Both cases then wait the same time before selecting the same Music item. The comparison uses the same tablet layout, hotcue pads, four-second loop and 4 ms cue delay.

The Mac ran expanded then closed and repeated the pair in reverse. Each process used one first load and 15 repeats. All 64 loads reused the retained preparation. The Mac file cache was not cleared between processes.

| Mac measure | Expanded first loads | Closed first loads | Expanded worst repeat | Closed worst repeat |
| --- | ---: | ---: | ---: | ---: |
| Selection to first layout | 11.39 to 11.85 ms | 9.20 to 11.90 ms | 16.54 ms | 14.16 ms |
| Selection to first timer callback | 13.47 to 13.88 ms | 11.01 to 13.79 ms | 18.69 ms | 16.19 ms |
| Longest queue gap through commit | 16.62 to 16.71 ms | 16.54 to 17.26 ms | 18.65 ms | 16.16 ms |
| Longest queue gap through writes | 20.91 to 21.12 ms | 21.14 to 21.66 ms | 18.65 ms | 17.42 ms |
| Scheduled cue to SwiftUI observer | 12.21 to 12.28 ms | 9.36 to 12.00 ms | 15.80 ms | 13.06 ms |

Expanded repeats added a paired median of 1.78 and 2.11 ms to first layout in the two orders. The median time after layout rose by 0.09 and 0.11 ms. Before transport commit, 13 of 30 expanded repeats had a queue gap above 16.67 ms. All 30 closed repeats stayed below that limit. Each first load had a later gap over 20 ms, including with the browser closed.

This Mac comparison locates the repeat cost in the first layout. It does not reproduce the A10X gap after mount or the reported 13-second freeze. Isolate the browser and deck-pair geometry updates on a retained repeat. Keep the first load after transport as a separate case. Verify visible presentation, physical touch and audible playback on the A10X after the hold.

The three replay and layout checks passed. `TestBuilds/r1237` holds the test patch, binary digest, input verification, fixture helper and raw traces with stage times and thread IDs. `timing-summary.txt` keeps each run and the matched repeat statistics. The private transfer and the restored library remain outside version control.
