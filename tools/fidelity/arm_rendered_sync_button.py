"""Render the TDJ1 controller's two live Sync requests in installer order."""

from itertools import product
from hashlib import sha256
import json
from pathlib import Path
from struct import pack, unpack, unpack_from
from subprocess import check_output
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, message, pair, put, regs, root
from arm_key_lock_cache import CHUNK_FRAMES
from arm_live_sync_button import MIX_CLOCK, SyncButton
from arm_rendered_live_sync import SOURCE_BPMS, SOURCE_POSITIONS, WARMUP
from arm_s2mk2_keylock_audio import stretched_chunks
from arm_scratch_release_cache import TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float

FOLLOWUP_FRAMES = 18_000


class RenderedSyncButton(SyncButton):
    installs_descriptors = True
    replacement_slots = 24

    def __init__(self, archive):
        super().__init__(archive)
        for address in (0x512C4, 0x59652, 0x32DD32, 0x32DBF6, 0xFB418):
            arm.hook_add(UC_HOOK_CODE, self.message_input, begin=address, end=address)

    def message_input(self, cpu, address, _size, _data):
        r0, r1, r2, _ = (cpu.reg_read(reg) for reg in regs)
        if address == 0x512C4:
            cpu.reg_write(regs[0], root)
            return
        if address == 0x59652:
            cpu.reg_write(regs[1], root)
            return
        if address == 0x32DD32:
            assert r0 == message
            put(r1, self.selected)
            cpu.reg_write(regs[0], 1)
        elif address == 0x32DBF6:
            assert r0 == message and r1 == 0xB
            cpu.mem_write(r2, bytes((self.enabled,)))
            cpu.reg_write(regs[0], 1)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def issue_request(self, selected, enabled):
        self.selected, self.enabled = selected, enabled
        put(message, 0x22)
        self.archive.call(0x51290, root, message, 0, root + 0x3800)

    def prepare(self, tempo, locked):
        self.layout = super().prepare(tempo, locked, replacement_slots=self.replacement_slots)
        return self.layout

    def render(self, renderers, frame, block):
        put(MIX_CLOCK + 0x24, *words(frame))
        return super().render(renderers, frame, block)

    def capture(self, selected, request, tempo, locked, block):
        result = self.press(selected, request, True, True, False, tempo, locked, True) if request else {}
        if not request:
            self.prepare(tempo, locked)
        engine, event, old, replacement = self.layout
        target, peer = old[selected], old[selected ^ 1]
        committed = [renderer for renderer in replacement if get(renderer + 4)[0] & 255]
        assert len(committed) == len(result.get("deadlines", []))
        assert all(get(renderer + 0x1A8)[0] == selected + 1 for renderer in committed)
        scheduled = [(pair(*get(renderer + 0x190, 2)), pair(*get(renderer + 0x198, 2)),
                      pair(*get(renderer + 0xC, 2)), word_float(get(renderer + 0x1E0)[0]))
                     for renderer in committed]
        sounding = [renderer for renderer, (start, end, _, _) in zip(committed, scheduled)
                    if (not end or start < end) and start < event + FOLLOWUP_FRAMES]
        if request:
            retirement = pair(*get(target + 0x198, 2))
            assert retirement - event in range(250, 260)
            cause = min(start for start, end, _, _ in scheduled if (not end or start < end))
            assert abs(cause - retirement) <= 1
        # Include the resampling lookahead and the overlap at both scheduled entries.
        low = min([min(SOURCE_POSITIONS) - WARMUP - 255, *(cursor for _, _, cursor, _ in scheduled)])
        high = max([max(SOURCE_POSITIONS) + FOLLOWUP_FRAMES,
                    *(cursor + FOLLOWUP_FRAMES * max(1, speed) for _, _, cursor, speed in scheduled)])
        self.prime_cache(low, high, scheduled, event)
        self.prepare_render_context(engine, block)
        # Begin before the old voice's fade so its cursor reaches the supplied mixer snapshot.
        origin = event - WARMUP - 256
        paths = [], [], []
        for frame in range(origin, event + FOLLOWUP_FRAMES, block):
            for pcm, voices in zip(paths, ((target,), sounding, (peer,))):
                pcm.extend(self.render(voices, frame, block))
        tail = slice(event - origin, event - origin + FOLLOWUP_FRAMES)
        outgoing, incoming, cue = (pcm[tail] for pcm in paths)
        combined = [(a + c, b + d) for (a, b), (c, d) in zip(outgoing, incoming)]
        result["canceled_voices"] = len(committed) - sum(not end or start < end for start, end, _, _ in scheduled)
        return result, combined, outgoing, incoming, cue

    def prime_cache(self, low, high, scheduled, event):
        for chunk in range(low // CHUNK_FRAMES, int(high) // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)

    def handoff(self, selected, request, tempo, locked, block):
        result, combined, outgoing, incoming, cue = self.capture(selected, request, tempo, locked, block)
        first_incoming = next(index for index, (_, right) in enumerate(incoming) if right)
        last_outgoing = max(index for index, (_, right) in enumerate(outgoing) if right)
        assert first_incoming in range(250, 265)
        assert last_outgoing - first_incoming in range(248, 258)
        assert all(left or right for left, right in combined)
        assert all(right == cue[0][1] for _, right in cue)
        source_at_event = 65536 * combined[0][0] / combined[0][1]
        assert abs(source_at_event - SOURCE_POSITIONS[selected]) < 1
        result.update(block=block, first_incoming=first_incoming, last_outgoing=last_outgoing,
                      source_at_event=source_at_event, entry_positions=[])
        reference = combined[first_incoming - 1][1]
        result["master_level_change"] = max(abs(right / reference - 1) for _, right in combined)
        for offset in (first_incoming, last_outgoing + 1, 2048, FOLLOWUP_FRAMES - 1):
            left, right = combined[offset]
            result["entry_positions"].append((offset, 65536 * left / right))
        if not locked:
            offset, position = result["entry_positions"][1]
            assert abs(position - SOURCE_POSITIONS[selected] - offset) < 32
        return result


class StereoSyncButton(RenderedSyncButton):
    def __init__(self, archive, data, *, locked=False):
        self.locked = locked
        self.stretched = {}
        if locked:
            for bpm, tempo in product(SOURCE_BPMS, (96, 150)):
                speed = word_float(float_word(tempo / bpm))
                self.stretched[speed] = stretched_chunks(archive, speed, end_source=95_000)
        super().__init__(archive)
        samples = [sample * 512 for sample in unpack(f"<{len(data) // 2}h", data)]
        self.channels = samples[::2], samples[1::2]

    def cache_block(self, index, chunk, rate, tag):
        super().cache_block(index, chunk, rate, tag)
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0] - 1
        destinations = get(cache + 0x25000 + slot * 0x30 + 8, 2)
        if index == 1:
            for destination, pcm in zip(destinations, self.stretched[self.cache_speed][chunk]):
                arm.mem_write(destination, pcm[:CHUNK_FRAMES * 4])
            return
        start = chunk * CHUNK_FRAMES
        for channel, destination in zip(self.channels, destinations):
            data = channel[start:start + CHUNK_FRAMES]
            data += [0] * (CHUNK_FRAMES - len(data))
            arm.mem_write(destination, pack(f"<{CHUNK_FRAMES}i", *data))

    def prime_cache(self, low, high, scheduled, event):
        if not self.locked or not scheduled:
            super().prime_cache(low, high, scheduled, event)
            return
        # The prepared replacement uses stretched coordinates. The live voices still read raw PCM.
        live_end = max(SOURCE_POSITIONS) + FOLLOWUP_FRAMES + CHUNK_FRAMES
        super().prime_cache(min(SOURCE_POSITIONS) - WARMUP - 255, live_end, [], event)
        chunks = set()
        for start, end, cursor, speed in scheduled:
            if start >= event + FOLLOWUP_FRAMES or (end and end <= start):
                continue
            assert speed == 1
            finish = min(end or event + FOLLOWUP_FRAMES, event + FOLLOWUP_FRAMES)
            chunks.update(range(cursor // CHUNK_FRAMES, (cursor + finish - start) // CHUNK_FRAMES + 2))
        for chunk in sorted(chunks):
            self.cache_block(1, chunk, 1, TAG)

    def render(self, renderers, frame, block):
        if not self.locked:
            return super().render(renderers, frame, block)
        replacement = bool(renderers) and renderers[0] in self.layout[-1]
        router = get(0x798400)[0]
        put(router, self.caches[int(replacement)])
        try:
            return super().render(renderers, frame, block)
        finally:
            put(router, self.caches[0])

    def compare_music(self, selected, tempo, block):
        if self.locked:
            self.cache_speed = word_float(float_word(tempo / SOURCE_BPMS[selected]))
        _, played, _, incoming, peer = self.capture(selected, (False, True), tempo, self.locked, block)
        if self.locked:
            entry, _, destination = min(unpack_from("<qqq", command, 0x14) for command in self.descriptors)
            deadline = entry - self.layout[1]
            source_delta = destination * self.cache_speed - SOURCE_POSITIONS[selected] - deadline
        _, held, _, _, held_peer = self.capture(selected, None, tempo, self.locked, block)
        assert peer == held_peer
        first_change = next(index for index, (actual, control) in enumerate(zip(played, held)) if actual != control)
        silence = sum(left == right == 0 for left, right in played)
        assert first_change in range(250, 265) and silence == 0
        fade = [(left / (1 << 24), right / (1 << 24)) for left, right in played[first_change - 1:first_change + 255]]
        result = dict(deck=selected, tempo=tempo, block=block, first_changed_frame=first_change,
                      silent_frames=silence, peak_step_during_fade=peak_step(fade))
        if self.locked:
            result.update(key_lock=True, first_incoming=next(index for index, sample in enumerate(incoming) if any(sample)),
                          deadline=deadline, replacement_source_delta=round(source_delta, 3))
        return result


def peak_step(pcm):
    return max(abs(actual - prev) for frame, previous in zip(pcm, pcm[1:]) for actual, prev in zip(frame, previous))


def native_music(probe, path, selected, tempo, block, *, locked=False):
    recordings = []
    for action in range(3):
        lines = check_output([probe, *map(str, (tempo, int(locked), block, FOLLOWUP_FRAMES, action, selected, path))],
                             text=True).splitlines()
        state = tuple(map(float, lines[0].split()))
        master_left, master_right, cue_left, cue_right = zip(*(tuple(map(float, line.split())) for line in lines[1:]))
        recordings.append((state, list(zip(master_left, master_right)), (cue_left, cue_right)))
    control_state, control, control_cue = recordings[0]
    results = {}
    for action, (state, output, cue) in zip(("sync", "phase_align"), recordings[1:]):
        assert len(output) == len(control) == FOLLOWUP_FRAMES and cue == control_cue
        if action == "phase_align":
            # A live crossfade starts with the same outgoing sample as uninterrupted playback.
            assert output[0] == control[0], (selected, tempo, block, output[0], control[0])
        first_change = next(index for index, (actual, held) in enumerate(zip(output, control)) if actual != held)
        silence = sum(left == right == 0 for left, right in output)
        assert first_change <= 2 and silence == 0
        results[action] = dict(source_jump=state[selected] - control_state[selected],
                               first_changed_frame=first_change, silent_frames=silence,
                               peak_step_first_255=peak_step(output[:256]))
    return results


def main():
    music = Path(sys.argv[2]) if len(sys.argv) > 2 else None
    data = music.read_bytes() if music else b""
    locked = "--key-lock" in sys.argv[4:]
    archive = ArchiveStretch(data if locked else b"")
    try:
        if music:
            digest = sha256(data).hexdigest()
            replay = StereoSyncButton(archive, data, locked=locked)
            for values in product((0, 1), (96, 150), (64, 128)):
                result = replay.compare_music(*values)
                result["source_sha256"] = digest
                if len(sys.argv) > 3:
                    result["generik"] = native_music(sys.argv[3], music, *values, locked=locked)
                print(json.dumps(result), flush=True)
            return
        replay = RenderedSyncButton(archive)
        requests = ((False, True), (True, True), (True, False))
        for values in product((0, 1), requests, (96, 150), (False, True), (64, 128)):
            print(json.dumps(replay.handoff(*values)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
