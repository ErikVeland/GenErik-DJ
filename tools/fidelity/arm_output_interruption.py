"""Replay the archived RemoteIO interruption decision on the ARMv7 app."""
from itertools import product
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP,
)


def interruption(archive, event, options, active, running, activation):
    arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
    arm.mem_map(0, 0x800000)
    arm.mem_write(0, archive[:0x800000])
    arm.mem_map(0x900000, 0x10000)
    listener, driver, engine, device = 0x900000, 0x900100, 0x900200, 0x901000
    notification, dictionary, number, type_key = 0x906000, 0x906100, 0x906200, 0x906300
    session, guard, stop, stack = 0x906400, 0x906500, 0x907000, 0x90F000

    def put(address, value):
        arm.mem_write(address, pack("<I", value))

    def get(address):
        return unpack("<I", arm.mem_read(address, 4))[0]

    # Use the listener’s inline callable and the archived engine and device vtables.
    put(listener + 0x38, 0x7A64C8)
    put(listener + 0x3C, driver)
    put(listener + 0x48, listener + 0x38)
    put(driver + 4, engine)
    put(engine, 0x7A2988)
    put(engine + 0x21C, device)
    arm.mem_write(engine + 0x1E0, bytes([active]))
    put(device, 0x7A6388)
    arm.mem_write(device + 0x4218, bytes([1, running]))
    put(device + 0x4208, 17)
    put(device + 0x4228, 1)
    put(device + 0x422C, 1)
    put(0x79886C, type_key)
    put(type_key, type_key)
    put(0x798020, guard)
    put(0x79800C, guard)
    put(dictionary, event if event is not None else 0xFFFFFFFF)
    put(dictionary + 4, options)

    actions = []
    finished = False

    def hook(vm, address, size, _):
        nonlocal finished
        r0, r1, r2, r3 = (vm.reg_read(reg) for reg in (
            UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3
        ))
        if address in (stop, 0x16E24C):
            # Record a thrown start error before the platform runtime unwinds.
            if address != stop:
                actions.append("start-error")
            finished = True
            vm.emu_stop()
            return
        if address == 0x5CF1DC:
            selector = archive[r1:archive.index(b"\0", r1)].decode()
            if selector == "userInfo":
                assert r0 == notification
                result = dictionary
            elif selector == "objectForKey:":
                assert (r0, r2) == (dictionary, type_key), (hex(r0), hex(r2))
                result = 0 if get(dictionary) == 0xFFFFFFFF else number
            elif selector == "unsignedIntegerValue":
                assert r0 == number
                result = get(dictionary)
            elif selector == "sharedInstance":
                result = session
            elif selector == "setActive:error:":
                assert (r0, r2, r3) == (session, 1, 0)
                actions.append("activate")
                result = int(activation)
            else:
                raise AssertionError(selector)
        elif address == 0x5CE22C:
            assert r0 == 17
            actions.append("start")
            result = 0
        elif address == 0x299850:
            # The output unit is already configured in this fixture.
            assert r0 == device
            result = 1
        elif address in (0x16E2D8, 0x298BCC):
            # Skip allocation and hardware-specific output reconfiguration.
            result = 0
        elif address in (0x5CFD4C, 0x5CFD5C, 0x5D045C, 0x5D047C, 0x29AEB4):
            result = 0
        else:
            return
        vm.reg_write(UC_ARM_REG_R0, result)
        vm.reg_write(UC_ARM_REG_PC, vm.reg_read(UC_ARM_REG_LR))

    arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
    arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
    arm.reg_write(UC_ARM_REG_R0, listener)
    arm.reg_write(UC_ARM_REG_R2, notification)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, stop | 1)
    arm.hook_add(UC_HOOK_CODE, hook)
    try:
        arm.emu_start(0x297BAD, stop + 2, count=3000)
    except Exception as error:
        raise RuntimeError(f"Archived PC 0x{arm.reg_read(UC_ARM_REG_PC):x}") from error
    assert finished, hex(arm.reg_read(UC_ARM_REG_PC))
    return actions, bool(arm.mem_read(device + 0x4219, 1)[0])


def main():
    archive = Path(sys.argv[1]).read_bytes()
    print("event,options,engine_active,unit_running,activation_allowed,actions,unit_running_after")
    for event, options, active, running, activation in product(
        (None, 0, 1, 2), (0, 1), (False, True), (False, True), (False, True)
    ):
        actions, running_after = interruption(archive, event, options, active, running, activation)
        expected = [] if event != 0 or not active or running else ["activate"]
        if expected:
            expected.append("start" if activation else "start-error")
        assert actions == expected, (event, options, active, running, activation, actions)
        assert running_after == (running or "start" in actions)
        print(f"{event},{options},{int(active)},{int(running)},{int(activation)},"
              f"{'+'.join(actions) or 'none'},{int(running_after)}")


if __name__ == "__main__":
    main()
