"""Replay the original pad and waveform touch packets in both lift orders."""

from itertools import product
from json import dumps

from arm_grid_tap_write import call, clear_message, ret, skip_host_runtime
from arm_hotcue_launch import arm, beat, get, message, put, regs, root
from arm_native_stored_loop import create_restored_cue
from arm_scrolling_freeze_pad import initialize_plot_runtime, read_plot_packets
from arm_scrolling_freeze_pad_clock import OUTPUT_FRAME, SOURCE_TIME, PreviewClock
from arm_stored_loop_recall import call as dispatch, controller, replay, write_pair
from arm_superslicer_row_ownership import initialize_modes


def read_pad_packets(slot):
    ui, incoming, table, delegate, panel = (root + index * 0x500 for index in range(5))
    deck_id, capture = root + 0x3000, root + 0x3010
    arm.mem_write(root, bytes(0x4000))
    put(ui, table)
    put(table + 0x54, deck_id | 1)
    put(ui + 0xD0, delegate)
    put(ui + 0x2B4, panel)
    put(delegate, table + 0x200)
    put(table + 0x208, capture | 1)
    packets = []

    def string(cpu, *_):
        destination, source = (cpu.reg_read(reg) for reg in regs[:2])
        put(destination, source)
        ret(cpu)

    def event_field(cpu, *_):
        event, name, destination = (cpu.reg_read(reg) for reg in regs[:3])
        assert event == incoming
        key = bytes(cpu.mem_read(get(name)[0], 7)).split(b"\0", 1)[0]
        put(destination, {b"id": 0x35D, b"tag": slot, b"serial": 42}[key])
        cpu.reg_write(regs[0], 1)
        ret(cpu)

    def select_deck(cpu, *_):
        assert cpu.reg_read(regs[0]) == ui
        cpu.reg_write(regs[0], 1)
        ret(cpu)

    def is_disabled(cpu, *_):
        cpu.reg_write(regs[0], 0)
        ret(cpu)

    def current_time(cpu, *_):
        cpu.reg_write(regs[0], 0)
        cpu.reg_write(regs[1], 0x3FF00000)
        ret(cpu)

    def publish(cpu, *_):
        start = cpu.reg_read(regs[1])
        packets.append(bytes(cpu.mem_read(start, 0xCC)))
        ret(cpu)

    hooks = {
        0x5D045C: skip_host_runtime,
        0x5D047C: skip_host_runtime,
        0x5D0F9C: clear_message,
        0x6F22C: is_disabled,
        0x3A136A: string,
        0x3A1752: skip_host_runtime,
        0x3A4F70: current_time,
        0x3B2CD8: event_field,
        0x3B2D28: event_field,
        deck_id: select_deck,
        capture: publish,
    }
    for phase in (1, 2):
        put(incoming, phase)
        arm.ctl_flush_tb()
        call(0xF2E20, ui, incoming, patches=hooks)
        assert arm.reg_read(regs[0]) == 1
    assert len(packets) == 2
    field = incoming + 0x100
    for packet, code in zip(packets, (0xA4, 0xA6)):
        arm.mem_write(message, packet)
        assert get(message)[0] == code
        for tag, value, decoder in ((1, 1, 0x32D736), (0x27, slot, 0x32D996), (0x28, 0, 0x32DBF6)):
            put(field, 0)
            call(decoder, message, tag, field)
            assert arm.reg_read(regs[0]) == 1 and get(field)[0] == value
    return dict(zip((0xA4, 0xA6), packets))


class ReleaseOrder(PreviewClock):
    def __init__(self, synced, slot, movement, packets, release_after, follow_up):
        super().__init__(synced, synced, False, 6 * beat, movement, (132_300, OUTPUT_FRAME), packets)
        self.slot = slot
        self.release_after = release_after
        self.follow_up = follow_up

    def intercept(self, cpu, address):
        if address == 0x17F468:
            write_pair(cpu.reg_read(regs[2]), 43_000_000)
            ret(cpu)
            return True
        return super().intercept(cpu, address)

    def check(self, mode, _events):
        assert mode == 7
        self.touch_event(0xA4)
        assert get(controller + 0xD8)[0] == self.slot and self.snapshot()[1] == (0, 1)
        waveform = [code for code in self.packets if code not in (0x8A, 0xA4, 0xA6)]
        for code in waveform[:self.release_after]:
            self.touch_event(code)
        self.touch_event(0xA6)
        parked_on_lift = bool(self.park_sources)
        for code in waveform[self.release_after:]:
            self.touch_event(code)
        projected = bool(self.projected_ticks)
        held_after_both = self.snapshot()[1] == (0, 1)
        if self.follow_up == "play":
            assert held_after_both
            put(root + 0xA98, *get(self.master, 12))
            dispatch(0x4CED8, root, 1, 0, 0)
            assert self.snapshot()[1] == (1, 0) and not self.park_sources
        elif held_after_both:
            if self.follow_up == "tap":
                self.touch_event(0xA4)
            self.touch_event(0xA6)
        if self.follow_up != "play":
            assert self.snapshot()[1] == (0, 0) and self.park_sources == [30_000_000]
        return dict(parked_on_lift=parked_on_lift, return_scheduled=projected, held_after_both=held_after_both)


if __name__ == "__main__":
    initialize_plot_runtime()
    initialize_modes()
    for slot, movement, synced in product((0, 7), (-200, 0, 200), (False, True)):
        cue, seek, length = create_restored_cue(slot, 6 * beat, 7 * beat)
        packets = read_plot_packets(2, SOURCE_TIME, 41, movement)
        packets.update(read_pad_packets(slot))
        waveform = [code for code in packets if code not in (0x8A, 0xA4, 0xA6)]
        for ordinal in range(len(waveform) + 1):
            drag_owned = bool(movement) and 2 <= ordinal < len(waveform)
            follow_ups = ("release", "tap", "play") if drag_owned else ("none",)
            for follow_up in follow_ups:
                arm.ctl_flush_tb()
                probe = ReleaseOrder(synced, slot, movement, packets, ordinal, follow_up)
                result = replay(6, False, synced, False, False, probe.quantum, slot, seek, length, 0xA6,
                                restored_cue=cue, clock_probe=probe, press=0x8A)
                assert result == dict(parked_on_lift=not drag_owned, return_scheduled=bool(movement) and ordinal >= 2,
                                      held_after_both=drag_owned), (slot, movement, synced, ordinal, result)
                print(dumps(dict(slot=slot, movement=movement, synced=synced, follow_up=follow_up,
                                 release_after=hex(waveform[ordinal - 1]) if ordinal else "press", **result)), flush=True)
