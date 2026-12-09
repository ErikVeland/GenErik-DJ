# GenErik DJ 1.5.1 handover

## Start here

`main` is the consolidated source. The `v1.5.1` release tag identifies the source used for the public iPhone and iPad candidate. Use the [App Store metadata](../app-store/release-1.5.1.md) for the English (Australia) listing. The public baseline is 1.5 build 308, source `137f4c9cd25573a4df8c7d77136b8e87fc4073d8`.

Read [AGENTS.md](../../AGENTS.md), the [request ledger](requests.md), and the [scoped fidelity record](fidelity-1.5.1.md#two-deck-ipad-and-original-z1-priorities). Work serially on a `feature/` branch. Merge each verified change into local `main`. Use the archived Traktor DJ 1.6.8.67 executable and production GenErik paths for comparisons. Leave the gig iPad untouched. Use separate authorisation for physical tests. Keep release qualification separate from the regular iPad test loop.

## Verified work

- Audio continuity comes first. The ledger links replay evidence for cold peer loads, queued Play and Stop, live Sync and Key Lock, loop and slice transitions, and recording during load. R991 covers a prepared load encountering a full standard renderer queue.
- Touch follows. The record covers overview pinch and preview, individual contact cancellation and ownership when touch and original Z1 input overlap. R986 covers handing an EQ band from hardware back to a finger that stays down.
- Original Z1 checks cover calibration, trim and EQ, Cue Mix, faders, headphone isolation and interrupted output. R987 covers a replacement first reported at interruption end. R988–R990 spread Key Lock starts across short callbacks under shared tempo changes, live Sync and simultaneous Stutter.

## Remaining comparisons

Track the parallel [2.0 external library sync milestone](external-library-sync-2.0.md) separately from the following fidelity checks.

1. Match Stutter's first contact on a deck with a previously dismissed loop. R1027 traces TDJ1's loop enable and confirms the retained bounds through the real display and scheduler updates. Verify that a single prepared transport action restores the retained loop and starts the touch. Test Loop Off during the hold separately to establish whether the injected no-loop release state is reachable. Paired music through live Sync and simultaneous Stutter remains open. [Stored loop replay](fidelity-1.5.1.md#stutter-reactivates-the-stored-loop) · [Key Lock replay](fidelity-1.5.1.md#live-key-lock-transition-on-stereo-music)
2. On separately authorised hardware, use the same tracks, clock and original Z1 for both apps. Measure A10X callback deadlines and both output buses during cold loading, recording and touch input. Check touch presentation and USB notification order.
3. Keep GenErik's documented choices when the archive would introduce silence or restart audio on a changed output without Play. Record any remaining difference and its evidence in the fidelity record.

## Evidence and release workflow

The reference executable and evidence are on the local iTunes volume. Keep the executable out of Git. The SHA-256 receipt is in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r963/reference.sha256`. The final host and archive receipts for R991 are in `/Volumes/iTunes/GenErik DJ Analysis/fidelity-reruns/2026-12-09-r991`.

1. Check release tag `v1.5.1` and [build 315](../testing/builds/315.json). Read the archive and IPA checksums there.
2. Use the saved build for upload. The signed IPA is in `TestBuilds/ipad/315/export-1/`. Use `python3 tools/ipad_test.py upload --number 315` after authorisation.
3. Before submission, verify the App Store privacy answers against the current optional contribution and moderator paths. The earlier published privacy answer predates moderator access. See the [shared analysis release checks](global-analysis-pool-r569.md#checks-before-release).
4. Apply the [1.5.1 metadata](../app-store/release-1.5.1.md) to the iOS version. Select the uploaded build after processing and confirm the listing before submission.

This candidate does not establish gig readiness. The [A10X performance gates](release-gates.md) still apply.
