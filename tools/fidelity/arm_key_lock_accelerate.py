"""Pass the archived Key Lock renderer's DSP imports to macOS Accelerate."""

import ctypes as C

from arm_hotcue_launch import arm, get, regs
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


FLOATS = C.POINTER(C.c_float)
STRIDE = C.c_long
LENGTH = C.c_ulong


class SplitComplex(C.Structure):
    _fields_ = [("realp", FLOATS), ("imagp", FLOATS)]


def floats(address, length, stride=1, extra=0):
    size = (length - 1) * stride + 1 + extra
    assert length > 0 and 0 < stride <= 2
    return (C.c_float * size).from_buffer_copy(arm.mem_read(address, size * 4))


def split_floats(address, length, stride):
    real, imag = get(address, 2)
    real_data = floats(real, length, stride)
    imag_data = floats(imag, length, stride)
    return SplitComplex(real_data, imag_data), ((real, real_data), (imag, imag_data))


class Accelerate:
    def __init__(self):
        self.lib = C.CDLL("/System/Library/Frameworks/Accelerate.framework/Accelerate")
        split = C.POINTER(SplitComplex)
        self.setups = []
        self.lib.vDSP_create_fftsetup.argtypes = [LENGTH, C.c_int]
        self.lib.vDSP_create_fftsetup.restype = C.c_void_p
        self.lib.vDSP_destroy_fftsetup.argtypes = [C.c_void_p]
        self.lib.vDSP_fft_zrip.argtypes = [C.c_void_p, split, STRIDE, LENGTH, C.c_int]
        self.lib.vDSP_ctoz.argtypes = [FLOATS, STRIDE, split, STRIDE, LENGTH]
        self.lib.vDSP_ztoc.argtypes = [split, STRIDE, FLOATS, STRIDE, LENGTH]
        functions = {
            0x5CE46C: self.create,
            0x5CE47C: self.ctoz,
            0x5CE4BC: self.zrip,
            0x5CE64C: self.ztoc,
        }
        for address, name in (
            (0x5CE55C, "vDSP_vadd"), (0x5CE58C, "vDSP_vdiv"), (0x5CE5CC, "vDSP_vmul"),
        ):
            fn = getattr(self.lib, name)
            fn.argtypes = [FLOATS, STRIDE, FLOATS, STRIDE, FLOATS, STRIDE, LENGTH]
            functions[address] = lambda args, fn=fn: self.binary(fn, args)
        for address, name in ((0x5CE65C, "vDSP_zvabs"), (0x5CE66C, "vDSP_zvphas")):
            fn = getattr(self.lib, name)
            fn.argtypes = [split, STRIDE, FLOATS, STRIDE, LENGTH]
            functions[address] = lambda args, fn=fn: self.complex_to_real(fn, args)
        self.lib.vDSP_vsmul.argtypes = [FLOATS, STRIDE, FLOATS, FLOATS, STRIDE, LENGTH]
        functions[0x5CE60C] = self.scale
        for address, fn in functions.items():
            arm.hook_add(UC_HOOK_CODE, self.invoke, fn, begin=address, end=address)

    @staticmethod
    def invoke(cpu, _address, _size, fn):
        args = [*(cpu.reg_read(reg) for reg in regs), *get(cpu.reg_read(UC_ARM_REG_SP), 3)]
        result = fn(args)
        if result is not None:
            cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def create(self, args):
        setup = self.lib.vDSP_create_fftsetup(*args[:2])
        assert setup
        self.setups.append(setup)
        return len(self.setups)

    def close(self):
        for setup in self.setups:
            self.lib.vDSP_destroy_fftsetup(setup)
        self.setups.clear()

    def zrip(self, args):
        handle, split, stride, power, direction = args[:5]
        data, channels = split_floats(split, 1 << (power - 1), stride)
        self.lib.vDSP_fft_zrip(self.setups[handle - 1], C.byref(data), stride, power, direction)
        for address, samples in channels:
            arm.mem_write(address, bytes(samples))

    def ctoz(self, args):
        source, step, split, stride, length = args[:5]
        data, channels = split_floats(split, length, stride)
        self.lib.vDSP_ctoz(floats(source, length, step, extra=1), step, C.byref(data), stride, length)
        for address, samples in channels:
            arm.mem_write(address, bytes(samples))

    def ztoc(self, args):
        split, step, output, stride, length = args[:5]
        data, _ = split_floats(split, length, step)
        samples = floats(output, length, stride, extra=1)
        self.lib.vDSP_ztoc(C.byref(data), step, samples, stride, length)
        arm.mem_write(output, bytes(samples))

    @staticmethod
    def binary(fn, args):
        a, step_a, b, step_b, output, stride, length = args
        samples = floats(output, length, stride)
        fn(floats(a, length, step_a), step_a, floats(b, length, step_b), step_b, samples, stride, length)
        arm.mem_write(output, bytes(samples))

    @staticmethod
    def complex_to_real(fn, args):
        split, step, output, stride, length = args[:5]
        data, _ = split_floats(split, length, step)
        samples = floats(output, length, stride)
        fn(C.byref(data), step, samples, stride, length)
        arm.mem_write(output, bytes(samples))

    def scale(self, args):
        source, step, scalar, output, stride, length = args[:6]
        samples = floats(output, length, stride)
        self.lib.vDSP_vsmul(floats(source, length, step), step, floats(scalar, 1), samples, stride, length)
        arm.mem_write(output, bytes(samples))
