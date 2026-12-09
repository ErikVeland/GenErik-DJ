"""Read the maximum frames passed by the archived Audio Unit setup."""
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_FP, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, put, regs, root, stack


unit = root + 0x100
owner = root + 0x200
put(owner, unit)
settings = []


def audio_unit_set_property(cpu, _address, _size, _user_data):
    handle, property_id, scope, element = (cpu.reg_read(register) for register in regs)
    pointer, size = get(cpu.reg_read(UC_ARM_REG_SP), 2)
    assert (handle, property_id, scope, element, size) == (unit, 14, 0, 0, 4)
    settings.append(get(pointer)[0])
    cpu.reg_write(regs[0], 0)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


hook = arm.hook_add(UC_HOOK_CODE, audio_unit_set_property, begin=0x5CE2CC, end=0x5CE2CC)
try:
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_R5, owner)
    put(stack + 0xB8, 0)
    arm.emu_start(0x2A6844 | 1, 0x2A6862, count=100)
    assert arm.reg_read(UC_ARM_REG_PC) == 0x2A6862

    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_FP, owner)
    arm.reg_write(UC_ARM_REG_R4, 0)
    arm.emu_start(0x2A69FC | 1, 0x2A6A1A, count=100)
    assert arm.reg_read(UC_ARM_REG_PC) == 0x2A6A1A
    assert settings == [4096, 4096], settings
    print("Both archived Audio Unit setup paths request a maximum of 4,096 frames per slice.")
finally:
    arm.hook_del(hook)
