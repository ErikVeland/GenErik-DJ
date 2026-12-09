"""Replay TDJ1 Beat Fix tap collection and the tempo writer dispatch."""

import json
from struct import pack, unpack

from unicorn.arm_const import UC_ARM_REG_FP, UC_ARM_REG_PC, UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_SL

from arm_grid_tap_write import call, clear_message, conversions, ret, words
from arm_hotcue_launch import arm, deck, entries, get, message, peer, put, regs, root, sentinel, stack, voice, voices


def word(value):
    return unpack("<I", pack("<f", value))[0]


def single(value):
    return unpack("<f", pack("<I", value))[0]


def gui_packet(side, event):
    arm.ctl_flush_tb()
    ui, table, sink, sink_table = (root + offset for offset in (0x7000, 0x7800, 0x7900, 0x7A00))
    deck_slot, submit_slot = sentinel + 4, sentinel + 8
    arm.mem_write(ui, bytes(0xB00))
    arm.mem_write(stack, bytes(0x600))
    put(stack + 0x14, ui)
    put(ui, table)
    put(ui + 0xD0, sink)
    put(table + 0x54, deck_slot | 1)
    put(sink, sink_table)
    put(sink_table + 8, submit_slot | 1)
    arm.reg_write(UC_ARM_REG_R5, ui)
    packets = []

    def bridge(cpu, address, _size, _data):
        r0, r1 = (cpu.reg_read(reg) for reg in regs[:2])
        if address == deck_slot:
            assert r0 == ui
            cpu.reg_write(regs[0], side + 1)
        elif address == submit_slot:
            assert r0 == sink
            packets.append(r1)
        elif address == 0xF3436:
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    patches = {**dict.fromkeys((deck_slot, submit_slot, 0xF3436), bridge), 0x5D0F9C: clear_message}
    if event == 0x8C:
        call(0xF3458, event, patches=patches)
    else:
        call(0xF2FEC, 0, 0, 0, event, patches=patches)
    assert len(packets) == 1
    field = ui + 0xB00
    call(0x32DD32, packets[0], field)
    assert get(field)[0] == side + 1
    return get(packets[0])[0], list(arm.mem_read(ui + 0x46C, 2))


class TapReplay:
    def __init__(self, side):
        self.side = side
        self.vector = root + 0x1000 - 0x30
        self.samples = voices + 0x400
        self.position = 0
        self.positions = []
        self.writes = []
        self.fit_calls = []
        self.fit = None
        arm.mem_write(root, bytes(0x8000))
        put(root + 0x7F4, entries, entries + 8)
        put(root + 0x7CC, self.vector)
        put(self.vector, self.samples, self.samples, self.samples + 256)
        put(root + 0x81C, voices, voices + 128)
        put(entries, entries + 8, entries + 12)
        put(entries + 8, deck, peer)
        for index, pointer in enumerate((deck, peer)):
            put(pointer, pointer + 0x200, 0, index + 1, index)
            put(pointer + 0x218, 0x17F3FD)
            put(pointer + 0x30, entries + 0x20, entries + 0x24)
            arm.mem_write(pointer + 0xBC, bytes((1, 0)))
        put(entries + 0x20, voice)

    def bridge(self, cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x512C4:
            cpu.reg_write(regs[0], root)
            return
        if address == 0x59638:
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        if address in (0x5AA44, 0x5AEE2):
            cpu.reg_write(UC_ARM_REG_R6, voices + 0x3FC)
            return
        elif address == 0x17F3FC:
            assert (r0, r1) == ((deck, peer)[self.side], root + 0xA98)
            self.positions.append(r0)
            return
        elif address == 0x17AB48:
            assert (r0, r1) == (voice, root + 0xA98)
            put(r2, *words(self.position))
            put(r3, 0, 0)
        elif address == 0x5D01EC:
            cpu.reg_write(regs[0], voices + 0x200)
        elif address == 0x181A1C:
            assert r1 == (deck, peer)[self.side]
            put(r0, 3 + self.side, 5)
        elif address == 0x26E60:
            if self.fit is None:
                put(r0, 0, 0, 0)
            else:
                beats = voices + 0x600
                put(r0, beats, beats + 48, beats + 48)
            self.fit_calls.append("candidates")
        elif address == 0x33CB40:
            self.fit_calls.append("fit")
            put(r0, *(word(value) for value in self.fit))
        elif address == 0x33164A:
            cpu.reg_write(regs[0], 1)
        elif address == 0x3316A2:
            cpu.reg_write(regs[0], word(120))
        elif address == 0x5D051C:
            value = int(single(r0))
            for register, part in zip(regs, words(value)):
                cpu.reg_write(register, part)
        elif address == 0x5BE8C:
            assert (r0, r1) == (root, self.side + 1)
            self.writes.append((single(r2), r3))
        ret(cpu)

    def samples_and_estimate(self):
        count = (get(self.vector + 4)[0] - self.samples) // 4
        samples = [single(value) for value in get(self.samples, count)]
        call(0x340BFC, self.vector)
        return samples, single(arm.reg_read(regs[0]))

    def dispatch(self, packet, fields=(), *, copied=False):
        arm.ctl_flush_tb()
        call(0x32D302, message, packet, self.side + 1, patches={0x5D0F9C: clear_message})
        for field, seconds in fields:
            call(0x32D5F4, message, field, *words(round(seconds * 10_000_000)))
        self.send_message(copied=copied)

    def send_message(self, *, copied=False):
        hooks = (0x512C4, 0x59638, 0x5D045C, 0x5D047C, 0x17F3FC, 0x17AB48, 0x3A136A, 0x3B26B0, 0x3A1752, 0x3B2558,
                 0x5D01EC, 0x60890, 0x244E0, 0x5BE8C)
        patches = {**dict.fromkeys(hooks + self.finish_hooks(), self.bridge), **conversions}
        if copied:
            # Supply the already copied packet to the per-deck command switch.
            arm.mem_write(stack, bytes(0x1600))
            arm.mem_write(stack + 0x1204, bytes(arm.mem_read(message, 0xCC)))
            put(stack + 0x11F4 + 0xDC, self.side + 1)
            arm.reg_write(UC_ARM_REG_FP, root)
            arm.reg_write(UC_ARM_REG_R8, stack + 0xC88)
            arm.reg_write(UC_ARM_REG_SL, stack + 0x11F4)
            call(0x57C18, stack + 0x1204, patches=patches)
        else:
            call(0x51290, root, message, patches=patches)

    def tap(self, position):
        self.position = round(position * 10_000_000)
        self.dispatch(0x39)
        assert not self.writes
        return self.samples_and_estimate()

    def finish_hooks(self):
        return (0x5AA44, 0x5AEE2, 0x5D045C, 0x5D047C, 0x3315F2, 0x181A1C, 0x1CA1C0, 0x328DBE,
                0x1C5744, 0x5D154C, 0x3A136A, 0x216F9C, 0x32E5E0, 0x3A14C6, 0x3992D0, 0x3A1F6C,
                0x3A1752, 0x26E60, 0x33CB40, 0x5D01CC, 0x33164A, 0x3316A2, 0x5D051C, 0x5BE8C,
                0x47F80, 0x5CF81C, 0x3290B4)

    def finish(self):
        self.dispatch(0x3A)
        return self.fit_calls, self.writes


def main():
    rows = []
    for side in (0, 1):
        for event, expected in ((0x8C, (0x39, [0, 0])), (0x9B, (0x3A, [1, 0])), (0x9C, (0x3B, [0, 0]))):
            assert gui_packet(side, event) == expected
            rows.append(dict(side=side, event=event, packet=expected[0], editor_flags=expected[1]))
        for positions, retained, bpm, expected in (
            ((2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5), 8, 120, [(120, 0)]),
            ((2, 2.5, 3.25, 3.5), 4, 120, [(120, 0)]),
            ((2, 2.5, 4, 4.5), 4, 72, [(72, 73500)]),
            ((2, 2.5, 4.0001, 4.5), 2, 120.02404, []),
            ((2, 2.5, 2, 2.5), 2, 120, []),
            ((2, 2.5, 2.5, 3), 4, 180, [(180, 29400)]),
        ):
            replay = TapReplay(side)
            taps = [replay.tap(position) for position in positions]
            assert len(replay.positions) == len(positions)
            assert taps[-1][0] == [single(word(position)) for position in positions[-retained:]]
            assert abs(taps[-1][1] - bpm) < 0.0001
            _, writes = replay.finish()
            assert writes == expected, (side, positions, writes)
            rows.append(dict(side=side, positions=positions, taps=taps, writes=writes))
        for count in range(1, 10):
            replay = TapReplay(side)
            for index in range(count):
                replay.tap(2.125 + index * 0.5)
            calls, writes = replay.finish()
            ready = count in (4, 8)
            assert calls == (["candidates"] if ready else []), (side, count, calls)
            assert writes == ([(120, 0)] if ready else []), (side, count, writes)
            assert len(replay.samples_and_estimate()[0]) == count
            rows.append(dict(side=side, count=count, candidates=calls, writes=writes))
        for fit, expected in ((None, (120, 0)), ((118, 0.17), (118, 7497)), ((90, 0.17), (120, 5512))):
            replay = TapReplay(side)
            for position in (2.125, 2.625, 3.125, 3.625):
                replay.tap(position)
            replay.fit = fit
            calls, writes = replay.finish()
            assert calls == (["candidates"] if fit is None else ["candidates", "fit"])
            assert writes == [expected], (side, fit, writes)
            rows.append(dict(side=side, supplied_fit=fit, writes=writes))
        replay = TapReplay(side)
        replay.tap(2)
        replay.tap(2.5)
        replay.dispatch(0x3B)
        assert replay.samples_and_estimate() == ([], 0)
        assert replay.tap(3) == ([3], 0)
        rows.append(dict(side=side, clear_then_tap=replay.samples_and_estimate()))
        replay = TapReplay(side)
        replay.tap(2)
        replay.dispatch(0x3F, [(0x3F, 2.125), (0x40, 4.125)], copied=True)
        assert replay.samples_and_estimate() == ([2.125, 2.625, 3.125, 3.625], 120)
        assert replay.writes == [(120, 0)]
        rows.append(dict(side=side, interval_taps=replay.samples_and_estimate(), writes=replay.writes))
        replay = TapReplay(side)
        selected = (deck, peer)[side]
        put(selected + 0x30, 0, 0)
        put(selected + 0x44, *words(21_250_000))
        stopped = [replay.tap(position) for position in (4, 4.5, 5, 5.5)]
        assert stopped[-1] == ([2.125] * 4, float("inf"))
        rows.append(dict(side=side, stopped_positions=stopped[-1][0]))
    replay = TapReplay(0)
    assert replay.tap(2) == ([2], 0)
    replay.side = 1
    assert replay.tap(2.5) == ([2, 2.5], 120)
    rows.append(dict(interleaved_decks=replay.samples_and_estimate()))
    print(json.dumps(rows, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
