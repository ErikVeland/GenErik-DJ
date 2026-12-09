"""Replay combined original Z1 reports through both TDJ1 stream readers."""
from struct import pack
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, put, regs
from compare_key_lock import ArchiveStretch


def replay(archive):
    accessory, analogue, buttons, source, sink, input_vtable, sink_vtable, axis, edge = (
        archive.allocate(0x400) for _ in range(9)
    )
    put(accessory, input_vtable)
    put(accessory + 0x38, sink)
    put(accessory + 0x44, buttons, 5)
    put(accessory + 0x5C, analogue, analogue + 14 * 28)
    put(input_vtable + 0x58, 0x16AC25)
    put(sink, sink_vtable)
    put(sink_vtable + 8, edge | 1)
    put(sink_vtable + 0x10, axis | 1)
    trace = []

    def capture(cpu, address, _size, _context):
        _, channel, value = (cpu.reg_read(register) for register in regs[:3])
        trace.append(("edge" if address == edge else "axis", channel, value))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address) for address in (axis, edge)]

    def reset(legacy):
        arm.mem_write(accessory + 0x8C, bytes((legacy,)))
        put(buttons, 0)
        for index in range(14):
            put(analogue + 28 * index, 16, 4080, 2048, int(index in (0, 5, 11, 12, 13)), -999, 0, 0)
        trace.clear()

    try:
        for legacy in (True, False):
            header = bytes.fromhex("33 c3 01" if legacy else "33 c3 00 1e 00 01")
            packets = [
                header + pack("<14HB", *([2048] * 13), 200 + step * 138,
                              16 if step in (5, 21) else 1 if step == 10 else 0)
                for step in range(1, 29)
            ]
            reset(legacy)
            for packet in packets:
                arm.mem_write(source, packet)
                archive.call(0x16ABAC, accessory, source, len(packet))
                assert arm.reg_read(regs[0]) == 1
            serial = list(trace)
            assert len([item for item in serial if item[:2] == ("axis", 13)]) == 28
            assert [item[1:] for item in serial if item[0] == "edge"] == [
                (4, 1), (4, 0), (0, 1), (0, 0), (4, 1), (4, 0)
            ]

            reset(legacy)
            combined = b"".join(packets)
            arm.mem_write(source, combined)
            archive.call(0x16ABAC, accessory, source, len(combined))
            assert arm.reg_read(regs[0]) == 1
            if legacy:
                assert trace == serial
                print("Legacy framing preserved all 28 crossfader positions and six button edges in order.")
            else:
                # The newer wrapper repeats its initial packet when one buffer contains several packets.
                assert trace == serial[:14]
                print("Length-prefixed framing preserved serial delivery. A combined buffer repeated the first report.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    ref = ArchiveStretch(b"")
    try:
        replay(ref)
    finally:
        ref.accelerate.close()
