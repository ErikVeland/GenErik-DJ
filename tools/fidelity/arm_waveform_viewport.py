"""Measure the detail waveform geometry before TDJ1 submits it to OpenGL."""

import hashlib
import json
import math
import struct
import sys
from pathlib import Path

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R5

from arm_waveform_reducer import AMPLITUDE, FRAMES, REFERENCE_SHA256, REGISTERS, WaveformReducer


WIDTH = 256
HEIGHT = 256
STATE = 0x920000
SOURCE = 0x921000
HEAP = 0xA00000
VERTICES = 0xA80000
VERTEX = struct.Struct("<ff16x")
SOURCE_FRAMES_PER_BLOCK = 2048
BYTES_PER_BLOCK = 512
DRAW_ELEMENTS = 0x5CD5C0
SELECT_LEVEL = 0x3127D6
NO_OPS = (0x3117DA, 0x5CEBDC, 0x5D01CC, 0x5D028C, 0x5D045C, 0x5D047C)


class DetailViewport(WaveformReducer):
    def __init__(self, archive):
        super().__init__(archive)
        self.cpu.mem_map(0x800000, 0x20000)
        self.cpu.mem_map(STATE, 0x200000)
        self.store_words(0x798020, STATE + 0x100)
        system_calls = (0x5CEAEC, 0x5D01EC, 0x5D027C, 0x5D0A9C, 0x5D0E0C)
        boundaries = (0x311718, 0x314296, DRAW_ELEMENTS, SELECT_LEVEL)
        for address in NO_OPS + system_calls + boundaries:
            self.cpu.hook_add(UC_HOOK_CODE, self.viewport_call, begin=address, end=address)

    def store_words(self, address, *words):
        self.cpu.mem_write(address, struct.pack(f"<{len(words)}I", *words))

    def viewport_call(self, cpu, address, _size, _data):
        if address == SELECT_LEVEL:
            self.selected_levels.append(cpu.reg_read(UC_ARM_REG_R5))
            return
        first, second = (cpu.reg_read(register) for register in REGISTERS[:2])
        results = ()
        if address == DRAW_ELEMENTS:
            assert second % 8 == 0
            # Each pair of triangles adds four 24-byte vertices and eight indices.
            length = (second + 8) // 8 * 4 * VERTEX.size
            mesh = list(VERTEX.iter_unpack(cpu.mem_read(VERTICES, length)))
            self.meshes.append(mesh)
        elif address == 0x311718:  # The stream fixture supplies the prepared blocks.
            results = (1,)
        elif address == 0x314296:  # Allocate a single visible range in the fixture.
            assert cpu.mem_read(first, 12) == bytes(12)
            cpu.mem_write(HEAP, bytes(cpu.mem_read(second, 12)))
            self.store_words(first, HEAP, HEAP + 12, HEAP + 12)
        elif address == 0x5CEAEC:
            assert first == 0xBA2  # GL_VIEWPORT
            self.store_words(second, 0, 0, WIDTH, HEIGHT)
        elif address == 0x5D01EC:
            assert 0 < first < 4096
            results = (self.next_allocation,)
            cpu.mem_write(self.next_allocation, bytes(first))
            self.next_allocation += (first + 15) & ~15
            assert self.next_allocation < VERTICES
        elif address == 0x5D027C:
            results = (1,)
        elif address == 0x5D0A9C:
            operand, = struct.unpack("<f", struct.pack("<I", first))
            results = struct.unpack("<I", struct.pack("<f", math.floor(operand)))
        elif address == 0x5D0E0C:
            operand, = struct.unpack("<d", struct.pack("<II", first, second))
            results = struct.unpack("<II", struct.pack("<d", math.log(operand)))

        for register, value in zip(REGISTERS, results):
            cpu.reg_write(register, value)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def project(self, left, frames_per_pixel, stream):
        span = WIDTH * frames_per_pixel
        assert SOURCE + len(stream) < HEAP
        self.cpu.mem_write(SOURCE, stream)
        self.store_words(STATE + 0x3C, SOURCE, SOURCE + len(stream), SOURCE + len(stream))
        end = VERTICES + WIDTH * 8 * VERTEX.size
        self.store_words(STATE + 0x60, VERTICES, end, end)
        self.selected_levels, self.meshes = [], []
        self.next_allocation = HEAP + 16
        assert self.call(0x3126F0, (STATE, left, left + span, 0)) == 1
        assert len(self.selected_levels) == 1 and len(self.meshes) == 3
        level, = self.selected_levels
        assert level == max(0, min(5, (frames_per_pixel // 32).bit_length() - 1))
        assert all(len(mesh) == 4 * (WIDTH // 2 + 2) for mesh in self.meshes)
        return level, self.meshes

    def project_impulse(self, left, frames_per_pixel, frame):
        span = WIDTH * frames_per_pixel
        first_block = left // SOURCE_FRAMES_PER_BLOCK
        block, offset = divmod(frame, SOURCE_FRAMES_PER_BLOCK)
        signal = [0.0] * FRAMES
        signal[offset] = AMPLITUDE
        records = self.reduce(signal)
        before = bytes((block - first_block) * BYTES_PER_BLOCK)
        reduced = b"".join(struct.pack("<4h", *record) for record in records)
        after = bytes((span // SOURCE_FRAMES_PER_BLOCK + 4) * BYTES_PER_BLOCK)
        stream = before + reduced + after
        level, meshes = self.project(left, frames_per_pixel, stream)
        peak_x, peak_y = max(meshes[2], key=lambda vertex: vertex[1])
        assert 0 < peak_x < 1 and peak_y > 1 / HEIGHT
        return level, (peak_x * span - (frame - left)) / frames_per_pixel


def main():
    archive = Path(sys.argv[1]).read_bytes()
    assert hashlib.sha256(archive).hexdigest() == REFERENCE_SHA256
    viewport = DetailViewport(archive)
    cases = []
    for frames_per_pixel in (8, 16, 32, 48, 63, 64, 127, 128, 255, 256, 511, 512, 1023, 1024):
        for left in (0, 63, 1023, 2049):
            for offset in (0, 31, 63):
                frame = left + WIDTH * frames_per_pixel // 2 + offset
                level, peak_offset = viewport.project_impulse(left, frames_per_pixel, frame)
                cases.append({"frames_per_raster_pixel": frames_per_pixel, "left_frame": left,
                              "impulse_frame": frame, "selected_frames_per_bin": 64 << level,
                              "high_crest_offset_raster_pixels": peak_offset})
    print(json.dumps({"reference_sha256": REFERENCE_SHA256, "tile_width": WIDTH, "cases": cases}, indent=2))


if __name__ == "__main__":
    main()
