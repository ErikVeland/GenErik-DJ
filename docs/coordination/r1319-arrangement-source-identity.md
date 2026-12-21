# R1319 Verify the audio before preparing sections

The library can reopen a Music source between rhythm and arrangement analysis. The arrangement reader previously checked sample rate, frame count and whether it could read the channels. It could prepare a different decode with the same dimensions under the saved recording identity.

The arrangement worker now checks the source digest before and after it writes temporary PCM. It also checks the exact channel count, sample rate and frame count. It publishes the PCM only after these checks pass. A changed source leaves any earlier result in place. The existing cached arrangement path still uses the saved sections and cues.

## Private R1235 source comparison

The Mac reused three MP3 pairs from [R1312](r1312-cross-decoder-preparation-audit.md). Each pair had the same sample rate, channel count and frame count. All six audio identities matched their respective decoded files. The paired files had different digests. The Mac tested each source against both saved identities.

| Structure PCM result | Previous reader | Revised reader |
| --- | ---: | ---: |
| Exact sources accepted | 6 of 6 | 6 of 6 |
| Crossed sources accepted | 6 of 6 | 0 of 6 |

All six exact writes produced the same PCM bytes as the control. Each crossed control wrote PCM from the other identity. The three clips were about 4.5 to 15.5 minutes long. Exact writes took 162 to 571 ms before the change and 339 to 999 ms after it on this Mac. The extra reads run on the arrangement worker. These timings cover the PCM write and source checks.

## Offline arrangement replay

The Mac ran the library preparation path for one of the saved recordings in a disposable workspace. The crossed source produced no arrangement or cue change. The exact source produced 18 sections and seven section cues. The app reopened these results without an audio source and kept the saved manual grid, the test manual cue and all 27,072 waveform bins. Complete arrangement preparation took 88 seconds with the Mac vocal model running on the CPU.

Four focused Mac Release tests passed. They cover exact source checks, clean rejection, output replacement and the existing playback source checks. The repository check reported the same ten historical broken links.

`TestBuilds/r1319` holds the private verification source, input digests, run logs and comparison. The iPad and delivery hold remains active. The physical freeze, device overhead and wider offline library coverage remain open.
