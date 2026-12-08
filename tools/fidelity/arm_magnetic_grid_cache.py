"""Replay the TDJ1 cached transient vector reader and its magnetic grid output."""

from collections import deque
import json
from struct import iter_unpack, pack

from arm_hotcue_launch import arm, get, put, regs
from arm_magnetic_grid_fit import MagneticFit, verify_anchor, verify_phase, verify_tempo
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC


VECTOR_DESCRIPTOR = 0x7F451C
EVENT_DESCRIPTOR = 0x7F464C
LEGACY_VECTOR = 0x7F445C


class TransientCache(MagneticFit):
    def __init__(self):
        super().__init__()
        self.tokens = deque()
        self.records_read = 0
        self.vectors_read = 0
        self.archive = self.allocate(0x40)
        self.version = self.allocate(4)
        self.stream = self.allocate(0x40)
        # The C++ stream's virtual ios_base offset is zero in this fixture.
        stream_table = self.allocate(0x40) + 12
        put(self.stream, stream_table)
        put(self.archive + 0x10, self.version, self.stream)
        put(VECTOR_DESCRIPTOR, 0x7F4534)
        put(EVENT_DESCRIPTOR, 0x7F4664)
        arm.hook_add(UC_HOOK_CODE, self.dispatch_object, begin=0x2A1672, end=0x2A1672)
        for address, callback in (
            (0x2721C, self.runtime_noop),  # Vector descriptor registration.
            (0xE5BD0, self.runtime_noop),  # Event descriptor registration.
            (0x5CF98C, self.read_double),
            (0x5CF99C, self.read_float),
            (0x5CF9BC, self.read_item_version),
            (0x5CF9CC, self.read_count),
        ):
            self.imports[address] = callback
            arm.hook_add(UC_HOOK_CODE, self.invoke, begin=address, end=address)

    def dispatch_object(self, cpu, _address, _size, _data):
        archive, destination, descriptor, _ = (cpu.reg_read(reg) for reg in regs)
        assert archive == self.archive
        if descriptor == VECTOR_DESCRIPTOR:
            self.vectors_read += 1
        elif descriptor == EVENT_DESCRIPTOR:
            self.records_read += 1
        else:
            raise AssertionError(f"Unexpected archive object {descriptor:#x}")
        # Bridge Boost's object registry and run the archived serializer callback.
        vtable, = get(descriptor)
        callback, = get(vtable + 8)
        for reg, value in zip(regs, (descriptor, archive, destination, 0), strict=True):
            cpu.reg_write(reg, value)
        cpu.reg_write(UC_ARM_REG_PC, callback)

    def read_token(self, stream, destination, expected, numeric_format):
        assert stream == self.stream
        kind, value = self.tokens.popleft()
        assert kind == expected, (kind, expected)
        arm.mem_write(destination, pack(numeric_format, value))
        return stream

    def read_double(self, stream, destination, *_):
        return self.read_token(stream, destination, "double", "<d")

    def read_float(self, stream, destination, *_):
        return self.read_token(stream, destination, "float", "<f")

    def read_item_version(self, stream, destination, *_):
        return self.read_token(stream, destination, "item version", "<I")

    def read_count(self, stream, destination, *_):
        return self.read_token(stream, destination, "unsigned long", "<I")

    def decode(self, tokens, version, library_version):
        self.tokens = deque(tokens)
        self.records_read = self.vectors_read = 0
        put(self.version, library_version)
        put(LEGACY_VECTOR, 0, 0, 0, 1)
        vector = self.allocate(12)
        wrapper = self.allocate(4)
        put(wrapper, vector)
        self.call(0x6B380, wrapper, self.archive, version)
        assert not self.tokens, list(self.tokens)
        first, end, _ = get(vector, 3)
        return bytes(arm.mem_read(first, end - first)) if first < end else b""


def vector_tokens(events, library_version):
    tokens = [("unsigned long", len(events))]
    if library_version >= 4:
        tokens.append(("item version", 0))
    for time, weight, auxiliary in events:
        tokens.extend((("double", time), ("float", weight), ("float", auxiliary)))
    return tokens


def main():
    cache = TransientCache()
    events = [(4.04 + index * 0.25, (1, 6)[index % 2], index / 8) for index in range(8)]
    event_times, weights, _ = zip(*events, strict=True)
    placeholder = [(0.125, 2, 0.5)]
    guide = [4 + beat * 0.5 for beat in range(4)]
    reference_fit = cache.fit(event_times, guide, weights)
    outcomes = {}
    cases = (
        ("legacy_library_3", 0, 3, vector_tokens(events, 3), events, 1, 8),
        ("legacy_library_4", 0, 4, vector_tokens(events, 4), events, 1, 8),
        (
            "versioned_vector", 1, 4,
            vector_tokens(placeholder, 4) + [("unsigned long", 1)] + vector_tokens(events, 4), events, 2, 9,
        ),
        ("empty_version", 1, 4, vector_tokens(placeholder, 4) + [("unsigned long", 0)], [], 1, 1),
        ("empty_vector", 0, 4, vector_tokens([], 4), [], 1, 0),
    )
    for name, version, library, tokens, expected, vectors, records in cases:
        data = cache.decode(tokens, version, library)
        exact = b"".join(pack("<dff", *event) for event in expected)
        assert data == exact, (name, list(iter_unpack("<dff", data)))
        assert (cache.vectors_read, cache.records_read) == (vectors, records), name
        fit = cache.fit_records(data, guide)
        if expected:
            verify_tempo(event_times, fit)
            verify_phase(event_times, guide, fit["candidate"], cache.phase_trace, weights)
            assert fit == reference_fit, (name, fit, reference_fit)
        verify_anchor(guide, fit)
        assert fit["commit"] == {"bpm": 120, "anchor_ticks": 1763 if expected else 0}, (name, fit)
        outcomes[name] = {
            "version": version, "archive_library": library, "vectors_read": vectors, "records_read": records,
            "events": list(iter_unpack("<dff", data)), "fit": fit,
        }
    print(json.dumps(outcomes, indent=2))


if __name__ == "__main__":
    main()
