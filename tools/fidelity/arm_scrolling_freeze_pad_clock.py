"""Trace TDJ1's synced Freeze takeover and the source clock of a moved finger lift."""

from itertools import product
from json import dumps

from unicorn.arm_const import UC_ARM_REG_LR

from arm_grid_tap_write import ret
from arm_hotcue_launch import arm, beat, deck, get, message, pair, regs
from arm_native_stored_loop import create_restored_cue
from arm_scrolling_freeze_pad import PlotPad, initialize_plot_runtime, make_pad_packet, read_plot_packets
from arm_stored_loop_recall import clock, controller, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


OUTPUT_FRAME = 320_000
FRAMES_PER_BEAT = 22_050
SOURCE_TIME = 12_500_000


class PreviewClock(PlotPad):
    def __init__(self, synced, reference, pad_lifts_first, cue_tick, movement, report, packets):
        super().__init__(synced, False, pad_lifts_first, SOURCE_TIME, packets, False)
        self.reference = reference
        self.cue_tick = cue_tick
        self.movement = movement
        self.report = report
        self.move_requests = []
        self.projected_ticks = []

    def intercept(self, cpu, address):
        if address == 0x17FEE0 and get(message)[0] == 0x93:
            command = cpu.reg_read(regs[1])
            self.move_requests.append(pair(*get(command + 4, 2)))
        elif address == 0x176450 and cpu.reg_read(UC_ARM_REG_LR) == 0x18033F:
            self.projected_ticks.append(pair(*get(cpu.reg_read(regs[2]), 2)))
            return True
        elif address == 0x18F176 and cpu.reg_read(UC_ARM_REG_LR) == 0x1765AF:
            report_frame, report_at = self.report
            write_pair(cpu.reg_read(regs[2]), report_at)
            cpu.reg_write(regs[0], report_frame)
            cpu.reg_write(regs[1], 0)
            ret(cpu)
            return True
        return super().intercept(cpu, address)

    def check(self, mode, _events):
        assert mode == 7
        first_source = SOURCE_TIME * beat // time_per_beat
        deadline = clock
        if self.synced and self.reference:
            deadline += (first_source - clock) % self.quantum
        assert self.preview_requests == [(deadline, first_source)]

        self.touch_event(0xA4)
        assert get(controller + 8)[0] == 2 and not arm.mem_read(deck + 0x15, 1)[0]
        expected = [(deadline, first_source), (clock, self.cue_tick)]
        assert self.preview_requests == expected

        waveform_lift = tuple(code for code in self.packets if code not in (0x8A, 0xA4, 0xA6))
        if self.pad_lifts_first:
            self.touch_event(0xA6)
        for code in waveform_lift:
            self.touch_event(code)
        if self.movement and not self.pad_lifts_first:
            # The fixed-grid fixture runs at 120 BPM with a 44.1 kHz output clock.
            lookahead = 512 * beat // FRAMES_PER_BEAT
            release = self.tick + lookahead
            assert self.projected_ticks == [release]
            output_frame = OUTPUT_FRAME + (release - clock) * FRAMES_PER_BEAT // beat
            report_frame, report_at = self.report
            source = round((report_frame + output_frame - report_at) * beat / FRAMES_PER_BEAT)
            expected.append((release, source))
            descriptor = self.render_requests[-1]
            assert pair(*descriptor[5:7]) == output_frame
            assert pair(*descriptor[9:11]) == round(source * FRAMES_PER_BEAT / beat)
            assert descriptor[11:15] == (0, 0, 0, 0)
        else:
            assert not self.projected_ticks
        assert self.preview_requests == expected
        assert self.move_requests == ([10 * time_per_beat - self.movement * 10_000] if self.movement else [])

        if not self.pad_lifts_first:
            self.touch_event(0xA6)
        assert self.park_sources == [round(self.cue_tick * time_per_beat / beat)]
        assert self.snapshot()[1] == (0, 0)
        return expected


if __name__ == "__main__":
    initialize_plot_runtime()
    initialize_modes()
    count = 0
    for cue_offset in (0, 750):
        cue_tick = 6 * beat + cue_offset
        cue, seek, length = create_restored_cue(0, cue_tick, cue_tick + beat)
        for synced, reference, pad_first, movement, report in product(
            (False, True), (False, True), (False, True), (-200, 0, 2, 200), ((132_300, OUTPUT_FRAME), (140_237, 321_000))
        ):
            packets = read_plot_packets(2, SOURCE_TIME, 41, movement)
            for code in (0xA4, 0xA6):
                packets[code] = make_pad_packet(code)
            arm.ctl_flush_tb()
            probe = PreviewClock(synced, reference, pad_first, cue_tick, movement, report, packets)
            requests = replay(6, False, synced, False, False, probe.quantum, 0, seek, length, 0xA6,
                              restored_cue=cue, clock_probe=probe, press=0x8A)
            print(dumps(dict(cue_tick=cue_tick, synced=synced, reference=reference, pad_first=pad_first,
                             movement=movement, report=report, requests=requests)))
            count += 1
    print(f"{count} archived Freeze pad takeover and moved-lift clock cases passed")
