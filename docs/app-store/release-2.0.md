# GenErik DJ 2.0 — release candidate

English (Australia), App Store app 6832211854. Candidate copy and capture plan, not an uploaded or tested release. The public iOS build is 1.5 (308), Mac 1.5 (309), as checked on 25 December 2026.

## Promotional text

Mix the music you own with expressive waveforms, loops and effects. Find prepared tracks faster and review your beat grid before the next blend.

## Description (both platforms)

Mix local, unprotected music on iPhone, iPad or Mac. Read the rhythm in layered waveforms and shape your next blend with EQ, effects, cues and loops. Browse your songs and playlists, sort by duration, and recall recent searches.

Mix on screen without a time limit. Try optional controller support and recording for 14 days. After the preview, each extra has a separate free allowance of 50 minutes per performance. Optional monthly or lifetime purchases unlock unlimited use of the corresponding extra. Lifetime purchases also include DJ name and logo personalisation. See the app for available plans and prices. Purchases never unlock additional songs; bring your own music.

Use the controller catalogue to check the connection and mapping for your particular model: https://dj.generik.au/controllers

Support: https://dj.generik.au/support
Privacy: https://dj.generik.au/privacy
Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

**Signed-build gate:** confirm the on-screen access rules, StoreKit plans and controller/recording flows on each platform before applying this description. On iPhone and iPad only, add the following paragraph after checking the signed build's cloud settings: “Reuse compatible automatic analysis from optional shared results. Check your fixed or variable-tempo grid evidence and review Flex Grid proposals before use. Keep preparation in your private iCloud account where available.” Mac copy must not promise the public analysis pool.

## What's New (candidate, both platforms)

- Smoother track changes and waveform handoff, with more efficient reuse of saved preparation.
- Recent searches, duration sorting, remembered playlist browser position and clearer deck loading controls.
- Fixed-grid and Flex Grid evidence in the library, so you can review variable-tempo tracks before mixing.
- Improved waveform navigation, including momentum on a quick flick and precise positioning on a slow drag (touch devices).
- More Apps and an optional support tip in Settings. Small holiday greetings appear on dates around Christmas and New Year without affecting the mixing workspace.

Verify each shipped platform's UI before submission. Remove unsupported platform-specific statements. Do not claim automatic external DJ library write-back, fully automatic variable-meter correction, TDJ1 parity or gig readiness.

## App Review notes

No account or hardware controller is necessary for on-screen mixing. Use local, unprotected audio files. Load two tracks, play a deck, and select a track for the stopped deck. Try the waveform, loops, Sync, Key Lock, EQ and effects. Search, select and load a track; check that its deck appears and the browser closes. Open Settings > Support to find the repeatable optional tip; it provides no unlock, feature or access entitlement. Existing purchased features are separate. Shared analysis on iOS is optional and has separate receive/contribute choices. No live music catalogue is bundled.

## Build and media qualification

Source: branch feature/release-2.0-20261225, remote base a946f1cc5 (R1671), plus five unique local commits and the support/seasonal commits. Local iPad test build 434 is already recorded. Reserve 435 for the next iOS candidate and 436 for the universal Mac candidate only after checking build records and ASC trains again. Both use marketing version 2.0.0. Use the public release scheme, disabled developer access, signed production CloudKit and original app identity org.generikdj.replica.audiocheck; iOS must include both iPhone and iPad families. Mac Store target must retain its sandbox and production iCloud distribution signing. Archive serially with a cache on a volume with enough free space. Keep a minimum 10 GiB free on boot, Music and iTunes volumes; do not disturb the global pool or active Macs. Verify signatures, embedded frameworks, actual public version/build, privacy manifests and exported artifact checksums.

Capture new images and preview video from the exact signed candidate or matching release simulator binary. The old R427/R430 screenshots and 1.5 captures are provenance references, not new 2.0 media. Existing original icon and header can be retained if visually checked against the candidate. Capture only disposable demo audio or silent footage; do not include private library data.

| Placement | Capture sequence |
| --- | --- |
| iPad wide | Two decks and waveform detail; active browser with recent searches and artwork; track grid evidence; wide four-deck view if supported; loop and EQ controls |
| iPhone / Duo | Closed display focused control and browser; full inner layout where supported; waveform controls and library |
| Mac | Native wide two-deck workspace; four-deck view if supported; search and sorted library; grid evidence |
| Preview (each accepted display slot) | 15–30 seconds of actual candidate UI: load a track, show waveform and loop navigation, return from browser and mix two tracks. No invented gameplay, audio or fake artwork. |

Use accepted ASC device dimensions and verify each uploaded asset's processed state. A professional listing needs the actual captures and previews; no new 2.0 media is claimed ready today.

## Open evidence

R1671 passed all 16 recorded waveform-hold loads, but both long runs lacked mix arrangement data at first Ready. The timed recheck recovered it 31.79 ms after commit. R1670 kept 2,617,856 peer stereo frames matched across alternating loads, but early Cue exceeded 16.67 ms on both recordings. The reported 13-second iPad freeze has not recurred across many user-tested builds; this does not establish full A10X, headphone cue or TDJ1 parity. Vendor library native write-back remains unqualified. Keep those limitations in the technical handover.

Before submission, verify the latest privacy questionnaire against the actual optional analysis contribution/moderation path, existing StoreKit plans and the new optional tip (product READY_TO_SUBMIT on 25 December). Check the new signed builds, real device media and App Review flows. Apple review and publication are separate from this candidate preparation.
