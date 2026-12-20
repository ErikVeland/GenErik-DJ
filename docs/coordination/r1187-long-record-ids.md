# R1187 · Keep the IDs for a dense arrangement

The Mac finished all 24 vocal windows for Retro Party. The original export failed. It left the full 305,226-byte result and the error in the [long recording run](r1175-large-arrangements.md).

The timing and section data were valid. The compressed stream used 50,005 bytes. Base64, JSON escaping and the outer fields brought the record to 67,951 bytes. The pool limit is 65,536 bytes.

## Keep every ID

The writer still tries plain JSON and the existing compressed form first. When both exceed the limit, it copies each UUID as 16 bytes. It replaces the text IDs in a private copy with zeroes. It appends the binary IDs to that copy in section order, then landmark order. One zlib stream covers the complete result.

The reader checks the audio identity before expansion during lookup. It checks the expansion limit, exact stream length, table length, number of records and empty ID slots. After it restores the IDs, the existing checks still reject duplicates, locked edits and invalid musical data.

The limits remain 65,536 bytes per record and 512 KiB after expansion. The new form requires an updated reader. The previous command line tool rejected this record and accepted the earlier 207-minute mix. Nothing went to the public pool.

## Verify the recording

The replacement took 56,055 bytes. All 20 reads recovered the original 650 sections and 612 landmarks with identical IDs. The median decode took 4.64 ms on the Mac. The slowest took 5.09 ms. The four earlier exports matched their saved bytes exactly.

The command line validator returned the same record name and bytes for all five recordings. It rejected duplicate section and landmark IDs, a nonempty ID slot, missing and extra IDs and a locked edit.

The test with 1,920 IDs failed on the old code and passed on the new code. All 22 focused checks passed.

## Reopen both reply orders

The storage test now compares every available saved result with direct alignment on the final grid. Previously it skipped that comparison on a combined reply if the timing stayed the same.

The Mac replayed all 48 historical registrations. The combined replies took ten pages. Sections before rhythm took 14 pages. Both orders restored 48 rhythm results, 6,460,856 waveform bins, 47 arrangements and 47 usable cue sets. Hello Sailors still needs its arrangement.

Retro Party kept its grid, 1,402,997 waveform bins, 650 aligned sections and eight suggested cues. It still lacks an accepted key and needs bar analysis. Across the 48 recordings, 45 need preparation, four lack an accepted key and 12 have older arrangements. The groups overlap.

The [three saved crates](r1172-crate-preparation.md) kept all 138 arrangements and usable cue sets in both reply orders. Both runs matched the earlier timing counts and audit flags. Of the 138 recordings, 119 had no audit flags. These results include 39 simulated registrations.

## Check playback separately

The [Mac replay](r1186-playback-timing.md) loaded the 64-minute mix 12 times with the other deck looping. The longest queue gap took 19.52 ms. Four first loads exceeded 16.67 ms. The slowest scheduled cue took 9.37 ms to reach its handler and 17.68 ms to reach SwiftUI. Pending mount took up to 7 ms, opening return 13 ms and transport commit 42.32 ms.

All cue updates reached SwiftUI before commit. The renderer reported zero missing frames, read misses and I/O errors. The iPad remains on hold. These checks cannot establish installed coverage, physical touch response, display timing or audible continuity.

## Evidence

The private files in `TestBuilds/r1187` use `8871591da` and the patches beside the logs. See `original.sha`, `Baseline.log`, `before.log`, `pack.log`, `Final.log`, `allOrders.log` and `reject`. The original Mac analyser stays on its earlier version. Check its final export separately.

The first storage comparison lacked timing rows for the combined replies. See `snapI` for those logs. The final comparison used `Final.patch`. See `verified/verification.csv`, `verified/storage.log`, `verified/split.log`, the three crate logs, `load.txt` and `cost.txt`.
