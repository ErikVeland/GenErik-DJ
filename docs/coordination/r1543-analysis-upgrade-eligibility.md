# R1543 · Check analysis upgrade eligibility first

The iPad analysis summary counts saved results by asking which recordings need an upgrade. R1542 moved fallback loading off this worker. The coverage scan still took seconds on the Mac.

An existing result can need an upgrade only when the requested generation is newer and declares a benefit. Check both conditions before comparing profile IDs or applying the legacy policy. A recording with no saved result still needs analysis.

## Private catalogue probe

The Release probe used 7,208 entries from the authorised R1235 catalogue and 6,036 recordings from the consolidated workspace. It checked upgrade decisions for all 6,036 recordings. Of these, 6,034 already had a result at the requested generation or newer.

On the probe thread, the profile checks for the known catalogue took 0.84 to 0.87 seconds. The early check reduced that stage to 0.41 to 0.42 ms. Both routes gave the same decision for every saved recording.

## Production coverage scan

Each Release executable ran six scans per catalogue state on the same background worker as the app. The counts and completion flag agreed on every run.

| Catalogue state | Before | After | Analysed | Missing | Deep |
| --- | ---: | ---: | ---: | ---: | ---: |
| Known downloads | 2.53 to 2.67 s | 108 to 124 ms | 6,081 | 1,127 | 6,079 |
| Registered tracks only | 2.30 to 2.50 s | 16 to 20 ms | 6,029 | 7 | 6,027 |

These counts describe the saved test inputs. Multiple catalogue rows can map to the same saved recording.

## Focused verification

Six Mac Release tests passed. They cover profile eligibility, prior result compatibility, coverage counts and fallback loading while the analysis worker is busy. The changed source passed the iOS SDK syntax check.

The mounted Mac replay loaded the private 64-minute mix eight times. Four loads used an immediate Music reply and four waited 100 ms. Every load restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,123,264 stereo frames with zero stream faults. All eight early cues exceeded the 16.67 ms deadline.

`TestBuilds/r1543` holds the source patch, timings, executable digests and replay logs. It includes the first build log, which stopped at debug symbol generation. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
