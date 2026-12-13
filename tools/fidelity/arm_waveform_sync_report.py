"""Replay TDJ1's waveform touch, drag, lift and subsequent tablet Sync tap."""

from itertools import product
import json

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR

from arm_hotcue_launch import arm, beat, get, message, pair, put, regs, root
from arm_hotcue_sync_report import HotcueSyncReport
from arm_live_sync_button import MIX_CLOCK
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, RATE


WAVEFORM_TOUCH = 0x8F
WAVEFORM_MOVE = 0x90
WAVEFORM_LIFT = 0x93
BLOCK = 128
GESTURE_INTERVAL = 4 * BLOCK


class WaveformSyncReport(HotcueSyncReport):
    def __init__(self, archive):
        super().__init__(archive)
        arm.hook_add(UC_HOOK_CODE, self.phase_operands, begin=0x1810F0, end=0x1810F0)

    def phase_operands(self, cpu, _address, _size, _context):
        master, local = (cpu.reg_read(register) for register in regs[1:3])
        self.phase_writes.append((cpu.reg_read(UC_ARM_REG_LR) - 1, pair(*get(master, 2)), pair(*get(local, 2))))

    def bridge(self, cpu, address, size, context):
        # Read the real message fields instead of substituting the earlier cache probe's inputs.
        if address in (0x32D736, 0x32DC90) and get(message)[0] in (WAVEFORM_TOUCH, WAVEFORM_MOVE, WAVEFORM_LIFT):
            return
        super().bridge(cpu, address, size, context)

    def gesture(self, controller, command, frame, offset, contact):
        put(MIX_CLOCK + 0x24, *words(frame))
        self.archive.call(0x1737C8, self.timing + 4, MIX_CLOCK, *words(frame))
        arm.mem_write(message, bytes(0xCC))
        self.archive.call(0x32D302, message, command, 0)
        self.archive.call(0x32D5F4, message, 0x1A, *words(offset))
        self.archive.call(0x32D326, message, 0x35, contact)
        self.archive.call(0x2C268, controller, message, self.timing, self.reply)

    def replay_drag(self, selected, tempo, flux, delta, *, tap):
        engine, old, slots = self.make_engine(False, self.replacement_slots)
        self.renderers = old + slots
        event = 4 * RATE * 60 // tempo
        positions = self.play_both(engine, event, selected, tempo, 2 * beat, True, BLOCK, selected_start=2 * beat)
        self.connect_players(engine, event, selected, True, True, True, True, True)
        self.phase_calls, self.phase_writes = [], []
        player = self.players[selected]
        allocate = self.archive.allocate
        controller, notifications, self.timing, self.reply, self.display = (
            allocate(size) for size in (0x200, 0x20, 16, 0xD0, 0x50)
        )
        # The deck-level Play latch and waveform anchor are fixture state.
        # Use the archive's virtual playing query and release scheduler.
        put(get(player)[0] + 0xC, 0x17F275, 0x181929, 0x181339)
        for deck, owner in zip(self.players, self.voices):
            put(deck + 4, MIX_CLOCK)
            arm.mem_write(deck + 0xBC, b"\1")
            arm.mem_write(deck + 0xC1, b"\1")
            arm.mem_write(owner + 0x4C, b"\1")
        put(player + 0x198, notifications, notifications, notifications + 0x20)
        put(player + 0x1A4, 1)
        arm.mem_write(player + 0x16, bytes((flux,)))
        put(self.timing, MIX_CLOCK)
        put(controller, player, 0, 1)
        put(controller + 0x20, *words(round(positions[selected] * 10_000_000 / RATE)))
        put(controller + 0xA8, 4)
        reports = [self.report(player, event)]
        for index, (command, offset, contact) in enumerate(
            ((WAVEFORM_TOUCH, 0, 4), (WAVEFORM_MOVE, delta, 4), (WAVEFORM_LIFT, delta, 5))
        ):
            frame = event + index * GESTURE_INTERVAL
            self.gesture(controller, command, frame, offset, contact)
            self.render_tracks(engine, frame, frame + GESTURE_INTERVAL, BLOCK)
            reports.append(self.report(player, frame + GESTURE_INTERVAL))
        tap_frame = event + 3 * GESTURE_INTERVAL
        if tap:
            put(root + 0x34, *words(tap_frame))
            self.archive.call(0x1737C8, root + 0x804, MIX_CLOCK, *words(tap_frame))
            self.recording = True
            self.emit_toggle(selected)
            self.recording = False
        pcm = self.render_tracks(engine, tap_frame, tap_frame + 2048, BLOCK)
        reports.append(self.report(player, tap_frame + 2048))
        clock = self.archive.allocate(8)
        self.archive.call(0x18F176, engine, selected + 1, clock)
        assert pair(*get(clock, 2)) == tap_frame + 2048
        source = pair(*(arm.reg_read(register) for register in regs[:2]))
        return dict(reports=reports, writes=self.phase_writes, routes=self.routes, source=source), pcm


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = WaveformSyncReport(archive)
        for deck, tempo, flux, delta in product((0, 1), (96, 150), (False, True), (-1_875_000, 1_875_000)):
            args = deck, tempo, flux, delta
            held, held_pcm = replay.replay_drag(*args, tap=False)
            tapped, tapped_pcm = replay.replay_drag(*args, tap=True)
            assert tapped["reports"][:4] == held["reports"][:4]
            assert tapped["reports"][-1]["source_time"] == held["reports"][-1]["source_time"]
            assert tapped_pcm[deck ^ 1] == held_pcm[deck ^ 1]
            for result in (held, tapped):
                assert [report["sync"] for report in result["reports"]] == [1] * 5, result
                assert [report["phase"] for report in result["reports"]] == [1, 1, 1, 0, 0], result
                assert [report["peer_phase"] for report in result["reports"]] == [1] * 5, result
                assert len(result["writes"]) == 1, result
                caller, master, local = result["writes"][0]
                assert caller == (0x1806D8 if flux else 0x18184E)
                assert (master - local) % (4 * beat)
            assert [route[0] for route in tapped["routes"]] == ["set", "reschedule"], tapped
            assert tapped["routes"][0][3] == 1
            tap_changed_pcm = sum(a != b for a, b in zip(tapped_pcm[deck], held_pcm[deck]))
            print(json.dumps(dict(deck=deck, tempo=tempo, flux=flux, delta=delta, held=held, tapped=tapped,
                                  tap_changed_pcm=tap_changed_pcm)), flush=True)
    finally:
        archive.accelerate.close()
