"""Run the TDJ1 source worker with a queued stretch request."""

from hashlib import sha256
import json
import wave

from arm_key_lock_cache import CHUNK_FRAMES, FIXTURE, OVERLAP_FRAMES, SLOTS
from compare_key_lock import ArchiveStretch, RATE, READER, SOURCE_FRAMES, arm, float_word, get, put
from unicorn import UC_HOOK_CODE


def replay(pcm):
    archive = ArchiveStretch(pcm)
    cache = archive.allocate(0x31000)
    read_index = cache + 0x30C8C
    running = cache + 0x30BD9
    entry = []
    waits = []

    def spawn(result, _attributes, callback, context):
        entry.append((callback, context))
        put(result, 1)
        return 0

    def wait(*_):
        waits.append(get(read_index, 2))
        arm.mem_write(running, b"\0")
        return 0

    def success(*_):
        return 0

    def increment(address, *_):
        value = (get(address)[0] + 1) & 0xFFFFFFFF
        put(address, value)
        return value

    archive.imports.update({
        0x5D03DC: increment,  # OSAtomicIncrement32Barrier
        0x5D109C: success,  # pthread_attr_init
        0x5D10BC: success,  # pthread_attr_setschedparam
        0x5D112C: spawn,
        0x5D11EC: success,  # pthread_mutex_lock
        0x5D120C: success,  # pthread_mutex_unlock
        0x5D111C: wait,
        0x5D141C: lambda *_: 31,  # sched_get_priority_max
        0x5D142C: success,  # sched_get_priority_min
        0x20BE00: success,  # Platform query used to choose thread priority.
        0x331860: archive.runtime_noop,  # Profiling counter.
    })
    for address in (0x20BE00, 0x331860):
        arm.hook_add(UC_HOOK_CODE, archive.invoke, begin=address, end=address)

    try:
        archive.call(0x18893A, cache, SLOTS)
        assert entry == [(0x1888B5, cache)], entry
        start = 8
        rate = float_word(1.25)
        put(cache, READER)
        put(cache + 0x20, 1, SOURCE_FRAMES // CHUNK_FRAMES)
        put(cache + 0x34, rate)
        put(cache + 0x30C28, 1)
        callback, context = entry[0]
        read_counts = []
        completion_counts = []
        for index, kind in enumerate((4, 1)):
            request = cache + 0x13000 + index * 0x30
            put(request, 0, start, 0, 0, rate, 0, kind, 0, 0, 0, 0, start)
            put(read_index + 4, index + 1)
            arm.mem_write(running, b"\1")
            previous_reads = len(archive.reads)
            archive.call(callback & ~1, context)
            read_counts.append(len(archive.reads) - previous_reads)
            completion_counts.append(get(cache + 0x30D4C)[0])
        assert waits == [(1, 1), (2, 2)]
        assert completion_counts == [0, 1]
        assert read_counts[0] > 0 and read_counts[1] == 0

        length = CHUNK_FRAMES + OVERLAP_FRAMES
        hashes = {}
        for slot in range(SLOTS):
            record = cache + 0x25000 + slot * 0x30
            if not arm.mem_read(record, 1)[0]:
                continue
            assert get(record + 0x28)[0] == rate and get(record + 0x1C, 2) == (length, 0)
            channels = [bytes(arm.mem_read(pointer, length * 4)) for pointer in get(record + 8, 2)]
            assert all(any(channel) for channel in channels)
            hashes[get(record + 0x10)[0]] = sha256(b"".join(channels)).hexdigest()
        assert sorted(hashes) == list(range(start, start + 23)), hashes
        return {"thread_entry": hex(callback), "queue_state_at_wait": waits,
                "completion_counts": completion_counts, "read_counts": read_counts,
                "source_reads": archive.reads, "pcm_sha256": hashes}
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    with wave.open(str(FIXTURE), "rb") as source:
        assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (2, 2, RATE)
        pcm = source.readframes(SOURCE_FRAMES)
    print(json.dumps(replay(pcm), indent=2))
