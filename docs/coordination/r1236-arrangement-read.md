# R1236 · Saved cues during waveform handoff

The second Mac updated `main` to `263fe4e45`, the [R1235 handover](r1235-mix-handoff.md). The active iPad and cloud holds continue.

## Local inputs

| Input | Status on this Mac |
| --- | --- |
| Development tools | Apple silicon, Xcode 27.2 and Swift Package Manager. The Xcode toolchain can use a workspace-local module cache. |
| Local analysis | R156 archive, 92,770 rows in its full manifest and both R628 plan shards. The R628 shards contain 93,624 distinct record names. The local campaign plan names match both original shards. |
| Music files | The recorded `/Volumes/iTunes` is absent. Music media enumeration returned a macOS permission error. The plan archives for the mix and Calling Africa are present. |
| Reference audio | The repository has synthetic TDJ1 clock fixtures. Earlier local test archives also have generated audio and decoder fixtures. |
| Private handover evidence | The R1177 retained library, R1229 helper and R1231 to R1234 test files are absent at their recorded paths. The tracked reports remain available. |

The R1233 seven-file comparison needs its original inputs. The local plan confirms the planned identities. Device adoption, offline playback and full preparation coverage need separate checks.

## Reproduce the second read

The Mac test held the first read on the saved arrangement queue. It cancelled the caller and started a second request, as the view does when the waveform becomes ready. The control ran two background reads for one load. The current model makes those requests share the in-flight read.

The shared read belongs to the deck, track, load token and audio identity. A new load gets its own read. Each caller checks its cancellation and the current deck before it can publish. Saved arrangement reads still use the background file queue.

Six focused Mac tests passed. These cover one read after a restart, two reads across a reload, rejection of stale sections and preservation of the manual cue. They also cover background file work, source opening during layout and touch cancellation.

The first control run put the break at the saved grid marker. The reload already had a cue there, so the allocator skipped the duplicate. The test now places the break at a later bar.

Four local pool tests also passed. They check exact AAC identity, MP3 packet and tail handling, and deferral of adoption for a loaded track. See `pool-identity-smoke.log`. The pool tests used local fixtures.

## Synthetic 64-minute replay

Each build loaded a 171,300,286-frame WAV made from the repository clock fixture. Deck B played a four-second loop in the offline renderer. The expanded browser used the tablet panel policy. The hotcue pads stayed open, and the scheduled headphone cue used the same delay on each pass.

Each run had one fresh registration and three repeats. The Mac file cache could already be warm for the first registration. The control ran first. The fixture omitted the saved catalogue and its full waveform and arrangement. These timings do not measure the effect of the shared read on that workload.

| Mac measure in ms | Control first | Revised first | Control worst repeat | Revised worst repeat |
| --- | ---: | ---: | ---: | ---: |
| Selection to first layout | 12.44 | 9.55 | 10.66 | 10.85 |
| Longest main queue gap through commit | 22.50 | 18.74 | 12.20 | 12.25 |
| Longest main queue gap after commit through writes | 9.06 | 12.28 | 10.55 | 10.10 |
| Scheduled cue to SwiftUI observer | 14.31 | 10.30 | 8.54 | 7.78 |
| Selection to transport commit | 65.10 | 61.08 | 34.74 | 38.44 |

On the first revised load, worker 74499 requested the provider within the first millisecond. It finished the preview at 9 ms. Main thread 259 mounted the pending view at 7 ms and received the opening at 11 ms. Registration returned at 18 ms. Transport committed at 61.08 ms. The longest main queue gap began at 25.20 ms, after the load request.

Both runs kept the peer loop active. The offline renderer reported zero read misses, missing frames and I/O errors. Both runs released the 64 MiB stream allocation at shutdown. The synthetic test measures model and queue events. Visible presentation, physical touch and audible output still need the A10X.

## Evidence and remaining work

`TestBuilds/r1236` holds the inventory, fixture generator, patches and binary digests. `duplicate-baseline-retry.log` records the control failure. `revised.log` records the focused pass. The synthetic traces with AVFoundation access include the stage times and thread IDs for each load. The first sandboxed trace failed before it could open the audio.

The repository checker found ten old absolute links to the first Mac in the TDJ1 reference notes. It found no issues in the changed files. Repeat the saved-mix test with the retained library when it is available. The pre-provider display gaps, the reported 13-second freeze and the eight-hour set remain open.
