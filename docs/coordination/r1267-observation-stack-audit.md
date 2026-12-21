# R1267 · Locate observation cleanup in the saved device traces

The build 400 watchdog stack contains `_NativeSet.copy`, `Set._Variant.remove` and two Observation cancellation frames. Both saved A10X profiles contain that same stack. The processor samples show SwiftUI above the cancellation. No app view appears in those stacks. [Build 400 incident](r1110-a10x-stalls.md)

The audit checked the private transfer digests and matched two real mix loads in each profile. It repeated the selection and load request alignment from R1232. The largest disagreement was 0.78 ms. The counts omit 1 ms at each stage boundary. [R1232 trace alignment](r1232-display-stages.md)

## Where the stack appeared

Each cell shows samples with the exact watchdog stack over all samples in the stated window.

| Window | A10X build 409 | A10X build 414 | Mac R1255 |
| --- | ---: | ---: | ---: |
| Selection to pending mount | 2 / 124 | 1 / 121 | 0 / 241 |
| Pending mount to next display callback | 0 / 213 | 0 / 180 | No matching window |
| Load request to transport request | 23 / 182 | 12 / 215 | 0 / 335 |
| Transport request to commit | 0 / 291 | 0 / 155 | 0 / 391 |
| Full capture | 320 / 68,981 | 315 / 61,761 | 0 / 19,456 |

The first matched load in each device capture accounted for 34 of the 35 copies in the wait for transport. These were repeat loads 11 and 3 in the saved runs. The longest sequence of adjacent copy samples spanned 5 ms on 409 and 2 ms on 414.

During the mount-to-callback intervals, layer commits appeared in 49 of 213 samples on 409 and 88 of 180 on 414. The later waits spent part of their time in observation cleanup. A cause for the earlier callback gap remains open.

The eight Mac profiles covered 32 loads with the private recording and the peer loop. Four of the 489 main-thread samples in their longest queue gaps showed observation cancellation. None showed the watchdog set-copy stack. The Mac sample set includes only running main threads. The saved device exports retain main-thread stacks without the state field. [R1255 Mac profile](r1255-cold-handoff-profile.md)

## Mac cancellation probe

The local probe created one Observation subscription per simulated observer. Each observer read one shared key and a separate trigger key. The probe changed the trigger keys one at a time to cancel the same number of subscriptions in each comparison. It compared one shared key with 64 shared keys.

| Observer count | One shared key, median CPU | 64 shared keys, median CPU |
| --- | ---: | ---: |
| 1,024 | 1.64 ms | 1.61 ms |
| 4,096 | 6.27 ms | 6.39 ms |
| 16,384 | 25.09 ms | 27.28 ms |
| 32,768 | 54.79 ms | 54.90 ms |

Each setting ran three times on macOS 27.0. Each run fired the expected number of callbacks. The later change to the shared keys fired zero. The measured time includes the trigger loop and callbacks. The number of A10X view subscriptions remains unknown.

`TestBuilds/r1267` holds the audit, input digests, probe source and results. The next authorised device trace needs stacks from selection to the first callback and from load request to transport request. The reported 13-second incident still lacks a matching load trace. The iPad hold continues.
