# R1296 · Skip abandoned cover reads before decoding

Each source has a shared thumbnail request. Cancellation previously stopped a row from presenting a thumbnail, while its queued work still ran. The background worker now checks for an interested caller before it starts. A later request for the same source can replace an abandoned request. A read that has started can finish and populate the cache for other callers.

Prepared covers and native cover lookups use the artwork worker. Embedded covers keep the existing AVFoundation fallback. The artwork queue has its own background priority and the playback source keeps its existing queue.

The focused check holds a decode on the worker while two other covers queue. It cancels both requests and requests one cover again. Only the active decode and the new request reach the decoder. The replay can use the embedded cover from a retained Music file through `TDJ_ARTWORK_CANCEL_SOURCE`.

## Mac checks

The queue check passed with a 4,082,017-byte cover from a private R1235 MP3 verified against its retained file digest. The focused tests also covered shared results, cache eviction, retries and the background thread priority. A separate test verified the embedded-cover fallback from an audio asset through to the thumbnail cache. The performer-policy test hit the same browser visibility assertion on both the original and revised binaries.

The paired replay used the private 64-minute mix and four-second peer loop. Each process visited 3,594 backgrounds in 448 scroll steps and returned to the top before loading the mix. Each made a first load and three repeats. Both versions ran first with immediate source replies and again with a 100 ms source hold. The private catalogue replay had saved cover references. The real embedded-cover test exercised image decoding separately.

| Worst measure | Current code | Revised |
| --- | ---: | ---: |
| Queue gap during the catalogue walk | 34.29 ms | 48.94 ms |
| Held source, first queue gap through saved writes | 25.78 ms | 21.73 ms |
| Held source, repeat queue gap through saved writes | 19.76 ms | 19.65 ms |
| Held source, first cue response | 12.67 ms | 9.46 ms |
| Immediate source, first queue gap through saved writes | 22.60 ms | 23.16 ms |
| Immediate source, first cue response | 23.98 ms | 24.24 ms |

All held and repeat cues met 16.67 ms. With immediate replies, late first cues fell from two to one. All 32 loads kept the loop, 388,443 waveform bins, 168 sections and eight cues. The renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 386,560 stereo master frames against the peer control.

## Held-source repeat and decision

Two extra pairs repeated the 448-step walk in alternating order. The worst walk interval was 33.76 ms on the current code and 33.91 ms on the revision. Both revised first queue gaps were shorter, from 26.05 to 21.29 ms and from 21.07 to 20.20 ms. The worst repeat gap increased from 18.81 to 20.81 ms. All cues met 16.67 ms. All 16 extra loads kept the waveform, cues, sections and peer audio.

Keep the queued-read cancellation and the background worker for native artwork. The Mac replay used an offscreen window, simulated input and offline audio. The iPad Music artwork path, the reported freeze, and the eight-hour A10X set remain open. The repository check reports the same ten broken historical links.

`TestBuilds/r1296` holds the source patch, fixture and binary digests, focused checks, paired timings and cold jump results.
