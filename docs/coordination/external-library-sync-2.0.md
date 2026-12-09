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

## Compare a rekordbox export

Run the comparison on a disposable collection. Match the test media paths in the expected XML and in the export.

1. Export the collection before the edit.
2. Make the test edit in a copy of the XML.
3. Import the edited copy into the disposable collection.
4. Restart rekordbox.
5. Export the collection again.
6. Compare the expected XML with the new export.

```sh
python3 tools/check_rekordbox_roundtrip.py expected.xml exported-after-restart.xml
```

The checker compares keys, grid markers, position marks, and the playlist tree. It resolves playlist references before comparing media paths. The exit code is 0 for a match, 1 for a difference, or 2 for an input error.

Seven host tests passed with synthetic XML. They cover track renumbering, both playlist reference formats, changed grid markers, cue clears, playlist order, and invalid input. The next check needs an installed copy of rekordbox and an export after restart. Automatic live-library writes remain open. [AlphaTheta XML format](https://cdn.rekordbox.com/files/20200410160904/xml_format_list.pdf).
