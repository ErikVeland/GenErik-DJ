"""Render the first TDJ1 takeover splice through the native tempo request and clock consumer."""

from itertools import product
import json

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, pair, put, regs, root
from arm_key_lock_cache import CHUNK_FRAMES
from arm_live_sync_clock import SyncClock
from arm_live_sync_button import MIX_CLOCK
from arm_rendered_live_sync import SOURCE_BPMS, SOURCE_POSITIONS, WARMUP
from arm_scratch_release_cache import TAG, words
from compare_key_lock import ArchiveStretch, word_float

PENDING_TEMPO = root + 0x8B4
RENDER_FRAMES = 4096


class TakeoverTempo(SyncClock):
    # The tempo consumer walks the complete mixer table.
    replacement_slots = 254

    def __init__(self, archive):
        super().__init__(archive)
        arm.hook_add(UC_HOOK_CODE, self.skip_tempo_notification, begin=0x417AC, end=0x417AC)
        arm.hook_add(UC_HOOK_CODE, self.external_clock, begin=0x20BE6A, end=0x20BE6A)

    def prepare(self, tempo, locked):
        engine, event, old, replacements = super().prepare(tempo, locked)
        for index in range(2):
            media = self.archive.allocate(0x80)
            arm.mem_write(media, bytes(arm.mem_read(self.media, 0x80)))
            put(media + 0x1C, index + 1, 0)
            put(engine + 0x418 + 4 * (3 + index), media)
        return engine, event, old, replacements

    def controller(self, cpu, address, size, context):
        if address == 0x416E8:
            self.routes.append(("reference_tempo", word_float(cpu.reg_read(regs[1]))))
            return
        super().controller(cpu, address, size, context)

    @staticmethod
    def skip_tempo_notification(cpu, _address, _size, _context):
        # The native writes complete before the controller builds its UI reply.
        cpu.reg_write(UC_ARM_REG_PC, 0x41882 | 1)

    @staticmethod
    def external_clock(cpu, _address, _size, _context):
        cpu.reg_write(regs[0], 0)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def live_replacements(replacements, selected):
        active = []
        for renderer in replacements:
            if not get(renderer + 4)[0] & 255 or get(renderer + 0x1A8)[0] != selected + 1:
                continue
            start = pair(*get(renderer + 0x190, 2))
            end = pair(*get(renderer + 0x198, 2))
            if not end or start < end:
                active.append((renderer, start, pair(*get(renderer + 0xC, 2))))
        return active

    def consume(self, engine, selected, output_frame):
        put(root + 0x44, engine)
        put(root + 0x34, *words(output_frame))
        put(MIX_CLOCK + 0x24, *words(output_frame))
        for index, player in enumerate(self.players):
            put(get(player)[0] + 0x1C, get(0x7A2B70 + 0x1C)[0])
            put(player + 4, MIX_CLOCK)
            arm.mem_write(player + 0xBC, bytes((index == selected,)))
        self.recording = True
        try:
            self.archive.call(0x4C084, root)
        finally:
            self.recording = False
        assert word_float(get(MIX_CLOCK + 0x10)[0]) == SOURCE_BPMS[selected]
        assert get(PENDING_TEMPO, 6) == (0,) * 6
        return pair(*get(MIX_CLOCK, 2))

    def measure(self, selected, tempo, locked, block, consume_offset):
        result = self.run(selected, tempo, locked, True, 9000)
        engine, event, old, replacements = self.layout
        pending = get(PENDING_TEMPO, 6)
        assert word_float(pending[0]) == SOURCE_BPMS[selected] and pending[5] == 1
        assert pair(*pending[3:5]) == event
        assert word_float(get(MIX_CLOCK + 0x10)[0]) == tempo
        active = self.live_replacements(replacements, selected)
        first = min(start for _, start, _ in active)
        assert 700 <= first - event <= 900, (first, event)
        cursors = [*SOURCE_POSITIONS, *(cursor for _, _, cursor in active if cursor >= 0)]
        for chunk in range((min(cursors) - WARMUP - 256) // CHUNK_FRAMES,
                           (max(cursors) + 2 * RENDER_FRAMES) // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)
        self.prepare_render_context(engine, block)
        origin = event - WARMUP - 256

        def upcoming(entries):
            return [renderer for renderer, start, _ in entries if start < event + RENDER_FRAMES]

        new = upcoming(active)
        channels = [[], [], []]
        original_descriptors = len(self.descriptors)
        clock_origin = None
        for frame in range(origin, event + RENDER_FRAMES, block):
            if consume_offset is not None and frame == event + consume_offset:
                clock_origin = self.consume(engine, selected, frame)
                new = upcoming(self.live_replacements(replacements, selected))
            paths = ((old[selected],), new, (old[selected ^ 1],))
            for index, (path, renderers) in enumerate(zip(channels, paths)):
                deck = selected ^ (index == 2)
                put(self.context + 0x38, engine + 0x1C20 + deck * 8, engine + 0x3C20 + deck * 8)
                path.extend(self.render(renderers, frame, block))
        outgoing, incoming, peer = [path[event - origin:event - origin + RENDER_FRAMES] for path in channels]
        first_sample = next(index for index, (_, right) in enumerate(incoming) if right)
        last_outgoing = max(index for index, (_, right) in enumerate(outgoing) if right)
        mixed = [(a + c, b + d) for (a, b), (c, d) in zip(outgoing, incoming)]
        zero_frames = mixed.count((0, 0))
        assert zero_frames == 0
        settled = 3072
        start, end = (65536 * left / right for left, right in (mixed[settled], mixed[settled + 512]))
        cache_rate = (end - start) / 512
        expected_rate = tempo / SOURCE_BPMS[selected] if consume_offset is None and not locked else 1
        assert abs(cache_rate - expected_rate) < 0.0002
        if consume_offset is None:
            assert first_sample - (first - event) in (0, 1)
        elif consume_offset <= 512:
            assert 250 <= first_sample - consume_offset <= 265
        assert all(right and right == peer[0][1] for _, right in peer)
        result.update(callback=block, consume_offset=consume_offset, clock_origin=clock_origin,
                      tempo_descriptors=len(self.descriptors) - original_descriptors,
                      pending_tempo=word_float(pending[0]), pending_output_frame=event,
                      active_tempo=word_float(get(MIX_CLOCK + 0x10)[0]), first_replacement=first_sample,
                      last_outgoing=last_outgoing, silent_frames=zero_frames, settled_cache_position=start,
                      settled_cache_rate=cache_rate)
        return result


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = TakeoverTempo(archive)
        for values in product((0, 1), (96, 150), (False, True), (64, 128), (None, 0, 512, 1024)):
            print(json.dumps(replay.measure(*values)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
