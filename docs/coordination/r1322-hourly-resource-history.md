# R1322 Keep memory and thermal history through a long set

The performance report keeps 720 detailed samples. At the regular 30-second interval, that covers about six hours. Extra cue and forced samples can shorten the window. When the buffer wraps, it retains the first sample and the cumulative peaks. It loses the resource ranges for the overwritten samples.

The report now also keeps an hourly resource history. Each entry records the first and last sample times, the total sample count and the number of successful footprint readings. It keeps the minimum and peak footprint and the worst sampled thermal state. The report retains up to 24 sampled hours and leaves gaps for hours without observations. Its elapsed clock starts at the first report sample and can include idle time.

The recorder updates the summary when it accepts a regular, cue or forced sample. Each summary uses the same readings as the detailed history. The `hourlyResources` field stores them in the regular performance report.

## Mac verification

Six focused Release tests passed. A simulated eight-hour clock supplied 961 samples. The exported report kept all the hourly summaries through the final time boundary, including the early memory peak and thermal state. The detailed buffer kept its latest 720 samples in order. The forced-sample test covered missing footprint readings, an unsampled interval and retention beyond 24 sampled hours.

The Mac also passed 42 saved A10X samples from the private R1235 transfer through the revised report writer. It checked both input digests. The two older reports each contain less than an hour of data.

| Saved A10X report | Samples | Last sample | Footprint range | Added summary bytes |
| --- | ---: | ---: | ---: | ---: |
| Build 409 | 39 | 1,113.25 s | 194.03 to 348.69 MiB | 252 |
| Build 418 | 3 | 34.09 s | 207.47 to 303.69 MiB | 250 |

`TestBuilds/r1322` holds the input digests, Release results and archived resource replay. The iPad hold remains active. Current thermal behaviour and eight hours of physical audio, display and touch response still need a live test.
