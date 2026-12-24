# R1561 · Restore a saved waveform on a stopped deck

A loaded Music deck could keep the decoder preview when its full waveform file was missing or damaged. Stopping both decks could rebuild the colour cache. The full waveform repair still required the DJ to unload the deck.

The deck now keeps its opening while the other deck plays. When both decks stop, it can restore the full waveform at its original file reference. The Music registration, audio fingerprint and full frame clock must match. The repair uses the saved native waveform bin size and checks the current load before it publishes the result. It keeps an existing complete colour cache and the saved preparation.

## Baseline

Both focused cases reproduced the lost full waveform. One removed the waveform file and colour cache. The other damaged the waveform file and kept a complete colour cache. The rendered peer buffers matched the reference in both cases.

The network-denied Mac probe staged a native waveform from the shorter authorised R1235 recording. It used a new registration for the copied audio path and kept the original track preparation. The first attempt used the saved path revision and failed the source check. The retry checked the private fingerprint and full frame clock before staging the new registration.

With a damaged waveform file and a complete colour cache, the baseline kept the preview after playback stopped. It left the damaged file in place and matched 196,096 stereo frames from the peer through a loop wrap.

## Recheck with the peer already playing

The first focused candidate run did not render a peer buffer before it selected the incoming track. The offline transport reported an empty peer and admitted the repair. The next run rendered a buffer, but the streamed fixture still waited for source data. The focused check now uses a resident loop from the existing fixture. The private probe and focused check both confirm the peer is playing before they select the track.

The corrected private probe left the damaged file in place while the peer played. All 196,096 stereo frames matched the uninterrupted peer through a loop wrap. After both decks stopped, the loaded deck restored the original reference and all 39,484 bins. The preparation and complete colour cache stayed intact.

Six Mac Release tests passed across ten cases. They cover missing and damaged waveform files, colour cache recovery, saved timing and the normal Music handoff. The three changed app files passed the iOS SDK parse check.

## Mounted mix replay

Eight ordinary loads used the same application source and the mounted Load slider. Four used immediate Music replies and four held the reply for 100 ms. Each restored all 388,443 saved bins, 168 sections and eight cues. The peer matched 2,141,184 stereo frames with zero stream faults. All eight early cues exceeded 16.67 ms.

`TestBuilds/r1561` retains the source patches, binaries and logs for the baseline, test retry and private replays. The reported A10X freeze, physical touch response and eight-hour set remain open.
