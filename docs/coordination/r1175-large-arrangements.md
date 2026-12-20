# R1175 · Keep long arrangements within the pool limit

The [Mac analyser](r1174-mix-analysis.md) finished all six vocal windows of The Wedding DJ. The original exporter then rejected the shared arrangement. That error can have several causes. The previous run did not keep a copy before export.

## What changed

The writer still checks the recording identity, timing, section names and automatic markers. Records of 65,536 bytes or less keep their original JSON. For a larger result the writer tries to compress the complete JSON with zlib. It keeps the same outer audio identity, analysis version and record name. The final record must fit the same 65,536 bytes.

The pool reader checks the outer identity against the track before it expands the data. It accepts one complete stream that expands to at most 512 KiB. It checks both identities and versions, then applies all the original checks. The catalogue uses its file queue for these checks. Older readers cannot read the compact form. The Mac did not publish any records.

## Mac evidence

The test for a large automatic arrangement failed with the original writer. After the change, 22 focused checks passed. They covered locked sections, an incorrect identity, truncated data, trailing bytes, false lengths and the earlier version 6 format. Two additional tests require saved replies. Both passed separately with the historical library.

The control restored all 48 rhythm records and 6,460,856 waveform bins. The app reopened 42 arrangements with usable cue positions. The two lookup modes each took ten pages.

A separate test used the earlier analysis without vocal phrases. The 84,887-byte result occupied 19,485 bytes. The reader retained all 259 sections and 111 landmarks, including their identifiers. The command line validator returned the same bytes. Across 40 reads the Mac took 1.48 ms at the median and 1.89 ms at most. These times exclude layout and display.

The old reader rejected only the compact sample. The new reader found eight cue positions for that recording. The app reopened the extra arrangement with its cues. Exclude this diagnostic sample from coverage. Check the full vocal results for all six mixes before counting them. Verify playback and touch on the A10X after the hold.

## Evidence

The private files in `TestBuilds/r1175` use `aa15e0794` with `pack.patch`. See `before.log`, `pack.log`, `sample.log`, `canonical.json`, `control.log`, `withoutVocalPhrases.log` and `withoutVocalPhrases/legacy.log`. The private Mac runner in `RoundTrip.swift` saves the original result before export and compares it with the decoded record. See `RoundTrip.sha` and `analysis.log`.
