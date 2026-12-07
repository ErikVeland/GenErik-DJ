"""Replay TDJ1 stored-loop pads over held Loop Slicer contacts."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, clock, controller, output, replay, time_per_beat, write_pair


arm.mem_map(0x814000, 0x1000)


class OverlappingContacts:
    def __init__(self, wave_first, pad_lifts, playing, flux, normal_pad_up):
        self.wave_first = wave_first
        self.pad_lifts_first = pad_lifts
        self.playing = playing
        self.flux = flux
        self.normal_pad_up = normal_pad_up
        self.begun = False
        self.events = []
        self.region_pointers = root + 0x9400
        self.region_records = root + 0x9480
        self.timing = root + 0x9800
        self.master = root + 0x9900
        self.touch_index = 2

    def intercept(self, cpu, address):
        r0, r1, r2, r3 = (cpu.reg_read(r) for r in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x51290 and not self.begun:
            self.begun = True
            # Give the native controller room for its slice tables and held contact IDs.
            active = [self.region_records + index * 0x18 for index in range(16)]
            for index, record in enumerate(active):
                start = (2 * beat + (index % 8) * beat // 8) * time_per_beat // beat
                end = start + time_per_beat // 8
                write_pair(record, start)
                write_pair(record + 8, end)
                arm.mem_write(record + 0x10, b"\1")
            put(self.region_pointers, *active)
            put(controller + 0x5C, self.region_pointers, self.region_pointers + 32)
            put(controller + 0x6C, self.region_pointers + 32, self.region_pointers + 64)
            put(controller + 0x88, root + 0x9700, root + 0x9700, root + 0x9740)
            put(controller + 0x168, root + 0x9740, root + 0x9740, root + 0x9780)
            put(controller + 0x18, root + 0x9B00, root + 0x9E00)
            put(deck, 0x7A2B70, self.master)
            put(voice + 0x1C4, self.master, root + 0x9E00)
            put(self.timing, self.master, clock, 0)
            put(self.master + 0x10, 0x42F00000)
            put(self.master + 0x24, 320000, 0)
            put(root + 0x8EC, self.master)
            return False
        if address == 0x32D996 and r0 == message and r1 in (0x3D, 0x3E):
            put(r2, 1 if r1 == 0x3D else self.touch_index)
            cpu.reg_write(regs[0], 1)
        elif address == 0x32D8FC and r0 == message and r1 == 0x35:
            put(r2, 41)
            cpu.reg_write(regs[0], 1)
        elif address == 0x34DE0:
            self.events.append(("bounds",))
            return True
        elif address == 0x17A9B8:
            write_pair(r0, pair(r2, r3) * time_per_beat // beat)
        elif address == 0x18371C:
            self.events.append(("slice request", pair(*get(sp, 2)), pair(*get(sp + 8, 2)), get(sp + 24)[0]))
            return False
        elif address == 0x1799B0:
            # Record the scheduler call and model the active voice flags at registration.
            self.events.append(("slice voice", pair(*get(sp, 2)), pair(*get(sp + 8, 2))))
            arm.mem_write(voice + 0x4C, b"\1")
            arm.mem_write(voice + 0x144, b"\1")
        elif address in (0x17A688, 0x179500, 0x17B980):
            return True
        elif address == 0x18F24A:
            self.events.append(("renderer entry", pair(*get(r1 + 36, 2))))
        elif address == 0x179638:
            self.events.append(("pad preview", pair(*get(sp, 2)), pair(*get(sp + 8, 2))))
            arm.mem_write(voice + 0x4C, b"\1")
            return False
        elif address == 0x17A906:
            self.events.append(("stop voice",))
            arm.mem_write(voice + 0x4C, b"\0")
            arm.mem_write(voice + 0x144, b"\0")
        elif address == 0x17A5C0:
            self.events.append(("end slice voice",))
            arm.mem_write(voice + 0x144, b"\0")
        elif address == 0x1806F4:
            self.events.append(("seek", pair(*get(r2, 2))))
            return True
        elif address in (0x180558, 0x17FE44, 0x183100):
            labels = {0x180558: "release Flux", 0x17FE44: "park cue", 0x183100: "release ordinary loop"}
            self.events.append((labels[address],))
            return False
        elif address == 0x18F176:
            write_pair(r2, 320000)
            cpu.reg_write(regs[0], 99225)
            cpu.reg_write(regs[1], 0)
        elif address == 0x176450:
            write_pair(r3, 4 * beat + beat // 2)
        elif address == 0x5D0F9C:
            cpu.mem_write(r0, bytes((r1 & 255,)) * r2)
        elif address == 0x5D027C:
            cpu.reg_write(regs[0], 0)
        elif address not in (
            0x15C068, 0x17C8B2, 0x18E3B0, 0x18F534, 0x18F65C, 0x18F6B2,
            0x33164A, 0x331A7C, 0x340B8, 0x3B26B0, 0x42EE18, 0x5D01CC,
        ):
            return False
        else:
            cpu.reg_write(regs[0], 0)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return True

    def snapshot(self):
        first, last = get(controller + 0x88, 2)
        return (last - first) // 4, tuple(arm.mem_read(deck + 0xC1, 2))

    def send(self, code):
        self.events.clear()
        put(message, code)
        call(0x51290, root, message, 0, output)
        return {event[0] for event in self.events}

    def check(self, mode, _press_events):
        assert mode == 9
        second = self.send(0xA4 if self.wave_first else 0xC2)
        waveform_owns = not self.wave_first or self.playing
        loop_start = 2 * beat if self.playing else 6 * beat
        assert get(deck + 0x1C, 4) == (loop_start, 0, loop_start + beat, 0)
        assert self.snapshot() == (int(waveform_owns), (int(self.playing), 1))
        if self.wave_first and self.playing:
            # The saved cue is out of range, so registration starts at the held slice's In.
            assert self.events == [("seek", 30_000_000), ("renderer entry", 49613)]
        elif self.wave_first:
            assert second == {"stop voice", "bounds", "pad preview"}
        else:
            assert "slice voice" in second

        self.touch_index = 4
        moved = self.send(0xC3)
        if waveform_owns:
            expected = (loop_start + beat // 2, loop_start + 5 * beat // 8)
            assert ("slice voice", *expected) in self.events
            assert get(voice + 0x1B4, 4) == (expected[0], 0, expected[1], 0)
        else:
            assert not moved

        pad_up = 0xA6 if self.normal_pad_up else 0xA8
        for code in ((pad_up, 0xC4) if self.pad_lifts_first else (0xC4, pad_up)):
            requests = self.send(code)
            if code == 0xC4:
                expected = {"end slice voice" if self.playing else "stop voice"} if waveform_owns else set()
            elif not self.normal_pad_up or self.playing:
                expected = set()
            elif waveform_owns:
                expected = {"release Flux"} if self.flux else set()
            else:
                expected = {"stop voice", "park cue"}
            assert requests == expected, (self.wave_first, self.playing, self.flux, code, requests)
            if code == pad_up and self.pad_lifts_first and waveform_owns:
                assert self.snapshot() == (1, (int(self.playing), 1))

        preview_remains = not waveform_owns and not self.normal_pad_up
        assert self.snapshot() == (0, (int(self.playing), int(preview_remains)))
        assert get(deck + 0x1C, 4) == (loop_start, 0, loop_start + beat, 0)


if __name__ == "__main__":
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product((False, True), repeat=6))
    for wave_first, pad_lifts, playing, sync, flux, normal_pad_up in cases:
        probe = OverlappingContacts(wave_first, pad_lifts, playing, flux, normal_pad_up)
        replay(9, playing, sync, flux, True, beat, 0, seek, length, 0xA6,
               restored_cue=record, clock_probe=probe, press=0xC2 if wave_first else 0xA4)
    print(f"{len(cases)} archived overlapping Loop Slicer and saved-loop pad cases passed")
