# R1143 · Save track registration with load history

The [saved workspace replay](r1142-library-replay.md) isolated a delay in the library actor. Each new registration caused its next event to rewrite the entire 33 MiB library. Later registrations waited for that write.

The library service now stages the changed tracks until it records a history event. It stores their waveforms in the existing waveform cache. It adds the compact track metadata and the event to the same atomic history write. An ordinary event can copy encoded registrations without decoding the track models. A new workspace still gets its first full save.

Recovery replays events and registrations in revision order. It skips revisions already in the full snapshot. The reader still accepts event-only journals. A subsequent full save consolidates the changes and removes the journal. An older build cannot read the new track updates from the journal. Preserve the current workspace and consolidate it with the new reader before any downgrade.

## Mac verification

On `d2dac7721`, the new test found two full rewrites and no pending journal. After the change, 12 focused checks passed. Another run passed 11 checks, including a failed journal write followed by a successful retry. The tests reopened two new registrations and a source replacement, checked event order and waveform hydration, and restored a stale journal after a full save.

Each offscreen run had two new registrations and ten repeat selections with the peer loop active. Both openings in the fixture matched the saved fingerprints in playback. These are Mac times in milliseconds.

| Run | First registration queue wait | First transport commit | Second transport commit | Worst callback gap |
| --- | ---: | ---: | ---: | ---: |
| Original | 7,078 | 7,267.52 | 1,756.89 | 47.97 |
| Journal | 1 | 190.34 | 254.65 | 46.03 |
| Journal repeat | 0 | 184.51 | 1,519.29 | 47.11 |
| Journal after waiting for peer writes | 3 | 436.97 | 342.03 | 44.06 |

The peer write in the control took 16.33 ms, down from 6,384 ms. The second selection in the repeat took 1,398 ms inside registration. One flush after transport commit took 1,585 ms. Each run kept the peer loop, reported no missing frames or read errors and released the stream allocation.

A separate service test ran during a competing analysis test. The first registration took 2,581 ms. It recovered all 6,039 tracks and 202 events. The library file stayed at 34,771,859 bytes. The remaining registration delay needs investigation.

See `TestBuilds/r1143/red.log`, `green.log`, `retry.log`, `actor.log`, `before.txt`, `results.txt` and the logs and patches for each replay. No iPad state or public records changed. The main queue measurements cannot establish physical response, audible continuity or long-set readiness.
