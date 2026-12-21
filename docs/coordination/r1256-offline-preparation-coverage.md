# R1256 · Measure preparation coverage from the private transfer

The Mac checked the original pool archive and replayed saved replies into a temporary copy of the 6,036-recording library. The replay used the saved Music catalogue and the app's all-downloads reader. It used local replies in place of the service. It did not start audio playback.

## Original pool archive

All 93,624 archives matched both their file digest and plan identity. Each generation 14 result matched the archive's decoded audio digest, sample rate, channel count and full frame count. The plan matched 4,495 distinct recordings in the saved library. The other 1,541 recordings have different identities.

| Data in the original archive | Recordings |
| --- | ---: |
| Full rhythm result | 93,624 |
| Fixed-grid candidate | 43,373 |
| Adaptive-grid candidate | 24,150 |
| Guided beat phase | 7,323 |
| Learned key result | 93,442 |
| Learned key score of at least 0.8 | 13,248 |
| Waveform payload | 0 |
| Arrangement payload | 0 |

Candidate counts can overlap. The app applies its own checks before it accepts a grid or key. The original rhythm archive contains no arrangement payloads. The separate arrangement backfill has its own results. See [R628](shared-arrangements-r628.md).

The transfer contains the source files for seven of the 911 same-path differences. The Mac reproduced each of those seven pairs in [R1238](r1238-mp3-boundaries.md). The other 904 pairs still need source files for the same check. The local R628 worker folders contain 3,857 arrangement files. Of these, 152 have a recording name in the saved library. The transfer already has replies for all 152 identities.

## Replay the saved catalogue

The catalogue lists 7,208 Music entries as downloaded. It links 6,088 entries to 5,973 distinct recordings and leaves 1,120 entries without a registration. Another 63 recordings have no download link in the saved catalogue. These counts use the saved catalogue status. The Mac did not open the Music URLs.

The replay used 1,540 rhythm replies and 1,888 arrangement replies. It restored all 100 waveforms that match a saved reference in the transfer. The app checked each waveform as it opened the file. The other waveform files in the transfer use different audio identities or analysis configurations.

The Mac used the production page selector and validators to find the exact rhythm matches. It selected 374 bounded rhythm pages and saved their matches in one call to the library service. The normal catalogue reader then applied the arrangement replies over 747 pages. The Mac reopened the saved workspace and ran the deck cue audit with the saved performance settings.

| Check across 6,036 recordings | Before | After |
| --- | ---: | ---: |
| Current deep rhythm result with full frame coverage | 4,495 | 6,017 |
| Saved fixed grid | 5,941 | 5,941 |
| Fixed grid with no outstanding bar analysis | 628 | 628 |
| Musical key selected by the app | 5,895 | 5,903 |
| Full saved waveform | 100 | 100 |
| Usable arrangement cache | 1 | 1,839 |
| Actionable cue in the deck's eight slots | 18 | 1,851 |
| All local preparation checks passed | 1 | 80 |

The reader applied 1,522 rhythm replies. Another 17 replies matched exactly but their recordings were outside the saved downloads. Including the 17 private results gives 6,034 available rhythm results. Two recordings still have no exact result. The reader left 5,313 recordings eligible for further bar analysis, including 1,008 of the new matches. It accepted one incoming deep grid. A saved grid measures availability. Musical accuracy still needs listening and timing checks.

The reader saved 1,838 arrangements. Of these, 1,739 used the version 6 migration and 99 used version 8. All 1,839 recordings with a usable arrangement had an actionable cue. The audit also found 12 recordings with an actionable cue and no usable arrangement.

| Saved crate | Entries | Registered | Usable arrangement and cue | All local checks passed |
| --- | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 | 47 | 38 |
| FNAF 00 Floor Run | 68 | 52 | 52 | 41 |
| FNAF Priority Requests | 25 | 10 | 10 | 7 |

The crate counts use the saved registrations. The [earlier crate replay](r1201-effective-cues.md) added temporary registrations for known recordings. This replay kept the original catalogue. All registered entries in the three crates had a full saved waveform.

## Verification and limits

The first pass through the normal reader saved each rhythm page separately. It stopped after 425 adoptions. All 425 adoptions and 1,580 arrangement caches agreed with the batched replay. Three key histories had different event times. The saved analysis, grid and key decisions agreed. Both workspaces kept the performance values, corrected keys and Traktor preparation.

The first batched test compared the raw performance bytes after shutdown. It failed because the save reordered JSON keys. The repeat compared the saved values and checked that each audit left the performance bytes intact.

`TestBuilds/r1256` holds the private input digests, test source, run logs, checkpoint comparison and title-level exceptions. It uses application source `e33b7692`. The reports measure file coverage in the transfer and local adoption in a copied workspace. Current service contents, offline Music playback and device adoption still need verification. The iPad and delivery holds continue.
