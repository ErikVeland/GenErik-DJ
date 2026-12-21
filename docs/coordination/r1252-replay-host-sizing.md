# R1252 · Compare AppKit sizing in the mix replay

The held-source replay recorded 527 to 602 host layout calls per repeat after the first callback. Most later samples went through AppKit window layout. See the [held-source profile](r1251-held-source-profile.md).

The offscreen window and its SwiftUI content already have a fixed frame of 1112 by 774 points. The trial compares default AppKit sizing with an empty `NSHostingView.sizingOptions` set. That set disables the constraints the host derives from its SwiftUI content. See the [Apple Developer documentation](https://developer.apple.com/documentation/swiftui/nshostingview/sizingoptions).

Both modes use the same test binary and check the window and content size. Both hold the provider reply for 100 ms while the four-second peer loop plays. The replay keeps the scheduled cue and the existing audio, waveform and preparation checks.

## Retained mix results

Each mode ran first once in each browser state. Each process made one first load and seven repeats. The measured layout calls followed the first queue callback and ended before the provider replied.

| Measure across repeats | Default sizing | Fixed sizing |
| --- | ---: | ---: |
| Median number of layout calls | 570 | 588 |
| Median layout CPU | 56.88 ms | 58.06 ms |
| Worst queue gap before source reply | 20.12 ms | 20.29 ms |
| Gaps over 16.67 ms before source reply | 13 of 28 | 13 of 28 |

The median paired change in repeat layout count was an increase in all four comparisons. The worst first-load cue response rose from 15.87 to 20.39 ms. Keep the default AppKit sizing in the replay. Preserve the fixed-sizing patch with the test results.

Two focused checks and 68 mix loads passed, including four with the original replay settings. Every load retained the full waveform, 168 sections and eight cues. The renderer reported zero read misses, missing frames and I/O errors.

Three [earlier samples](r1251-held-source-profile.md) contained a repeat animation inside host layout after the first callback. The loading ring uses a repeating animation. Isolate that animation with the same source wait and keep the Play button and ring visible.

`TestBuilds/r1252` holds the binary digest, patch, logs, settings and `comparison.txt`. The reported 13-second freeze and A10X acceptance remain open.
