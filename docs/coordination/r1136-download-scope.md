# R1136 · Shared lookup for downloads outside playlists

The saved build 411 catalogue contained 7,208 available Music entries. Its 69 playlists covered 7,097 distinct entries. Of the 111 other downloads, only Windowlicker by Aphex Twin lacked a deep rhythm result. The audit also flagged 94 of the 111 for arrangements or cues.

The [MP3 replay](r1135-saved-audio.md) produced the exact rhythm record for Windowlicker. The app never requested it because the Music source belonged to no playlist.

## Settings

The default lookup still covers downloaded playlist entries. After the user enables **Use shared analysis**, the Global analysis pool settings show **Include downloads outside playlists**. This choice starts off. Turning off shared analysis clears it. Contributions keep their own setting.

The extra lookup checks only local Music sources with a registered audio identity. It uses the catalogue's existing source index. It keeps the same 16-name limit, idle checks and protection for loaded tracks. The two scopes save their positions separately. Changing scope during a request prevents the old response from advancing the new lookup.

## Mac verification

All 12 focused checks passed. They covered missing playlists, a change of consent during lookup, protected audio, loaded tracks, the saved positions and manual corrections. The first replay applied the missing Windowlicker record. It accepted all 1,102 rhythm records in the earlier snapshot.

The next comparison used the same saved catalogue and the same 1,152 rhythm files for both settings. The first 989 recordings in the private recovery batch had verified results, including ten earlier exceptions.

| Download selection | Pages | Distinct rhythm records applied | Arrangements with a usable cue |
| --- | ---: | ---: | ---: |
| Playlists | 851 | 1,151 | 1,728 |
| All downloads | 865 | 1,152 | 1,774 |

The 1,152 records cover 1,166 Music entries that lacked deep rhythm analysis at the audit. The earlier audit found 4,514 entries with deep results. Another 406 await a Mac match. Two lack a candidate and 1,120 lack a saved audio identity. These figures do not measure full preparation.

See `TestBuilds/r1136/downloads.log`, `snap11-0.log` and `snap11-1.log`. The first compile failure is in `full.log`. The private entry report is `TestBuilds/r1125/snap11 Music coverage.csv`.

The Mac tests use private copies of the catalogue and responses. They do not contact CloudKit or the device. Confirm the settings, signed environment, downloaded items and adopted results on the A10X after the hold.
