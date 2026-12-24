# R1626 · Keep Music registration responsive during a reviewed preparation save

Applying a reviewed external grid or key change encoded and saved the full workspace on the library queue. Music registration used the same queue. The first Mac probe reproduced a 2.48-second registration wait.

The worker now checks the reviewed changes. The existing staged-save path encodes and writes the replacement file on the worker. The library queue checks the revision and stored files before it commits the replacement. If a Music registration changes the revision, the save checks the proposal against the newer snapshot. The existing review checks protect newer grid and key edits and stop the save if the playback context changes.

## Private comparison

The Mac probe uses copies of the real 6,037-track workspace and its playback journal. It supplies one controlled grid change and asks to register the authorised R1235 peer six milliseconds after it starts the reviewed save. It checks the grid, other track records, Music source and load event after reopening.

| Order | Control registration | Revised registration | Control grid save | Revised grid save |
| --- | ---: | ---: | ---: | ---: |
| Control first | 2,469.50 ms | 20.99 ms | 2,457.43 ms | 2,453.78 ms |
| Revised first | 2,531.00 ms | 19.32 ms | 2,519.83 ms | 2,429.31 ms |

Both revised registrations finish before the grid save. All four runs reopen with the expected grid, Music link and history. The grid save still takes about 2.4 seconds.

## Verification

Four focused Mac tests passed across eight cases. They cover registration during the save, fixed and adaptive grids, grid clearing, protected tracks, a changed grid, an invalid clock and cancellation. The iOS SDK parsed the changed Swift source.

The two mounted R1235 replays covered eight loads. Each restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 2,126,848 stereo frames with no stream faults. All 190 checked headphone buffers matched after the fade. Early Cue reached the headphones in 26.54–48.02 ms against the 16.67 ms limit.

The repository checker reports the same ten broken archive links as the control. The reported freeze, physical A10X response and eight-hour set remain open. `TestBuilds/r1626` holds the tested patch, binary digests and replay results.
