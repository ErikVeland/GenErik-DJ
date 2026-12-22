# R1415 Keep pending deck clocks at the requested position

The deck can show an incoming track before the transport accepts it. During that interval the time row still used the outgoing track's frame. The arrangement cue could also use that frame with the incoming track's sections.

The load now keeps its requested source frame for the time row until playback accepts it. An ordinary Music load shows the file start. A load requested at another position shows that position. The arrangement cue waits for the same handoff before it reads the deck clock.

## Verification

The native tests hold transport after the incoming header appears on both decks. They check the clock with the pending preview visible and again after the playback task removes it. The managed test requests a load at 3.25 seconds while the outgoing deck is at eight seconds. It checks that the pending readout ignores outgoing clock updates and refreshes on acceptance.

The baseline showed the outgoing frame in all three cases. The first native test run tried to seek before the stream was ready. The test now uses the ordinary jump path and waits for stream preparation. All 16 focused Mac cases passed with the fix. The three Swift source files passed the iOS SDK syntax check.

## Private mix replay

The Mac replay parks the outgoing deck at 0:37 and holds transport after the R1235 mix header appears. The original clock showed 0:37 elapsed and 1:04:08 remaining in both run orders. The fixed clock showed 0:00 elapsed and the full 1:04:45 remaining.

The other deck's four-second loop matched 13,824 stereo frames while transport waited. All eight loads reached headphones. The replay matched another 191,488 stereo frames on the other deck.

## Ordinary load replay

Each Mac process walks 448 catalogue steps. It loads the mix once and repeats the load three times. The browser starts partly open and Music replies immediately. The cue falls due 4 ms after selection or 5 ms after the deck request. The replay uses 512-frame software buffers and the 16.67 ms limit. Each version runs first at least once per cue schedule.

The fix showed the full waveform later in both initial deck-request pairs. The follow-up pairs gave mixed results. One fixed run had a 27.42 ms gap between software render callbacks. The fixed run in the reverse order had a maximum gap of 13.32 ms.

| Cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deck request, baseline | 76.13 ms | 61.03 ms | 24.19 ms | 18.71 ms | 5/20 |
| Deck request, fix | 74.25 ms | 58.88 ms | 24.18 ms | 18.65 ms | 7/20 |
| Selection, baseline | 77.98 ms | 66.47 ms | 43.87 ms | 46.91 ms | 8/8 |
| Selection, fix | 79.35 ms | 60.15 ms | 41.49 ms | 47.46 ms | 8/8 |

All 56 ordinary loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 13,440,512 stereo frames with zero read misses, missing frames or I/O errors.

Keep the clock on the requested source frame during the handoff. The early cue deadline, reported freeze and physical A10X response remain open. `TestBuilds/r1415` holds the source patches, fixture and executable digests, and all replay results. The repository check found the same ten historical broken links.
