# R1505 · Keep verified rhythm replies for the next save

The shared catalogue could lose an exact rhythm reply if the library save failed. Another catalogue pass then needed to download the reply again.

The catalogue checks the exact audio identity, current analysis generation and full frame coverage before it retains the reply. A later pass checks the same conditions again and leaves the verified names out of the download request. It can save the retained replies if the remaining request fails. The catalogue removes a retained reply after it saves the matching result for every target in the page.

The existing download settings and playback protection also apply to retained replies. The catalogue uses the same background file queue as section recovery.

## Offline archive replay

The Mac replay used five distinct recordings with saved full waveforms and matching section replies from the private R1256 archive. It loaded the sections first. It then blocked the library save and returned four matching rhythm replies and one reply from a different recording.

The catalogue retained the four exact replies and rejected the crossed reply. After restart, the catalogue left the four saved names out of the request. The remaining request returned an offline error. All four results reopened with full rhythm, exact waveform bins, usable arrangement caches and automatic cue data. The replay checked corrected keys and protected grids. The catalogue removed all four retained replies after the save.

Ten focused Release tests cover exact matching, manual preparation, consent, retry delays, interrupted section saves and playback protection. The iOS SDK parsed the changed source. `TestBuilds/r1505` holds the tested patch, binary digests and local logs.

The fixture replay uses the normal catalogue path with controlled replies and no network access. The two unresolved recordings still lack exact matches. [R1456](r1456-consolidated-rhythm.md)

Live service coverage and iPad adoption remain open.
