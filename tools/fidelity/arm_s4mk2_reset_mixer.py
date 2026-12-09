"""Replay the archived reset commands through TDJ1's voice queue."""

from itertools import product
import json
from struct import unpack

from arm_hotcue_launch import arm, beat, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_release_voice import ReleaseTiming, S2ReleaseVoice
from arm_s4mk2_reset_platter import replay
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, float_word


FRAME = 88_200
EXACT_BEAT = 42 * beat
ENVELOPE_OFFSETS = (-256, -255, -254, -192, -128, -64, -2, -1, 0, 1, 2, 16, 64, 128, 256)


def renderers(probe, loop, clock, commands, block):
    archive = probe.archive
    timing = ReleaseTiming(command_frame=FRAME, beat_tick=clock, rate=128 / 120, synced=True)
    outgoing, incoming = probe.prepare(True, False, timing)
    engine = get(voice + 0x1C8)[0]
    slots = [outgoing, incoming]
    for _ in range(len(commands) - 1):
        slot = archive.allocate(0x500)
        archive.call(0x194030, slot, 2)
        put(slot + 0x134, 1 << 24)
        put(slot + 0x160, 1 << 24)
        slots.append(slot)
    put(engine + 0x18, *slots)
    put(CLOCK, *words(FRAME), *words(clock), float_word(128))
    for media in (probe.media, probe.sound):
        put(media + 0x5C, 1_500_000, 0)

    log = []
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
    chunks = set()
    for slot in final:
        entry = slot["entry"]
        chunks.update(range(max(0, entry // CHUNK_FRAMES - 2), (entry + 28_000) // CHUNK_FRAMES + 2))
    for chunk in sorted(chunks):
        probe.cache_block(0, chunk, 1, TAG)

    context = archive.allocate(0x200)
    left, right, *scratch = (archive.allocate(block * 4) for _ in range(6))
    put(context, *scratch)
    put(context + 0x10, 0x1000, 0, left, right)
    put(context + 0x20, block, 0)
    put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
    put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
    capture = [dict(first=None, last=None, audible=0) for _ in slots]
    deadline = log[-1]["nominal_frame"]
    envelope = {offset: [] for offset in ENVELOPE_OFFSETS if deadline + offset >= FRAME}
    silent_frames = 0
    for frame in range(FRAME, max(FRAME, final[-1]["starts"]) + 512 + block, block):
        put(context + 0x28, *words(frame))
        for buffer in (left, right, *scratch):
            arm.mem_write(buffer, bytes(block * 4))
        prior = (0,) * block
        offsets = [offset for offset in envelope if frame <= deadline + offset < frame + block]
        for renderer, output in zip(slots, capture):
            archive.call(0x194C40, renderer, context)
            samples = unpack(f"<{block}i", arm.mem_read(left, block * 4))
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
    if clock <= EXACT_BEAT:
        assert all(output["audible"] == 0 for output in capture[:-1]), (clock, block, capture)
        assert FRAME <= capture[-1]["first"] <= FRAME + 2, (clock, block, capture)
    else:
        assert capture[0]["audible"] > 0 and capture[-2]["audible"] > 0, (clock, block, capture)
        assert capture[0]["first"] < capture[-2]["first"] < capture[-1]["first"], (clock, block, capture)
        assert all(output["audible"] == 0 for output in capture[1:-2]), (clock, block, capture)
        assert log[-1]["nominal_frame"] - capture[-1]["first"] == 254, (clock, block, log, capture)
        for offset in (-255, -254, -192, -128, -64, -2, -1):
            outgoing, incoming = envelope[offset][-2:]
            assert abs(outgoing / TAG + offset / 256) < 0.0001, (block, offset, outgoing)
            assert abs(incoming / TAG - (255 + offset) / 256) < 0.0001, (block, offset, incoming)
    assert silent_frames <= 2, (clock, block, capture, silent_frames)
    return dict(loop=loop, clock=clock, block=block, commands=log, output=capture, envelope=envelope,
                pcm_tag=TAG, silent_frames=silent_frames)


def main():
    cases = []
    for side, bpm, loop, clock in product((0, 1), (120, 144), (False, True),
                                          (EXACT_BEAT - 1, EXACT_BEAT, EXACT_BEAT + 1)):
        commands = []
        replay(side, bpm, 3333, 8835, False, live=(True, loop), shared_clock=clock, commands=commands)
        cases.append((side, bpm, loop, clock, commands))

    archive = ArchiveStretch(b"")
    try:
        probe = S2ReleaseVoice(archive)
        print(json.dumps([dict(side=side, bpm=bpm, **renderers(probe, loop, clock, commands, block))
                          for (side, bpm, loop, clock, commands), block in product(cases, (64, 128, 256))],
                         indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
