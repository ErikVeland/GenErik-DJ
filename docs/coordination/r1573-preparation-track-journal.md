# R1573 · Keep beatgrid saves off the Music registration queue

A manual beatgrid edit saved the full library on the actor that registers newly selected Music tracks. A registration that followed the edit could wait for the full save.

The test used disposable copies of the 6,036-track private R1456 workspace. It moved one saved beatgrid origin by 128 frames and registered the verified R1235 peer recording. Each reopened copy kept the new grid, original key, deep rhythm and all 21,985 waveform bins. It also kept the new registration and load event.

Manual preparation edits now use the [track save path for recovered waveforms](r1570-recovered-waveform-save.md). The worker prepares a single track journal update. A full journal or an older workspace uses the background full save. The library actor checks the current revision before commit. A concurrent registration can advance the revision, and the edit then retries against that revision.

The service saves consecutive edits in order. Applying a shared beatgrid checks the current preparation and playback gate before it saves. A stale shared grid leaves the current preparation intact.

## Results

The normal journal runs requested registration 20 to 25 ms after the grid save. One baseline ran between the two revised runs. Times below are in milliseconds.

| Measure | Baseline | Revised |
| --- | ---: | ---: |
| Music registration | 2,133 to 2,190 | 24.30 to 26.37 |
| Beatgrid save | 2,140 to 2,198 | 46.61 to 50.83 |

A separate pair started with a full journal. The registration took 2,220 ms on the baseline and 23.45 ms on the revision. The revised full save took 4,055 ms. It prepared the snapshot again after the registration advanced the revision. The baseline finished saving in 2,224 ms before the registration returned.

Five focused Mac Release tests passed across nine cases. The held-save check let a registration and its load event commit while the worker waited. Both grid edits then committed in order. It checked both the journal and full-save branches. The iOS SDK parsed the changed Swift source.

The network-denied waveform recovery test passed after correcting the local replay settings filename. Eight mounted R1235 loads each restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,133,504 stereo frames with zero stream faults.

All eight first changed headphone buffers exceeded 16.67 ms. They arrived in 34.37 to 48.47 ms. Two later threshold readings reached the same reference sample, frame 964,616, at 82.97 and 120.11 ms. The first changed buffer is a separate measure from the reference threshold. [Cue buffer phase](r1359-repeat-cue-buffer-phase.md)

`TestBuilds/r1573` retains the source patch, binary digests, timed probes and logs. The original workspace and R1235 fixture checksums matched after replay. The reported freeze, physical A10X response and eight-hour set remain open.
