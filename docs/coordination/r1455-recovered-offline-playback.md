# R1455 · Play the recovered recordings offline

[R1452](r1452-retained-caf-waveforms.md) rebuilt 32 waveform caches from exact R156 iPad audio exports. This replay tests those files through the app while the private R1235 peer plays a four-second loop.

The Mac opens a disposable copy of the recovered workspace. It checks the digest, sample rate, frame count and channel count of each CAF against the saved analysis. Both decoder paths read every frame. The replay denies network access and uses the verified CAFs through a local Music provider. It supplies the one local-media recording through its saved workspace filename.

Each pass selects the saved track ID. The first pass auditions the start, an interior position and a later position on the headphone bus. It renders across a peer loop wrap while the incoming deck plays. The second pass loads the same ID again and auditions its start. An independent peer-only transport supplies the expected master samples for every compared block.

## Results

The two decoders matched bit for bit across 242,254,903 stereo source frames and 90.96 minutes of audio. Thirty recordings use 44.1 kHz and two use 48 kHz. All 64 saved-ID loads reached the headphone bus. The 128 auditions included an actionable cue for every recording.

The peer master matched 6,148,096 stereo output frames across 32 loop wraps. The offline stream reported zero source read misses, missing output frames and I/O errors.

| Preparation check | Result |
| --- | ---: |
| Complete current rhythm | 32 recordings |
| Saved grid | 32 recordings |
| Grid with no bar analysis pending | 1 recording |
| Manual or edited grid retained | 31 recordings |
| Selected key | 32 recordings |
| Corrected key retained | 30 recordings |
| Complete waveform | 32 recordings |
| Saved arrangement | 32 recordings with 355 sections |
| Actionable performance cues | 32 recordings with 231 cues |

The current cue allocator supplied a frame-zero cue for the recording that lacked an actionable cue in the [R1425 audit](r1425-original-pool-audit.md). The replay auditioned that cue and kept all 32 saved arrangements.

All 31 older Music records received a local playback registration on their first load and reused it on their second. The production reader replayed these updates from the history journal when it reopened the workspace. The original library file, 167 waveform files and 1,896 arrangement files matched byte for byte. The active registrations retained their analysis and saved preparation.

A separate fixture added a manual cue and a deliberately empty cue slot to one archived recording. The app auditioned the cue and preserved both slots through first registration, repeat playback and reopening.

The two full rhythm gaps from R1425 remain outside this set. Actual Music downloads in the three priority crates require a separate offline playback check. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1455` holds the executable and input digests, source, audio results, copied workspace and preparation audit.
