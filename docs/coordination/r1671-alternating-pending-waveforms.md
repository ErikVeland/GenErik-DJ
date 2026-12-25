# R1671 · Verify the pending waveform while Music waits

The [alternating replay](r1670-mixed-preparation-replay.md) verified the full waveform after Load. This check uses the same mounted playlist, two recordings and four-second peer loop. Music holds its reply so the test can examine the pending deck before source opening completes.

The test compares the complete pending waveform with the saved bins for the selected recording. It also checks the pending track ID and requires the sample to precede the Music reply. These checks apply to the alternating saved-preparation replay with a reply hold of at least 100 ms.

The partly open and expanded runs use a 100 ms hold and Cue due at 4 ms. A separate partly open run holds each recording for 13.25 seconds and sets Cue due at 500 ms. Both keep 512-frame blocks and the 16.67 ms deadline.

## Pending waveform checks

All 16 loads with a 100 ms hold matched the selected recording's ID and every saved bin before Music replied. Times to the pending sample start at selection. Cue times start at the scheduled deadline.

| Browser and recording | Complete pending waveform sample | First changed Cue buffer |
| --- | ---: | ---: |
| Partly open, mix | 43.80–58.91 ms | 43.15–54.12 ms |
| Partly open, second recording | 44.79–53.96 ms | 46.19–54.54 ms |
| Expanded, mix | 25.22–53.00 ms | 23.71–44.47 ms |
| Expanded, second recording | 35.79–46.65 ms | 35.00–39.72 ms |

The peer matched 2,607,616 stereo frames with zero stream faults. All 395 checked headphone buffers matched after the fade. Every Cue exceeded 16.67 ms while Music still held its reply. This check measures the pending waveform data. Physical display and touch acceptance remain open.

## Long hold

The first long run kept both full waveforms available before the Music reply. The main queue ran 1,646 and 1,649 callbacks during the two waits. The peer matched 2,202,624 stereo frames with zero stream faults. The first changed Cue buffers took 9.60 and 17.39 ms.

The mix reached Ready with its full waveform, but the replay found zero sections and cues on its first preparation check. It reported two saved-arrangement failures. The second recording returned nine sections and seven actionable cues at the same check. The long hold reproduces a preparation handoff gap in the Mac replay. The reported 13-second display freeze still needs a matching trace.

The run with the exact pending-waveform check reproduced both arrangement failures. It observed the mix's 168 sections and eight cue slots at 31.79 ms after transport commit, 3.65 ms after the failed check. The second recording had its preparation at the first check. Both pending waveforms passed the exact comparison and the peer matched 2,207,744 frames with zero stream faults.

The archive keeps both failing runs. [R1288](r1288-saved-arrangement-at-load.md) reported longer first queue gaps when its trial published the arrangement at commit. The timing here records when the current restore becomes available.

`TestBuilds/r1671` contains the settings, input and executable digests, logs and timing analysis.
