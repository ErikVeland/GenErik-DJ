# GenErik DJ 1.5 for iPhone and iPad

## What's New

Global sharing for track analysis. Get your music ready to mix faster with a shared pool of over 93,000 analysed tracks. GenErik DJ can reuse beat and key analysis when it finds an exact match for a downloaded track in your Music library. On iPhone and iPad, choose whether to use shared analysis, contribute automatic beat and key analysis, or both. Both choices are off by default. The Mac 1.5 release does not use the global pool.

- Faster launch and more responsive mixing. On iPad, both waveforms scroll with less work while you mix, move panes or record the screen.
- Get back to your set sooner. Your cached Music library and last tracks appear while audio prepares in the background. Playheads, loops, Sync and Key Lock return with both decks stopped.
- Start synced tracks with Beat Lock. Play matches the position in the bar when it is less than one beat ahead. Otherwise it lines up the nearest beat and queues the start. Tap Play again to cancel.
- Scrub and pinch the overview stripe to preview a track position. Tap the detailed waveform to jump there and follow playback again. With Sync off, the jump is immediate. With Sync on, Quantize Size sets the timing.
- Move or resize a loop with two fingers while you use EQ or the crossfader. Adjust EQ with two fingers. Flux controls where playback resumes when you leave a loop or release a slice.
- Track suggestions learn from tracks you mix together and give recent Music downloads more weight. The library shows more available artwork.
- Feel the A/B loader settle on iPad. On compatible iPhones, haptics mark loading, loop steps, pane stops and the crossfader centre.
- Find the installed version, build number and release history in Help & About.

## Release evidence

Version 1.5 replaces the planned 1.1.1 update. The in-app history keeps the public 1.0 and 1.0.1 entries. Build 296 targeted 1.1.1 and stopped before signing because Xcode could not write to its caches. It was never uploaded.

Apple received build 297 from `dbaf72788` on 6 December 2026 and started processing it. The signed export targets iPhone and iPad, and the binary contains the 1.5 history. App Review and release remain open. [Build record](../testing/builds/297.json)

On 6 December 2026, App Store Connect accepted build 308 and saved the revised English (Australia) What's New text. The saved text matched the version history embedded in build 308. Build 308 replaced 297 while the draft was Ready for Review. [Build 308 record](../testing/builds/308.json)

App Store Connect records submission at 12:02 pm Brisbane time on 6 December 2026. The read-only check during the CloudKit deployment showed build 308 Waiting for Review. The deployment made no App Store changes. [App Store Connect](https://appstoreconnect.apple.com/apps/6832211854/distribution/ios/version/inflight)

Erik confirmed speed and shared analysis on 6 December 2026. The updated notes compare against public iOS 1.0.1 build 271 and include the iPad display and stripe changes through build 307. The release shows separate choices to use or contribute shared analysis on first launch. [1.0.1 build record](../testing/builds/271.json) · [307 build record](../testing/builds/307.json)

Reconciliation of the App Store privacy answers with moderator access to contributed data remains open. The last recorded label says Data Not Collected. [Pool release checks](../coordination/global-analysis-pool-r569.md#checks-before-release)

## R618 Global sharing headline

Apple rejected the What’s New edit for build 308 while the version was Ready for Distribution. The revised copy is ready for the next editable version.
