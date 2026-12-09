"""Replay two TDJ1 playing Hotcue presses and releases on one clock."""

from itertools import product
import json
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_dual_key_lock_seek import DualKeyLockSeek
from arm_hotcue_launch import arm, get, message, put, regs
from arm_playing_hotcue_keylock import HotcueMix
from arm_scratch_release_cache import CLOCK, words
from compare_key_lock import ArchiveStretch, RATE


class DualKeyLockHotcue(DualKeyLockSeek):
    def __init__(self, archive):
        super().__init__(archive)
        self.bridges[0x32D996] = HotcueMix.pad_slot

    def message_input(self, cpu, address, size, data):
        if address == 0x32DBF6 and get(message)[0] in (0xA4, 0xA6):
            cpu.reg_write(regs[0], 0)
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
            return
        super().message_input(cpu, address, size, data)

    def seek(self, index, event):
        allocate = self.archive.allocate
        player, controller, slot, cue = (allocate(size) for size in (0x400, 0x400, 0x10, 0x80))
        timing, reply = allocate(0x10), allocate(0x100)
        put(player, 0x7A2B70, CLOCK, index + 1, index + 1)
        put(slot, self.voices[index], cue)
        put(player + 0x30, slot, slot + 4)
        put(player + 0x54, slot + 4, slot + 8)
        put(cue + 0x14, *words((3 + index) * 10_000_000))
        put(controller, player, 0, 1)
        put(controller + 0xD8, -1)
        arm.mem_write(player + 0xBC, b"\1")
        arm.mem_write(player + 0x14, b"\1")
        put(timing, CLOCK)
        self.archive.call(0x1737C8, timing + 4, CLOCK, *words(event))
        put(message, 0xA4, 0)
        self.archive.call(0x34780, controller, message, timing, reply)
        assert get(controller + 0xD8)[0] == 0
        self.pads.append((controller, timing, reply))

    def press_and_release(self, tempo, block, reverse):
        self.pads = []
        result = self.seek_both(tempo, block, reverse)
        expected = []
        for index in result["order"]:
            cue = (3 + index) * RATE
            expected.extend(((cue - 255, 1, 3), (cue, 1, 5)))
        assert [request[1:] for request in result["cache_requests"]] == expected
        requests = self.requests[:]
        for controller, timing, reply in self.pads:
            put(message, 0xA6, 0)
            self.archive.call(0x34780, controller, message, timing, reply)
            assert get(controller + 0xD8)[0] == 0xFFFFFFFF
        assert self.requests == requests
        assert all(arm.mem_read(voice + 0x168, 1) == b"\1" for voice in self.voices)
        return dict(result, releases=2)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = DualKeyLockHotcue(archive)
        for inputs in product((96, 150), (64, 128, 512), (False, True)):
            print(json.dumps(replay.press_and_release(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
