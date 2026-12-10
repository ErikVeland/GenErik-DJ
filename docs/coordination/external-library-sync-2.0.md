# GenErik DJ 2.0 external library sync

The [2.0 milestone](https://github.com/ErikVeland/GenErik-DJ/milestone/1) and [tracking issue](https://github.com/ErikVeland/GenErik-DJ/issues/21) cover automatic two-way sync between existing GenErik DJ and external DJ libraries. Start with rekordbox. Qualify Traktor and Serato separately. [TDJ1 fidelity](fidelity-1.5.1.md) continues alongside this work.

## Current support

| Library | Verified starting point | First open comparison |
| --- | --- | --- |
| rekordbox | AlphaTheta documents XML collection export and playlist import. The exchange format carries track references, playlist order, grid markers and cue or loop positions. GenErik DJ has no rekordbox adapter. | Check which fields re-import updates on an already-linked track in a disposable existing collection. Verify how the application exposes subsequent changes. |
| Traktor Pro | GenErik DJ can inspect and import existing NML collections. The import code already retains source evidence and protects cleared cue slots. Native Instruments documents the collection and its backup import. | Qualify write-back and read-back of the same track entry while retaining fields owned by Traktor. |
| Serato DJ | Serato documents crate storage and file-based cues. Its database and crate handling varies by version. | Identify the supported versions and qualify crate, beatgrid, cue and loop storage separately on a copy. |

The [rekordbox developer format](https://rekordbox.com/en/support/developer/) defines the first exchange fixture. The [rekordbox 7 manual](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=46) documents playlist import. An XML file round trip alone cannot fulfil automatic sync with the existing collection. Qualify writes by reading the edited entry back from the DJ application after restart. [Traktor collection recovery](https://support.native-instruments.com/support/solutions/articles/69000879494-how-to-restore-the-traktor-track-collection-from-a-backup) · [Serato library files](https://support.serato.com/hc/en-us/articles/204022904-What-is-in-the-Serato-folder) · [Serato Cue Points](https://support.serato.com/hc/en-us/articles/226518228-Cue-Points)

## Acceptance

- Link existing entries in both apps without duplicating tracks or moving media. Preserve playlist order and folder placement.
- Transfer supported changes in both directions. Verify keys, beat grids, Hot Cues and saved loops by reading the actual destination. Preserve deliberate clears and unrelated metadata.
- Remember the last common revision for each link. Merge independent changes. Retain conflicting revisions for review. Replaying a transfer must leave the collection stable.
- Detect a changed, moved or unsupported target. Use a supported transaction or defer the write. Retain recovery data and preserve the user's library.
- Defer work while GenErik DJ plays, loads or records. Keep audio files and device-local playback state in place.
- Demonstrate the workflow on a disposable copy of each supported collection before enabling automatic write-back.

## First check

Use the [disposable round-trip harness](../testing/rekordbox-roundtrip.md) to extend the [synthetic rekordbox XML fixture](fixtures/rekordbox-roundtrip.xml). It generates two WAVs and 16 complete XML cases for identity, grids, Hot Cues, memory cues, both loop kinds, clears, playlist order and replay. The export comparator checks native identity continuity, duplicate counts and expected field values.

The independent Python tests run without either DJ application. For interoperability, use a separate disposable macOS user. Add the WAVs directly to its empty rekordbox collection and capture native IDs before importing XML. Apply each edit, restart and export, then replay the import and check again. Make reverse-direction edits in rekordbox separately. Generated XML and simulated exports do not establish persistent application updates. GenErik adapter integration, automatic sync and live collection writes remain open.
