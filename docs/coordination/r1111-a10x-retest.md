# R1111 · A10X retest, 19 December 2026

**Release blocked.** The long freeze did not recur. Visible stalls remain. At 15:22 Brisbane time playback had stopped and the iPad was free for Finder Music sync. Build 408 showed the end of the silent test. A normal launch returns to the DJ workspace.

## One hour with the build 407 waveform change

The iPad ran [407](../testing/builds/407.json) from 829e63c24. The separate silent diagnostic ran the same shared code on iPad7,3 with iOS 17.7.11. It used ui3600, display sampling, a shuffled catalog of 115,219 tracks and analysis every 16 seconds. The Mac restarted during the run. The iPad finished the test.

- Over 3,606 seconds, 337,565 audio callbacks peaked at 5.592 ms. The diagnostic recorded zero deadline misses, render failures, invalid timestamps, timing events, recording drops or timestamp gaps.
- During playback, 3,829 of 149,861 display intervals reached 50 ms. The longest was 185.2 ms. Including setup and cleanup, the maximum was 983.4 ms. All 15 sampled gaps over 250 ms fell outside the control clock.
- The test failed. Of 149,779 control batches, 105,775 ran late. Peak delay was 156.0 ms.

[Earlier samples](r1110-a10x-stalls.md) implicated SwiftUI observation cleanup in the long stall. Commit 0f064c83f moved overlay reads out of the scrolling waveform body. The retest did not identify the first bad commit or prove that cleanup caused every load stall.

## Paired Music replay

[408](../testing/builds/408.json) from b49365a39 loaded “22: GenErik in the Open Air II” (64:44) on A. B played “Calling Africa” in a four-second loop. Both fingerprints matched the original iPad sources. The original load event was logged 2.68 seconds after the 102.31-second gap ended. The time of the original tap is unknown.

Two initial loads and 12 extended loads kept the peer loop active at the checks. The extended run used existing Music registrations and a copy of saved settings. The first load included process startup effects. A cold registration remains untested.

| Extended run, 12 loads | Median | Worst |
| --- | ---: | ---: |
| Selection to pending view mount | 60.6 ms | 76.3 ms |
| Selection to display callback after mount | 162.2 ms | 173.5 ms |
| Selection to source open return | 350.9 ms | 512.0 ms |
| Selection to transport acceptance | 716.0 ms | 873.3 ms |
| Longest display interval per load | 199.8 ms | 226.4 ms |

The longest display interval across the run was 280.5 ms during browser expansion. The first extended load ran under Time Profiler. The audio check recorded 85,553 callbacks, a 2.26 ms peak and zero faults. Output was silent and selection was automatic. Physical touch response, frame presentation and audible onset remain unverified.

## Next comparison

Time Profiler sampled main-thread gradient drawing near 80.02 seconds. [409](../testing/builds/409.json) removes a covered deck gradient to test its contribution. It is signed and awaits installation after sync. Compare the same sources and loop with matching profiling conditions. Verify the fingerprints again after sync.

The waveform marker missed deck A. Commit 230b5278d binds it earlier and passed seven focused tests. Builds through 409 omit this change. Verify waveform handoff in a later build. Physical touch, audible playback and the eight-hour set remain open.

Local evidence is in `TestBuilds/r1111/`. The hour used fingerprint `c49e8a02d27e533e5fc18797b9ea5e1405e0afef4eb9f582e716e981913b3e3f`. See `result.json`, `ui-frame-observations.json`, `paired.json`, `extended408.json`, `paired.trace` and `mount.log`.
