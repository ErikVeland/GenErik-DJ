# R1609 · Record the full waveform handoff on iPad

The Mac replay records two waveform stages. `waveformMounted` marks the first mount of the loaded detail view. `fullWaveformMounted` marks the mount with complete bins. The iPad scrolling view reported its initial appearance. The stationary view skipped both stages.

Seven verified A10X reports contain 25 loads on build 409 and five on build 418. All 30 record the pending view and transport commit. Only six record the loaded waveform mount. The reports contain zero full waveform mount events. [Build 409 audit](r1556-retain-stalled-native-loads.md) · [Build 418 timing](r1232-display-stages.md)

Both drawing paths use the mount check from the Mac replay. The check compares the load token and coverage. The recorder keeps ownership after a preview and releases it after the full mount. If a replacement load takes the deck, the recorder rejects the old event. The stage measures the view mount with complete data. Device footage can verify the rendered waveform.

## Verification

Three focused Mac Release tests passed. They check waveform ownership, touch attribution and trace retention. The iOS SDK parsed the changed file.

The authorised R1235 replay ran 20 mounted loads across the control and revised builds. It checked partly open and expanded dismissal with the peer deck on a four-second loop. Every load recorded the pending, loaded and full waveform mounts in order. For the first revised expanded load, the waveform first mounted at 62.0 ms. The full waveform mounted at 73.3 ms. The first stationary load also recorded separate mounts, 11.5 ms apart.

All 20 loads restored 388,443 bins, 168 sections and eight cues. The peer matched 5,322,240 stereo frames with zero stream faults. `TestBuilds/r1609` holds the verified fixture inputs, source patch, binary digest and replay logs. The physical A10X timing, reported freeze and eight-hour set remain open.
