# Full fidelity 2.0 design

## Intent

GenErik DJ 2.0 will keep the familiar TDJ1 performance feel and add two-way library sync with rekordbox, Traktor and Serato.
The active product target remains the iPad, as required by the project rules.
The release must preserve audio continuity, touch response and the simple live workspace.

## Goals

- Link existing tracks and library entries without duplicate tracks or moved audio files.
- Sync supported changes in both directions for keys, beat grids, Hot Cues, saved loops, playlist order and folder placement.
- Preserve deliberate clears, manual edits and metadata that another DJ app owns.
- Detect conflicts, moved files, stale targets and unsupported fields before a write.
- Make transfers repeat-safe and recoverable after interruption or failure.
- Defer sync work while GenErik DJ plays, loads or records.
- Qualify each supported library version with a disposable collection and a read-back after restart.
- Keep the TDJ1 fidelity work and A10X release gates active through the 2.0 work.

## Non-goals

- Copy, move or rename audio files. Serato metadata tag updates may rewrite tag bytes only; they must preserve the encoded audio sample payload exactly and must not re-encode audio.
- Change the ordinary live mixing surface to configure or monitor library sync.
- Claim support from an XML or database parse alone.
- Ship one-way export as a substitute for two-way sync.
- Add a desktop companion under the current iPad-only target rule.

## Anti-goals

- Never overwrite a collection or media tag after its identity or revision changes without a fresh comparison.
- Never delete external cues or metadata because a field is absent from an import.
- Never write to an external library while its owner app holds an unsafe lock.
- Never run parsing, hashing or file writes when they can delay audio or touch work.
- Never claim TDJ1 fidelity or gig readiness from host tests or build success alone.

## Approaches

| Approach | Fit |
| --- | --- |
| iPad file-provider connectors | Fits the active product target and the existing security-scoped file picker. It requires proof that each app accepts updates to existing entries through files the iPad can read and write. Recommended. |
| macOS or Windows companion | Could reach desktop library files directly, but expands the supported platforms beyond the current project rule. Revisit only if vendor workflows make the iPad path unworkable and Erik changes that rule. |
| One-way interchange files | Easier to build, but fails the two-way sync requirement. Do not use as the release design. |

The iPad approach is conditional on vendor-level round-trip proof. If a library does not expose a supported, safe write path, stop that connector and present the evidence for a scope decision. Do not silently replace it with one-way exchange.

## Design

Each connector reads its vendor format into a shared library-sync model. The model records the external library identity, stable track identity, media identity, fields supported by that connector and the last common revision. It keeps vendor-specific fields outside the shared fields so writes preserve data that GenErik DJ does not own.

The sync engine compares the current external entry, the saved common revision and GenErik DJ state. It applies independent changes, preserves deliberate clears and presents conflicting edits for review. It rejects ambiguous track matches. A repeated transfer with no new changes produces no further writes.

Each connector separates parsing, field mapping, comparison, write preparation and read-back verification. It stages a complete proposed update, checks the source revision again, saves a recovery copy where the provider supports it, writes through coordinated file access, then reads the updated entry back. A failed check leaves the source untouched. App-specific write rules and supported versions remain open until the disposable-library checks establish them.

Serato metadata tag writes are approved for fields that the qualified Serato version uses. Preserve the audio sample payload byte-for-byte. Do not re-encode audio. Adapter tests and a disposable-library round trip must verify the sample payload. If the format cannot preserve the payload, keep that field unsupported. Before a Serato tag writer, add a durable multi-file transaction journal. Check each file identity and revision. Save recovery copies before the first replacement. Support rollback after process interruption. Show every file that still needs recovery.

The existing Traktor importer and merge plan provide a starting point for identity checks, protected cue clears and revalidation before persistence. They remain read-only until a safe writer has passed the same checks. The current catalog accepts NML version 17 with `PROGRAM="Traktor DJ"`. It does not accept Traktor Pro collections. Traktor Pro needs its own compatibility work.

The vendor documents checked for this design show different access paths:

| Library | Documented path | Design consequence |
| --- | --- | --- |
| rekordbox | The developer guide describes XML as an Imported Library in the Bridge pane. Its iOS guide describes Mobile and Cloud Library Sync between AlphaTheta apps. [Developer guide](https://rekordbox.com/en/support/developer/?lang=en) · [Library Sync](https://rekordbox.com/en/support/faq/library-sync-6/) | Prove that an XML update changes the same existing record after restart. Native sync between rekordbox apps does not establish third-party access. |
| Traktor Pro | The collection file is `collection.nml`. Traktor Pro updates it when the app closes. Its restore workflow can replace collection tags and overwrite newer file tags. [File locations](https://support.native-instruments.com/support/solutions/articles/69000879348-files-folders) · [Restore workflow](https://support.native-instruments.com/support/solutions/articles/69000879494-how-to-restore-the-traktor-track-collection-from-a-backup) | Identify Pro versions and write rules. Detect an active Pro session or defer writes until it closes. Preserve the complete source document and verify existing entry identities. |
| Serato DJ | Serato documents Subcrates exports and a separate Library folder. An independent 5.0.0 test on one library observed SQLite crate changes flowing from `root.sqlite` into `master.sqlite` after restart. Serato 5 stores Lucid and previous grids alongside each other. [Library backup](https://support.serato.com/hc/en-us/articles/202305054-Backing-up-and-moving-your-library-to-a-new-computer) · [Independent 5.0 findings](https://github.com/LegendT/serato-crates-sync/blob/f639281b9b12b74779af385853b719f6f7e4e3e3/docs/internals.md#what-the-statements-about-serato-rest-on) · [Grid modes](https://support.serato.com/hc/en-us/articles/17557222838543-Fixed-and-Flexible-beatgrids) | Qualify the live crate store, both grid modes and per-file tags with a disposable copy from the exact current version. Verify stable entry IDs after restart and access through the iPad document picker. |

These documents establish vendor workflows. They do not establish a safe third-party writer for an existing collection. Confirm each path with a disposable collection before implementing its writer.

Sync setup stays in Library & Preparation. The live surface gets a clear status and any conflict that needs a decision. Sync runs only when playback, loading and recording are idle. It yields to performance work and resumes after the app becomes idle.

The connector order is rekordbox, Traktor, then Serato. This order follows the existing project milestone. It does not lower the completion bar for any named library. Each connector must pass its own release gate before 2.0 can claim support for it.

## Compatibility and evidence gates

Before implementation for each connector:

1. Name the vendor app and supported versions.
2. Identify the documented import, export and file-access path on iPad.
3. Confirm that an update changes the existing linked entry, not a detached copy or duplicate.
4. Identify the fields that can be read, written and preserved.
5. Confirm how the app behaves when the library changes, moves, locks or closes during sync.

For each connector, use a disposable library with existing linked entries. Change a cue and grid in GenErik DJ, sync, restart the vendor app and verify the same entries. Repeat in the other direction. Cover deliberate deletion, independent edits, conflicting edits, duplicate identities, moved media, cancellation, interrupted writes and replay of an unchanged revision. Verify playlist order and folder placement where the format supports them.

## TDJ1 fidelity and release gates

The fidelity track continues beside library integration. Re-score current `main` with the frozen TDJ1 rubric and update the evidence for later source changes. Compare rendered audio and touch behaviour on the same tracks and clock for the high-priority workflows. Keep all unresolved differences and product choices visible.

Release qualification must pass the A10X gates for two-deck audio, touch, frame pacing, loading, recording, background work, output routes and sustained use. Erik remains the acceptance tester. No 2.0 release claim is valid until all three library connectors pass their round trips and the A10X and TDJ1 release gates pass.

## Constraints and open items

- The active application target is iPadOS 17 or later. Do not add a companion target without a project-rule change.
- The current Traktor parser accepts only original Traktor DJ NML version 17. It does not parse Traktor Pro collections.
- Current Traktor file linking and refresh are read-only. The existing file picker does not prove write support for any provider.
- The rekordbox XML fixture is synthetic. It does not prove that rekordbox updates existing native entries.
- Serato DJ for iOS syncs its own crate changes to desktop through a Serato account. This does not establish a third-party GenErik path or track-field write-back.
- Serato documents Hot Cues in the track file and writes iOS BPM/key edits directly to audio files. Erik has approved tag-only metadata writes, subject to byte-for-byte preservation of encoded audio samples and qualification against a disposable library.
- The shared file transaction replaces one library document. It does not coordinate edits across Serato track files or recover a partial multi-track update. A durable journalled multi-file transaction is required before Serato tag writes.
- Supported versions, writable provider paths and safe commit rules remain to be established for all three vendors.
- The [R994 TDJ1 baseline](../../coordination/fidelity-1.5.1.md#r994-weighted-baseline-for-20) covers current app source. The original collection comparison and A10X acceptance remain open.

## Approval boundary

This document defines the proposed product and integration design. Implementation, new dependencies and platform changes wait for Erik's review and approval of this design.
