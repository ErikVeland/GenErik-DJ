"""Replay the archived reset commands through TDJ1's voice queue."""

from itertools import product
import json
from struct import pack, unpack
from sys import argv

from arm_hotcue_launch import arm, beat, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_release_voice import ReleaseTiming, S2ReleaseVoice
from arm_s4mk2_reset_platter import replay
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float


FRAME = 88_200
EXACT_BEAT = 42 * beat
SOURCE_SPEED = 128 / 120
ENVELOPE_OFFSETS = (-256, -255, -254, -192, -128, -64, -16, -2, -1, 0, 1, 2, 16, 64, 128, 256)
ATTACK_OFFSETS = (0, 1, 2, 4, 16, 64, 128, 192, 254, 255, 256)
SOURCE_PHASE_OFFSETS = (16, 64, 128, 256, 512, 1024)
PCM_PHASE_SLOPE = 64


def renderers(probe, loop, clock, commands, block, seam_offset=None, warm_outgoing=False,
              source_phase=False, phase_reference=None, key_lock=False):
    archive = probe.archive
    timing = ReleaseTiming(command_frame=FRAME, beat_tick=clock, rate=SOURCE_SPEED, synced=True)
    outgoing, incoming = probe.prepare(True, key_lock, timing)
    engine = get(voice + 0x1C8)[0]
    slots = [outgoing, incoming]
    for _ in range(len(commands) - 1 + int(key_lock)):
        slot = archive.allocate(0x500)
        archive.call(0x194030, slot, 2)
        put(slot + 0x134, 1 << 24)
        put(slot + 0x160, 1 << 24)
        slots.append(slot)
    put(engine + 0x18, *slots)
    put(CLOCK, *words(FRAME), *words(clock), float_word(128))
    for media in (probe.media, probe.sound):
        put(media + 0x5C, 1_500_000, 0)

    context = archive.allocate(0x200)
    left, right, *scratch = (archive.allocate(4096 * 4) for _ in range(6))
    put(context, *scratch)
    put(context + 0x10, 0x1000, 0, left, right)
    put(context + 0x20, block, 0)
    put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
    put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))

    def begin_callback(frame):
        put(context + 0x28, *words(frame))
        for buffer in (left, right, *scratch):
            arm.mem_write(buffer, bytes(block * 4))

    def cache_chunk(chunk):
        probe.cache_block(0, chunk, 1, TAG)
        if key_lock:
            probe.cache_block(1, chunk, SOURCE_SPEED, 2 * TAG)

    primed = set()
    outgoing_at_command = None
    if warm_outgoing:
        warm_start = FRAME - (8 if key_lock else 4) * block
        if key_lock:
            warm_tick = clock - round((FRAME - warm_start) * beat * 128 / (60 * 44_100))
            put(CLOCK, *words(warm_start), *words(warm_tick), float_word(128))
            put(CLOCK + 0x24, *words(warm_start))
            archive.call(0x1791E0, voice, CLOCK, *words(warm_tick), stack_args=(*words(7 * beat), 0))
            slots = slots[1:]
            outgoing = slots[0]
        position = pair(*get(outgoing + 0xC, 2))
        primed.update(range(position // CHUNK_FRAMES - 2, (position + 4096) // CHUNK_FRAMES + 2))
        for chunk in sorted(primed):
            cache_chunk(chunk)
        for frame in range(warm_start, FRAME, block):
            begin_callback(frame)
            archive.call(0x194C40, outgoing, context)
        outgoing_at_command = unpack("<i", arm.mem_read(left + (block - 1) * 4, 4))[0]
        assert outgoing_at_command > TAG * (1.98 if key_lock else 0.99), (block, position, outgoing_at_command)
        put(CLOCK, *words(FRAME), *words(clock), float_word(128))
        put(CLOCK + 0x24, *words(FRAME))

    log = []
    probe.requests.clear()
    for address, stamp, arguments in commands:
        archive.call(0x173748, CLOCK, *words(stamp))
        nominal_frame = pair(*(arm.reg_read(register) for register in regs[:2]))
        archive.call(address, voice, CLOCK, *words(stamp), stack_args=arguments)
        log.append({
            "requested_tick": stamp,
            "nominal_frame": nominal_frame,
            "slots": [
                dict(sequence=get(slot + 0x1C0)[0], entry=pair(*get(slot + 0xC, 2)),
                     starts=pair(*get(slot + 0x190, 2)), ends=pair(*get(slot + 0x198, 2)))
                for slot in slots
            ],
        })
    final = log[-1]["slots"]
    seam = None
    loop_reader_enabled = None
    if seam_offset is not None:
        arguments = commands[-1][2]
        seam = tuple(round(pair(*arguments[i:i + 2]) * 22050 / beat) for i in (0, 2))
        loop_reader_enabled = arm.mem_read(slots[-1] + 0x1F4, 1)[0] != 0
        assert not loop_reader_enabled, (seam_offset, block)
    chunks = set()
    for slot in final:
        entry = slot["entry"]
        chunks.update(range(max(0, entry // CHUNK_FRAMES - 2), (entry + 28_000) // CHUNK_FRAMES + 2))
    if seam is not None:
        chunks.update(range(seam[1] // CHUNK_FRAMES - 2, seam[1] // CHUNK_FRAMES + 2))
    phase_origin = final[-1]["entry"]
    for chunk in sorted(chunks - primed):
        cache_chunk(chunk)
        if seam is not None or phase_reference is not None:
            cache = probe.caches[0]
            index = get(cache + 0x30B94)[0] - 1
            frames = range(chunk * CHUNK_FRAMES, (chunk + 1) * CHUNK_FRAMES)
            pointer = get(cache + 0x25000 + index * 0x30 + 8)[0]
            if phase_reference is not None:
                pcm = [TAG + PCM_PHASE_SLOPE * max(-1024, min(8192, frame - phase_origin)) for frame in frames]
            else:
                start, end = seam
                pcm = [
                    TAG * (4 if start - 1024 <= frame < start else
                           2 if start <= frame < start + 1024 else
                           3 if end - 1024 <= frame < end else 1)
                    for frame in frames
                ]
            arm.mem_write(pointer, pack(f"<{CHUNK_FRAMES}i", *pcm))

    capture = [dict(first=None, last=None, audible=0) for _ in slots]
    deadline = log[-1]["nominal_frame"]
    envelope = {offset: [] for offset in ENVELOPE_OFFSETS if deadline + offset >= FRAME}
    if warm_outgoing:
        envelope.update({FRAME + offset - deadline: [] for offset in ATTACK_OFFSETS})
    silent_frames = 0
    first_incoming_cursor = None
    phase_frames = {}
    capture_end = max(FRAME, final[-1]["starts"]) + 512 + block
    if source_phase:
        capture_end = max(capture_end, deadline + SOURCE_PHASE_OFFSETS[-1] + 1)
    for frame in range(FRAME, capture_end, block):
        begin_callback(frame)
        prior = (0,) * block
        offsets = [offset for offset in envelope if frame <= deadline + offset < frame + block]
        phase_offsets = [offset for offset in SOURCE_PHASE_OFFSETS if frame <= deadline + offset < frame + block]
        for renderer, output in zip(slots, capture):
            measure_phase = source_phase and renderer == slots[-1] and phase_offsets
            archive.call(0x194C40, renderer, context)
            if warm_outgoing and frame == FRAME and renderer == slots[-1]:
                first_incoming_cursor = pair(*get(renderer + 0xC, 2))
            samples = unpack(f"<{block}i", arm.mem_read(left, block * 4))
            if measure_phase:
                for offset in phase_offsets:
                    sample = deadline + offset - frame
                    contribution = samples[sample] - prior[sample]
                    if phase_reference is None:
                        phase_frames[offset] = contribution
                    else:
                        gain = phase_reference[offset] / TAG
                        assert gain > 0, (clock, block, offset, gain)
                        phase_frames[offset] = phase_origin + (contribution / gain - TAG) / PCM_PHASE_SLOPE
            for offset in offsets:
                sample = deadline + offset - frame
                envelope[offset].append(samples[sample] - prior[sample])
            changed = [frame + offset for offset, (a, b) in enumerate(zip(prior, samples)) if a != b]
            if changed:
                if output["first"] is None:
                    output["first"] = changed[0]
                output["last"] = changed[-1]
                output["audible"] += len(changed)
            prior = samples
        silent_frames += prior.count(0)
    if key_lock and clock > EXACT_BEAT:
        assert capture[-1]["first"] == deadline - 254, (clock, block, capture)
        assert silent_frames == 0, (clock, block, capture)
        for offset in (-255, -254, -192, -128, -64, -2, -1):
            outgoing, incoming = envelope[offset][-2:]
            assert abs(outgoing / (2 * TAG) + offset / 256) < 0.0015, (block, offset, outgoing)
            assert abs(incoming / (2 * TAG) - (255 + offset) / 256) < 1 / 256 + 0.001, (block, offset, incoming)
    elif warm_outgoing:
        delay = max(0, final[-1]["starts"] - FRAME)
        assert capture[-1]["first"] == FRAME + delay + 1, (clock, block, capture)
        assert silent_frames == 0, (clock, block, capture)
        incoming_tag = 2 * TAG if key_lock else TAG
        outgoing_tag = 2 * TAG if outgoing_at_command > 1.5 * TAG else TAG
        for offset in ATTACK_OFFSETS if phase_reference is None else ():
            voices = envelope[FRAME + offset - deadline]
            age = max(0, offset - delay)
            incoming = min(1, age / 256)
            outgoing = 1 if offset < delay else max(0, (255 - age) / 256)
            incoming_tolerance = 1 / 256 + 0.001 if key_lock else 0.001
            assert abs(voices[-1] / incoming_tag - incoming) < incoming_tolerance, (clock, block, offset, voices)
            assert abs(sum(voices[:-1]) / outgoing_tag - outgoing) < 0.0015, (clock, block, offset, voices)
    elif clock <= EXACT_BEAT:
        assert all(output["audible"] == 0 for output in capture[:-1]), (clock, block, capture)
        assert FRAME <= capture[-1]["first"] <= FRAME + 2, (clock, block, capture)
    else:
        assert capture[0]["audible"] > 0 and capture[-2]["audible"] > 0, (clock, block, capture)
        assert capture[0]["first"] < capture[-2]["first"] < capture[-1]["first"], (clock, block, capture)
        assert all(output["audible"] == 0 for output in capture[1:-2]), (clock, block, capture)
        assert log[-1]["nominal_frame"] - capture[-1]["first"] == 254, (clock, block, log, capture)
        if seam is None:
            for offset in (-255, -254, -192, -128, -64, -2, -1):
                outgoing, incoming = envelope[offset][-2:]
                assert abs(outgoing / TAG + offset / 256) < 0.0001, (block, offset, outgoing)
                assert abs(incoming / TAG - (255 + offset) / 256) < 0.0001, (block, offset, incoming)
        else:
            tags = {
                0: ((-192, 4), (-128, 4), (-64, 4), (0, 2)),
                16: ((-192, 4), (-128, 4), (-16, 2)),
                64: ((-192, 2), (-128, 2), (-16, 2)),
            }
            for offset, tag in tags[seam_offset]:
                expected = tag * (255 + offset) / 256
                assert abs(envelope[offset][-1] / TAG - expected) < 0.0002, (seam_offset, block, offset, envelope[offset])
    assert silent_frames <= 2, (clock, block, capture, silent_frames)
    return dict(loop=loop, clock=clock, block=block, commands=log, output=capture, envelope=envelope,
                seam=seam, seam_offset=seam_offset, loop_reader_enabled=loop_reader_enabled,
                outgoing_at_command=outgoing_at_command, first_incoming_cursor=first_incoming_cursor,
                phase_frames=phase_frames, pcm_tag=TAG, silent_frames=silent_frames,
                key_lock=key_lock, cache_rates=sorted({word_float(rate) for _, _, rate, _ in probe.requests}))


def verify_source_phase(rows):
    def key(row):
        return row["side"], row["bpm"], row["loop"], row["block"]

    controls = {key(row): row["phase_frames"] for row in rows
                if row["commands"][-1]["nominal_frame"] - FRAME >= 255}
    for row in rows:
        lead = row["commands"][-1]["nominal_frame"] - FRAME
        expected = max(0, 255 - lead) * SOURCE_SPEED
        control = controls[key(row)]
        lag = {offset: control[offset] - row["phase_frames"][offset] for offset in SOURCE_PHASE_OFFSETS}
        assert all(abs(value - expected) < 0.3 for value in lag.values()), (key(row), lead, expected, lag)
        row["source_phase_lag_frames"] = lag


def main():
    cases = []
    seam_probe = "--loop-seam" in argv[2:]
    source_phase = "--source-phase" in argv[2:]
    key_lock = "--key-lock" in argv[2:]
    assert sum((seam_probe, source_phase, key_lock)) <= 1
    warm_outgoing = "--immediate" in argv[2:] or source_phase or key_lock
    loops = (True,) if seam_probe else (False, True)
    clocks = (EXACT_BEAT + 1,) if seam_probe else (EXACT_BEAT - 1, EXACT_BEAT, EXACT_BEAT + 1)
    if warm_outgoing:
        clocks = tuple(EXACT_BEAT - lead for lead in (0, 1, 8, 24, 48, 51))
    if key_lock:
        clocks += (EXACT_BEAT + 1,)
    for side, bpm, loop, clock in product((0, 1), (120, 144), loops, clocks):
        commands = []
        replay(side, bpm, 3333, 8835, False, live=(True, loop), shared_clock=clock, commands=commands)
        for offset in ((0, 16, 64) if seam_probe else (None,)):
            adjusted = commands.copy()
            if offset is not None:
                for i in range(1, len(commands), 2):
                    address, stamp, args = commands[i]
                    adjusted[i] = (address, stamp, (*args[:4], *words(pair(*args[:2]) + offset)))
            cases.append((side, bpm, loop, clock, adjusted, offset))

    archive = ArchiveStretch(b"")
    try:
        probe = S2ReleaseVoice(archive)
        rows = []
        for (side, bpm, loop, clock, commands, offset), block in product(cases, (64, 128, 256)):
            row = renderers(probe, loop, clock, commands, block, offset, warm_outgoing, source_phase, key_lock=key_lock)
            if source_phase:
                reference = row["phase_frames"]
                measured = renderers(probe, loop, clock, commands, block, offset, warm_outgoing, True, reference)
                row["phase_frames"] = measured["phase_frames"]
            if key_lock:
                assert float_word(SOURCE_SPEED) in {float_word(rate) for rate in row["cache_rates"]}, row["cache_rates"]
            rows.append(dict(side=side, bpm=bpm, **row))
        if source_phase:
            verify_source_phase(rows)
        print(json.dumps(rows, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
