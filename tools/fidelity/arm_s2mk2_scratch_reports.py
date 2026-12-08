"""Replay TDJ1 S2 MK2 platter reports and check the mixer clock."""

from itertools import product

from unicorn import UC_HOOK_CODE

from arm_hotcue_controller_clock import ControllerClock
from arm_hotcue_launch import arm, put
from arm_scratch_release_cache import double_words
from compare_key_lock import ArchiveStretch, word_float


def main():
    archive = ArchiveStretch(b"")
    clock = ControllerClock(archive)
    clock.bridges[0x5CD3C8] = archive.clear
    clock.hooks.append(arm.hook_add(UC_HOOK_CODE, clock.bridge, begin=0x5CD3C8, end=0x5CD3C8))
    now = 100
    clock.bridges[0x331898] = lambda *_: double_words(now)
    accessory, history, sink, report = (archive.allocate(0x300) for _ in range(4))
    put(accessory + 0x38, sink)
    put(accessory + 0x74, history, history + 8)
    put(sink, 0x79F578)

    def raw(side, alternate, position, timestamp):
        arm.mem_write(report, bytes(66))
        put(report + 4 * side, (timestamp << 10) | position)
        arm.mem_write(report + 15, bytes((alternate << 7,)))
        archive.call(0x1691C8, accessory, 1, report, 66)

    checks = 0
    for side, alternate in product(range(2), repeat=2):
        def check(label, rate, enabled, counts):
            nonlocal checks
            rows = clock.capture(128)
            actual, actual_enabled, reference, _ = rows[side]
            assert abs(word_float(actual) - rate) < 1e-6, (label, word_float(actual), rate)
            assert actual_enabled == enabled, (label, actual_enabled, enabled)
            assert word_float(reference) == counts, (label, word_float(reference), counts)
            assert rows[1 - side][:3] == (0, 0, 0)
            checks += 1
            print(side, alternate, label, word_float(actual), actual_enabled, word_float(reference))

        now = 100
        clock.reset()
        clock.contact(side, True)
        put(history, -999, -999)
        put(clock.provider + 0x74 + side * 24, 1000)
        scale = (96000 if alternate else 88200) / 555
        samples = []
        last_motion = 1000
        series = (
            (1020, 1000, 0), (1022, 2000, 2), (1, 3000, 3), (1, 4000, 0),
            (1022, 5000, -3), (1019, 6200, -3), (0, 7200, 5), (17, 0x3FFEF0, 17),
            (19, 0x3FFF70, 2), (21, 20, 2), (24, 1500, 3),
        )
        for position, timestamp, counts in series:
            raw(side, alternate, position, timestamp)
            if counts:
                samples = (samples + [scale * counts / (timestamp - last_motion)])[-5:]
                last_motion = timestamp
            check(f"report-{timestamp}", sum(samples) / len(samples) if samples else 0, 1, counts)
        now = 129
        archive.call(0x1483F8, clock.provider, clock.input)
        check("idle-29ms", sum(samples) / 5, 1, 0)
        now = 130
        archive.call(0x1483F8, clock.provider, clock.input)
        check("idle-30ms", 0, 1, 0)
        raw(side, alternate, 26, 2500)
        rate = scale * 2 / 5000
        check("first-motion-after-idle", rate, 1, 2)
        clock.contact(side, False)
        check("normal-release", rate, 0, 0)

        clock.contact(side, True)
        for index in range(1, 6):
            raw(side, alternate, 26 + 40 * index, 2500 + 1000 * index)
            clock.capture(128)
        clock.contact(side, False)
        check("fast-release", scale * 40 / 1000, 1, 0)
        now = 160
        archive.call(0x1483F8, clock.provider, clock.input)
        check("fast-release-after-idle", 0, 0, 0)
    clock.close()
    print(f"{checks} archived S2 MK2 scratch checks passed.")


if __name__ == "__main__":
    main()
