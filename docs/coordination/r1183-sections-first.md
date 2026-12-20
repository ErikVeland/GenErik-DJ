# R1183 · Keep section boundaries until the grid is ready

The [saved rhythm match for Music Box (Remix)](r1180-archive-bars.md) corrects the downbeat by two beats. The tempo and anchor stay the same. The test used the earlier Music entry, its waveform and both private pool replies.

## Reproduce the failure

With both replies on the same page, the reader applied rhythm first. The app reopened 15 sections and eight cue suggestions. When sections arrived first, the old grid merged two sections. The app stored 14 sections and eight suggestions.

When the rhythm arrived, the reader skipped the saved sections. They were valid at the start of the page. Applying the new grid made them unusable. The audit found no usable arrangement or cue after restart.

## Keep the original reply

The idle reader saves the validated section reply when it lacks rhythm data. The file sits outside the deck cache. Its name identifies the local track and the versioned audio record. The deck reads the normal arrangement file.

When rhythm arrives, the reader checks the original reply against the audio again. It aligns the original sections to the final grid and generates cue suggestions. The save retains manual corrections. The reader then removes the temporary copies. Each pending reply uses up to 64 KiB. Files can remain while rhythm is unavailable.

An earlier app can leave aligned sections without an original reply. When the grid can change, the reader requests the missing original with the rhythm. The page limit stays at 16 record names. Recovery in this case depends on the pool returning the original.

## Reopen both orders

Both orders restored 15 sections and eight suggestions for Music Box (Remix). The audit found no issues. All 21 focused checks passed. Restart tests covered versions 6 and 8 with and without the original file. Each recovered an opening section that the earlier grid merged into the next section.

The Mac replayed [the three saved crates](r1172-crate-preparation.md) in two temporary libraries. The first received both kinds of reply in 24 pages. The second received sections first and rhythm later in 33 pages. Both adopted 80 rhythm results and kept 58 existing results.

The second replay compared every saved arrangement and cue suggestion with the direct result on the final grid. All 138 matched. Both runs kept the complete waveforms. The audit flags matched the earlier conservative replay exactly.

| Status in the saved replay | Distinct recordings |
| --- | ---: |
| No issues | 119 |
| No accepted key | 14 |
| Unresolved grid | 1 |
| Preparation pending | 4 |

Two of the four still had deferred musical analysis. The replay used 99 earlier registrations and 39 simulated registrations. It cannot establish current Music access, public availability, device adoption or installed cues.

## Check playback separately

The Mac repeated [the prepared 64-minute load](r1182-commit-gap.md) after the pool tests. All 80 loads kept the other deck looping and retained 168 sections and eight cues. Every scheduled cue reached SwiftUI before transport commit. The offline renderer reported no missing frames, read misses or I/O errors. Both runs released the streams.

| Worst time in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| Pending mount | 8 | 7 |
| Opening returned | 16 | 14 |
| Cue to handler | 10.99 | 12.51 |
| Cue to SwiftUI | 17.19 | 17.90 |
| Main queue interval | 19.14 | 16.73 |
| Transport commit | 48.34 | 43.32 |

The queue still exceeded 16.67 ms. The test used a Mac window without a display link. Physical touch, display gaps, actual time to playable and continuous audio need an A10X run after the hold.

## Evidence

The private files in `TestBuilds/r1183` use `11b848b67`. See `MusicBox.sha`, `joint.log` and `before.log` for the original comparison. The first implementation failed to compile in `saved.log`. The first successful read used `retained.patch`. The initial upgrade test failed in `olderBefore.log`.

The final tests used `upgrade.patch`. See `upgrade.log`, `finalJoint.log`, `finalSplit.log`, `finalJoinedCrates.log`, `finalSplitCrates.log` and `timing.txt`. The Mac used local replies throughout. It made no requests to the pool or the iPad.
