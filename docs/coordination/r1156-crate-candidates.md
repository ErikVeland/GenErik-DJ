# R1156 · Audio intervals for offline preparation

## Why the same Mac recording could miss

The saved [crate audit](r1123-verified-sections.md#final-crate-replay) contained 39 Music entries without a registered audio identity. The earlier Brightside scan supplied 28 Mac candidates. A private scan prepared the other 11 from local files.

Each Mac candidate had a generation 14 rhythm archive. A second decode reproduced only 32 of the 39 waveforms on the first pass. The original section reader rejected six of those seven files.

### MP3

The standard and precise reads of two files returned exactly 529 fewer frames than the archive. The frame counts agreed with the MP3 tags. The older recovery path removed the tags and sought past the priming interval. It missed the original decoded audio.

| Recording | Rate in Hz | Tagged decode in frames | Archive in frames |
| --- | ---: | ---: | ---: |
| BIG SHOT, Camellia Remix | 44,100 | 12,909,568 | 12,910,097 |
| From Now On, Battle 2 | 48,000 | 12,619,581 | 12,620,110 |

The Mac now checks the last standard decode before it tries the packet copy. The file must be stereo at 44.1 or 48 kHz. It must lack exactly 529 frames. The preceding 529 frames must contain only zeros in both channels. The existing [silent ending check](r1129-mp3-endings.md) then tests a private copy with the ending restored. Both complete file hashes matched.

### AAC

The 48 kHz M4A reads could stop early or retain part of a final packet. The same source for “Nightmare by Design” returned 9,199,616 frames instead of 9,200,448. The standard and precise timing reads missed the same 832 frames. The packet table reported the longer interval.

The comparison read 11 Mac candidates twice per setting. Each read kept the original starting frame. Acceptance required the complete decoded hash, sample rate, frame count and channel count.

| End time for the reader | Exact matches in 22 reads |
| --- | ---: |
| No explicit limit | 20 |
| Saved length plus 2,048 frames | 18 |
| Saved length rounded up to the next reader tick | 20 |
| Rounded length plus one tick | 22 |

The Mac tools now use the last setting when the source is M4A and the saved identity specifies 48 kHz stereo. One tick lasts 1/600 second. The extra tick keeps the final packet in the read. The Mac can discard up to 1,024 extra frames if the complete saved interval matches. The [44.1 kHz check](r1153-saved-aac.md) still requires exactly 64 extra frames. The tools keep the original file and the normal retry limits. The live decoder stays unchanged.

A separate comparison used 12 saved registrations. Both settings matched all 11 known M4A recordings twice. Both rejected the M4A version of “Doctorin' the Uprising” against the saved MP3 identity.

## Mac verification

Nine focused tests passed. The two optional tests then checked the 13-hour AAC file and 31 MP3s. All passed. The tests covered nonzero audio, adjacent frame counts, wrong hashes and the contents of rejected inputs.

The waveform reader verified all 1,067,206 bins across the 39 candidates after recovery. All had grids. Three lacked accepted musical keys.

- SharaX Official, “Spider Dance Levels”
- Camellia Official, “From Now On (Battle 2) Camellia Remix”
- NateWantsToBattle, “No More”

Two candidate durations differed from the saved Music catalogue. Both Mac packet counts agreed with the shorter lengths.

| Recording | Saved catalogue in seconds | Mac in seconds |
| --- | ---: | ---: |
| JT Music, “Another Five Nights” | 482.194 | 241.038 |
| Jorge Aguilar II, “Run Run!” | 411.924 | 205.923 |

The earlier audit also flagged “NOW'S YOUR CHANCE TO BE A” among the registered recordings.

## Crate readback

The new Mac reader processed the seven original compressed files. Each new generation 14 archive reproduced the required identity. The section worker recovered all six rejections from the original files. The optional Core ML encoder could not load. The bundled Whisper model ran on the CPU. The app reader then opened each saved waveform, checked the applied rhythm result and resolved version 8 sections. It found usable suggested cues on all 39 Mac recordings.

The [earlier replay](r1123-verified-sections.md#final-crate-replay) covers the other 99 distinct recordings. The following counts include the 14 recordings that appear in both FNAF playlists. Each group has version 8 sections and between three and eight usable suggestions per recording. These are suggested cues for empty slots. The tests cannot establish musical accuracy or the contents of current device slots.

| Playlist | Basis | Entries | Grids | Keys |
| --- | --- | ---: | ---: | ---: |
| H&D 00 Floor Run | Exact saved identity | 47 | 47 | 39 |
| H&D 00 Floor Run | Mac candidate | 12 | 12 | 10 |
| FNAF 00 Floor Run | Exact saved identity | 52 | 51 | 49 |
| FNAF 00 Floor Run | Mac candidate | 16 | 16 | 16 |
| FNAF Priority Requests | Exact saved identity | 10 | 10 | 10 |
| FNAF Priority Requests | Mac candidate | 15 | 15 | 14 |

“My Ordinary Life” by The Living Tombstone still lacks a grid. Fourteen distinct recordings need a key check. Three need a duration check. The private CSV lists every playlist position.

## Wider library

The 1,120 unregistered entries shared no Music source IDs with the older Mac inventory. The private comparison used title, artist, album and file paths to locate candidates. It grouped multiple paths only when all their archives identified the same audio. A fresh decode verified a renamed copy of “Another Silent Way”. The two files called “Chaos Bergentrückung” had the same displayed duration and different hashes.

| Mac evidence for unregistered entries | Entries |
| --- | ---: |
| Full campaign candidate | 742 |
| Brightside candidate | 120 |
| New private candidate | 11 |
| Different audio identities among candidates | 104 |
| Incomplete archive coverage | 143 |

Of the 873 candidates, 867 had durations within two seconds of the catalogue. Six need a duration check. The comparison did not establish any new iPad identity. None of these candidates count towards the [1,572 recovered registered entries](r1153-saved-aac.md).

After the hold, confirm each recording against the current iPad audio. Check local waveforms, grids, keys, sections and actual cue slots. Keep manual corrections. No transfer or publication took place in this comparison.

The private evidence is in `TestBuilds/r1156`. See `source.txt`, `interval.patch`, `limit.patch`, `limit.log`, `fixtures.log`, `lengths-audio.log`, `retry1.log`, `tail1.log`, `aac1.log`, `aac2.log`, `end1.log`, `bounds1.log`, `rounded1.log`, `known1.log`, `waves.log`, `verifiedWaves.log`, `sections.log`, `post.log`, `post-sections.log`, `additional.log`, `revisions.log`, `full.log`, `report.log`, `final.log`, `Local candidate checks.csv` and `Crate analysis by recording.csv`.
