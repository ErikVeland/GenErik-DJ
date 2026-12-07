"""Replay the TDJ1 Freeze button with live playback and a parked or detached preview."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_frozen_stripe_pinch import FrozenPinch
from arm_freeze_load_geometry import nearest_tick
from arm_hotcue_launch import arm, beat, deck, get, message, pair, regs, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import controller, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


class ManualFreeze(FrozenPinch):
    def __init__(self, playing, preview, anchor, interval):
        super().__init__(7 * time_per_beat // 4, anchor, interval, interval)
        self.playing = playing
        self.preview = preview
        self.interval = interval
        self.target = 7 * time_per_beat

    def intercept(self, cpu, address):
        r0, r1, r2, _ = (cpu.reg_read(reg) for reg in regs)
        lr = cpu.reg_read(UC_ARM_REG_LR)
        if address == 0x51290 and not self.begun:
            write_pair(deck + 0x44, self.position)
            if self.playing:
                arm.mem_write(voice + 0x100, b"\1")
            return super().intercept(cpu, address)
        if address in (0x17F468, 0x356F0):
            # Keep the actual live-versus-parked read and viewport publisher.
            return True
        if address == 0x17F502:
            # The fixture has no alternate playback source at the paused status query.
            cpu.reg_write(regs[0], 0)
            cpu.reg_write(UC_ARM_REG_PC, 0x17F505)
            return True
        if address == 0x17AB48:
            write_pair(r2, self.position)
        elif address == 0x17F930:
            write_pair(r2, 0)
        elif address == 0x32DC90 and get(message)[0] == 0x9C and r1 == 0x19:
            write_pair(r2, self.target)
            cpu.reg_write(regs[0], 1)
        elif address in (0x17AF2A, 0x17AFC8, 0x3A1280):
            pass
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, lr)
        return True

    def check(self, mode, _events):
        if self.preview == "none":
            before = self.transport
        else:
            assert mode == 1
            if self.preview == "released":
                self.send(0x9C)
            before = self.transport_state()
            self.send(0x9D)

        selected = self.position if self.playing or self.preview == "none" else self.target
        origin = nearest_tick(round((selected - self.anchor) * beat / time_per_beat), self.interval)
        assert get(controller + 8)[0] == 6
        assert arm.mem_read(controller + 0x96, 1) == b"\0"
        self.check_output(origin, self.interval, True)
        assert self.transport_state() == before
        assert not self.preview_requests and not self.render_requests

        self.send(0x9D)
        assert get(controller + 8)[0] == 1
        assert self.transport_state() == before


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product((False, True), ("none", "held", "released"),
                         (0, time_per_beat // 2), (beat // 2, 5 * beat // 8)))
    for playing, preview, anchor, interval in cases:
        replay(1, playing, False, False, False, 0, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=ManualFreeze(playing, preview, anchor, interval),
               press=0x9D if preview == "none" else 0x9B)
    print(f"{len(cases)} archived manual Freeze entry and exit cases passed.")
