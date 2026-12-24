# R1575 · Bound the section cache across deck replacements

Each distinct loaded recording could leave its section data in memory after another track replaced it. Section arrays, their preparation contexts and observation slots stayed resident. The existing waveform cleanup already kept the sources that the decks still use.

Deck cache cleanup now keeps sections for loaded, committed and pending recordings. It also keeps the most recently replaced recording on each deck for a quick return. An accepted load updates that previous recording. A failed load keeps sections available on the outgoing deck. Eject releases the hold for that deck.

Earlier recordings reopen their saved sections through the existing background reader. The ordinary arrangement and cue files still own the saved preparation.

## Private replay

The Mac replay used three verified R1235 audio exports and their saved arrangements from the private R1456 workspace. It loaded them through the normal deck load path in 12 transitions. The peer played a four-second loop from the authorised recording.

The baseline retained three section records after the third load and throughout the subsequent rotation. Nine returns already had sections in memory. The peer matched 246,272 stereo frames across one loop wrap.

The revision retained two section records from the second load onwards. All three immediate returns kept warm sections. The six older returns reopened the exact saved section files in 0.76 to 2.41 ms. The recorded baseline and revised replay kept the same saved bytes. The peer again matched all 246,272 stereo frames.

## Focused checks

Five Mac Release tests passed across 16 cases. They cover the playing deck, a failed replacement and a return while the previous section file is unavailable. They also check older saved replies and an interrupted waveform read. The iOS SDK parsed the three changed Swift files.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,142,208 stereo frames with zero stream faults. First changed headphone buffers arrived in 28.87 to 49.34 ms. All eight exceeded the 16.67 ms limit.

`TestBuilds/r1575` retains both replay binaries, source patches, settings and raw logs. The archived workspace and R1235 fixture digests matched after the runs. The reported freeze, physical A10X response and eight-hour set remain open.
