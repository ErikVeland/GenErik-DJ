# R97: Automatic original Z1 audio routing

Erik reported silent Z1 headphones on 9 November 2026. Build 155 is assumed from the recorded install history.
He requires TDJ-style automatic setup. A routing setting is not an acceptable prerequisite.

## Cause and reference

Native Z1 accessory control and audio output use separate connections. The native control path was automatic.
The audio path defaulted to stereo master, which omits the headphone bus.

NI documents [automatic Z1 audio setup in TDJ2](https://support.native-instruments.com/support/solutions/articles/69000879425-traktor-dj-2-ios-audio-interface-compatibility).
Its [original Z1 routing reference](https://support.native-instruments.com/support/solutions/articles/69000879502-how-to-use-the-traktor-kontrol-z1-as-a-midi-controller-and-audio-interface-with-ableton-live)
specifies main on 1–2 and cue on 3–4. The latter reference uses Ableton, but documents the same physical outputs.
The preserved local TDJ package is version 2.4.1, not TDJ1. These facts do not establish identical analogue response or latency.

## Behaviour

- Identify the original Z1 by its name on the active USB or line-output audio route.
- Select main 1–2 and headphones 3–4 before the output engine starts.
- Request four channels after session activation, then check the actual hardware format.
- Show automatic Z1 routing instead of a routing switch or picker.
- Restore this routing after reconnect. Preserve the existing output-recovery and Sync rules.
- Keep cue audio out of the main mix and set recording.
- Keep MAIN and headphone volume under their existing hardware controls.

Apple requires an active session before [requesting the output channel count](https://developer.apple.com/documentation/avfaudio/avaudiosession/setpreferredoutputnumberofchannels(_:)).
An unavailable four-channel Z1 route reports a failure rather than silently dropping the headphone bus.
An active Z1 disconnect preserves the deck state and requires Play before sending audio to another output. The same check applies when the replacement reports the original Z1 name with a different audio port ID. The playback controller checks the port again just before it starts a prepared output graph.
Generic interfaces retain their manual routing choice. Accessory controls alone cannot claim a speaker or Bluetooth output.

## Verification

The regression test reproduced stereo-only startup before the fix. Nine focused host tests passed.
They cover automatic selection, manual-choice isolation, reconnect, interruption permission, deck position and Sync preservation,
sample continuity during repeated detection, and cue isolation from master and recording outputs.
Logs remain under `TestBuilds/r97/`, including the failing regression run.
Hardware listening, actual iPad port identification and A10X touch acceptance remain open.

Signed [build 160](../testing/builds/160.json) includes this change from `eedd347ed`.
The A10X accepted installation and launch. No device actions followed.

## Build 251 lost audio when the original Z1 connected

Erik reported silent output, failed starts from UI Play and Mode + A/B, and slow waveform scrubbing. The crossfader and preview strip responded. The build 251 iPad report shows Z1 input and Z1 output together. Its system log shows repeated audio output setup and teardown while the Z1 was connected.

The split-output code requested four channels by count alone. Apple's standard-format initializer accepts one or two channels in this form. It returned nil for four in the reproduction. The app then threw an error before submitting Play. Waveform audition called the same output setup. R97 made that path automatic when the Z1 connected. The earlier build 144 live report records working Z1 controls, and R97 records that the previous default was stereo master.

R527 supplies an ordered four-channel layout for both the source and the hardware connection. Host audio checks rendered four independent signals in the expected order at 44.1 and 48 kHz, including conversion from 48 to 44.1 kHz. Master uses channels 1–2 and headphone cue uses 3–4. Listening and touch checks on the physical Z1 remain open. [Build 252](../testing/builds/252.json).

## Build 252 played in headphones with silent rear RCA

Erik confirmed audio in the original Z1 headphones. The rear MAIN OUT RCA pair feeding the AUX input was silent. The iPad audio log reported Left, Right, Discrete 2 and Discrete 3 on the Z1. Build 252 set all four labels to discrete. In a host conversion to the reported hardware layout, this silenced the first two channels and passed headphone cue.

R528 uses the Z1 labels for the source and output connections. Distinct signals passed on all four channels at 44.1 and 48 kHz, including conversion between those rates. The physical check is rear RCA sound with independent headphone cue. [Build 253](../testing/builds/253.json).
