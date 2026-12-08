# Paired sustained playback from a scratch-return position

The comparison used TDJ1 1.6.8.67 and GenErik main at `36aa4757c`. It ran at 44.1 kHz with 128-frame callbacks and a shared release position of source frame 176,400. GenErik ran two decks through reverse scratch and returned both to forward playback at the same output boundary. The TDJ1 ARM replay installed a unity-rate voice at the supplied position and ran its renderer, gain ramp and mixer. It supplies decoded samples and platform operations. One original voice is compared with each independent GenErik deck.

GenErik held the selected source positions through the return. The archive voice reported a position 254 source frames behind at the one-second, ten-second and full-run endpoints. The common output clock advanced by the same amount as the received samples. This is the archive voice's pre-roll offset in the playback fixture. The original scratch-release dispatcher is outside this replay.

The full comparison rendered 1,984,384 frames, about 45 seconds. From frame 512 onward, every tested channel reported zero silent frames. Each channel advanced by one PCM tag count per frame. Neither GenErik deck lost source time. The original voice fades up from silence, while GenErik has a running scratch signal at release. The measured fade shapes have different starting states. The comparison does not establish paired scratch-release envelope or non-unity Key Lock fidelity.

## Weighted TDJ1 benchmark

The rerun used the existing rubric and the 72.95% baseline. All 30 host tests and nine probes completed on the final attempt. The results remain 38.60 match points, 14.20 difference points and 47.20 unverified points. The supported interval is 38.60% to 85.80%. The earlier attempt hit its streamed preparation timeout and remains in evidence.

Full original scratch release, two-deck mixing under matched load, recording and background work remain open. This comparison changed the benchmark tools. No device testing ran.
