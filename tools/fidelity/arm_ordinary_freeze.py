"""Replay TDJ1's ordinary Freeze press, Play and lift without a loop."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, peer, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_queued_slice_pad_overlap import QueuedOverlap
from arm_stored_loop_recall import call, clock, controller, output, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


class OrdinaryFreeze(QueuedOverlap):
    def __init__(self, synced, reference, flux, promote, quantum, interval, column, *, region_start=2 * beat):
        super().__init__(True, False, False, flux, 0)
        self.synced = synced
        self.reference = reference
        self.promote = promote
        self.quantum = quantum
        self.interval = interval
        self.region_start = region_start
        self.touch_index = column
        self.preview_requests = []
        self.render_requests = []
        self.voice_actions = []

    def intercept(self, cpu, address):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x51290 and not self.begun:
            handled = super().intercept(cpu, address)
            held = root + 0x97C0
            arm.mem_write(held, bytes(8))
            put(controller + 0x78, held, held + 8, held + 8)
            put(controller + 0x50, self.interval, 0)
            put(voice + 0x124, 0x3F800000)
            if self.region_start != 2 * beat:
                for column in range(16):
                    record = self.region_records + column * 0x18
                    start = self.region_start + column % 8 * (beat // 8)
                    write_pair(record, start * time_per_beat // beat)
                    write_pair(record + 8, (start + beat // 8) * time_per_beat // beat)
            if self.reference:
                peer_voice = root + 0x9600
                put(root + 0x7F8, entries + 8)
                put(entries + 4, entries + 32)
                put(entries + 32, peer)
                put(peer, 0x7A2B70, self.master, 2, 2)
                put(peer + 0x30, root + 0x9780, root + 0x9784)
                put(root + 0x9780, peer_voice)
                arm.mem_write(peer + 0xBC, b"\1")
                arm.mem_write(peer + 0xC1, b"\1")
                arm.mem_write(peer_voice + 0x4C, b"\1")
            return handled
        if address == 0x32D996 and r0 == message and r1 == 0x27:
            put(r2, self.touch_index)
            cpu.reg_write(regs[0], 1)
        elif address == 0x40A58:
            cpu.reg_write(regs[0], int(self.reference and get(r1)[0] == 2))
        elif address == 0x18F24A:
            # Read the original installation descriptor before mixing.
            self.render_requests.append(get(r1, 0x84 // 4))
            cpu.reg_write(regs[0], 0)
        elif address == 0x179524:
            cpu.reg_write(regs[0], 0)
        elif address == 0x1791E0:
            source = pair(*get(cpu.reg_read(UC_ARM_REG_SP), 2))
            self.preview_requests.append((pair(r2, r3), source))
            # Run native registration so Play and lift see the same voice.
            return True
        elif address in (0x179638, 0x180558, 0x1818F8, 0x17A906):
            self.voice_actions.append(address)
            if address == 0x180558:
                return True
            return super().intercept(cpu, address)
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return True

    def check(self, mode, events):
        assert mode == 6
        assert ("message", 0xA3) in events and get(output)[0] == 0
        source = self.region_start + self.touch_index * (beat // 8)
        if self.interval:
            source = source // self.interval * self.interval
        deadline = clock
        if self.synced and self.reference and self.quantum:
            phase = source % self.quantum
            deadline = (clock - phase + self.quantum - 1) // self.quantum * self.quantum + phase
        expected_preview = [(deadline, source)]
        assert self.preview_requests == expected_preview, (vars(self), expected_preview)
        descriptor, = self.render_requests
        assert pair(*descriptor[9:11]) == (source * 22050 + beat // 2) // beat
        assert descriptor[11:15] == (0, 0, 0, 0)
        assert self.snapshot() == (0, (0, 1)) and arm.mem_read(voice + 0x4C, 1)[0]
        assert not self.voice_actions

        if self.promote:
            put(root + 0xA98, *get(self.master, 12))
            call(0x4CED8, root, 1, 0, 0)
            assert self.snapshot() == (0, (1, 0))

        self.touch_event(0xAA)
        assert self.snapshot() == (0, (int(self.promote), 0))
        assert self.preview_requests == expected_preview and self.render_requests == [descriptor]
        expected_actions = [0x1818F8] if self.promote else [0x17A906]
        if self.promote and self.flux:
            expected_actions.append(0x180558)
        assert self.voice_actions == expected_actions, (vars(self), expected_actions)


class PlayingFreeze(OrdinaryFreeze):
    def __init__(self, synced, flux, offset, interval, *, region_start=2 * beat):
        super().__init__(synced, False, flux, False, beat, interval, 3, region_start=region_start)
        self.playing = True
        self.offset = offset
        self.seeks = []

    def intercept(self, cpu, address):
        if address == 0x51290 and not self.begun:
            handled = super().intercept(cpu, address)
            # Supply a live Flux clock anchored to the fixture's current output sample.
            put(deck + 0xF0, 0x100, 320000, 0, clock - 16 * beat + self.offset, 0, 0x42F00000)
            return handled
        if address in (0x1806F4, 0x20C160):
            # Run the ordinary seek and the return clock through the original deck code.
            return True
        if address == 0x17B980:
            self.seeks.append(pair(*(cpu.reg_read(reg) for reg in regs[1:3])))
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
            return True
        return super().intercept(cpu, address)

    def check(self, mode, _events):
        assert mode == 6 and not self.preview_requests
        source = self.region_start + self.touch_index * (beat // 8)
        if self.interval:
            source = source // self.interval * self.interval
        assert self.seeks == [source * time_per_beat // beat], self.seeks
        self.touch_event(0xAA)
        assert self.snapshot() == (0, (1, 0))
        assert self.seeks == [source * time_per_beat // beat]
        if not self.flux:
            assert not self.preview_requests and not self.render_requests and not self.voice_actions
            return
        assert self.voice_actions == [0x180558]
        (tick, source), = self.preview_requests
        descriptor, = self.render_requests
        assert tick == self.tick and descriptor[11:15] == (0, 0, 0, 0)
        projected = self.tick - 16 * beat
        if not self.synced or abs(self.offset) >= 0.0125 * beat:
            projected += self.offset
        assert abs(source - projected) <= 1, (self.synced, self.offset, source, projected)


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    quanta = (0, beat // 4, beat // 2, beat, 4 * beat)
    intervals = (0, beat // 8, beat // 4, beat // 2, beat, 2 * beat)
    clock_cases = [(synced, reference, False, False, quantum, interval, column)
                   for synced, reference, quantum, interval, column
                   in product((True, False), (True, False), quanta, intervals, (1, 3, 7))]
    handoff_cases = [(synced, reference, flux, promote, quantum, 0, 2)
                     for (synced, reference, flux, promote), quantum
                     in product(product((False, True), repeat=4), (0, 4 * beat))]
    cases = clock_cases + handoff_cases
    for synced, reference, flux, promote, quantum, interval, column in cases:
        probe = OrdinaryFreeze(synced, reference, flux, promote, quantum, interval, column)
        replay(6, False, synced, flux, False, quantum, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=probe, press=0xA9)
    print(f"{len(cases)} archived stopped-deck ordinary Freeze press, Play and lift cases passed")
    live_cases = list(product((False, True), (False, True), (-96, -28, 0, 28, 96), (0, beat // 4, beat)))
    for synced, flux, offset, interval in live_cases:
        probe = PlayingFreeze(synced, flux, offset, interval)
        replay(6, True, synced, flux, False, beat, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=probe, press=0xA9)
    print(f"{len(live_cases)} archived playing-deck ordinary Freeze and Flux return cases passed")
    wide_cases = list(product((False, True), (False, True), (False, True), (2 * beat, 4 * beat)))
    for playing, synced, flux, interval in wide_cases:
        probe = (
            PlayingFreeze(synced, flux, 0, interval, region_start=5 * beat) if playing else
            OrdinaryFreeze(synced, False, flux, False, beat, interval, 3, region_start=5 * beat)
        )
        replay(6, playing, synced, flux, False, beat, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=probe, press=0xA9)
    print(f"{len(wide_cases)} archived wide-zoom reads used the full region interval.")
