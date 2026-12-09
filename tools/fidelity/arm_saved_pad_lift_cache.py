"""Trace TDJ1 cache reads on a Key Lock saved-loop lift at Loop Out."""

import json

from unicorn import UC_HOOK_CODE, UC_HOOK_MEM_WRITE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, pair, regs
from arm_key_lock_cache import CHUNK_FRAMES
from arm_saved_loop_keylock import LOOP_IN, LOOP_OUT
from arm_saved_pad_lift_mix import SavedPadLift
from compare_key_lock import ArchiveStretch, float_word, word_float


class PadLiftCacheTrace(SavedPadLift):
    def prepare(self, speed, locked, sync, flux, block, launch):
        super().prepare(speed, locked, sync, flux, block, launch)
        self.retirement_frame = None
        self.callbacks = []
        if self.warm_redirect:
            self.cache_block(1, LOOP_IN // CHUNK_FRAMES, speed, 0)

    def lift(self):
        def record(cpu, _address, _size, _unused):
            self.retirement_frame = pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2]))

        hook = arm.hook_add(UC_HOOK_CODE, record, begin=0x18E3B0, end=0x18E3B0)
        try:
            super().lift()
        finally:
            arm.hook_del(hook)

    def render_tail(self, lift, block):
        reads = []
        lookups = []
        cursor_writes = []
        cursor = self.voices[0] + 0xC

        def trace(cpu, address, _size, _unused):
            a, b, c, d = (cpu.reg_read(reg) for reg in regs)
            if address == 0x197DA6:
                reads.append(dict(frame=pair(b, c), count=d))
            elif address == 0x18B4C4:
                _, _, _, rate = get(cpu.reg_read(UC_ARM_REG_SP), 4)
                lookups.append(dict(cache=self.caches.index(a), frame=pair(c, d), rate=word_float(rate)))
            elif address == 0x18D6E4:
                reads[-1]["hit"] = bool(a)
            else:
                lookups[-1]["hit"] = bool(a)

        def cursor_write(cpu, _access, address, size, value, _unused):
            cursor_writes.append(dict(pc=hex(cpu.reg_read(UC_ARM_REG_PC)), offset=address - cursor,
                                      size=size, value=value))

        hooks = [arm.hook_add(UC_HOOK_CODE, trace, begin=address, end=address)
                 for address in (0x197DA6, 0x18B4C4, 0x18D674, 0x18D692, 0x18D6DC, 0x18D6E4)]
        hooks.append(arm.hook_add(UC_HOOK_MEM_WRITE, cursor_write, begin=cursor, end=cursor + 7))
        pcm = []
        try:
            for frame in range(lift, lift + 384, block):
                reads.clear()
                lookups.clear()
                cursor_writes.clear()
                samples = self.render(frame, block, True)
                self.callbacks.append(dict(start=frame, reads=reads.copy(), lookups=lookups.copy(),
                                           cursor=pair(*get(cursor, 2)), cursor_writes=cursor_writes.copy(),
                                           audible=sum(sample != 0 for sample in samples)))
                pcm.extend(samples)
        finally:
            for hook in hooks:
                arm.hook_del(hook)
        return pcm


def check(probe, speed, delay, warmed):
    probe.warm_redirect = warmed
    settings = dict(speed=speed, locked=True, near_out=True)
    probe.take(128, False, delay, False, **settings)
    held = probe.callbacks
    probe.take(128, False, delay, True, **settings)
    retired = probe.callbacks
    assert probe.retirement_frame == retired[0]["start"]
    assert all(block["audible"] == 128 for block in held)
    assert all(read["hit"] for block in held for read in block["reads"])
    assert any(lookup["cache"] == 1 and lookup["hit"] for block in held for lookup in block["lookups"]), held

    wrap = int(LOOP_OUT / word_float(float_word(speed)))
    assert any(read["frame"] < wrap < read["frame"] + 128 for read in held[0]["reads"])
    if speed == 1.25:
        assert any(lookup["cache"] == 1 and lookup["hit"] for block in retired for lookup in block["lookups"]), retired
        assert all(read["hit"] for block in retired for read in block["reads"])
        assert all(read["frame"] > wrap for read in retired[1]["reads"])
        assert [block["audible"] for block in retired] == [128, 127, 0]
    else:
        assert retired[0]["reads"] == [] and retired[0]["cursor"] == LOOP_IN
        assert len(retired[1]["reads"]) == 2
        assert all(read["frame"] == LOOP_IN and read["hit"] == warmed for read in retired[1]["reads"])
        assert any(lookup["cache"] == 1 and lookup["hit"] == warmed for lookup in retired[1]["lookups"])
        assert [block["audible"] for block in retired] == [0, 127 if warmed else 0, 0]
    print(json.dumps(dict(speed=speed, warm_redirect=warmed, held=held, retired=retired)))


def main():
    archive = ArchiveStretch(b"")
    try:
        probe = PadLiftCacheTrace(archive)
        for case in ((1.25, 512, False), (0.8, 510, False), (0.8, 510, True)):
            check(probe, *case)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
