# R1606 · Recover retained rhythm during library preparation

[R1605](r1605-retained-rhythm-before-lookup.md) restores rhythm replies for the current catalogue page. The idle library pass could still find a verified recording and wait for power to analyse it. A reply for that recording could already be on disk while the catalogue waited to retry.

The matching pass now checks the retained reply after it resolves the recording. It uses the full saved audio identity, current rhythm profile and complete frame coverage. The existing library journal saves the result. Detailed analysis keeps its power requirement.

This recovery checks the active library job, global analysis setting, thermal state and playback gate. It keeps the reply if another saved recording still needs that exact result. The existing arrangement pass can then recover sections against the verified rhythm and saved grid.

## Private archive replay

The authorised recording has 20,096 saved waveform bins. The verified rhythm reply covers all 8,862,336 frames. The Mac replay stages the original rhythm and section replies. It runs the normal library pass on battery with network access disabled and a catalogue retry pending.

The control reopened the full waveform. It left the rhythm reply in its pending file and saved no arrangement. The same executable passed the case where rhythm was already present in the library.

The revised pass restored the complete rhythm result, a usable arrangement and automatic cues. It preserved all 20,096 waveform bins, the locked grid and the corrected key. The Music provider received zero preparation requests. The catalogue retry time stayed in place.

Three focused Mac Release tests passed across ten cases. They cover battery and thermal limits, consent, migrated sections and interrupted pages. Both cases of the private battery test passed. The R1605 offline catalogue restart also passed. The iOS SDK parsed all three changed application files.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues per load. The peer matched 2,125,824 stereo frames with zero stream faults. All 191 checked headphone buffers matched after the fade. The first changed buffers took 24.83 to 53.94 ms. All eight exceeded the 16.67 ms limit.

`TestBuilds/r1606` holds the test and application patches, binary digests and offline replay logs. The reported freeze, live pool coverage and physical A10X acceptance remain open.
