# R1386 Keep the cover from the opened Music file

The pending deck can read an embedded cover from the selected Music file. The loaded deck used the track metadata and lost the file URL. The Mac reads embedded Music artwork from the audio file. The lost URL made the loaded header show the waveform icon.

The deck keeps the local file that supplied the accepted audio opening. The load keeps that URL with its playback preparation. The deck offers it to the cover worker after transport accepts the load. The native PCM recording identity distinguishes artwork requests after a source replacement.

The cover worker keeps its prepared-image preference. It reads the opened file if Music directs the artwork request to another file. The URL stays with the active load in memory.

## Mac verification

The control read the pending cover, then returned no thumbnail after the load. The revised deck returned the same thumbnail pixels before and after the load.

A failed replacement kept the file for the track already on the deck. In both successful replacement cases, the deck used the newly opened file. One case kept the Music revision and changed the opening fingerprint.

Seven focused tests passed across eight cases. They cover embedded artwork, shared thumbnail reads, load rollback and the waveform handoff. The iOS SDK parsed the three application files.

## 64-minute mix replay

The private R1235 Mac replay compares the Release build from `231664b0` with the cover change. Each process walks 448 catalogue steps before one first load and three repeats. The browser starts closed or partly open. The peer deck plays the four-second loop throughout.

The replay uses 512-frame software buffers and the existing 16.67 ms limit.

### First candidate

The first candidate offered the artwork file when the deck header changed. The test scheduled the headphone cue 4 ms after selection or 5 ms after the deck load request.

The first comparison covers 32 loads. Each cell gives the control followed by the revised load. Cue times run from the cue deadline to the end of the first changed headphone buffer.

| Browser and cue schedule | First cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 4 ms after selection | 26.37 → 31.94 ms | 31.80 → 29.46 ms | 4/4 → 3/4 |
| Partly open, 4 ms after selection | 42.96 → 45.36 ms | 41.64 → 49.45 ms | 4/4 → 4/4 |
| Closed, 5 ms after deck request | 33.14 → 24.29 ms | 21.09 → 18.17 ms | 2/4 → 3/4 |
| Partly open, 5 ms after deck request | 21.66 → 19.04 ms | 16.78 → 14.01 ms | 2/4 → 1/4 |

The recheck reversed the order for the partly open selection cue and the closed deck-request cue. The early repeat delay reversed. The closed deck-request recheck again added late cues. Across both orders, the control missed three of eight closed deck-request cues. The first candidate missed six of eight.

All 24 selection cues reached the native queue before the deck request. The 24 deck-request commands reached the queue 0.03 to 0.10 ms after the transport request. Most of that command wait fell between the two requests.

All 48 loads in this comparison kept the waveform, sections and cues. The peer loop matched 11,488,768 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

### Artwork after transport acceptance

The revised load waits for an accepted transport generation before it offers the local file. The focused test holds the transport task and checks the artwork source before and after release. The replay checks cues due 5 ms after the deck request and 18 ms after transport commit.

| Browser and cue schedule | First cue | Worst repeat cue | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 5 ms after deck request | 22.10 → 21.67 ms | 18.78 → 18.44 ms | 2/4 → 2/4 |
| Partly open, 5 ms after deck request | 20.59 → 23.44 ms | 14.52 → 14.46 ms | 1/4 → 1/4 |
| Closed, 18 ms after commit | 21.32 → 14.49 ms | 9.59 → 10.73 ms | 1/4 → 0/4 |
| Partly open, 18 ms after commit | 12.52 → 16.02 ms | 10.22 → 7.33 ms | 0/4 → 0/4 |

All 32 revised comparison loads showed 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,655,936 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

Keep the cover handoff at transport acceptance. The Mac still recorded late cues during the deck handoff. The reported freeze and physical A10X response remain open.

`TestBuilds/r1386` holds the baseline failures, both source patches, executable digests, cue timings and private replay logs.
