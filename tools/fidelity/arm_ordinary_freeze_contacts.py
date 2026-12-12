"""Replay overlapping ordinary Freeze region presses and lifts in TDJ1."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_ordinary_freeze import OrdinaryFreeze, PlayingFreeze
from arm_stored_loop_recall import call, clock, controller, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


class RegionContacts:
    def configure_contacts(self, columns, latest_lifts_first):
        self.touch_index, self.next_column = columns
        self.latest_lifts_first = latest_lifts_first

    def intercept(self, cpu, address):
        if address == 0x4CDD0:
            write_pair(cpu.reg_read(regs[1]), self.tick)
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
            return True
        return super().intercept(cpu, address)

    def held_regions(self):
        flags = arm.mem_read(get(controller + 0x78)[0], 8)
        return [column for column, held in enumerate(flags) if held]

    def check(self, mode, _events):
        assert mode == 6
        first, second = self.touch_index, self.next_column
        assert self.held_regions() == [first]
        self.touch_index = second
        self.touch_event(0xA9)
        assert self.held_regions() == [second]
        assert self.snapshot() == (0, (int(self.playing), int(not self.playing)))
        assert not arm.mem_read(deck + 0x15, 1)[0]

        sources = [2 * beat + column * (beat // 8) for column in (first, second)]
        if self.playing:
            expected_seeks = [source * time_per_beat // beat for source in sources]
            assert self.seeks == expected_seeks and not self.preview_requests
        else:
            deadlines = [clock, self.tick]
            if self.synced and self.reference:
                phase = sources[0] % self.quantum
                deadlines[0] += (phase - deadlines[0]) % self.quantum
            assert self.preview_requests == list(zip(deadlines, sources)), (vars(self), deadlines)
            assert len(self.render_requests) == 2
            assert all(descriptor[11:15] == (0, 0, 0, 0) for descriptor in self.render_requests)
        assert not self.voice_actions

        lift_order = (second, first) if self.latest_lifts_first else (first, second)
        released = False
        for column in lift_order:
            self.touch_index = column
            self.touch_event(0xAA)
            released |= column == second
            assert self.held_regions() == ([] if released else [second])
            assert self.snapshot() == (0, (int(self.playing), int(not self.playing and not released)))
            if self.playing:
                assert self.seeks == expected_seeks
            if not released:
                assert not self.voice_actions

        expected_release = 0x180558 if self.playing else 0x17A906
        observed_count = len(self.voice_actions)
        if self.playing and not self.flux:
            assert observed_count == 0 and not self.render_requests
        else:
            expected_count = 2 if self.latest_lifts_first or first == second else 1
            assert self.voice_actions == [expected_release] * expected_count


class StoppedContacts(RegionContacts, OrdinaryFreeze):
    def __init__(self, synced, reference, flux, columns, latest_lifts_first):
        super().__init__(synced, reference, flux, False, beat // 4, 0, columns[0])
        self.configure_contacts(columns, latest_lifts_first)


class PlayingContacts(RegionContacts, PlayingFreeze):
    def __init__(self, synced, reference, flux, columns, latest_lifts_first):
        super().__init__(synced, flux, 0, 0)
        self.reference = reference
        self.configure_contacts(columns, latest_lifts_first)


class RegionAfterPlay(StoppedContacts):
    def __init__(self, flux, reported_playing, columns):
        super().__init__(True, True, flux, columns, True)
        self.reported_playing = reported_playing
        self.seek_sources = []

    def intercept(self, cpu, address):
        if address == 0x1806F4:
            self.seek_sources.append(pair(*get(cpu.reg_read(regs[2]), 2)))
        return super().intercept(cpu, address)

    def check(self, mode, _events):
        assert mode == 6
        initial, = self.preview_requests
        assert initial[0] > self.tick
        put(root + 0xA98, *get(self.master, 12))
        call(0x4CED8, root, 1, 0, 0)
        assert self.snapshot() == (0, (1, 0))
        assert self.preview_requests == [initial]

        # Compare both values of the renderer's playing indicator.
        arm.mem_write(deck + 0xBC, bytes((self.reported_playing,)))
        self.touch_index = self.next_column
        self.touch_event(0xA9)
        source = 2 * beat + self.next_column * (beat // 8)
        expected = [initial]
        if self.reported_playing:
            assert self.seek_sources == [source * time_per_beat // beat]
        else:
            expected.append((self.tick + (source - self.tick) % self.quantum, source))
            assert not self.seek_sources
        assert self.preview_requests == expected
        assert self.held_regions() == [self.next_column]

        self.touch_event(0xAA)
        assert self.snapshot() == (0, (1, 0))
        assert self.preview_requests == expected and not self.held_regions()


class FreezePadContacts(OrdinaryFreeze):
    def __init__(self, wave_first, pad_lifts_first, synced, flux):
        super().__init__(synced, False, flux, False, beat // 4, beat // 8, 2)
        self.wave_first = wave_first
        self.pad_lifts_first = pad_lifts_first

    def intercept(self, cpu, address):
        if address == 0x32D996:
            r0, r1 = (cpu.reg_read(reg) for reg in regs[:2])
            if r0 == message and r1 == 0x27 and get(message)[0] in (0xA4, 0xA6):
                # Pad messages carry the slot. Region messages carry the column.
                return False
        return super().intercept(cpu, address)

    def waveform_held(self):
        return any(arm.mem_read(get(controller + 0x78)[0], 8))

    def check(self, mode, _events):
        assert mode == (6 if self.wave_first else 9)
        assert self.waveform_held() == self.wave_first
        if self.wave_first:
            descriptor, = self.render_requests
            assert descriptor[11:15] == (0, 0, 0, 0)
            assert not arm.mem_read(deck + 0x15, 1)[0]
            self.touch_event(0xA4)
        else:
            assert not self.preview_requests
            self.touch_event(0xA9)
            start = (6 * beat + self.touch_index * self.interval) * time_per_beat // beat
            end = start + self.interval * time_per_beat // beat
            assert ("slice request", start, end, 1) in self.events
        assert get(controller + 8)[0] == 9
        assert get(deck + 0x1C, 4) == (6 * beat, 0, 7 * beat, 0)
        assert self.waveform_held() == (not self.wave_first)

        order = (0xA6, 0xAA) if self.pad_lifts_first else (0xAA, 0xA6)
        previous_actions = len(self.voice_actions)
        self.touch_event(order[0])
        if self.pad_lifts_first and not self.wave_first:
            assert self.waveform_held() and arm.mem_read(voice + 0x144, 1)[0]
        elif self.pad_lifts_first:
            assert ("park cue",) in self.events
        else:
            # The controller stops the voice on a raw region lift after the mode change.
            assert self.voice_actions[previous_actions:] == [0x17A906]
        self.touch_event(order[1])
        assert not self.waveform_held() and not arm.mem_read(voice + 0x144, 1)[0]
        assert self.snapshot()[1] == (0, 0)
        assert get(controller + 0xD8)[0] == 0xFFFFFFFF
        assert arm.mem_read(deck + 0x15, 1)[0]
        assert get(deck + 0x1C, 4) == (6 * beat, 0, 7 * beat, 0)


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    options = list(product(product((False, True), repeat=5), ((1, 5), (5, 1), (3, 3))))
    for (playing, synced, reference, flux, latest_lifts_first), columns in options:
        fixture = PlayingContacts if playing else StoppedContacts
        probe = fixture(synced, reference, flux, columns, latest_lifts_first)
        replay(6, playing, synced, flux, False, probe.quantum, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=probe, press=0xA9)
    print(f"{len(options)} archived ordinary Freeze two-region press and lift cases passed")
    after_play = list(product((False, True), (False, True), ((1, 2), (5, 3))))
    for flux, reported_playing, columns in after_play:
        probe = RegionAfterPlay(flux, reported_playing, columns)
        replay(6, False, True, flux, False, probe.quantum, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=probe, press=0xA9)
    print(f"{len(after_play)} archived ordinary Freeze region changes after Play passed")
    pad_overlaps = list(product((False, True), repeat=4))
    for wave_first, pad_lifts_first, synced, flux in pad_overlaps:
        probe = FreezePadContacts(wave_first, pad_lifts_first, synced, flux)
        replay(6, False, synced, flux, False, probe.quantum, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=probe, press=0xA9 if wave_first else 0xA4)
    print(f"{len(pad_overlaps)} archived ordinary Freeze and saved-loop pad overlaps passed")
