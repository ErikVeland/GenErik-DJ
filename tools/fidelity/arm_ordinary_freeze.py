"""Replay a stopped TDJ1 deck's ordinary Freeze press, Play and lift."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, peer, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_queued_slice_pad_overlap import QueuedOverlap
from arm_stored_loop_recall import call, clock, controller, output, replay
from arm_superslicer_row_ownership import initialize_modes


class OrdinaryFreeze(QueuedOverlap):
    def __init__(self, synced, reference, flux, promote, quantum, interval, column):
        super().__init__(True, False, False, flux, 0)
        self.synced = synced
        self.reference = reference
        self.promote = promote
        self.quantum = quantum
        self.interval = interval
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
        source = 2 * beat + self.touch_index * (beat // 8)
        if self.interval:
            subdivision = min(beat, self.interval)
            source = source // subdivision * subdivision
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
