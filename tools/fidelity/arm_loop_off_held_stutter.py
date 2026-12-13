"""Render TDJ1's tablet Loop Off while a Stutter contact is held."""

from itertools import product
import json
from pathlib import Path
from struct import unpack
from subprocess import check_output
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC

from arm_direct_stutter_voice import DirectVoice
from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, sentinel, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, float_word


class HeldStutterLoopOff(DirectVoice):
    def __init__(self, archive):
        super().__init__(archive)
        self.commands = None
        for address in (0x2CBBE, 0x18F24A, 0x18E3B0):
            arm.hook_add(UC_HOOK_CODE, self.observe_loop_off, begin=address, end=address)

    def observe_loop_off(self, cpu, address, _size, _context):
        if address == 0x2CBBE:
            cpu.reg_write(UC_ARM_REG_PC, sentinel)
        elif self.commands is not None:
            if address == 0x18F24A:
                descriptor = cpu.reg_read(regs[1])
                self.commands.append(("start", *(pair(*get(descriptor + offset, 2)) for offset in (0x14, 0x24))))
            else:
                self.commands.append(("retire", pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2])), cpu.reg_read(regs[3])))

    def tablet_loop_off(self, tick):
        allocate = self.archive.allocate
        controller, message, timing, reply = (allocate(size) for size in (0x400, 0xCC, 12, 0xCC))
        put(controller, deck)
        put(controller + 8, 2, 1)
        put(timing, CLOCK, *tick)
        self.archive.call(0x32D2E2, message, 0x96)
        self.archive.call(0x32D2D0, reply)
        self.archive.call(0x2A710, controller, message, timing, reply)

    def populate_ordinary_plan(self, frame, tick):
        voice_state = bytes(arm.mem_read(voice, 0x1C4))
        put(CLOCK + 0x24, *words(frame))
        self.archive.call(0x1737C8, tick, CLOCK, *words(frame))
        # Run the normal track planner with a stopped voice and no active slice.
        for offset in (0x4C, 0x100, 0x144, 0x188):
            arm.mem_write(voice + offset, b"\0")
        self.archive.call(0x176E10, voice, CLOCK, CLOCK, *get(tick, 2), stack_args=(0,))
        track_end = bytes(arm.mem_read(voice + 0x50, 8))
        event_vector = bytes(arm.mem_read(voice + 0x9C, 12))
        arm.mem_write(voice, voice_state)
        # Load the plan and end position into the captured Stutter state.
        arm.mem_write(voice + 0x50, track_end)
        arm.mem_write(voice + 0x9C, event_vector)
        begin, end, _ = get(voice + 0x9C, 3)
        assert 0 < begin < end
        assert pair(*get(voice + 0x50, 2)) > 3 * beat
        return (end - begin) // 0x50

    def replay_off(self, plan, flux, *, lift, tempo_edit, seed_ordinary=False):
        block = 128
        frame = plan["launch_frame"]
        descriptor = bytes.fromhex(plan["direct"][-1])
        engine, renderer_id, _, slice_end = self.install_preview(descriptor, frame, block)
        for address, data in plan["controller_state"]:
            arm.mem_write(address, bytes.fromhex(data))
        put(CLOCK, 320000, 0, 0, 0, float_word(plan["old_bpm"]))
        put(voice + 0x30, 300000 // 22050)
        arm.mem_write(deck + 0xBC, b"\1")
        arm.mem_write(deck + 0x16, bytes((flux,)))
        extras = [self.archive.allocate(0x500) for _ in range(12)]
        put(engine + 0x1C, *extras)
        for renderer in extras:
            self.archive.call(0x194030, renderer, 2)
            for offset in (0x134, 0x160):
                put(renderer + offset, 1 << 24)
        for chunk in range(200000 // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)
        tick, display = (self.archive.allocate(size) for size in (8, 0x80))
        ordinary_events = self.populate_ordinary_plan(frame, tick) if seed_ordinary else 0
        edit = plan["edit_frame"]
        off, lift_frame = edit + 128, edit + 256
        finish = lift_frame + 32768
        direct_pcm, incoming_pcm, transitions, commands = [], [], [], []
        last_cursor = None
        off_tick = None
        while frame < finish:
            if frame == edit and tempo_edit:
                self.change_tempo(plan)
            if frame == off or (frame == lift_frame and lift):
                put(CLOCK + 0x24, *words(frame))
                self.archive.call(0x1737C8, tick, CLOCK, *words(frame))
                self.commands = []
                if frame == off:
                    off_tick = pair(*get(tick, 2))
                    self.tablet_loop_off(words(off_tick))
                else:
                    self.archive.call(0x183AFA, deck, CLOCK, *get(tick, 2))
                assert not self.commands
                self.commands = None
                assert get(deck + 0x14)[0] >> 8 & 255 == 0
                assert get(voice + 0x144)[0] & 255 == 0
            next_boundary = min(boundary for boundary in (edit, off, lift_frame, finish) if boundary > frame)
            count = min(block, next_boundary - frame)
            put(self.context + 0x20, count)
            old = self.render((self.renderer,), frame, count)
            if frame >= off:
                last_cursor = pair(*get(self.renderer + 0xC, 2))
                assert get(self.renderer + 0x1C0)[0] == renderer_id
                for renderer in extras:
                    if get(renderer + 4)[0] & 255:
                        self.archive.call(0x194C40, renderer, self.context)
                combined = zip(*(unpack(f"<{count}i", arm.mem_read(buffer, count * 4)) for buffer in self.buffers[:2]))
                incoming_pcm.extend((left - prior_left, right - prior_right)
                                    for (left, right), (prior_left, prior_right) in zip(combined, old))
                direct_pcm.extend(old)
                now = frame + count
                put(CLOCK + 0x24, *words(now))
                self.archive.call(0x17F468, deck, CLOCK, display)
                state = get(deck + 0xBC)[0] & 255, get(voice + 0x100)[0] & 255
                if not transitions or transitions[-1][1:] != state:
                    transitions.append((now - off, *state))
                self.commands = []
                self.archive.call(0x176CD0, voice, CLOCK, 0, 0)
                commands.extend((now - off, kind, deadline - off, source) for kind, deadline, source in self.commands)
                self.commands = None
            else:
                self.archive.call(0x17AF2A, voice)
            frame += count
        assert transitions[0][1:] == (1, 1)
        assert transitions[-1][1:] == (0, 0)
        assert last_cursor >= slice_end
        first_incoming = next((index for index, (_, sample) in enumerate(incoming_pcm) if sample), None)
        starts = [command for command in commands if command[1] == "start" and command[2] > 0]
        replacement_tick = None
        if tempo_edit:
            assert starts and first_incoming is not None, (starts, first_incoming)
            assert starts[0][3] > 0
            assert starts[0][2] - first_incoming in (254, 255)
            self.archive.call(0x1737C8, tick, CLOCK, *words(off + starts[0][2]))
            replacement_tick = pair(*get(tick, 2))
            next_whole_beat = (off_tick + beat - 1) // beat * beat
            assert off_tick < replacement_tick < next_whole_beat
        elif seed_ordinary:
            assert starts and first_incoming is not None
            assert starts[0][0] < first_incoming
            assert transitions[-1][0] < first_incoming
            assert starts[0][2] - first_incoming in (254, 255)
        else:
            assert not starts and first_incoming is None
        direct_source = [round(65536 * left / right, 3) if right else None for left, right in direct_pcm]
        incoming_source = [round(65536 * left / right, 3) if right else None for left, right in incoming_pcm]
        offsets = (0, 512, 2048, 4096, 8192)
        assert abs(direct_source[512] - direct_source[0] - 512) < 2
        assert abs(direct_source[8192] - direct_source[4096]) < 2
        result = dict(
            slice_end=slice_end, last_cursor=last_cursor, transitions=transitions,
            first_replacement=starts[0] if starts else None, first_incoming=first_incoming,
            off_tick=off_tick, replacement_tick=replacement_tick, ordinary_events=ordinary_events,
            direct_source=[(offset, direct_source[offset]) for offset in offsets],
            first_incoming_source=incoming_source[first_incoming] if first_incoming is not None else None,
            silent_mix_frames=sum(left + incoming_left == right + incoming_right == 0
                                  for (left, right), (incoming_left, incoming_right) in zip(direct_pcm, incoming_pcm)))
        return result, direct_pcm, incoming_pcm


def main():
    planner = Path(__file__).with_name("arm_live_stutter_tempo.py")
    paths = ((False, True),) if "--seed-ordinary" in sys.argv[2:] else ((False, False), (True, False))
    archive = ArchiveStretch(b"")
    try:
        mixer = HeldStutterLoopOff(archive)
        for old, new in ((120, 150), (150, 90)):
            plan = json.loads(check_output([sys.executable, str(planner), sys.argv[1],
                                           "--release-voices", *map(str, (old, new, 2, 5, 512, 100))]))
            for flux, (tempo_edit, seed_ordinary) in product((0, 1), paths):
                held = mixer.replay_off(plan, flux, lift=False, tempo_edit=tempo_edit, seed_ordinary=seed_ordinary)
                released = mixer.replay_off(plan, flux, lift=True, tempo_edit=tempo_edit, seed_ordinary=seed_ordinary)
                assert held == released
                print(json.dumps(dict(old_bpm=old, new_bpm=new, flux=flux, tempo_edit=tempo_edit,
                                      lift_matches_hold=True, **held[0])), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
