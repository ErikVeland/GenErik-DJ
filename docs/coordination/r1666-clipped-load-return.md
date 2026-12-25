# R1666 · Test the clipped Load knob reset at commit

[R1665](r1665-load-return-layout.md) found repeated layout after transport commit with the Load spring active. This candidate kept the release spring and replaced only the clipped knob view once the same native load committed. Reopening or replacing the load cleared the reset.

One Mac Release executable compared the reset with the spring alone. The partly open browser ran the control first. The expanded browser ran the reset first. Both pairs used the mounted playlist slider and held the Music reply for 100 ms. Corresponding releases differed by at most 10.67 ms around the peer loop.

## Result

The reset callback ran 0.114–0.140 ms after commit in all eight candidate loads. It still left hundreds of host layouts after commit. Each table cell gives control then candidate across the three repeat loads at that height.

| Browser | Layouts in the first 50 ms after commit | Median layout CPU in those 50 ms | Layouts after commit through writes | Worst display gap after commit |
| --- | ---: | ---: | ---: | ---: |
| Partly open | 247 → 444 | 14.18 → 26.52 ms | 1,318 → 1,926 | 15.40 → 14.59 ms |
| Expanded | 392 → 423 | 24.99 → 27.09 ms | 1,338 → 1,727 | 16.33 → 18.54 ms |

The worst repeat display gap after commit fell by 0.81 ms at the partly open height and grew by 2.21 ms at the expanded height. First Cue took 15.05 ms longer with the partly open browser and 21.58 ms longer with the expanded browser. Both differences occurred before the reset. The slowest repeat full waveform arrived 4.26 ms sooner at the partly open height and 1.43 ms later at the expanded height.

**Archive the reset.** Replacing the knob view at commit left the measured layout work in place. The release transaction also affects the deck letters and warning. Keep the verified Load path. A spring change needs to address the animation work itself and preserve visible feedback through release and reopen. The dock ring moved its animation to the existing layer in [R1254](r1254-loading-ring-layer.md).

## Verification

The Mac Release build passed the focused knob ownership and travel checks. The iOS SDK parsed the changed sources. All 16 mounted loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 5,693,440 stereo frames with zero stream faults. All 387 headphone buffers checked after fade matched. Every first changed Cue buffer still exceeded 16.67 ms.

`TestBuilds/r1666` holds the candidate patch, build logs, binary digest, replay settings and results. The reported freeze, A10X comparison and eight-hour set remain open.
