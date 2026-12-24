# R1530 · Compare keeping the detail opening through transport acceptance

[R1529](r1529-mounted-cue-windows.md) located a cue delay while the detail waveform mounts during transport preparation. The first immediate-reply load waited 15.97 ms for the main thread to receive the completed asset. The detail waveform mounted inside that interval.

The trial keeps the existing opening renderer for a direct native load at frame zero until playback accepts the track. It uses the saved or decoded bins for that load. The deck publishes its track and transfers saved waveform preparation at the usual stage. The browser dismissal and the input check for an unaccepted load keep their existing timing.

Seven focused Mac Release tests passed across 12 cases. They cover saved waveform coverage, the incoming timing, cancellation, queued Play, browser ownership and touches before acceptance. The iOS SDK parsed both changed source files.

## Mounted cue comparison

The control uses app and test source at `52a12ce6`. Each offline process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts at 346 points. The Load slider selects the private 64-minute R1235 mix once and repeats it three times. The other deck plays a four-second loop. The renderer uses 512-frame blocks and the 16.67 ms cue limit.

Two pairs use immediate Music replies and schedule the mounted headphone cue 4 ms after the deck load request. The second pair reverses the run order. Separate checks schedule the cue after transport commit and at selection.

Each cell gives the trial minus the control for the first load and slowest repeat. Times are in milliseconds. The cue column measures the first block with a changed headphone sample.

| Cue and run order | Cue time | Transport commit | Full waveform | Display gap through commit |
| --- | ---: | ---: | ---: | ---: |
| Immediate, 4 ms after load request, control first | −2.26 / −4.46 | −15.17 / −8.39 | −1.65 / +24.24 | −6.05 / −1.97 |
| Immediate, 4 ms after load request, trial first | +2.71 / +7.42 | −8.13 / +8.20 | +9.49 / +33.81 | −7.01 / +4.64 |
| Immediate, 4 ms after commit, trial first | +2.85 / −5.04 | +16.56 / +2.68 | +27.29 / +25.29 | −0.18 / −3.67 |
| Held, 4 ms after selection, control first | +7.18 / −5.00 | −4.64 / −0.78 | +22.68 / +30.30 | −3.34 / −3.60 |

In the load-request comparison, the main thread received the asset 1.02 to 4.21 ms sooner after worker completion. That reduction held across all eight load pairs. The first transport commit arrived sooner in both orders. The slowest repeat cue took longer in the reverse order.

The loaded detail mounted 14.65 to 23.23 ms before commit on all 16 control loads. It mounted 6.00 to 17.58 ms after commit on all 16 trial loads. The slowest repeat full waveform took longer in all four pairs. Late first signals rose from six to nine out of 16. The largest increase in the worst repeat display gap after commit was 1.97 ms.

All 32 loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched all 8,503,296 stereo frames with zero streaming faults.

## Decision

Archive the trial. Keeping the opening through acceptance shortened the asset return wait. It also delayed the full waveform on repeats and missed three more cue deadlines. Keep the current handoff and the phase measurements. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1530` holds the exact trial patch, executable digests, settings and replay logs. The repository check reports the same ten historical archive links as the control.
