"""Replay the guide marks that TDJ1 sends to its magnetic grid fit."""

from itertools import product
import json
from struct import pack, unpack

from arm_grid_phase_guides import guide_times
from arm_grid_phase_release import stop
from arm_grid_tap_record import waveform_period
from arm_grid_tap_write import CLOCK_RATE, call, conversions, double_bits, ret, words
from arm_hotcue_launch import arm, put, regs, root, stack
from arm_magnetic_grid_fit import MagneticFit
from unicorn.arm_const import (
    UC_ARM_REG_D8, UC_ARM_REG_D16, UC_ARM_REG_D17, UC_ARM_REG_FP, UC_ARM_REG_R5, UC_ARM_REG_R8, UC_ARM_REG_SL,
)


def guide_marks(left, right, *, pinch):
    engine = root + 0x3000
    buffer = root + 0x4000
    arm.mem_write(root, bytes(0x8000))
    put(engine + 0x7CC, buffer)
    put(engine + 0x3E0, *words(left))
    put(stack + 0xF9C, *words(right))
    put(stack + 0x12E4, *words(left))
    put(stack + 0x2C, engine)
    for register, value in (
        (UC_ARM_REG_SL, stack + 0x11F4), (UC_ARM_REG_R8, engine), (UC_ARM_REG_FP, engine),
        (UC_ARM_REG_R5, CLOCK_RATE), (UC_ARM_REG_D8, double_bits(CLOCK_RATE)),
        (UC_ARM_REG_D16, double_bits(left)), (UC_ARM_REG_D17, double_bits(right)),
    ):
        arm.reg_write(register, value)
    marks = []

    def capture(cpu, _address, _size, _data):
        marks.append(unpack("<f", pack("<I", cpu.reg_read(regs[1])))[0])
        ret(cpu)

    # Enter the phase calculation with a drag long enough to select the fit.
    call(0x585CE if pinch else 0x58162, patches={**conversions, 0x340B84: capture, 0x5AA10: stop})
    assert len(marks) == 4
    return marks


def displayed_guide(center, width, seconds, bpm, *, pinch):
    left, right = guide_times(center, width, seconds * CLOCK_RATE, waveform_period(bpm), pinch=pinch)
    return [center, width, seconds, bpm, pinch, left, right, guide_marks(left, right, pinch=pinch)]


def main():
    guides = [displayed_guide(center, width, seconds, bpm, pinch=pinch)
              for center, width, seconds, bpm, pinch in product(
                  (-4_287_809, 0, 6_675_226, 75_000_000, 79_500_000, 1_199_093_982),
                  (600, 624, 800, 936), (1.2, 2.5, 3.0, 4.91), (40.17, 120, 123.45, 160), (False, True),
              )]
    fixture_guides = [displayed_guide(75_000_000, 800, 3, 120, pinch=False),
                      displayed_guide(79_500_000, 800, 2.5, 120, pinch=True)]
    fitter = MagneticFit()
    saved_origin = 352_800
    fits = []
    for fixture, events in product(fixture_guides, ([], [4.04, 4.41, 5.05, 5.4])):
        marks = fixture[-1]
        result = fitter.fit_records(b"".join(pack("<dff", event, 1, 0) for event in events), marks,
                                    saved_bpm=120, saved_anchor=saved_origin, analysis_bpm=120)
        fits.append({"guide": fixture, "events": events, "commit": result["commit"]})
    print(json.dumps({"guides": guides, "fits": fits}, indent=2))


if __name__ == "__main__":
    main()
