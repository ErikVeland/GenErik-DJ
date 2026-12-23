# R1524 · Prepare waveform saves off the library queue

The library previously encoded the full snapshot on its serial queue when it saved a completed Music waveform. The same queue accepts new Music registrations. [R1504](r1504-playback-history-encoding.md) moved journal encoding off that queue. Full waveform saves use a separate path.

The shared analysis save worker now validates, compacts and encodes the snapshot. The library actor checks the revision and commits the atomic write. If a Music registration or edit advances the revision, the worker prepares the save again with the current library. If a separate writer changes the library file or journal, the actor rejects the stale result. The save still requires the same recording and full waveform coverage.

## Mac Release checks

Six focused tests passed. One test held a prepared save during a grid edit, a Music registration and a playback event. The retry kept all three changes and the complete waveform after reopen. A separate test verified that a new workspace save survives an older pending save. The iOS SDK parsed the changed source.

## Registration during a full waveform save

The probe used the exact R1235 mix file. Its opening fingerprint and length matched the private replay manifest. The production decoder read all 171,300,286 frames and produced 388,437 bins. Each run started with a new copy of the R1455 library and journal. The library file was 39,498,403 bytes and reopened with 6,037 tracks and 262 events.

The control uses the archived TDJCore Release object from `f84804db`. The probe registered the mix under a new test identity and started saving its complete waveform. After about 20 ms, the probe requested a second registration. The returned snapshot verified which operation entered the library first.

The probe reopened each workspace and verified both registrations, both new load events and the complete waveform. The original archive stayed untouched. The first two pairs overlapped the Release build. Use the later pairs for timing.

| Run | Registration wait | Waveform save elapsed | Registration entered before the save |
| --- | ---: | ---: | --- |
| Control first | 2,181.35 ms | 2,186.40 ms | No |
| Candidate second | 22.45 ms | 4,246.03 ms | Yes |
| Candidate first | 25.87 ms | 4,341.74 ms | Yes |
| Control second | 2,195.44 ms | 2,204.13 ms | No |

The new registration advanced the revision and caused a second encode in each candidate run. That increased the time to save the full waveform. The actor still writes the prepared library file before it accepts the next change.

## Mounted browser replay

Both builds loaded the private mix from the partly open browser. The other deck played a four-second loop. Each build made four loads with immediate Music replies and four with replies held for 100 ms. The replay checks the normal handoff with the saved waveform.

All 16 loads restored 388,443 saved bins, 168 sections and eight cues. The playing deck matched 4,264,960 stereo frames with zero streaming faults. All 16 early headphone cues exceeded 16.67 ms.

The reported 13-second screen freeze and physical A10X acceptance remain open.

`TestBuilds/r1524` holds the exact patch, binary digests, probe source, replay settings and logs. The repository check reports the same ten historical archive links as the control.
