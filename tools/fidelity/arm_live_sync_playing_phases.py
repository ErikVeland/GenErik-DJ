"""Press TDJ1 Sync after two native Play voices establish independent phases."""

from itertools import product
import json
from struct import unpack_from

from arm_hotcue_launch import arm, beat, get, pair, put, regs
from arm_key_lock_cache import CHUNK_FRAMES
from arm_rendered_live_sync import SOURCE_BPMS
from arm_rendered_sync_button import RenderedSyncButton
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, RATE, float_word


class PlayingPhases(RenderedSyncButton):
    def play_both(self, engine, event, selected, tempo, peer_start, initially_synced, block, *,
                  selected_start=2 * beat + 3 * beat // 8):
        call = self.archive.call
        begin = event - 2048
        put(CLOCK, event, 0, 4 * beat, 0, float_word(tempo))
        put(CLOCK + 0x24, *words(begin))
        tick = self.archive.allocate(8)
        call(0x1737C8, tick, CLOCK, *words(begin))
        start_tick = get(tick, 2)
        for index, (owner, bpm) in enumerate(zip(self.voices, SOURCE_BPMS)):
            synced = index != selected or initially_synced
            start = selected_start if index == selected else peer_start
            put(owner + 0x124, float_word(tempo / bpm if synced else 1))
            put(owner + 0x30, 300000 // int(60 * RATE / bpm))
            for offset in (0x4C, 0x100, 0x10C, 0x188):
                arm.mem_write(owner + offset, b"\0")
            arm.mem_write(owner + 0x118, bytes((synced,)))
            call(0x176E10, owner, CLOCK, CLOCK, *start_tick, stack_args=(0,))
            if not synced:
                arm.mem_write(owner + 0x130, b"\0")
            call(0x1791E0, owner, CLOCK, *start_tick, stack_args=(*words(start), 0))
        for chunk in range(140000 // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)
        self.prepare_render_context(engine, block)
        self.render_tracks(engine, begin, event, block)
        positions = []
        for index in (1, 2):
            call(0x18F176, engine, index, tick)
            positions.append(pair(*(arm.reg_read(register) for register in regs[:2])))
            assert positions[-1] > 0 and pair(*get(tick, 2)) == event
        return positions

    def render_tracks(self, engine, start, stop, block):
        pcm = [], []
        for frame in range(start, stop, block):
            for index in (1, 2):
                renderers = [renderer for renderer in self.renderers
                             if get(renderer + 4)[0] & 255 and get(renderer + 0x1A8)[0] == index]
                put(self.context + 0x38, engine + 0x1C18 + 8 * index, engine + 0x3C18 + 8 * index)
                pcm[index - 1].extend(self.render(renderers, frame, block))
        return pcm

    def capture(self, selected, tempo, peer_start, initially_synced, block, *, press, peer_aligned=False):
        engine, old, slots = self.make_engine(False, self.replacement_slots)
        self.renderers = old + slots
        event = 4 * 60 * RATE // tempo
        positions = self.play_both(engine, event, selected, tempo, peer_start, initially_synced, block)
        result = dict(sources_at_press=positions)
        if press:
            put(CLOCK + 0x24, *words(event))
            self.press_prepared(engine, event, selected, (initially_synced, True), True, True, peer_aligned,
                                tempo, False, True)
            entry, _, source = min(unpack_from("<qqq", command, 0x14) for command in self.descriptors)
            delta = source - positions[selected]
            assert 0 < delta < 1024, (selected, tempo, positions, source)
            result.update(entry=entry - event, entry_source=source, source_advance=delta)
        pcm = self.render_tracks(engine, event, event + 2048, block)
        assert all(left or right for channel in pcm for left, right in channel)
        return result, pcm


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = PlayingPhases(archive)
        for selected, tempo, initially_synced in product((0, 1), (96, 150), (False, True)):
            phases = []
            for peer_start in (5 * beat // 4, 15 * beat // 4):
                args = selected, tempo, peer_start, initially_synced, 128
                result, audio = replay.capture(*args, press=True)
                control, held_audio = replay.capture(*args, press=False)
                assert result["sources_at_press"] == control["sources_at_press"]
                assert audio[selected ^ 1] == held_audio[selected ^ 1]
                result["first_audio_change"] = next(i for i, (heard, held) in
                                                    enumerate(zip(audio[selected], held_audio[selected])) if heard != held)
                assert result["first_audio_change"] in range(250, 266)
                phases.append(result)
            assert phases[0]["entry_source"] == phases[1]["entry_source"]
            assert phases[1]["sources_at_press"][selected ^ 1] - phases[0]["sources_at_press"][selected ^ 1] > 2 * RATE // 2
            print(json.dumps(dict(deck=selected, tempo=tempo, initially_synced=initially_synced, phases=phases)), flush=True)
    finally:
        archive.accelerate.close()
