# R1318 Keep the longest diagnostic display gaps

The iPad Audio Check report now keeps up to 32 of the longest gaps across the full mounted interface lifetime. Each record keeps the callback number, both raw arrival ticks and both output frame numbers when available. These fields let a later trace compare the gap with audio output and control events.

## Saved evidence from the R1235 workload

The Mac audit verified the saved reports against the private R1235 transfer manifest. The iPad reports identify the same 64-minute mix, an active four-second peer loop and deck A as the load target.

| Evidence | Timing |
| --- | --- |
| Build 409, load 14 | Transport committed 16,401.79 ms after selection. The wait from registration request to deck load request was 15,358.16 ms. The longest retained display gap was 174.44 ms and ended 169.88 ms after selection, before the registration request. |
| Build 418, four loads | The longest display gap for each load was 97.43 to 108.32 ms. All four crossed pending deck mount and ended 0.193 to 0.203 ms before the provider request. |
| R1282 Mac replay, four held loads | The imposed registration wait was 13.24 seconds. The longest main-queue gap during the writes was 17.71 ms. The simulated Play handler began within 3.65 ms of its deadline. |

The original 13.23-second stall came from a one-hour run with a full event buffer. The summary has the duration. Its report has no individual event to align to the audio clock. The Build 409 report also has limited event coverage during the registration wait. Keep both limits when interpreting the timings. See [the one-hour report](r1110-a10x-stalls.md), [the selection stage comparison](r1232-display-stages.md) and [the Mac registration replay](r1282-long-registration-replay.md).

## Report fields

- `gaps.events` continues to hold the first qualifying events. `gaps.eventsDropped` still counts the events that exceeded that capacity.
- `gaps.longestEvents` holds up to `gaps.longestEventCapacity` events in callback order. For each gap, the larger of the display interval and callback arrival interval sets its rank. The two lists can overlap.
- The default longest-event capacity is 32. A smaller configured capacity also reduces this list. A capacity of zero disables both lists.

## Verification

The four focused Release tests passed. One test filled all 128 places in the initial timeline and then supplied synthetic gaps of 13.23 and 89.471 seconds. Both late events kept their arrival ticks, output frames and callback numbers. The test also checked the encoded report. A second test verified both clock sources and capacities of zero and two.

The iPad hold remains active. The cause of the physical freeze, device overhead and eight-hour audio continuity still require hardware evidence.
