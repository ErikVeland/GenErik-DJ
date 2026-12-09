"""Replay a missing or unreadable TDJ1 transient cache through Beat Fix Apply."""

import json
from itertools import product

from unicorn.arm_const import (
    UC_ARM_REG_D8, UC_ARM_REG_D9, UC_ARM_REG_D10, UC_ARM_REG_D11,
    UC_ARM_REG_D12, UC_ARM_REG_D13, UC_ARM_REG_D14, UC_ARM_REG_D15,
    UC_ARM_REG_FP, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6,
    UC_ARM_REG_R7, UC_ARM_REG_R8, UC_ARM_REG_R9, UC_ARM_REG_SL, UC_ARM_REG_SP,
)

from arm_grid_tap_tempo import TapReplay
from arm_grid_tap_write import ret
from arm_hotcue_launch import arm, get, put, regs, voices


class ColdTapReplay(TapReplay):
    saved_registers = (
        UC_ARM_REG_SP, UC_ARM_REG_FP, UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6,
        UC_ARM_REG_R7, UC_ARM_REG_R8, UC_ARM_REG_R9, UC_ARM_REG_SL,
        UC_ARM_REG_D8, UC_ARM_REG_D9, UC_ARM_REG_D10, UC_ARM_REG_D11,
        UC_ARM_REG_D12, UC_ARM_REG_D13, UC_ARM_REG_D14, UC_ARM_REG_D15,
    )

    def __init__(self, side, problem):
        super().__init__(side)
        self.problem = problem
        self.io = []
        self.caller = {}

    def finish_hooks(self):
        return super().finish_hooks() + (
            0x26EB0, 0x27046, 0x5CFF2C, 0x347E80, 0x5D0AEC, 0x26F68, 0x5CFF3C,
            0x5D020C, 0x5D02AC, 0x5CE3BC, 0x67AF0, 0x2A1672, 0x5AF60, 0x5D021C, 0x5D023C,
        )

    def bridge(self, cpu, address, size, data):
        r0, r1, _, _ = (cpu.reg_read(reg) for reg in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x26E60:
            self.caller = {reg: cpu.reg_read(reg) for reg in self.saved_registers}
            put(r1, 0, 0, 0)
            cpu.mem_write(r1 + 1, b"fixture.events\0")
            return
        if address in (0x26EB0, 0x27046):
            # The isolated archive has no platform stack guard.
            cpu.reg_write(regs[2 if address == 0x26EB0 else 1], voices + 0x3FC)
            return
        if address == 0x26F68:
            put(voices + 0x740, 0)
            put(sp + 0xA0, voices + 0x74C)
            return
        if address == 0x347E80:
            self.io.append("stream")
            put(sp + 0xE8, int(self.problem == "unreadable"))
        elif address == 0x5D0AEC:
            assert bytes(cpu.mem_read(r0, 15)) == b"fixture.events\0"
            assert bytes(cpu.mem_read(r1, 2)) == b"r\0"
            self.io.append("open-read")
            cpu.reg_write(regs[0], 0)
        elif address == 0x5D020C:
            cpu.reg_write(regs[0], voices + 0x760)
        elif address in (0x5D02AC, 0x2A1672):
            self.io.append("file-error" if address == 0x5D02AC else "decode-error")
            # Resume the actual Apply exception handler after platform unwinding.
            for register, value in self.caller.items():
                cpu.reg_write(register, value)
            put(self.caller[UC_ARM_REG_SP] + 0x108, voices + 0x760)
            cpu.reg_write(UC_ARM_REG_PC, 0x5AF0F)
            return
        elif address == 0x5AF60:
            self.io.append("caught")
            return
        elif address not in (0x5CFF2C, 0x5CFF3C, 0x5CE3BC, 0x67AF0, 0x5D021C, 0x5D023C):
            return super().bridge(cpu, address, size, data)
        ret(cpu)


def main():
    rows = []
    for side, problem, case in product((0, 1), ("missing", "unreadable"), (
        ((2.125, 2.625, 3.125, 3.625), (120, 0)),
        ((2, 2.5, 4, 4.5), (72, 73500)),
        ((2, 2.5, 2.5, 3), (180, 29400)),
    )):
        positions, expected = case
        replay = ColdTapReplay(side, problem)
        for position in positions:
            replay.tap(position)
        _, writes = replay.finish()
        expected_io = (["stream", "open-read", "file-error", "caught"] if problem == "missing"
                       else ["stream", "decode-error", "caught"])
        assert replay.io == expected_io, (side, problem, replay.io)
        assert writes == [expected], (side, problem, writes, expected)
        rows.append(dict(side=side, problem=problem, positions=positions, io=replay.io, writes=writes))
    print(json.dumps(rows, indent=2))


if __name__ == "__main__":
    main()
