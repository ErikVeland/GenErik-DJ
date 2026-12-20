# R1137 · Registration and response during a load

The [earlier Mac run](r1134-source-handoff.md) took 2,240 ms from the first registration request to the playback load request. The old trace cannot distinguish a busy library actor from delayed UI work.

The trace now records entry to the library actor, registration completion, return to the main actor and adoption. A cancelled request checks cancellation before it changes the library. A controlled test held the library, selected a track and queued Play. The deck accepted Play while the registration was still waiting. It played after release.

## Loop replay

An 8 ms main queue timer ran during each selection in the offscreen Mac test. The gap includes the time from selection to the first callback and the time from the last callback to the transport commit. The test forces layout in the selection turn. It cannot measure display presentation or physical touch latency.

| Mac run | Loads | Median worst gap per load | Worst gap | Worst transport time |
| --- | ---: | ---: | ---: | ---: |
| Ordinary | 44 | 39.62 ms | 44.33 ms | 109.93 ms |
| With stack sampling | 44 | 42.61 ms | 100.57 ms | 241.13 ms |

Both worst gaps began at selection. The ordinary run mounted the pending view in 7 ms at the median and 11 ms at worst. The decoder was ready within 2 ms on every ordinary load. On the two new registrations the actor finished within the same millisecond in the integer trace. Return to the main actor took a further 13 and 16 ms. Neither run reproduced the 2,240 ms wait.

The 13 focused checks passed. The sampled replay also passed its audio and ownership checks. Both runs kept the peer loop and matched every opening. The offline stream reported zero missing frames, read misses and I/O errors. The 64 MiB stream allocation returned to zero.

The sampled main thread included a fallback waveform path stack in 914 of 5,341 samples. The profile covers the whole run. It does not locate those samples within the first callback gap. A private single-pass path trial preserved all 128 paths. Its small and inconsistent timing change did not justify a source change.

See `TestBuilds/r1137/measure.patch`, `measure.log`, `sampled.log`, `sampled.sample`, `response.py` and `paths.log`. Keep the A10X hold in effect. After the hold, check real display gaps, touch response and external audio throughout the load and the long set.
