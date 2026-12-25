# R1669 · Measure the first graph update during Load

[R1668](r1668-waveform-handoff-timing.md) found a median wait of 39.09 ms from opening worker resume to main-thread receipt on immediate repeat loads. This check divides that wait at the pending mount and host layout markers. It also records the main thread at both browser heights during the full Load gesture.

## Sustained replay

The 192 [ordinary partly open loads](r1647-sustained-mounted-playlist.md) ran with the current app source and immediate Music replies. The dismissal call took at most 0.132 ms. Both host layouts finished before opening result receipt and the Cue handler in every load.

| Wait after the opening worker resumed | First load | Repeat median | Slowest repeat |
| --- | ---: | ---: | ---: |
| Before first host layout | 11.03 ms | 20.45 ms | 27.77 ms |
| During first host layout | 2.66 ms | 6.30 ms | 8.02 ms |
| Between host layouts | 0.72 ms | 1.40 ms | 1.66 ms |
| During second host layout | 0.56 ms | 1.25 ms | 1.52 ms |
| After second layout to opening result receipt | 3.38 ms | 10.06 ms | 15.59 ms |

The slowest opening result waited 51.37 ms and the first changed Cue buffer missed its deadline by 41.48 ms in the same load. The main thread entered the Cue handler before it received the opening result in 128 loads. Source receipt and Cue entry can both wait on the same view work.

## Full Load profiles

The archived Mac Release executable uses the app source from `c9ab866e` and the [R1649 test setup allowance](r1649-large-catalogue-dismissal.md). The app source matches `8c0f7e43`. The two offline runs use the native playlist, the authorised R1235 mix, a four-second peer loop and 512-frame blocks. Each run walks 448 catalogue steps, loads the mix once and repeats the gesture 11 times. The browser starts at 346 or 692 points. Time Profiler and Thread Activity record the same process.

| Wait | Partly open first | Partly open repeat median / worst | Expanded first | Expanded repeat median / worst |
| --- | ---: | ---: | ---: | ---: |
| Opening worker resume to receipt | 36.28 ms | 29.35 / 44.46 ms | 12.74 ms | 16.14 / 32.53 ms |
| Opening worker resume to first layout | 19.44 ms | 14.97 / 24.12 ms | 2.64 ms | 8.42 / 16.26 ms |
| First changed Cue buffer from deadline | 43.40 ms | 35.40 / 53.05 ms | 25.19 ms | 23.94 / 42.75 ms |

The sustained run remains the ordinary timing baseline. These two runs use the profiler to identify work within the measured intervals.

In the wait before first layout, the scheduled SwiftUI update appeared in 189 of 193 running samples at 346 points and all 96 at 692 points. View body or list work appeared in 65 and 35 samples. Sizing appeared in 24 and 12. The named app frames covered several views. Each closest named app frame appeared at most twice per height.

The scheduler recorded a median of 16.96 ms of main-thread CPU before first layout at 346 points and 7.51 ms at 692 points. Before the pending waveform view mounted, those medians were 14.42 and 6.44 ms. The main thread blocked for at most 0.011 ms per load before first layout. After the second layout, Core Animation commit appeared in 58 of 84 and 21 of 35 running samples through opening result receipt.

Keep the [scoped browser observation](r1280-browser-dismissal-observation.md), [clipped selection](r1481-partly-open-playlist-dismissal.md) and [waveform strip reuse](r1643-retained-reload-waveform-strips.md). The measured dismissal call offers little time to recover. Look for repeat view work before the pending view mounts. Check any change against the full Load at both heights, with first and slowest repeat Cue, display gap, waveform and commit.

## Verification

Both profiled replays passed. All 24 loads restored 388,443 bins, 168 sections and eight cues. The peer matched 3,509,248 stereo frames with zero stream faults. All 558 checked headphone buffers matched after the fade. All 24 early Cue responses exceeded 16.67 ms. The reported 13-second freeze, physical TDJ1 comparison and eight-hour set remain open.

`TestBuilds/r1669` holds the traces, settings, phase analysis and input digests.
