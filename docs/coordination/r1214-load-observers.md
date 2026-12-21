# R1214 · Keep one observer on the playing deck during the Mac replay

The replay checks that loading A leaves B unchanged. Swift Observation keeps this check until a tracked value changes. The test added a new check for each load. A successful run never fired any of them.

The replay now sets up this check once before the first load. It checks the result on every pass. A change between two passes also fails the test. This change affects the Mac replay only.

## Count the entries separately

A temporary probe counted entries in the model and selected child objects in the same offscreen Mac window. Both runs used the same 48 loads and deck commands. Both used the same executable. A test flag selected the number of observers.

| Point in the run | One check per load | One check per run |
| --- | ---: | ---: |
| Before selection | 167 | 167 |
| After one load | 309 | 309 |
| After four loads | 345 | 312 |
| After eight loads | 389 | 312 |
| After 24 loads | 565 | 312 |
| After 48 loads | 829 | 312 |
| After window removal, before model shutdown | 531 | 14 |

After 48 loads the difference was 517 entries. Each of the 47 extra checks registered with 11 stores. These included the track, waveform, controls and load state on the playing deck. The largest set for one property had 76 entries in the first run and 29 in the second.

The probe covered only the objects it inspected. The app excludes this probe and the replay. These results cannot explain the [A10X observation stacks](r1110-a10x-stalls.md) or the 13-second freeze.

## Measure the loads without the probe

Nine focused tests passed. The [64-minute replay](r1212-waveform-pressure.md) used the saved library with hotcue pads open and a four-second loop on B. The test scheduled one synthetic headphone cue on B per load. The early cue fell due 4 ms after selection. Later cues fell due 1 ms after a playback update began.

| Cue timing | Loads | Median response | Worst response | Responses over 16.67 ms | Loads with long gaps |
| --- | ---: | ---: | ---: | ---: | ---: |
| After selection | 96 | 11.93 ms | 18.79 ms | 9 | 25 |
| Second update | 48 | 3.72 ms | 11.56 ms | 0 | 16 |
| Third update | 48 | 3.92 ms | 5.57 ms | 0 | 21 |

The cue time ends at a SwiftUI callback. Across 192 loads, the pending view mounted within 13 ms. The source returned within 21 ms. The worst transport commit took 55.94 ms. These stages cannot establish visible response or first playable sound.

In 62 loads the main queue had a gap over 16.67 ms by transport commit. Of these gaps, 60 began at selection. The worst gap before commit lasted 21.60 ms. One of the 62 loads also had a 24.28 ms gap from 48.24 to 72.52 ms. It crossed the commit at 48.30 ms. The second update began at 72.71 ms.

All loads kept the playing loop, 168 sections and eight suggested cues. The offline renderer reported zero missing frames, read misses and I/O errors. It released the stream buffers. Check both displays, physical touch and audible output on A10X after the hold.

Private evidence in `TestBuilds/r1214` uses cf52caf74 with the patch beside each log. See `probe.patch`, `observer-results.txt`, `final.log`, the four verified logs and `Verified-report.txt`. The probe runs have separate logs. They contribute no timings to the table.
