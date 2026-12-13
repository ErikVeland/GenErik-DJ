"""Replay TDJ1 cold Synced Play against an unlooped deck."""

from itertools import product
import json

from arm_cold_synced_play_flux import ColdFluxReferencePlay
from arm_hotcue_launch import arm, beat
from arm_live_sync_clock import SyncClock
from compare_key_lock import ArchiveStretch


class ColdUnloopedReferencePlay(ColdFluxReferencePlay):
    def issue_request(self, selected, enabled):
        SyncClock.issue_request(self, selected, enabled)

    def prepare_reference(self, selected, locked, flux):
        assert not flux
        self.flux = False
        self.run(selected, 96, locked, True, 9000)
        engine, press, _, replacements = self.layout
        self.consume(engine, selected, press)
        assert self.live_replacements(replacements, selected)
        assert arm.mem_read(self.players[selected] + 0x14, 3) == bytes((1, 0, 0))
        assert arm.mem_read(self.voices[selected] + 0x144, 1) == bytes(1)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = ColdUnloopedReferencePlay(archive)
        for deck, locked, block, immediate, delay in product(
            (0, 1), (False, True), (64, 128), (False, True), (0, 1, 2, 5, 9, None)
        ):
            parked = None if immediate else (11 + deck) * beat + 100
            result = replay.cold_start(deck, locked, False, block, delay, parked)
            result["immediate"] = immediate
            result["reference_loop"] = False
            print(json.dumps(result), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
