"""Render TDJ1's direct Stutter voice and poll its native renderer cursor."""

from itertools import product
import json
from pathlib import Path
from struct import unpack_from
from subprocess import check_output
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import archive as executable, arm, deck, get, pair, put, regs, root, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_live_sync_button import MIX_CLOCK
from arm_rendered_live_sync import LiveSyncMixer, remainder
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float


class DirectVoice(LiveSyncMixer):
    def __init__(self, archive):
        super().__init__(archive)
        self.voices = [voice]
        arm.mem_write(0x814000, executable[0x810000:0x811000])
        archive.imports.update({0x5D01CC: archive.runtime_noop, 0x5D027C: lambda *_: 0, 0x5D05CC: remainder})
        for address in (0x42EE18, 0x16FCA2, 0x32BFCC):
            self.bridges[address] = lambda *_: 0
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)
        self.dispatch = None
        arm.hook_add(UC_HOOK_CODE, self.capture_scheduled, begin=0x18F24A, end=0x18F24A)

    def capture_scheduled(self, cpu, _address, _size, _context):
        if self.dispatch is not None:
            command = cpu.reg_read(regs[1])
            self.dispatch.append(tuple(pair(*get(command + offset, 2)) for offset in (0x14, 0x24)))
            cpu.reg_write(regs[0], 0)
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def scheduled_refresh(self):
        refresh = pair(*get(voice + 0x94, 2)) << 14
        put(CLOCK + 0x24, *words(max(refresh, pair(*get(CLOCK + 0x24, 2)))))
        self.dispatch = []
        self.archive.call(0x176CD0, voice, CLOCK, 0, 0)
        result, self.dispatch = self.dispatch, None
        return result

    def install_preview(self, descriptor, frame, block):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(1, False)
        engine = get(voice + 0x1C8)[0]
        put(engine, CLOCK)
        put(engine + 0x418, self.media)
        put(engine + 0xC18, self.media)
        put(engine + 0x6C34, 17)
        put(CLOCK + 0x24, *words(frame))
        put(self.media + 0x54, 0, 0, 300000, 0)
        self.archive.call(0x194030, self.renderer, 2)
        for offset in (0x134, 0x160):
            put(self.renderer + offset, 1 << 24)
        command = self.archive.allocate(len(descriptor))
        arm.mem_write(command, descriptor)
        self.archive.call(0x18F24A, engine, command)
        renderer_id = get(self.renderer + 0x1C0)[0]
        assert renderer_id and get(self.renderer + 4)[0] & 255
        put(voice + 0x104, renderer_id)
        arm.mem_write(voice + 0x100, b"\1")
        loop_start, loop_end = (unpack_from("<q", descriptor, offset)[0] for offset in (0x48, 0x50))
        assert 0 < loop_start < loop_end
        for chunk in range(loop_start // CHUNK_FRAMES, (loop_end + 512) // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)
        self.prepare_render_context(engine, block)
        return engine, renderer_id, loop_start, loop_end

    def cursor_report(self, engine):
        destination = self.report
        self.archive.call(0x18F6F2, engine, voice + 0x104, destination)
        return pair(*get(destination, 2))

    def change_tempo(self, plan):
        edit = plan["edit_frame"]
        old_clock = CLOCK
        new_clock = self.archive.allocate(0x30)
        assert word_float(get(voice + 0x124)[0]) == plan["old_bpm"] / 120
        put(old_clock, 320000, 0, 0, 0, float_word(plan["old_bpm"]))
        put(old_clock + 0x24, *words(edit))
        self.archive.call(0x173838, new_clock, old_clock, float_word(plan["new_bpm"]), edit, stack_args=(0,))
        table, controller = self.archive.allocate(4), self.archive.allocate(0x20)
        put(table, controller)
        put(controller, deck, 0, 9)
        put(root + 0x7F4, table, table + 4)
        put(MIX_CLOCK, *get(old_clock, 5))
        clock_words = get(new_clock, 5)
        self.archive.call(0x4C898, root, *clock_words[:3], stack_args=(*clock_words[3:], plan["edit_tick"], 0))
        assert tuple(get(MIX_CLOCK, 5)) == clock_words
        assert word_float(get(voice + 0x124)[0]) == plan["new_bpm"] / 120
        put(CLOCK, *get(new_clock, 5))
        return pair(*get(voice + 0x84, 2))

    def replay(self, plan, block, repeat_poll, *, apply_edit=True):
        descriptor = bytes.fromhex(plan["direct"][-1])
        launch = plan["launch_frame"]
        engine, voice_id, loop_start, loop_end = self.install_preview(descriptor, launch, block)
        for address, data in plan["controller_state"]:
            arm.mem_write(address, bytes.fromhex(data))
        put(voice + 0x30, 300000 // 22050)
        self.report = self.archive.allocate(8)
        direct_flag = voice + 0x100
        real_positions = []
        output = []
        frame = launch
        edit = plan["edit_frame"]
        end = edit + loop_end - loop_start + block
        group_launch = None
        while frame < end:
            if frame == edit and apply_edit:
                group_launch = self.change_tempo(plan)
            count = min(block, (edit if frame < edit else end) - frame)
            put(self.context + 0x20, count)
            output.extend(self.render((self.renderer,), frame, count))
            cursor = self.cursor_report(engine)
            assert cursor == pair(*get(self.renderer + 0xC, 2))
            real_positions.append(cursor)
            self.archive.call(0x17AF2A, voice)
            assert get(direct_flag)[0] & 255 == 1
            frame += count
        eligible = self.scheduled_refresh() if apply_edit else []
        assert not eligible
        after_retirement = []
        if repeat_poll:
            arm.mem_write(voice + 0x10C, b"\1")
            self.archive.call(0x17AF2A, voice)
            assert get(direct_flag)[0] & 255 == 0
            after_retirement = self.scheduled_refresh()
            assert after_retirement
        refresh_frame = pair(*get(CLOCK + 0x24, 2))
        future = [(deadline, source) for deadline, source in after_retirement if deadline >= refresh_frame]
        assert not repeat_poll or future
        assert output[0] == (0, 0) and output[1:].count((0, 0)) == 0
        assert any(after < before for before, after in zip(real_positions, real_positions[1:]))
        summary = dict(voice_id=voice_id, source_bounds=(loop_start, loop_end), first_report=real_positions[0],
                       last_report=real_positions[-1], group_launch_after_edit=group_launch,
                       rendered_frames=len(output), repeated_poll=repeat_poll,
                       replacement_requests_after_retirement=len(after_retirement),
                       future_requests_after_retirement=len(future),
                       first_future_delay=future[0][0] - refresh_frame if future else None)
        return summary, output, real_positions


def main():
    planner = Path(__file__).with_name("arm_live_stutter_tempo.py")
    command = [sys.executable, str(planner), sys.argv[1], "--voices"]
    archive = ArchiveStretch(b"")
    try:
        mixer = DirectVoice(archive)
        for (old_bpm, new_bpm), columns, step, elapsed in product(((120, 150), (150, 90)), (2, 5), (256, 512), (100, 240)):
            plan = json.loads(check_output([*command, *map(str, (old_bpm, new_bpm, 2, columns, step, elapsed))]))
            for block in (64, 128):
                _, control, control_reports = mixer.replay(plan, block, False, apply_edit=False)
                for repeat_poll in (False, True):
                    row, pcm, reports = mixer.replay(plan, block, repeat_poll)
                    assert pcm == control and reports == control_reports
                    print(json.dumps(dict(old_bpm=old_bpm, new_bpm=new_bpm, columns=columns, step=step,
                                          elapsed_ticks=elapsed, block=block,
                                          direct_pcm_matches_control=True, **row)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
