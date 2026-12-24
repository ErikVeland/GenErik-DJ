# R1611 · Restore saved sections before the catalogue lookup

[R1605](r1605-retained-rhythm-before-lookup.md) saves verified rhythm replies already on disk before it asks the catalogue for other records. The same page could still wait for that lookup before applying its saved sections. In the Mac baseline, four recordings had full rhythm when the lookup started. Zero had a usable arrangement with automatic cues.

The page now checks its retained section replies on the idle file queue. When rhythm is complete, it applies each verified reply against the current grid before lookup. The existing writer preserves manual corrections. Playback protection, consent and the catalogue version guard the write.

The page skips requests for a current arrangement it restored locally. A recovered legacy arrangement can serve the deck while the page asks for the current version. A failed local write keeps the reply for the normal save attempt after lookup. An unfinished request keeps the page at its current position.

## Verification

The authorised archive test removes four arrangement caches from a temporary copy and keeps the original replies. At the start of the offline lookup, all four saved arrangements reopen with automatic cues. The control reopens none at that point. The recovered recordings keep exact waveform bins and protected preparation. The crossed rhythm reply stays unresolved.

The larger sections-first replay handled simulated partial replies across 41 catalogue pages. It reopened sections and automatic cues for all 152 recordings. Twenty-nine focused Mac Release tests passed. They cover playback protection, repair, interrupted writes and an upgrade from locally recovered version 6 sections to version 8.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The looping deck matched 2,135,040 stereo frames with zero stream faults. All early Cue responses exceeded 16.67 ms. The iOS SDK parsed the changed application file.

`TestBuilds/r1611` holds the baseline failure, exact source patches, binary digests and network-denied replay results. Live pool coverage, physical A10X response and the eight-hour set remain open.
