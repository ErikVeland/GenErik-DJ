# R1171 · Verify shared results after a library save

The [catalogue replay](r1169-offline-arrangements.md) checked what the reader could accept. The new Mac test passes saved replies through the playlist lookup in the app. It saves to a temporary workspace, shuts down the model and reopens the library. The audit reads the stored tracks with an empty catalogue. This prevents it from opening Music assets. The test uses no network.

## Three saved crates

The [build 411 catalogue](r1123-verified-sections.md) contained 99 registered recordings across the three crates. The other 39 had [Mac candidates](r1156-crate-candidates.md). The second test paired those candidates with their earlier Music IDs in a separate library. The third test combined both groups. Each track had the same flags in its separate and combined tests.

| Crate | Earlier registrations | Simulated registrations | No flags in combined test | Key missing | Grid missing | Preparation pending |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 47 | 12 | 48 | 10 | 0 | 1 |
| FNAF 00 Floor Run | 52 | 16 | 57 | 3 | 1 | 7 |
| FNAF Priority Requests | 10 | 15 | 21 | 1 | 0 | 3 |
| Distinct entries | 99 | 39 | 115 | 14 | 1 | 8 |

The three crates overlap. The Mac reader accepted 80 deep results and preserved the 19 existing ones in the registered group. All 39 candidates already had deep results. All 138 reopened with full rhythm coverage, waveforms, version 8 arrangements and usable cue suggestions. The five manual or locked grids and seven corrected keys in the registered group survived. No test verified installed cue positions or musical accuracy.

My Ordinary Life had no resolved grid. Five Nights at Freddy's and It's Been So Long still carried the deferred flag. They had deep results and waveform-only imports. The six other preparation flags need separate checks. The private file `TestBuilds/r1171/Crate storage check.csv` lists all entries, their evidence and the remaining flags.

## Waveform files

The first registered test lacked the 99 waveform files. The audit reported that gap. Earlier local decodes matched every saved audio hash, sample rate, channel count and frame count. The Mac rebuilt the waveforms and read back 1,750,836 identical bins.

The optimised helper used the verified R1166 core object. The source difference concerned MP3 recovery. The waveform test used decoded CAF files. The debug check stopped after its first four files matched the optimised files byte for byte. The final test used the current app reader and all 99 rebuilt files.

## Historical identities

The separate [48 historical recordings](r1166-historical-audio.md) had no overlap with these crates. All 48 deep results and waveforms survived the save. At the second storage checkpoint, all 25 new arrangements and 12 version 6 arrangements supplied usable cues. Eleven remained pending. The Mac kept 30 manual or locked grids and 30 corrected keys.

## Evidence and limits

The Mac used `d07f1f648` with `historical.patch`. The replay requires `TDJ_POOL_STORAGE_FIXTURE` with a saved catalogue, library and local payloads. The private directory `TestBuilds/r1171` holds the fixtures and logs. See `historical.log`, `Midrun.log`, `Registered.log`, `Simulated.log`, `FullCrate.log`, `AllCrates.log`, `Verify.log`, `Fast.log`, `crosscheck.txt` and `waves.sha`. The scope and interrupted page tests also passed.

The Mac kept all results private. The current iPad registrations, actual pool replies, local media playback and installed cues remain unverified. Check those after the hold.
