# R1326 Refresh headphone cues on the control tick

The existing Mac replay applies controls in an idle transport and checks when SwiftUI reports the cue selection. A live transport applies the same command in an audio callback. This check measures when the command enters the queue, when the headphones change and when SwiftUI reports the change.

## Separate audio and interface timing

The clocked replay uses the retained 64-minute R1235 mix and a four-second loop on deck B. A single worker renders 512-frame stereo blocks for the trial and an independent peer reference at the sample clock rate. It checks every master frame. It uses the reference cue signal to detect the first audible sample when the cue turns on and the first quiet sample when it turns off. It records that sample's position and the time at the end of its buffer.

The Mac made a first load and three repeats for each source reply. Each process walked 448 catalogue steps. The cue fell due 18 ms after transport commit. The held source replied after 100 ms.

| First cue, relative to its deadline | Immediate source | Held source |
| --- | ---: | ---: |
| Native command accepted | 10.66 ms | 13.96 ms |
| First audible headphone buffer complete | 20.44 ms | 23.13 ms |
| SwiftUI read the cue state | 27.46 ms | 47.41 ms |
| SwiftUI reported the cue change | 29.15 ms | 49.27 ms |

The worker matched 2,127,872 stereo master frames across both processes. The longest observed render interval was 13.32 ms. All eight cue changes reached the headphone bus. The ordinary idle replay measured 19.24 and 17.19 ms to SwiftUI for the first immediate and held cues. It uses a different render schedule.

## Read the cue state on the control tick

The existing 10 ms control maintenance tick now reads the published headphone cue bits while output is active. It uses the native snapshot sequence to read one completed state for up to four decks. It updates a deck's cue indicator when that bit changes. The view follows the native cue target. The headphone signal follows the existing gain sweep.

## Compare both paths in Release

The Mac ran both paths in the same binary. The immediate and held Music replies each ran in both orders. Each process started fresh and used the same catalogue, mix and peer. The cue fell due 18 ms after each transport commit.

| Replay measure | Full refresh only | With control tick readback |
| --- | ---: | ---: |
| First SwiftUI cue reports over 16.67 ms | 4/4 | 4/4 |
| Worst first SwiftUI cue report, immediate reply | 33.21 ms | 23.75 ms |
| Worst first SwiftUI cue report, held reply | 49.34 ms | 25.10 ms |
| Repeat SwiftUI cue reports over 16.67 ms | 8/12 | 1/12 |
| Median time from native acceptance to first SwiftUI report | 26.57 ms | 10.67 ms |
| First headphone buffers over 16.67 ms | 2/4 | 3/4 |
| Worst first headphone buffer completion | 20.33 ms | 22.09 ms |
| Longest render interval | 14.47 ms | 13.32 ms |

All 32 cues reached the native queue within 16.67 ms. All repeat headphone buffers were ready within that limit. The first headphone results varied with command time and render phase. The indicator update uses the existing timer and adds no work to the renderer.

All 32 loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. Both transports recorded zero streaming misses or I/O errors. The trials matched all 8,515,584 stereo master frames with the peer reference. Each cue reached its expected headphone level. All streams closed after shutdown.

Three focused Release tests passed. They checked the mix fixture's source identity, the cue probe's interval and cue readback across four decks. The ARM64 iOS transport syntax check passed with the existing loop recorder warning. The Mac test measures render buffers and SwiftUI observation. The first cue deadline, the original iPad freeze, physical output and the eight-hour acceptance run remain open.

`TestBuilds/r1326` holds the input and binary digests, the source patches and all replay results. The private R1235 assets stayed local.
