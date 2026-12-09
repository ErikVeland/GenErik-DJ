"""Run the TDJ1 pre-speaker capture path with the next cache block unavailable."""

from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs, stack
from arm_key_lock_cache import CHUNK_FRAMES
from arm_output_buses import OutputBuses
from arm_scratch_release_cache import divide
from compare_key_lock import ArchiveStretch


class RecordingOutput(OutputBuses):
    def __init__(self, archive):
        self.engine = archive.allocate(0x400)
        self.mixer_state = archive.allocate(0x7000)
        self.recorder = archive.allocate(0x80)
        self.cache = archive.allocate(0x31000)
        self.router = archive.allocate(0x20)
        self.archive = archive
        self.missing_blocks = 0
        super().__init__()
        archive.imports.update({0x5D04CC: divide, 0x5D10FC: archive.runtime_noop})
        for address in (0x331A7C, 0x42EE18):
            arm.hook_add(UC_HOOK_CODE, self.skip_notification, begin=address, end=address)

    def skip_notification(self, cpu, address, _size, _data):
        if address == 0x42EE18:
            self.missing_blocks += 1
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def system_call(self, cpu, address, size, data):
        if address == 0x5D04CC:
            return  # ArchiveStretch supplies the integer division import.
        if address == 0x32C02C:
            queue_index = cpu.reg_read(regs[0])
            put(queue_index, get(queue_index)[0] + 1)
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        else:
            super().system_call(cpu, address, size, data)

    def capture(self, cpu, address, size, data):
        if address != 0x1901BE:
            super().capture(cpu, address, size, data)
            return
        left = cpu.reg_read(regs[3])
        right, frames, upper = get(stack, 3)
        assert not upper
        self.recording = tuple(unpack(f"<{frames}i", arm.mem_read(channel, frames * 4)) for channel in (left, right))

    def run(self, frames, room):
        for pointer, size in ((self.mixer_state, 0x7000), (self.recorder, 0x80), (self.cache, 0x31000)):
            arm.mem_write(pointer, bytes(size))
        self.missing_blocks = 0
        self.controls(0.5, 1, 0, reset=True)
        put(self.engine + 0x34, self.mixer_state)
        put(self.router + 8, self.cache)
        put(0x798400, self.router)
        put(self.recorder, 7)
        put(self.recorder + 0xC, 1)
        start = CHUNK_FRAMES - room
        put(self.recorder + 0x20, start, 0)
        put(self.cache + 0x30B94, 1)
        left, right = (self.archive.allocate(CHUNK_FRAMES * 4) for _ in range(2))
        record = self.cache + 0x25000
        put(record, 0, 7, left, right, 0)
        put(record + 0x1C, start, 0, 1)

        untouched = self.render_output(frames)
        put(self.mixer_state + 0x6C18, self.recorder)
        under_pressure = self.render_output(frames)
        assert under_pressure == untouched
        assert self.missing_blocks == 1
        assert get(self.recorder + 0x20, 2) == (start, 0)
        assert get(record + 0x1C, 2) == (CHUNK_FRAMES, 0)
        assert get(self.cache + 0x30C3C)[0] == 1
        for pointer, samples in zip((left, right), self.recording):
            assert get(pointer + start * 4, room) == samples[:room]


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = RecordingOutput(archive)
        for block in (64, 128):
            for room in (1, 17, block - 1):
                replay.run(block, room)
        print("Six archived cache-boundary cases preserved the prefix, master and headphone output.")
    finally:
        archive.accelerate.close()
