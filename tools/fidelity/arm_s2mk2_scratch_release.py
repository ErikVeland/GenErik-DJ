"""Check S2 MK2 scratch release hysteresis at the TDJ1 mixer."""

from itertools import product
from math import isclose

from unicorn import UC_HOOK_CODE

from arm_hotcue_controller_clock import ControllerClock
from arm_hotcue_launch import arm, put
from arm_scratch_release_cache import double_words
from compare_key_lock import ArchiveStretch, float_word, word_float


def main():
    archive = ArchiveStretch(b"")
    clock = ControllerClock(archive)
    clock.bridges[0x5CD3C8] = archive.clear
    clock.hooks.append(arm.hook_add(UC_HOOK_CODE, clock.bridge, begin=0x5CD3C8, end=0x5CD3C8))
    now = 100
    clock.bridges[0x331898] = lambda *_: double_words(now)
    checks = 0

    for side, alternate, direction in product(range(2), range(2), (-1, 1)):
        scale = (96000 if alternate else 88200) / 555
        provider_side = clock.provider + side * 24

        def check(label, expected_rate, expected_active, expected_counts=0, expected_mode=None):
            nonlocal checks
            rows = clock.capture(128)
            rate, active, counts, _ = rows[side]
            rate, counts = word_float(rate), word_float(counts)
            assert isclose(rate, expected_rate, abs_tol=1e-6), (label, rate, expected_rate)
            assert active == expected_active, (label, active, expected_active)
            assert counts == expected_counts, (label, counts, expected_counts)
            assert rows[1 - side][:3] == (0, 0, 0)
            mode = tuple(arm.mem_read(provider_side + 0x4A, 2))
            if expected_mode is not None:
                assert mode == expected_mode, (label, mode, expected_mode)
            checks += 1
            print(side, alternate, direction, label, rate, active, counts, mode)

        def motion(timer, counts):
            put(clock.input, 0, timer, counts, alternate)
            archive.call(0x15C44A, clock.host, side, clock.input)

        def spin():
            clock.reset()
            clock.contact(side, True)
            for index in range(1, 6):
                motion(1000 * index, direction * 40)
            check("held-fast", direction * scale * 40 / 1000, 1, direction * 200)
            clock.contact(side, False)
            check("lift-fast", direction * scale * 40 / 1000, 1)

        now = 100
        spin()
        now = 120
        motion(6000, direction * -60)
        check("reverse-still-fast", direction * scale * 20 / 1000, 1, direction * -60)
        now = 149
        archive.call(0x1483F8, clock.provider, clock.input)
        check("extended-idle-29", direction * scale * 20 / 1000, 1)
        now = 150
        archive.call(0x1483F8, clock.provider, clock.input)
        check("extended-idle-30", 0, 0)

        now = 100
        spin()
        motion(6000, direction * -60)
        check("first-reverse", direction * scale * 20 / 1000, 1, direction * -60)
        motion(7000, direction * -60)
        check("second-reverse", 0, 1, direction * -60, (0, 1))
        motion(8000, direction * 100)
        check("rim-post-scratch-mode", direction * scale * 12 / 1000, 1, direction * 100, (0, 1))
        clock.contact(side, True)
        check("recontact-before-idle", direction * scale * 12 / 1000, 1, expected_mode=(1, 1))
        now = 130
        archive.call(0x1483F8, clock.provider, clock.input)
        check("recontact-idle", 0, 1, expected_mode=(1, 1))
        clock.contact(side, False)
        check("recontact-release-after-idle", 0, 0, expected_mode=(0, 0))

        for rate in (3, 3.0001):
            clock.reset()
            clock.contact(side, True)
            motion(1000, direction * 40)
            clock.capture(128)
            put(provider_side + 0x40, float_word(direction * rate))
            clock.contact(side, False)
            retains_tail = int(rate > 3)
            check(f"lift-threshold-{rate}", direction * rate, retains_tail, expected_mode=(retains_tail, 0))

        for rate in (1, 1.0001):
            spin()
            put(clock.input, float_word(direction * rate))
            archive.call(0x148344, clock.provider, side, clock.input)
            tail_mode = (int(rate > 1), int(rate <= 1))
            check(f"tail-threshold-{rate}", direction * rate, 1, expected_mode=tail_mode)
    clock.close()
    print(f"{checks} archived S2 MK2 release checks passed.")


if __name__ == "__main__":
    main()
