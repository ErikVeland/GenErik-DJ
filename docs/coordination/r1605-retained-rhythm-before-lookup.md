# R1605 · Restore retained rhythm before the next lookup

An interrupted catalogue save can leave verified rhythm replies on disk. The restart path checked those replies but waited for the remaining network request before it saved them. An unrelated lookup could delay progress with data the app already had.

The catalogue now saves the retained replies for the current page before it asks for new ones. Both paths use the same identity and full-coverage checks, library journal and playback gate. A failed save leaves its replies available for another attempt. The lookup still controls when the catalogue advances its cursor.

## Private archive replay

The replay copies five recordings from the authorised archive and saves their sections. It forces a library write failure, then supplies four exact rhythm replies and one reply from a different recording. The app restarts on the copy with network access disabled. When the remaining request starts, the test opens the library and its journal again. The request then fails with an offline error.

The control had saved zero of the four retained results when the request started. The revised build had saved all four. The test reopened complete rhythm, exact waveforms and usable arrangements with automatic cue data. The saved grid and key protections passed. The app rejected the crossed reply. It removed the four retained reply files after the journal saved their results.

Three focused Mac Release tests passed across ten cases. They cover consent, playback protection, partial replies, retry delays and reopening saved sections. The iOS SDK parsed the changed source.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,127,872 stereo frames with zero stream faults. All 203 headphone buffers checked after the fade matched their target. The early cues took 23.70 to 52.12 ms and exceeded the 16.67 ms limit.

`TestBuilds/r1605` holds the test and application patches, binary digests and network-denied replay logs. This check covers retained replies on the current page. The two unmatched archive recordings and physical A10X acceptance remain open.
