# R628 Shared song arrangements

The Mac backfill starts from the 93,624 identities in the verified R612 Production seed. It reads the saved deep results and checks for a current arrangement first. It verifies the decoded audio before it runs the existing structure analyser. Each worker saves one result at a time on the iTunes volume and can resume from those results. Unresolved sources and tracks with insufficient section evidence have separate outcomes.

CloudKit stores arrangements under separate versioned record names. They carry automatic sections and landmarks, with no audio, transcripts, track metadata or manual preparation. The publisher requires a matching rhythm record. It verifies each record by reading back the saved bytes. The public track total still counts rhythm records.

The app looks for missing arrangements while idle, with Use shared analysis enabled. It preserves local corrections and generates automatic section cues from the incoming sections. An updated app must pass device checks before release.

## Verification

On 7 December 2026, the Mac pilot produced eight sections for a vocal track and twelve sections for an instrumental track. Both tracks matched their saved decoded audio. The publisher read both arrangement records back from Production. A separate read matched both original rhythm payloads and returned the rhythm pool total of 93,624.

Eight focused host tests passed. They cover audio identity, structure validation and preservation of a saved manual grid and locked section. Source `fdfe04834` built the Mac worker. Two background workers started on the iTunes volume. The frozen plan includes all 93,624 saved archives and at least one candidate source for each identity. It also includes 236 arrangement cache candidates. The workers check compatibility before reuse.

The campaign lives in `/Volumes/iTunes/GenErik DJ Analysis/r628/production-campaign`. The folder holds the frozen worker and source revision, plan, work logs and Production receipts. The publisher runs while the workers process the plan. A restart reads completed payloads and receipts again.

Some short clips have no usable song sections. Other local sources may fail the exact decoded-audio check. The workers record those outcomes for review. A live app lookup on the A10X iPad remains open.
