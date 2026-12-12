"""Replay original scrolling waveform contacts over a saved-loop pad in TDJ1."""

from itertools import product
from json import dumps

from arm_grid_tap_write import call as call_ui, clear_message, conversions, ret, skip_host_runtime, words
from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root
from arm_native_stored_loop import create_restored_cue
from arm_ordinary_freeze_contacts import FreezePadContacts
from arm_stored_loop_recall import call, clock, controller, old_start, old_end, output, replay, time_per_beat
from arm_superslicer_row_ownership import initialize_modes
from compare_key_lock import float_word


def initialize_plot_runtime():
    arm.mem_map(0x813000, 0x1000)
    arm.mem_write(0x8135F0, b"\1")


def check_waveform_hit_targets():
    wave, grid = root, root + 0x500
    regions = [root + 0x800 + index * 0x140 for index in range(8)]
    children, result, point = root + 0x1400, root + 0x1480, root + 0x1500
    arm.mem_write(root, bytes(0x2000))
    put(wave, 0x79D218)
    put(grid, 0x79D370)
    put(children, *regions, grid)
    put(wave + 0x1C, children, children + 4 * (len(regions) + 1))
    put(wave + 0x280, grid)
    for view in (wave, grid):
        put(view + 0x28, float_word(400), float_word(200), float_word(800), float_word(400))
        arm.mem_write(view + 0x61, b"\1")
        put(view + 0x64, float_word(1))
    for index, region in enumerate(regions):
        put(region, 0x79C6F4)
        put(region + 0x28, float_word(50 + 100 * index), float_word(200), float_word(100), float_word(400))
        put(region + 0x64, float_word(1))
        # The original region constructor at 0xE06BA disables its hit-test flag.
        assert arm.mem_read(region + 0x61, 1) == b"\0"

    for show_grid in (False, True):
        # The deck mode handler calls this setter to hide or show the slicer grid.
        call_ui(0xE5894, wave, show_grid)
        for x in range(25, 800, 100):
            put(point, float_word(x), float_word(200))
            put(result, 0)
            call_ui(0x3AD040, wave, point, result)
            assert arm.reg_read(regs[0]) == 1
            assert get(result)[0] == (grid if show_grid else wave)
    print("16 archived Freeze and Loop Slicer waveform hit targets passed")


def read_plot_packets(lift_mode, source_time, contact_id, movement):
    return dict(read_plot_sequence(lift_mode, source_time, contact_id, (movement,) if movement else ()))


def read_plot_sequence(lift_mode, source_time, contact_id, movements):
    ui, wave, packet_copy, point, table, delegate = (root + index * 0x800 for index in range(6))
    deck_id, capture, position, width, activate = (root + i for i in range(0x3000, 0x3050, 0x10))
    arm.mem_write(root, bytes(0x4000))
    put(ui, table)
    put(table + 0x54, deck_id | 1)
    put(ui + 0x10C, wave)
    put(ui + 0xD0, delegate)
    put(ui + 0x394, root + 0x3300)
    put(root + 0x33A0, 1)
    put(ui + 0x468, root + 0x3500)
    put(root + 0x3600, root + 0x3700)
    put(root + 0x3700, table + 0x300)
    put(ui + 0x4C0, 6)
    put(delegate, table + 0x200)
    put(table + 0x208, capture | 1)
    # Use the real UITrackDeck waveform listener vtable.
    put(ui + 0x100, 0x79D680)
    put(wave, table + 0x300)
    put(wave + 0xE4, ui + 0x100)
    put(table + 0x318, position | 1)
    put(table + 0x320, width | 1)
    put(table + 0x388, activate | 1)
    put(wave + 0xF0, *words(source_time), float_word(0.5))
    put(wave + 0x1C4, float_word(1))
    put(wave + 0x100, *words(10000))
    put(point, float_word(400), float_word(200))
    packets = []

    def publish(cpu, _address, _size, _data):
        start = cpu.reg_read(regs[1])
        packets.append(bytes(cpu.mem_read(start, 0xCC)))
        ret(cpu)

    def select_deck(cpu, _address, _size, _data):
        assert cpu.reg_read(regs[0]) == ui
        cpu.reg_write(regs[0], 1)
        ret(cpu)

    def geometry(cpu, address, _size, _data):
        if address == position:
            view = cpu.reg_read(regs[1])
            put(cpu.reg_read(regs[0]), float_word(140) if view == root + 0x3700 else 0, 0)
        else:
            cpu.reg_write(regs[0], float_word(800))
        ret(cpu)

    def current_time(cpu, _address, _size, _data):
        cpu.reg_write(regs[0], 0)
        cpu.reg_write(regs[1], 0x3FF00000)
        ret(cpu)

    hooks = {
        **conversions,
        0x3A4F70: current_time,
        0x5D045C: skip_host_runtime,
        0x5D047C: skip_host_runtime,
        0x5D0F9C: clear_message,
        deck_id: select_deck,
        capture: publish,
        position: geometry,
        width: geometry,
        activate: skip_host_runtime,
    }
    arm.ctl_flush_tb()
    call_ui(0xE4920, wave, point, contact_id, 1, patches=hooks)
    put(ui + 0x4C0, lift_mode)
    for movement in movements:
        put(point, float_word(400 + movement), float_word(200))
        call_ui(0xE49D8, wave, point, contact_id, patches=hooks)
    call_ui(0xE4A84, wave, point, contact_id, patches=hooks)

    if movements:
        codes = (0x8A, 0x8E, 0x8B, 0x8F) + (0x8E, 0x8F) * (len(movements) - 1) + (0x92, 0x93)
    else:
        codes = (0x8A, 0x92, 0x94)
    assert len(packets) == len(codes), [hex(int.from_bytes(packet[:4], "little")) for packet in packets]
    for expected, packet in zip(codes, packets):
        arm.mem_write(packet_copy, packet)
        assert get(packet_copy)[0] == expected
        fields = [(0x32D736, 0x01, 1), (0x32D736, 0x35, contact_id)]
        if expected == 0x8A or not movements:
            fields.append((0x32DC90, 0x19, source_time))
        for getter, tag, value in fields:
            put(point, 0, 0)
            call_ui(getter, packet_copy, tag, point)
            assert arm.reg_read(regs[0]) == 1 and pair(*get(point, 2)) == value
    return tuple(zip(codes, packets))


def make_pad_packet(code):
    call_ui(0x32D302, message, code, 1, patches={0x5D0F9C: clear_message})
    call_ui(0x32D326, message, 0x27, 0)
    return bytes(arm.mem_read(message, 0xCC))


class PlotPad(FreezePadContacts):
    def __init__(self, synced, flux, pad_lifts_first, source_time, packets, region_first):
        super().__init__(True, pad_lifts_first, synced, flux)
        self.source_time = source_time
        self.packets = packets
        self.region_first = region_first
        self.park_sources = []

    def intercept(self, cpu, address):
        if address == 0x51290 and not self.begun and not self.region_first:
            arm.mem_write(message, self.packets[0x8A])
        if address == 0x5D0CAC:
            put(cpu.reg_read(regs[0]), 1, 0)
            cpu.reg_write(regs[0], 0)
            ret(cpu)
            return True
        if address in (0x32D996, 0x32DC90, 0x32DBF6, 0x32D736):
            # Read the real typed fields on the packets from the touch fixture.
            if cpu.reg_read(regs[0]) == message and get(message)[0] in self.packets:
                return True
        if address == 0x17FE44:
            self.park_sources.append(pair(*get(cpu.reg_read(regs[1]), 2)))
        return super().intercept(cpu, address)

    def send(self, code):
        self.events.clear()
        arm.mem_write(message, self.packets[code])
        call(0x51290, root, message, 0, output)

    def check(self, mode, _events):
        assert mode == (6 if self.region_first else 7)
        assert self.waveform_held() == self.region_first
        assert self.snapshot() == (int(not self.region_first), (0, 1))
        first_source = 2 * beat + self.touch_index * (beat // 8) if self.region_first else (
            self.source_time * beat // time_per_beat)
        assert self.preview_requests == [(clock, first_source)]
        assert self.render_requests[0][11:15] == (0, 0, 0, 0)

        self.touch_event(0xA4)
        pad_mode = 9 if self.region_first else 2
        expected_sources = [(clock, first_source)]
        expected_actions = []
        assert get(controller + 8)[0] == pad_mode
        assert not self.waveform_held()
        assert arm.mem_read(deck + 0x15, 1)[0] == self.region_first
        bounds = (6 * beat, 7 * beat) if self.region_first else (old_start, old_end)
        assert get(deck + 0x1C, 4) == (bounds[0], 0, bounds[1], 0)
        if self.region_first:
            expected_actions.append(0x179638)
        else:
            expected_sources.append((clock, 6 * beat))
            assert self.render_requests[1][11:15] == (0, 0, 0, 0)

        waveform_lift = tuple(code for code in self.packets if code not in (0x8A, 0xA4, 0xA6))
        lift_order = (0xA6, *waveform_lift) if self.pad_lifts_first else (*waveform_lift, 0xA6)
        released = False
        for code in lift_order:
            self.touch_event(code)
            if code == 0xA6:
                released = True
                expected_actions.append(0x17A906)
                assert self.events == [("park cue",)]
            else:
                assert not self.events
            if code == 0x93 and not self.region_first and not released:
                # This route reads the voice position supplied by the stopped-deck fixture.
                expected_sources.append((clock + 287, 4 * beat + beat // 2))
            assert self.voice_actions == expected_actions and self.preview_requests == expected_sources
            assert self.snapshot()[1] == (0, int(not released))
            assert get(controller + 0xD8)[0] == (0xFFFFFFFF if released else 0)
            assert get(controller + 8)[0] == pad_mode
            assert get(deck + 0x1C, 4) == (bounds[0], 0, bounds[1], 0)
            assert arm.mem_read(deck + 0x15, 1)[0] == self.region_first
        assert self.park_sources == [6 * time_per_beat]
        return mode, pad_mode, bounds, expected_sources, self.park_sources[0]


if __name__ == "__main__":
    initialize_plot_runtime()
    initialize_modes()
    check_waveform_hit_targets()
    cue, start, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product(product((False, True), repeat=5), ((12_500_000, 41), (13_125_000, 42))))
    for (region_first, sync, flux, pad_lifts_first, moved), (source_time, contact) in cases:
        packets = read_plot_packets(9 if region_first else 2, source_time, contact, 200 if moved else 0)
        for code in (0xA4, 0xA6):
            packets[code] = make_pad_packet(code)
        # The controller harness installs a different Unicorn code hook from the UI fixture.
        arm.ctl_flush_tb()
        probe = PlotPad(sync, flux, pad_lifts_first, source_time, packets, region_first)
        first_mode, pad_mode, bounds, previews, park_time = replay(
            6, False, sync, flux, False, probe.quantum, 0, start, length, 0xA6,
            restored_cue=cue, clock_probe=probe, press=0xA9 if region_first else 0x8A)
        print(dumps(dict(
            initial_press="region" if region_first else "waveform", sync=sync, flux=flux,
            pad_lifts_first=pad_lifts_first, moved=moved, contact=contact, source_time=source_time,
            modes=(first_mode, pad_mode), loop_enabled=region_first, bounds=bounds, previews=previews,
            park_time=park_time,
        )))
    print(f"{len(cases)} archived scrolling waveform and saved-loop pad cases passed")
