# R1618 · Let the other deck register while a mix hint saves

An early mix hint adds a provisional grid and key after a Music load. The save encoded the pending playback journal on the same library queue that accepts the next Music selection. In two runs with the private library, all 48 second-deck registrations waited for the hint save.

The hint save now uses the existing playback history encoder. If a registration or edit advances the library revision during encoding, the hint checks the current source and grid again. The save commits only if the workspace and journal are still current. An edit that sets a manual grid takes precedence.

## Private comparison

Each run copies the archived library with 6,037 recordings, 262 events and a 319,712-byte journal. It opens each authorised R1235 recording before timing registration. The probe requests the second registration 0.75 ms after it starts the hint save. Each run reopens its copy and checks the metadata, both Music links and the event sequence.

| Run | Registration median / worst | Hint save median | Registrations before the hint saved |
| --- | ---: | ---: | ---: |
| Initial control | 45.84 / 59.55 ms | 31.91 ms | 0 of 24 |
| Control first | 53.73 / 82.01 ms | 37.86 ms | 0 of 24 |
| Revised second | 34.01 / 43.64 ms | 72.96 ms | 24 of 24 |
| Revised first | 34.94 / 43.60 ms | 73.13 ms | 24 of 24 |
| Control second | 52.06 / 61.53 ms | 35.85 ms | 0 of 24 |

The second registration finished 17.12 to 19.72 ms sooner at the median in the two paired comparisons. The hint save took 35.10 to 37.28 ms longer. It includes another encoding pass so the pending journal records both changes.

The four core tests check registration and a manual grid edit during encoding. They also check failed write retries and verify that an independent workspace save survives. The interface test checks that the deck applies and saves a matching hint. All five passed. The iOS SDK parsed the changed Swift source.

## Mounted R1235 replay

All eight loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,128,896 stereo frames with zero stream faults. All 199 checked headphone buffers matched after the fade.

The early Cue took 20.16 to 51.73 ms, above the 16.67 ms limit. Compared with R1617, the slowest repeat Cue took 5.68 ms longer with the partly open browser. It took 7.41 ms less with the expanded browser. The isolated registration comparison establishes the timing gain.

The reported freeze and physical A10X response remain open. `TestBuilds/r1618` holds the tested patch, input and binary digests, paired registration logs and mounted replay results.
