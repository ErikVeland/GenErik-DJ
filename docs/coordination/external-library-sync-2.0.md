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

Use the [synthetic rekordbox XML fixture](fixtures/rekordbox-roundtrip.xml) to test mapping of track IDs, escaped paths, playlist order, beatgrid positions and two types of cue. Point its references at disposable audio. Begin with both tracks already in a test collection. Modify one cue and one grid in each direction. Capture the resulting export and check whether rekordbox updates the existing entries. Inspect Hot Cues and memory cues separately. The fixture is prepared for this check. Interoperability and live collection writes remain open.

## 10 December 2026 qualification check

The local environment has no app matching rekordbox in `/Applications`, no mounted vendor-media volume, and no vendor-generated collection file in the project. The only available XML is the synthetic fixture above. The local `NSFileCoordinator` transaction test proves a recoverable write to a normal file; it does not prove that rekordbox imports that file into the same existing collection entry.

Official documentation adds a path risk. The developer guide says to select a generated XML file as the Bridge `Imported Library`. The rekordbox 7.3.0 manual describes XML tracks as addable to Collection and XML playlists as importable into Playlists. It does not describe applying edited XML fields to the same existing native Collection record. This evidence does not prove that such a round trip is impossible, but it does not support a two-way writer claim. [Developer guide](https://rekordbox.com/en/support/developer/?lang=en) · [rekordbox 7.3.0 manual, XML library](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=19) · [rekordbox 7.3.0 manual, playlist import](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=46)

OneLibrary does not close this gate. AlphaTheta documents USB export of playlists and track data for compatible hardware. It warns that full compatibility between DJ applications is not guaranteed. Its current software list shows rekordbox, marks Traktor Pro 4 as available in the coming months, and does not list Serato. This does not establish iPad access or write-back to any existing vendor collection. Do not count OneLibrary as support for the three requested connectors without separate same-entry round-trip evidence. [AlphaTheta OneLibrary compatibility and FAQ](https://alphatheta.com/en/onelibrary/)

The current Serato iOS app adds a native Serato-to-Serato path. Serato says crates created or changed on iOS sync through a Serato account and appear in desktop Serato. Its documented computer transfer sends desktop crates to the iOS app. This does not establish a third-party GenErik interface or prove that beatgrid and cue edits update the same desktop track. Serato's current storage guide lists `Subcrates` as the primary crate store and `DatabaseV2` as legacy. Keep the disposable-library test for GenErik's own connector. [Serato iOS crates](https://support.serato.com/hc/en-us/articles/17923584393871-Crates-in-Serato-DJ-for-iOS) · [Serato iOS transfer](https://support.serato.com/hc/en-us/articles/18042171009167-Adding-files-to-the-Serato-DJ-for-iOS-Library) · [Current Serato folder contents](https://support.serato.com/hc/en-us/articles/204022904-What-is-in-the-Serato-folder)

Serato says Hot Cues are saved to the track file. Its current iOS metadata editor writes fields such as BPM and key directly to the audio file. Erik has approved tag-only metadata writes, with the encoded sample payload kept byte-for-byte identical and no re-encoding. A disposable-library qualification must verify the exact tag fields and read-back behaviour. [Serato Cue Points](https://support.serato.com/hc/en-us/articles/226518228-Cue-Points) · [Serato iOS track metadata](https://support.serato.com/hc/en-us/articles/17923590139535-Editing-Track-Metadata)

The shared file transaction currently replaces one library document per commit. It does not coordinate a set of media files or recover a partially applied set. Before a Serato writer can start, add a durable journalled multi-file transaction with per-track identity and revision checks, backups before the first replacement, restart recovery, and a receipt that exposes every unresolved file. Adapter tests must also prove sample-payload identity across tag updates.

Task 1 remains open. Do not implement or claim the rekordbox writer until a disposable collection from a named rekordbox version can be imported, restarted and checked for the same existing record in both directions. Required evidence: the vendor-generated XML and the exact app version, plus access to verify the round trip or a recorded post-restart result from that disposable collection.
