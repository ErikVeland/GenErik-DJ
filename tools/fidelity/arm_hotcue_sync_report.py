"""Replay an occupied playing Hot Cue through the archive's Sync report."""

from itertools import product
import json
from struct import unpack_from

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, get, message, pair, put, regs, root
from arm_live_sync_button import MIX_CLOCK
from arm_live_sync_toggle_gesture import TabletSync
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, RATE

CUE_TIME = 21_875_000
CUE_FRAME = round(CUE_TIME * RATE / 10_000_000)


class HotcueSyncReport(TabletSync):
    def __init__(self, archive):
        super().__init__(archive)
        for address in (0x1810F0, 0x181CA8):
            arm.hook_add(UC_HOOK_CODE, self.record_phase_call, begin=address, end=address)

    def bridge(self, cpu, address, size, context):
        if address == 0x32D996 and get(message)[0] in (0xA4, 0xA6):
            # Supply the stored pad index at the fixture input boundary.
            r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
            cpu.reg_write(regs[0], self.pad_slot(r0, r1, r2, r3))
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
            return
        super().bridge(cpu, address, size, context)

    @staticmethod
    def pad_slot(_message, field, output, _unused):
        assert field == 0x27
        put(output, 0)
        return 1

    def record_phase_call(self, _cpu, address, _size, _context):
        self.phase_calls.append(hex(address))

    def pad(self, controller, event, frame):
        put(MIX_CLOCK + 0x24, *words(frame))
        self.archive.call(0x1737C8, self.timing + 4, MIX_CLOCK, *words(frame))
        put(message, event)
        self.archive.call(0x34780, controller, message, self.timing, self.reply)

    def report(self, player, frame):
        put(MIX_CLOCK + 0x24, *words(frame))
        self.archive.call(0x17F468, player, MIX_CLOCK, self.display)
        peer = self.players[self.players.index(player) ^ 1]
        self.archive.call(0x1865F6, peer)
        peer_phase = arm.reg_read(regs[0])
        self.archive.call(0x17ECCC, player)
        synced = arm.reg_read(regs[0])
        self.archive.call(0x1865F6, player)
        return {
            "sync": synced,
            "phase": arm.reg_read(regs[0]),
            "peer_phase": peer_phase,
            "source_time": pair(*get(self.display, 2)),
        }

    def replay(self, selected, tempo, flux, initial_phase, *, tap):
        block = 128
        engine, old, slots = self.make_engine(False, self.replacement_slots)
        self.renderers = old + slots
        event = 4 * 60 * RATE // tempo
        self.play_both(engine, event, selected, tempo, 2 * beat, True, block, selected_start=2 * beat)
        self.connect_players(engine, event, selected, True, True, True, True, True)
        self.phase_calls = []
        player = self.players[selected]
        put(player + 4, MIX_CLOCK)
        allocate = self.archive.allocate
        controller, cue, cue_list, notifications = (allocate(size) for size in (0x200, 0x40, 4, 0x20))
        self.timing, self.reply, self.display = (allocate(size) for size in (16, 0xD0, 0x50))
        put(self.timing, MIX_CLOCK)
        put(controller, player, 0, 1)
        put(controller + 0xD8, -1)
        put(cue_list, cue)
        put(cue + 0x14, CUE_TIME, 0)
        put(player + 0x54, cue_list, cue_list + 4)
        put(player + 0x198, notifications, notifications, notifications + 0x20)
        put(player + 0x1A4, initial_phase)
        arm.mem_write(player + 0x16, bytes((flux,)))
        before = self.report(player, event)

        # Set the deck-level Play latch after starting and measuring the voices.
        arm.mem_write(player + 0xBC, b"\1")
        self.recording = True
        self.pad(controller, 0xA4, event)
        self.recording = False
        cue_voices = [unpack_from("<qqq", command, 0x14) for command in self.descriptors]
        assert get(controller + 0xD8)[0] == 0
        contact_pcm = self.render_tracks(engine, event, event + 1024, block)
        held = self.report(player, event + 1024)
        self.pad(controller, 0xA6, event + 1024)
        assert get(controller + 0xD8)[0] == 0xFFFFFFFF
        release_pcm = self.render_tracks(engine, event + 1024, event + 2048, block)
        released = self.report(player, event + 2048)

        if tap:
            put(root + 0x34, *words(event + 2048))
            self.archive.call(0x1737C8, root + 0x804, MIX_CLOCK, *words(event + 2048))
            self.recording = True
            self.emit_toggle(selected)
            self.recording = False
        tail = self.render_tracks(engine, event + 2048, event + 4096, block)
        after = self.report(player, event + 4096)
        return dict(before=before, held=held, released=released, after=after, routes=self.routes, cue_voices=cue_voices,
                    phase_calls=self.phase_calls), [touch + lift + rest
                                                   for touch, lift, rest in zip(contact_pcm, release_pcm, tail)]


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = HotcueSyncReport(archive)
        for deck, tempo, flux, initial_phase in product((0, 1), (96, 150), (False, True), (0, 1)):
            args = deck, tempo, flux, initial_phase
            held, held_pcm = replay.replay(*args, tap=False)
            tapped, tapped_pcm = replay.replay(*args, tap=True)
            for result in (held, tapped):
                assert [voice[2] for voice in result["cue_voices"]] == [CUE_FRAME]
                assert result["before"]["source_time"] < CUE_TIME - 5_000_000
                assert CUE_TIME < result["held"]["source_time"] < CUE_TIME + 500_000
                for stage in ("before", "held", "released"):
                    assert (result[stage]["sync"], result[stage]["phase"]) == (1, initial_phase)
                    assert result[stage]["peer_phase"] == 1
            assert held["phase_calls"] == []
            assert (held["after"]["sync"], held["after"]["phase"]) == (1, initial_phase)
            assert tapped["routes"][0][0:2] == ("set", deck)
            assert tapped["routes"][0][3] == 1 - initial_phase
            assert (tapped["after"]["sync"], tapped["after"]["phase"]) == (1 - initial_phase, 0)
            assert held["after"]["peer_phase"] == tapped["after"]["peer_phase"] == 1
            assert tapped_pcm[deck ^ 1] == held_pcm[deck ^ 1]
            assert all(left or right for left, right in held_pcm[deck ^ 1])
            print(json.dumps(dict(deck=deck, tempo=tempo, flux=flux, initial_phase=initial_phase,
                                  held=held, tapped=tapped)), flush=True)
    finally:
        archive.accelerate.close()
