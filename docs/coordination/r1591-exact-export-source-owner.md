# R1591 · Relink a Music entry to its exact saved recording

An existing Music registration can refer to a different recording from the one in its playback export. On the previous build, that registration took priority even when the library already had a complete match for the export. The load decoded the waveform again and still failed the source check.

The app now checks for an exact saved recording when it verifies a private export. The file digest, sample rate, frame count and channel count must agree before the app reuses its full saved waveform. The library save transfers the Music entry to the exact recording in one operation. The previous recording keeps its preparation and other entries.

## Private baseline

The replay uses the authorised 64-minute R1235 mix. The old Music registration has 171,303,025 frames at 44.1 kHz. The prepared recording and its playback export have 171,300,286 frames at the same rate. The two recordings use separate cues. The prepared recording also has a locked manual grid, corrected key and cue loop.

On R1590, the load failed after two transport source checks and one waveform decode. The Music entry still belonged to the old recording. The playing deck matched 352,256 stereo frames.

## Exact recording recovery

The same load on R1591 reached Ready and linked the Music entry to the prepared recording. It opened a streamed asset and restored all 388,437 waveform bins. The bins matched the R1585 saved result. Both recordings kept their manual preparation and cues. The playing deck stayed sample-exact through a loop wrap.

| Music entry | Export release to Ready | Full source reads | Fresh waveform decodes | Peer frames matched |
| --- | ---: | ---: | ---: | ---: |
| Old registration | 5.55 s | 2 | 0 | 284,160 |
| New Music alias | 1.75 s | 1 | 0 | 262,144 |

The old registration still needs a source check before the app knows it must retry. The retry verifies the complete export and passes that proof to transport. Both source checks took 3.45 seconds in total. The save that updates both records took another 2.05 seconds on the background worker.

## Verification

Five focused Mac Release tests passed across 17 cases. They cover matching and mismatched clocks, changed source files, damaged waveform caches, and playback when the other deck is active. The iOS SDK parsed the changed source.

Eight ordinary mounted loads with held and immediate Music replies restored 388,443 bins, 168 sections and eight cues. The playing deck matched 2,139,136 stereo frames with zero stream faults. The first changed headphone buffers took 34.42 to 60.22 ms. All eight exceeded 16.67 ms. The early cue deadline, reported freeze, physical A10X response and eight-hour set remain open.

Three earlier probe runs reached Ready and saved the exact bins before the diagnostics failed. The report records one transport request marker per selection and a worker trace per attempt. The final probe checks the two workers and counts the full source reads from both attempts. `TestBuilds/r1591` retains those runs, the source and binary digests, and the passing results.

## Decisions from earlier trials

- Keep the browser dismissal and layout baseline. Trace the work before the first cue handler and identify a specific cause before changing either path again. Search focus moved to a smaller view in R1589, and the first layout started later in all four pairs. [R1581](r1581-cue-before-source.md) · [R1589](r1589-scoped-search-focus.md)
- Keep the R1585 waveform handoff. R1586 moved the work earlier and delayed transport. Prioritise skipping verified work. Compare the first and slowest repeat cue, full waveform and transport with the same mix and browser height. Require sample-exact peer audio. [R1585](r1585-exact-export-waveform-reuse.md) · [R1586](r1586-export-waveform-handoff.md)
