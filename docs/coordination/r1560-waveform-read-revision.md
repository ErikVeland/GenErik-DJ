# R1560 · Hand off the current saved waveform

Music can start a saved waveform read before transport takes over the deck. If the deck loads a newer waveform revision, the earlier handoff waited for the old read to return before it compared the file references. The deck could reach Ready and still show only the decoder preview.

The read now carries the saved waveform identity it started with. Deck handoff checks the identity before it takes the task. A matching read still passes to the deck, including a read whose saved file has since disappeared. If the revisions differ, the deck starts its current read and the outgoing preview cancels its own task. The returned waveform still passes the existing source check before it joins the deck cache.

## Baseline

The focused test held an earlier waveform read independently of cancellation. The matching case passed. The stale case still lacked the current waveform after two seconds. Its eventual full waveform matched the current revision once the earlier read could return.

A separate network-denied probe used the authorised R1235 mix and peer files. It opened the exact saved mix and held an earlier waveform revision across the normal transport handoff. The deck reached Ready while the full waveform remained unavailable for the one-second observation window. Releasing the earlier read restored all 388,443 current bins. The four-second peer loop matched 196,608 stereo frames, including a wrap.

## Release checks

The same private probe reopened all 388,443 current bins while the earlier read still waited. It kept the saved timing and matched the same 196,608 stereo frames through a loop wrap. The sample comparison used the uninterrupted peer as its reference.

Six focused Release tests passed across 13 cases. They cover matching and stale reads, cancellation, source replacement, overview preparation and peer-deck observation. The iOS SDK parsed both changed app files. The first revised Mac build exposed a Swift actor isolation error in the test task. The retry kept that task on the main actor.

Eight ordinary mounted loads used the partly open browser and the same real playlist and mix. Four used immediate Music replies and four held the reply for 100 ms. All eight restored the exact source, 388,443 bins, 168 sections and eight cues. The peer matched 2,157,568 stereo frames with zero stream faults. All eight early cues exceeded 16.67 ms.

`TestBuilds/r1560` retains the source patches, the baseline failure, the private probe and the mounted replay logs. The reported A10X freeze, physical touch response and eight-hour set remain open.
