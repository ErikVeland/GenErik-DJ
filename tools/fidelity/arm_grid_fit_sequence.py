"""Replay two Beat Fix commands whose order changes the second route."""

from arm_grid_fit_release import guide_marks
from arm_grid_phase_release import release, route, translate
from arm_grid_tap_record import waveform_period
from arm_magnetic_grid_fit import MagneticFit


def main():
    first_marks = guide_marks(0, 16_666_666, pinch=True)
    left = 60_000_000
    for bpm, expected in ((120, "direct"), (144, "magnetic")):
        right = left + 4 * waveform_period(bpm)
        packet = release(320, 348, 800, 20_000_000, left, left, right)
        assert translate(packet, False) == -700_000
        assert route()[0] == expected
    second_marks = guide_marks(left, right, pinch=False)
    fitter = MagneticFit()
    first = fitter.fit_records(b"", first_marks, saved_bpm=120, saved_anchor=352_800)["commit"]
    assert first == {"bpm": 144, "anchor_ticks": 0}
    second = fitter.fit_records(b"", second_marks, saved_bpm=first["bpm"], saved_anchor=first["anchor_ticks"])["commit"]
    assert second == {"bpm": 144, "anchor_ticks": 36_750}
    print(first, second, "70 ms uses the magnetic route at the fitted tempo")


if __name__ == "__main__":
    main()
