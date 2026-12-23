# Flex Grid: real-music timing audit

Two requested recordings reproduced missing adaptive maps in the production
first and deep passes. The deep analysis completed and reopened unchanged.
The recordings are private fixtures; this repository contains no audio.

| Recording | First-pass BPM | Deep tempo candidate | Beat interval outliers | Bar spacings of four | Adaptive candidate |
| --- | ---: | ---: | ---: | ---: | --- |
| Faded Silence (Discosid's Throwback Thursday Mashup) | 125.018 | 125.416 | 11/741 | 167/196 | none |
| Pinball Number Count (DJ Food Re-edit: Special Extension By Strictly Kev) | unresolved | 160.081 | 247/511 | 47/203 | none |

The observed peaks are model outputs, not verified musical annotations.
Faded Silence also has a one-half-beat period region in the model output.
The Pinball edit has bar spacings between one and eight observed beats.
Do not infer meter or supply a grid from these observations alone.

The current candidate fitter requires a ±12% interval band and 90% four-beat
bar consistency. BeatTiming and native alignment assume four beats per bar.
A variable tempo grid is not yet a variable meter grid.

Use tools/flex_grid_checkpoint_audit.py on existing complete DeepAnalysis
checkpoints to verify exact window identity/digest and report timing evidence
without changing a library. The two focused tool tests cover a consistent
four-beat series, irregular bar observations and a corrupted window.

Next: disambiguate subdivision and octave changes with verified beat and bar
annotations. Extend the timing representation with explicit bar anchors
before changing native alignment, beat jumps, loops or waveform labels.
Compare fixed and adaptive maps against the same reference anchors across
the whole track; preserve locked and user-edited grids. Classify each
recording as verified fixed, verified variable, unresolved or unexamined.
Existing analysis flags alone cannot establish timing accuracy.
