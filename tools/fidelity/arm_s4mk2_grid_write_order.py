"""Verify sequential S4 phase writes against the archived origin writer."""

from arm_grid_tap_record import write_record


if __name__ == "__main__":
    for first, residual, expected_first, expected_final in (
        (106666, -3333, 88670, 88655),
        (-106666, -6666, 87730, 87701),
        (120000, 6666, 88729, 88758),
        (-113333, -3333, 87700, 87685),
    ):
        origin = write_record(120, 88200, -1, first)
        final = write_record(120, 88200, origin, residual)
        combined = write_record(120, 88200, -1, first + residual)
        assert (origin, final) == (expected_first, expected_final), (first, residual, origin, final)
        assert final != combined, (first, residual, final, combined)
        print(first, residual, origin, final, combined)
    print("4 two-write cases preserved the intermediate 44.1 kHz record.")
