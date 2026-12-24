# R1582 · Time preparation of the first Music export

[R1579](r1579-verified-music-export.md) removed a second full-file check. This replay times the work before the first load request. It uses the same app code and the authorised 64-minute R1235 mix. Each run starts without a registration for the incoming recording.

The Mac probe uses the existing analysis timers. Its test provider starts the fallback task on the main actor so the task inherits the timers. The analysis and save work still use the existing workers. The clock starts after the provider makes the temporary export and just before it releases the export to the app.

| Measure | Run 1 | Run 2 |
| --- | ---: | ---: |
| Export release to load request | 3,934 ms | 4,007 ms |
| Complete source check | 1,678 ms | 1,724 ms |
| Decode and waveform calculation | 2,112 ms | 2,157 ms |
| Save preparation and commit | 35.48 ms | 32.25 ms |
| Total wait for the analysis and save workers | 0.17 ms | 0.18 ms |
| Export release to Ready | 3,947 ms | 4,025 ms |

The source check and waveform decoder account for 96 to 97 per cent of the interval before the load request. The save took less than 36 ms. Further work on the first export should reduce the measured waveform cost or reuse preparation after an exact source check.

The separate sampled run found 389 of 934 decode samples in the channel-power scan. `AVAudioFile` reads accounted for 229 samples. The scan measures the stereo channels and their downmix before it calculates peaks and RMS. The sampled run took 5.43 seconds to reach Ready.

Both runs checked the complete 1,370,406,384-byte export once and reused that check for the playback asset. They reopened the load event and all 388,437 saved waveform bins. The peer loop matched 524,288 stereo frames across the two runs. The mounted early cue is a separate interval before the source reply. [R1581](r1581-cue-before-source.md)

`TestBuilds/r1582` holds the probe source, app object digests, logs and local fixture check. Physical A10X response, the reported freeze and the eight-hour set remain open.
