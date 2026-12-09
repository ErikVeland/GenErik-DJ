"""Replay TDJ1's tablet Sync toggle with native packets and phase state."""

from itertools import product
import json

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, get, message, pair, put, regs, root
from arm_live_sync_playing_phases import PlayingPhases
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, RATE


class TabletSync(PlayingPhases):
    def __init__(self, archive):
        super().__init__(archive)
        arm.hook_add(UC_HOOK_CODE, self.copy_queued_message, begin=0x147ED8, end=0x147ED8)
        self.bridges[0x3B2558] = archive.runtime_noop
        arm.hook_add(UC_HOOK_CODE, self.bridge, begin=0x3B2558, end=0x3B2558)

    def copy_queued_message(self, cpu, _address, _size, _context):
        packet = cpu.reg_read(regs[1])
        assert get(packet)[0] == 0x23
        cpu.mem_write(message, bytes(cpu.mem_read(packet, 0xCC)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def message_input(self, cpu, address, size, context):
        if address not in (0x32DD32, 0x32DBF6):
            super().message_input(cpu, address, size, context)

    def bridge(self, cpu, address, size, context):
        if address != 0x32D996:
            super().bridge(cpu, address, size, context)

    def mark_half_sync(self, selected, player):
        engine = get(self.voices[selected] + 0x1C8)[0]
        source_frame = pair(*get(engine + 0x1C20 + selected * 8, 2))
        source_tick = round(source_frame * beat * SOURCE_BPMS[selected] / (60 * RATE))
        master, local, notifications = (self.archive.allocate(size) for size in (8, 8, 0x20))
        put(master, 4 * beat, 0)
        put(local, *words(source_tick))
        put(player + 0x1A4, 1)
        put(player + 0x198, notifications, notifications, notifications + 0x20)
        self.archive.call(0x1810F0, player, master, local, 1)
        assert get(player + 0x1A4)[0] & 255 == 0
        assert get(player + 0x19C)[0] == notifications + 4

    def issue_request(self, selected, _enabled):
        player = self.players[selected]
        self.playing[selected] = self.target_playing
        if self.native_phase_change:
            self.mark_half_sync(selected, player)
        else:
            put(player + 0x1A4, self.phase_aligned)
        self.emit_toggle(selected)
        self.phase_after_press = get(player + 0x1A4)[0] & 255

    def emit_toggle(self, selected):
        emitter = self.archive.allocate(0x100)
        for index in (0, 1):
            put(emitter + 0x44 + 24 * index, get(self.players[index] + 0xC)[0])
        self.archive.call(0x148250, emitter, selected)
        self.archive.call(0x51290, root, message, 0, root + 0x3800)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = TabletSync(archive)
        replay.native_phase_change = False
        for deck, playing, aligned, synced in product((0, 1), (False, True), (False, True), (False, True)):
            replay.phase_aligned = aligned
            replay.target_playing = playing
            enabled = (playing and not aligned) or not synced
            result = replay.press(deck, (synced, enabled), True, True, True, 96, False, True)
            print(json.dumps(dict(playing=playing, aligned=aligned, **result)), flush=True)

        replay.native_phase_change = replay.target_playing = True
        for deck, tempo in product((0, 1), (96, 150)):
            phases = []
            for start in (5 * beat // 4, 15 * beat // 4):
                args = deck, tempo, start, True, 128
                result, audio = replay.capture(*args, press=True, peer_aligned=True)
                assert replay.phase_after_press == 0
                control, held = replay.capture(*args, press=False)
                assert control["sources_at_press"] == result["sources_at_press"]
                assert audio[deck ^ 1] == held[deck ^ 1]
                result["first_audio_change"] = next(i for i, (actual, reference) in enumerate(zip(audio[deck], held[deck]))
                                                    if actual != reference)
                assert result["first_audio_change"] in range(250, 266)
                phases.append(result)
            assert phases[0]["entry_source"] == phases[1]["entry_source"]
            print(json.dumps(dict(deck=deck, tempo=tempo, half_sync=phases)), flush=True)
    finally:
        archive.accelerate.close()
