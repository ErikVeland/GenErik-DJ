# R1584 · Process stereo samples up to the next waveform bin

A separate Mac profile on [R1583](r1583-stereo-waveform-scan.md) found 156 of 397 decode samples in the waveform bin pass. The channel-power scan accounted for 118, and the audio file read accounted for 121. The bin pass mixed the channels and checked the bin length for every frame.

For waveform-only stereo decoding, the app now selects the sample reader once per decoder buffer. It processes each run up to the next bin or cancellation checkpoint. The same accumulator adds each sample in frame order and carries an incomplete bin across buffers. The test for a change in channel choice across a buffer boundary also checks a final bin with one frame.

## First export replay

The Mac replay uses the authorised 64-minute R1235 mix with no incoming registration. The control matches `7eed0215`. Both builds use the same provider, settings and source checks.

| Run order | Time saved in waveform decoder | Time saved from export release to Ready |
| --- | ---: | ---: |
| Control first | 184.46 ms | 172.05 ms |
| Revised first | 125.65 ms | 0.48 ms |

The source check took 104.04 ms longer in the revised-first comparison. The decoder improved in both orders. The Ready timings differed by less than 1 ms in the revised-first comparison.

The recheck used the same revised executable between two control runs. The revised deck reached Ready in 3,352.11 ms. The controls took 3,521.15 and 3,559.86 ms. The revised decoder took 1,566.37 ms, down from 1,735.20 and 1,753.39 ms on the controls.

Across all seven first-export runs, each saved waveform had 388,437 bins and matched the control byte for byte. Each run reopened the load event. The playing deck matched 1,835,008 stereo frames against the reference.

## Verification

Six Mac Release tests passed across 17 cases. They cover partial bins, phase cancellation, cancellation during decoding, persistence and source verification. The iOS SDK parsed the changed source. Both full analysis and waveform-only analysis matched all 1,600 bins on the mono and stereo fixtures across builds.

Eight mounted loads used held and immediate replies. All eight restored 388,443 waveform bins, 168 sections and eight cues. The looping deck matched 2,154,496 stereo frames with zero stream faults. The changed headphone buffers took 37.59 to 58.36 ms. All eight exceeded the 16.67 ms limit.

`TestBuilds/r1584` retains the source patch, CPU samples, verified control objects, probe source and replay evidence.

Physical A10X response, the reported freeze and the eight-hour set remain open.
