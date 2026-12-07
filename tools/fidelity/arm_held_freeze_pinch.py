"""Replay overview zoom and pan while the TDJ1 deck holds an ordinary Freeze region."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_frozen_stripe_pinch import FrozenPinch
from arm_freeze_load_geometry import nearest_tick
from arm_freeze_on_load import LoadedFreeze
from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import clock, controller, replay, time_per_beat
from arm_superslicer_row_ownership import initialize_modes


class HeldFreeze(FrozenPinch):
    def __init__(self, playing, flux, retarget, pan):
        super().__init__(2 * time_per_beat, 0, 5 * beat // 8, 7 * beat // 16)
        self.playing = playing
        self.flux = flux
        self.retarget = retarget
        self.pan = pan
        self.seeks = []

    def intercept(self, cpu, address):
        if address == 0x51290 and not self.begun:
            handled = super().intercept(cpu, address)
            put(deck + 0xF0, 0x100, 320000, 0, clock - 16 * beat, 0, 0x42F00000)
            return handled
        if address in (0x1806F4, 0x20C160):
            # Let the native seek and Flux return use the fixture's clock.
            return True
        if address == 0x17B980:
            self.seeks.append(pair(*(cpu.reg_read(reg) for reg in regs[1:3])))
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
            return True
        return super().intercept(cpu, address)

    def held_regions(self):
        flags = arm.mem_read(get(controller + 0x78)[0], 8)
        return [column for column, held in enumerate(flags) if held]

    def reads(self):
        return self.seeks[:], self.preview_requests[:], self.render_requests[:], self.voice_actions[:]

    def check(self, mode, events):
        LoadedFreeze.check(self, mode, events)
        self.send(0x15)
        first = self.geometry[-1][0]
        self.touch_index = 2
        self.touch_event(0xA9)
        assert self.held_regions() == [2]
        sources = [first + 2 * self.initial]
        reads_at_press = self.reads()
        active_state = self.snapshot()
        voice_state = arm.mem_read(voice + 0x4C, 1)
        source_state = self.transport_state()

        self.send(0x29)
        self.next_interval = self.resized
        self.send(0x15)
        self.finished = True
        self.send(0x29)
        origin = nearest_tick(first + 4 * (self.initial - self.resized), self.resized)
        assert self.geometry[-1] == (origin, self.resized, 8)
        if self.pan:
            self.target += 3 * time_per_beat + time_per_beat // 8
            self.send(0x9B)
            target_tick = round(self.target * beat / time_per_beat)
            origin = nearest_tick(target_tick, self.resized) - 4 * self.resized
            assert self.geometry[-1] == (origin, self.resized, 8)
        assert self.snapshot() == active_state and self.reads() == reads_at_press and self.held_regions() == [2]
        assert self.transport_state() == source_state and arm.mem_read(voice + 0x4C, 1) == voice_state

        if self.retarget:
            self.touch_index = 6
            self.touch_event(0xA9)
            assert self.held_regions() == [6]
            sources.append(origin + 6 * self.resized)
        if self.playing:
            assert self.seeks == [self.source_time(source) for source in sources]
            assert not self.preview_requests
        else:
            assert self.preview_requests == [(clock, source) for source in sources]
            assert not self.seeks
        requests = self.preview_requests[:]

        self.touch_event(0xAA)
        assert not self.held_regions() and self.snapshot() == (0, (int(self.playing), 0))
        if self.playing and self.flux:
            assert self.voice_actions == [0x180558]
            (deadline, source), = self.preview_requests
            assert deadline == self.tick and abs(source - (self.tick - 16 * beat)) <= 1
        else:
            assert self.voice_actions == ([] if self.playing else [0x17A906])
            assert self.preview_requests == requests


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product((False, True), repeat=4))
    for playing, flux, retarget, pan in cases:
        replay(1, playing, False, flux, False, 0, 0, seek, length, 0xAA, restored_cue=record,
               clock_probe=HeldFreeze(playing, flux, retarget, pan), press=0xAF)
    print(f"{len(cases)} archived held Freeze zoom, pan, retarget and release cases passed.")
