"""Follow two TDJ1 Sync setters through native voice dispatch and the first splice."""

from itertools import product
import json
from struct import unpack
from subprocess import check_output
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_rendered_stutter import StutterMixer
from arm_scratch_release_cache import CLOCK, TAG, double_words, words
from compare_key_lock import ArchiveStretch, float_word, word_float

SOURCE_BPMS = (120, 128)
SOURCE_POSITIONS = (52920, 60180)
WARMUP = 1024


def remainder(left_low, left_high, right_low, right_high):
    left = pair(left_low, left_high)
    right = pair(right_low, right_high)
    magnitude = abs(left) % abs(right)
    return words(-magnitude if left < 0 else magnitude)


class LiveSyncMixer(StutterMixer):
    source_bpms = SOURCE_BPMS

    def __init__(self, archive):
        super().__init__(archive)
        self.bridges[0x33164A] = lambda *_: 1
        archive.imports.update({
            0x5D01CC: archive.runtime_noop,
            0x5D05CC: remainder,
            0x5D054C: lambda low, high, *_: double_words(pair(low, high)),
        })
        self.recording = False
        for address in (0x176450, 0x18E3B0, 0x18F24A, 0x3316A2):
            arm.hook_add(UC_HOOK_CODE, self.observe, begin=address, end=address)

    def observe(self, cpu, address, _size, _context):
        if address == 0x3316A2:
            owner = cpu.reg_read(regs[0]) - 0xBC
            cpu.reg_write(regs[0], float_word(self.source_bpms[self.voices.index(owner)]))
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        elif self.recording:
            r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
            if address == 0x176450 and cpu.reg_read(UC_ARM_REG_LR) == 0x177CE7:
                self.queries.append(pair(*get(r2, 2)))
            elif address == 0x18E3B0:
                self.retirements.append((r3, pair(r1, r2)))
            elif address == 0x18F24A:
                self.descriptors.append(bytes(arm.mem_read(r1, 0x84)))
                if not self.installs_descriptors:
                    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    installs_descriptors = False

    def render(self, renderers, frame, block):
        put(CLOCK + 0x24, *words(frame))
        put(self.context + 0x28, *words(frame))
        for buffer in self.buffers:
            arm.mem_write(buffer, bytes(block * 4))
        for renderer in renderers:
            self.archive.call(0x194C40, renderer, self.context)
        stereo = [unpack(f"<{block}i", arm.mem_read(buffer, block * 4)) for buffer in self.buffers[:2]]
        return list(zip(*stereo))

    def make_engine(self, locked, replacement_slots):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(1, locked)
        allocate = self.archive.allocate
        engine = allocate(0x9800)
        put(voice + 0x1C8, engine)
        self.voices = [voice, allocate(0x220)]
        arm.mem_write(self.voices[1], bytes(arm.mem_read(voice, 0x220)))
        outgoing = [self.renderer, allocate(0x500)]
        incoming = [allocate(0x500) for _ in range(replacement_slots)]
        put(engine, CLOCK)
        put(engine + 0x18, *outgoing, *incoming)
        put(engine + 0x418, self.media, self.media, self.media)
        put(engine + 0xC18, self.media, self.media, self.media)
        put(engine + 0x6C34, 17)
        put(self.media + 0x54, 0, 0, 300000, 0)
        for renderer in outgoing + incoming:
            self.archive.call(0x194030, renderer, 2)
            for offset in (0x134, 0x160):
                put(renderer + offset, 1 << 24)
        for index, owner in enumerate(self.voices, 1):
            put(owner + 4, index, 1)
            put(owner + 0x30, 32)
            arm.mem_write(owner + 0x100, b"\0")
        self.queries, self.retirements, self.descriptors = [], [], []
        return engine, outgoing, incoming

    def prepare(self, tempo, locked, replacement_slots=2):
        engine, outgoing, incoming = self.make_engine(locked, replacement_slots)
        allocate = self.archive.allocate
        event = 4 * 60 * 44100 // tempo
        for index, source in enumerate(SOURCE_POSITIONS, 1):
            # Seed the audible outgoing voice from the renderer's source coordinate.
            command = allocate(0x84)
            put(command, index, 1, 0x7F, float_word(1))
            put(command + 0x14, *words(event - WARMUP))
            put(command + 0x24, *words(source - WARMUP))
            put(command + 0x38, 0x10000)
            put(command + 0x7C, float_word(1))
            put(command + 0x80, 1)
            arm.mem_write(command + 0x45, b"\1")
            arm.mem_write(command + 0x58, b"\1")
            self.archive.call(0x18F24A, engine, command)
        put(CLOCK + 0x10, float_word(tempo))
        put(CLOCK + 0x24, *words(event))
        for index, source in enumerate(SOURCE_POSITIONS, 1):
            # Supply the mixer snapshot that the native position query reads.
            put(engine + 0x1C18 + index * 8, *words(source))
            put(engine + 0x3C18 + index * 8, *words(event))
        return engine, event, outgoing, incoming

    def compare(self, tempo, locked, block):
        engine, event, outgoing, incoming = self.prepare(tempo, locked)
        allocate = self.archive.allocate
        self.recording = True
        partitions = []
        for owner in self.voices:
            player, slot = allocate(0x400), allocate(0x10)
            put(slot, owner)
            put(player + 0x30, slot, slot + 4)
            first = len(self.descriptors)
            self.archive.call(0x181A40, player, CLOCK, 4 * beat, 0, stack_args=(1, 1))
            assert arm.mem_read(player + 0x14, 1) == b"\1"
            assert len(self.descriptors) > first
            partitions.append(self.descriptors[first:])
        self.recording = False
        assert len(self.queries) == 2 and self.queries[0] == self.queries[1]
        assert [group for group, _ in self.retirements] == [1, 2]
        deadline = self.retirements[0][1]
        assert self.retirements[1][1] == deadline
        assert 1000 <= deadline - event <= 1070
        records = []
        for old, new, commands in zip(outgoing, incoming, partitions):
            descriptor = commands[0]
            command = allocate(len(descriptor))
            arm.mem_write(command, descriptor)
            entry = pair(*get(command + 0x14, 2))
            assert abs(entry - deadline) <= 1
            self.archive.call(0x18F24A, engine, command)
            assert pair(*get(new + 0x190, 2)) == entry - 255
            retirement = pair(*get(old + 0x198, 2))
            assert retirement == deadline - 255
            cursor = pair(*get(new + 0xC, 2))
            rate = word_float(get(command + 0x7C)[0])
            records.append(dict(command_count=len(commands), speed=rate, cache_cursor=cursor,
                                command_source=pair(*get(command + 0x24, 2)), entry_frame=entry,
                                retire_frame=retirement, preroll_frame=entry - 255))
        # Both outgoing voices are at unity. Supply tagged PCM for the first splice.
        first_frame = min(min(SOURCE_POSITIONS) - WARMUP - 255, *(record["cache_cursor"] for record in records))
        last_frame = max(max(SOURCE_POSITIONS) + 2048, *(record["cache_cursor"] + 1024 for record in records))
        for chunk in range(first_frame // CHUNK_FRAMES, last_frame // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)

        self.prepare_render_context(engine, block)

        for old, new, record in zip(outgoing, incoming, records):
            origin = event - WARMUP
            pcm = [sample for frame in range(origin, deadline + 256, block)
                   for sample in self.render((old, new), frame, block)]
            window = pcm[WARMUP:deadline + 256 - origin]
            record["silent_frames"] = sum(left == right == 0 for left, right in window)
            record["right_min"] = min(right for _, right in window)
            record["right_max"] = max(right for _, right in window)
            assert record["silent_frames"] == 0 and window[-1][1] > 0, record
            record["settled_source"] = 65536 * window[-1][0] / window[-1][1]
        return dict(tempo=tempo, key_lock=locked, block=block, event_frame=event, deadline=deadline,
                    source_positions=SOURCE_POSITIONS, position_query_tick=self.queries[0], decks=records)

    def prepare_render_context(self, engine, block):
        allocate = self.archive.allocate
        self.context = allocate(0x200)
        self.buffers = [allocate(4096 * 4) for _ in range(6)]
        left, right, *work = self.buffers
        put(self.context, *work)
        put(self.context + 0x10, 0x1000, 0, left, right)
        put(self.context + 0x20, block, 0)
        put(self.context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
        put(self.context + 0x44, float_word(1), 1, float_word(1), float_word(1))

def compare_native(probe, reference):
    tempo, key_lock, block = (reference[key] for key in ("tempo", "key_lock", "block"))
    frames = reference["deadline"] - reference["event_frame"] + 256
    arguments = [probe, *map(str, (tempo, int(key_lock), block, frames))]
    recordings = [check_output([*arguments, str(action)], text=True).splitlines() for action in range(3)]
    control = [tuple(map(float, line.split())) for line in recordings[0][1:]]
    results = {}
    for action, lines in zip(("sync", "phase_align"), recordings[1:]):
        position_a, position_b, rate_a, rate_b = map(float, lines[0].split())
        rendered = [tuple(map(float, line.split())) for line in lines[1:]]
        assert len(rendered) == len(control) == frames
        assert all(abs(rate - tempo / bpm) < 1e-9 for rate, bpm in zip((rate_a, rate_b), SOURCE_BPMS))
        if action == "sync":
            assert (position_a, position_b) == SOURCE_POSITIONS
        else:
            # The first press uses the shared clock. The next sees the first deck synced.
            expected_positions = [4 * 60 * 44100 / bpm for bpm in SOURCE_BPMS]
            assert all(abs(position - expected) < 1e-6
                       for position, expected in zip((position_a, position_b), expected_positions))
        silent_main = sum(left == right == 0 for left, right, _, _ in rendered)
        silent_cue = sum(left == right == 0 for _, _, left, right in rendered)
        assert silent_main == silent_cue == 0
        cue_level_error = max(abs(frame[3] / held[3] - 1) for frame, held in zip(rendered, control))
        assert cue_level_error < 0.02, (tempo, key_lock, block, action, cue_level_error)
        first_changes = [next(index for index, (frame, held) in enumerate(zip(rendered, control))
                              if frame[channel] != held[channel]) for channel in (0, 2)]
        assert max(first_changes) <= 2
        results[action] = dict(source_positions=(position_a, position_b), first_changed_frames=first_changes,
                               master_silent_frames=silent_main, cue_silent_frames=silent_cue,
                               cue_level_change=cue_level_error)
    return results


def main():
    archive = ArchiveStretch(b"")
    try:
        mixer = LiveSyncMixer(archive)
        for tempo, locked, block in product((96, 150), (False, True), (64, 128)):
            result = mixer.compare(tempo, locked, block)
            if len(sys.argv) == 3:
                result["generik"] = compare_native(sys.argv[2], result)
            print(json.dumps(result), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
