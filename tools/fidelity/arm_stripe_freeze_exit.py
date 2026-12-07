"""Replay Freeze exit while a slice is held after a stopped stripe park."""

from itertools import product

from arm_held_stripe_freeze import HeldStripeFreeze
from arm_hotcue_launch import arm, beat, deck, get, pair, put, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, clock, controller, replay, time_per_beat
from arm_superslicer_row_ownership import initialize_modes


class StripeFreezeExit(HeldStripeFreeze):
    def __init__(self, anchor, interval, promote, flux, stripe_lifts_after_exit):
        super().__init__(anchor, interval, True, promote)
        self.flux = flux
        self.stripe_lifts_after_exit = stripe_lifts_after_exit

    def play(self):
        put(root + 0xA98, *get(self.master, 12))
        call(0x4CED8, root, 1, 0, 0)

    def lift_stripe(self):
        self.target -= 2 * time_per_beat
        self.send(0x9C)

    def check(self, mode, _events):
        assert mode == 1
        parked = pair(*get(deck + 0x44, 2))
        assert parked == self.target
        # The source-position adapter must reflect the cue that the stripe parked.
        self.position = parked
        self.send(0x9D)
        assert get(controller + 8)[0] == 6
        self.touch_index = 0
        self.touch_event(0xA9)
        assert self.snapshot() == (0, (0, 1))
        assert len(self.preview_requests) == 1 and self.preview_requests[0][0] == clock
        if self.promote:
            self.play()
        if not self.stripe_lifts_after_exit:
            self.lift_stripe()

        self.send(0x9D)
        assert get(controller + 8)[0] == 1
        actions = [0x1818F8] if self.promote else [0x17A906]
        if self.promote and self.flux:
            actions.append(0x180558)
        assert self.voice_actions == actions
        assert self.snapshot() == (0, (int(self.promote), 0))
        assert arm.mem_read(voice + 0x4C, 1)[0] == int(self.promote)
        if not self.promote:
            assert pair(*get(deck + 0x44, 2)) == parked

        transport = self.transport_state()
        if self.stripe_lifts_after_exit:
            self.lift_stripe()
        self.touch_event(0xAA)
        assert self.transport_state() == transport
        assert self.voice_actions == actions and len(self.preview_requests) == 1
        if not self.promote:
            self.play()
            assert self.snapshot() == (0, (1, 0))
            assert len(self.preview_requests) == 2


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product((0, time_per_beat // 2), (beat // 2, 5 * beat // 8), (False, True),
                         (False, True), (False, True)))
    for anchor, interval, promote, flux, stripe_lifts_after_exit in cases:
        replay(1, False, False, flux, False, 0, 0, seek, length, 0xAA, restored_cue=record,
               clock_probe=StripeFreezeExit(anchor, interval, promote, flux, stripe_lifts_after_exit), press=0x9B)
    print(f"{len(cases)} archived Freeze exit and old-contact lift cases passed.")
