# R1567 · Recover saved waveforms from an exact Music export

[R1452](r1452-retained-caf-waveforms.md) restored 32 waveforms from verified Music exports. The idle library repair can receive the original compressed file from Music. It previously checked that file against the saved export identity and stopped on the digest mismatch.

A network-denied Mac check used 12 authorised R1235 source files from the [R1238](r1238-mp3-boundaries.md) and [R1268](r1268-paired-pool-identities.md) comparisons. The current Music decoder reproduced nine archived earlier exports and one later export. The remaining two files produced neither of their expected exports in that decode. The check verified the supplied file digests before decoding.

Idle Music waveform repair still tries the supplied local file first. On a digest mismatch it can decode a provider-owned file into the app's private temporary directory. The existing waveform reader checks the full export digest, sample rate, channels and frame count before the app saves any waveform. The app removes the temporary export when the repair ends. A file the provider already exported uses its existing path.

The matching pass uses the saved recording and the existing waveform recovery save. This keeps the grid, key, deep rhythm and performance preparation attached to the same recording. The app checks that the library can still do idle work before decoding and before saving.

## Verification

The normal idle matching pass restored all 21,985 bins of a saved R1456 recording from its authorised local MP3. The bins matched the saved waveform after reopening the workspace. It kept the grid, key, deep rhythm and saved cue loop. A crossed recording with the same Music metadata left the library revision and waveform cache unchanged. Reading the repaired waveform opened no further Music source. The app removed both temporary exports.

Two focused Mac tests passed for native waveform reuse and matching on battery. Three separate network-denied checks passed for the real repair, playback and interrupted shared rhythm save. The playback check reopened the R1235 mix with 388,443 bins, 168 sections and eight cues. It matched 236,544 stereo peer frames with zero stream faults. The iOS SDK parsed the changed application files.

`TestBuilds/r1567` holds the expected identities, source and binary digests, and private replay logs. The scoped build initially omitted the real-file test. The later build includes it and records the passing result. The two unresolved pool identities, live service coverage and A10X acceptance remain open.

## Apply the load evidence

The same Mac executable varied by up to 16.11 ms on the first immediate-reply cue. Small differences in a first-load pair therefore need a repeatable cause in the profile. [R1536](r1536-replay-repeatability.md)

Hiding the native table moved its sampled work ahead of the first layout. The repeat cues improved and the held-reply first cues got slower. First cue, repeat cue and full waveform remain separate measures. The saved waveform revision and idle repair fixes address reproduced failures with exact audio readback. [R1566](r1566-clipped-native-catalogue.md) · [R1560](r1560-waveform-read-revision.md) · [R1561](r1561-parked-waveform-repair.md)
