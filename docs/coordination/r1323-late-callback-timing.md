# R1323 Keep the largest late audio faults

The performance report kept timestamps for the first 64 audio callback faults. It counted every later fault. If the first 64 slots filled early, the report had no individual timestamps for the rest of the set.

The report now retains two additional events after the first list fills. It keeps the largest absolute sample-clock gap. It also keeps the deadline overrun that exceeded its frame budget by the most. Both records include the callback index, Mach timestamps and preceding buffer. The sample-clock record keeps the signed frame difference when it fits in a finite number. The report still counts all faults omitted from the first list, including those it records under `lateTiming`.

The serial callback updates a late record only when the new fault exceeds its previous maximum. Each update uses a fixed amount of preallocated storage. The report checks a sequence number before and after it reads the record. It makes up to three attempts if the read overlaps an update. The iOS ARM64 compiler output shows no extra clock reads, memory accesses or branches on the fault-free callback path.

## Verification

The saved R1235 A10X reports cover 104,367 callbacks on build 409 and 3,195 on build 418. Both recorded zero deadline overruns, timestamp gaps and render failures. Ten focused Release checks passed with injected faults, concurrent reads, older reports and JSON export after the sample history wrapped.

The native Thread Sanitizer check produced 65,536 increasing gaps. Two readers verified 6,944 complete records during publication. Thread Sanitizer reported no data races.

The Mac replay loaded the retained 64-minute R1235 mix eight times with the four-second peer loop running. It matched every stereo frame in the peer comparison, including 2,541,568 frames during four deliberate 13.23-second main actor pauses. Each first supplied display callback after a pause read the current peer playhead. All eight loads reached the headphone bus with zero streaming misses. The longest intervals between supplied display callbacks ranged from 17.56 to 21.94 ms in the four unpaused loads.

`TestBuilds/r1323` holds the tested source and input digests, native check and replay results.

The iPad hold remains active. A live A10X test still needs to measure callback cost, audible output and physical touch and display response over eight hours.
