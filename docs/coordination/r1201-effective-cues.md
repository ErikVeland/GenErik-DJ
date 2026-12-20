# R1201 · Check the cues that the deck can install

The earlier audit counted a saved suggestion as a usable cue. It missed three cases in a five-case test. A grid marker already occupied the only boundary. The DJ had deleted the prepared cues or protected the empty slots in the other cases.

The audit now applies the same import and grid rules as the deck in memory. It uses the same section allocator as the deck. It checks that a cue fits the track and occupies one of the eight slots. It excludes grid markers and flags an import failure. All five tests confirmed that the saved performance file kept the same bytes.

The migration test previously used only a single intro at the grid marker. Both variants failed with the new audit. The test now also has a verse at the third bar. It checks the marker and the verse cue on the deck after restart. The single intro still has a separate test.

## Reopen the library and inspect the slots

The Mac replay now mounts each arrangement on a deck in a temporary library after the audit. It compares the installed cues with the audit result. The two reply orders gave identical results across all three sets. All 99 simulated record failures recovered.

| Saved set | Suggestions | Usable cues on the deck | Recordings with usable cues |
| --- | ---: | ---: | ---: |
| Crates | 1,050 | 926 | 138 of 138 |
| Other saved audio | 1,156 | 1,021 | 152 of 152 |
| Historical registrations | 345 | 334 | 45 of 48 |

The historical test caught three false positives. My Own Space 15, Babes Beat 1 and Babes Beat 3 each had one section. In each case the aligned start matched the only grid marker within one frame. The test now requires proof of this collision if a saved arrangement yields no usable cue. All other flags matched [the earlier test](r1198-partial-lookup.md).

## Check the crates

| Crate | Entries | With usable cues | Fewest usable cues on one track | Without audit flags |
| --- | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 59 | 2 | 49 |
| FNAF 00 Floor Run | 68 | 68 | 4 | 60 |
| FNAF Priority Requests | 25 | 25 | 7 | 22 |

Fourteen recordings appear in two crates. The replay used 99 earlier registrations and 39 simulated ones. All 138 had full rhythm coverage, a waveform and a usable arrangement. The test used temporary performance settings. The current iPad registrations, manual slots and offline audio still need a separate check.

Of the 19 flagged recordings, 14 had key scores from 0.102 to 0.752. Nine came from replayed pool replies and five from saved results. None reached the automatic threshold of 0.8. Earlier archives for nine of these recordings gave no stronger key. My Ordinary Life still lacks a fixed grid. Four recordings retain the [earlier preparation flags](r1172-crate-preparation.md).

## Evidence

The private Mac files in `TestBuilds/r1201` use `a01053723` and the patch beside each log. See `before.log`, `effective.log` and `checked-historical-joint.log` for the failures. The final run passed four allocator tests and eight focused Swift tests. See `final.log`, the six `final-` replays, `compare.txt`, `Crate review.csv` and `Crate readback.csv`. The Mac used saved replies only. The iPad remains on hold.
