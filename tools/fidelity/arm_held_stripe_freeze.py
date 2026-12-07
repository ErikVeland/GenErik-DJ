"""Replay a held stopped stripe cue into Freeze, audition, Play and release."""

from itertools import product

from arm_freeze_load_geometry import nearest_tick
from arm_hotcue_launch import beat, get, put, root
from arm_manual_freeze_entry import ManualFreeze
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, clock, controller, replay, time_per_beat
from arm_superslicer_row_ownership import initialize_modes


class HeldStripeFreeze(ManualFreeze):
    def __init__(self, anchor, interval, touch_first, promote):
        super().__init__(False, "held", anchor, interval)
        self.touch_first = touch_first
        self.promote = promote

    def check(self, mode, _events):
        assert mode == 1
        selected = self.target
        origin = nearest_tick(round((selected - self.anchor) * beat / time_per_beat), self.interval)
        parked = self.transport_state()
        self.send(0x9D)
        assert get(controller + 8)[0] == 6
        self.check_output(origin, self.interval, True)
        assert self.transport_state() == parked
        self.touch_index = 0
        if self.touch_first:
            self.touch_event(0xA9)
        before_lift = self.transport_state()
        audible = self.snapshot()
        count = len(self.preview_requests)
        self.target -= 2 * time_per_beat
        self.send(0x9C)
        assert get(controller + 8)[0] == 6
        assert self.transport_state() == before_lift
        assert self.snapshot() == audible
        assert not self.bounds and not self.regions and len(self.preview_requests) == count
        if not self.touch_first:
            self.touch_event(0xA9)
        assert self.preview_requests == [(clock, origin)]
        assert self.snapshot() == (0, (0, 1))
        if self.promote:
            put(root + 0xA98, *get(self.master, 12))
            call(0x4CED8, root, 1, 0, 0)
            assert self.snapshot() == (0, (1, 0))
        self.touch_event(0xAA)
        assert self.snapshot() == (0, (int(self.promote), 0))
        assert self.preview_requests == [(clock, origin)]



if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product((0, time_per_beat // 2), (beat // 2, 5 * beat // 8), (False, True), (False, True)))
    for anchor, interval, touch_first, promote in cases:
        replay(1, False, False, False, False, 0, 0, seek, length, 0xAA, restored_cue=record,
               clock_probe=HeldStripeFreeze(anchor, interval, touch_first, promote), press=0x9B)
    print(f"{len(cases)} archived held stripe Freeze and old-contact lift cases passed.")
