# R566 Community beatgrids

This developer pilot adds two explicit actions in Grid Edit → Grid Options → Community beatgrids:

- **Contribute this correction** sends the grid, any adaptive timing anchors, and the audio identity to the review queue. No audio, title, artist, file path, cue points, account ID field, or playlist is included in the payload. CloudKit still associates the submission with the signed-in account.
- **Check for a shared grid** fetches the approved grid for this exact audio identity. It displays the grid type and tempo. **Save for next load** makes a separate local change. The loaded deck keeps its current grid until reloaded. Retain imported, locked, manual, adaptive and locally edited grids. Reject stale preparation and different audio.

Both actions require idle playback and completed audio analysis. The app does not scan tracks or contribute or apply grids automatically. The developer-access gate hides the pilot from store users; the simulator path is disabled. A client throttle allows one submission every 30 seconds per app process. This is not server-side abuse protection.

## Record types and review

- Both types live in the existing CloudKit container's **public database**, separate from private preparation sync and automatic SharedAnalysisV1. Authenticated users can create their intake records. The schema does not grant general reads of the intake or client publication. CloudKit administrators can review records in Console; a designated reviewer can use the separate SharedGridModerator role. Verify permission boundaries with two test accounts before use.
- A reviewer checks provenance, listens to the exact same source and confirms representative downbeats before approving. Export only the submission's decoded `timing` bytes to a review file. Run `tdj-tool prepare-shared-grid-publication reviewed-timing.json` to validate and emit a single CloudKit Web Services create request. Only the authorised moderation account or server key sends it. Create intentionally refuses to replace an existing public record; review any replacement separately. Keep moderator credentials outside the app.
- Apply and verify the schema in **Development** first. Verify submit, other-account access denial, moderation, lookup and save with two consenting accounts and generated audio. Check that a shifted or re-encoded version misses, errors leave local work unchanged, and network work cannot interfere with playback. Verify A10X audio and touch.
- Before wider release, add server-enforced intake quotas and an abuse/removal process, review public-data and App Store privacy implications, and qualify the production schema. No schema deployment, role assignment, user file transfer, or App Store change is part of this source change.

## Local verification

The focused macOS host suite passed seven grid and shared-catalogue tests. It covered transfer between separate synthetic library records, metadata filtering, exact matching, bounded validation, performance protection, and refusal when local preparation changed. The moderation command generated the expected create-only record JSON for valid metadata and refused an invalid schema version. These checks did not contact CloudKit or run on iOS.
