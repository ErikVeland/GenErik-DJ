"""Replay TDJ1 Beat Fix Apply through the tempo writer and shared clock."""

import json
from itertools import product
from struct import pack, unpack

from unicorn.arm_const import UC_ARM_REG_SP

from arm_grid_tap_tempo import TapReplay, single, word
from arm_grid_tap_write import call, conversions, ret, words
from arm_hotcue_launch import arm, deck, get, pair, peer, put, regs, root, sentinel, voice


class TapWriterReplay(TapReplay):
    def __init__(self, side, playing, companion, old_bpm, master_bpm, loop=False):
        super().__init__(side)
        self.selected = (deck, peer)[side]
        self.companion = (deck, peer)[1 - side]
        self.playing = {self.selected: playing, self.companion: companion != "stopped"}
        self.old_bpm = old_bpm
        self.routes = []
        self.rate_updates = []
        self.voice_calls = []
        self.parked_time = None
        self.clock = root + 0xA98
        self.update_tick = 5 * 4096 + 512
        self.voice_tick = 7 * 4096 + 512
        self.source_time = 21_250_000
        self.output_frame = 88_200
        put(root + 0x34, *words(self.output_frame))
        put(root + 0x804, *words(self.update_tick))
        put(self.clock, *words(86_000), *words(5 * 4096), word(master_bpm))
        put(voice + 0xBC, 3 + side, 5, word(120), word(old_bpm), *words(0), *words(1_024))
        put(voice + 0x160, *words(round(1024 * 10_000_000 / 44_100)))
        arm.mem_write(voice + 0x118, bytes((1,)))
        arm.mem_write(voice + 0x4C, bytes((playing,)))
        for index, address in enumerate((deck, peer)):
            put(address + 0x20C, (sentinel + 0x10) | 1)
            put(address + 0x3C, *words(4 * 4096))
            put(address + 0x44, *words(self.source_time + index * 1_000_000))
            synced = address == self.selected or companion != "unsynced"
            arm.mem_write(address + 0x14, bytes((synced, loop and address == self.selected)))
            put(address + 0x1C, *words(6 * 4096), *words(10 * 4096))

    def finish_hooks(self):
        hooks = tuple(address for address in super().finish_hooks() if address not in (
            0x33164A, 0x3316A2, 0x5BE8C,
        ))
        return hooks + (
            sentinel + 0x10, 0x40A58, 0x32BFCC, 0x1865F6, 0x17F468, 0x1820C8,
            0x17E948, 0x17ECD0, 0x17FDE0, 0x17FE44, 0x43D78, 0x490B0, 0x40B68,
            0x614AE, 0x60AE8, 0x1C5F16, 0x3B2290, 0x5D055C, 0x5D01EC, 0x60890, 0x244E0,
            0x175C18, 0x17B118, 0x18E3B0, 0x176450, 0x176B7E, 0x17C8B8, 0x176CD0, 0x17BDD0,
            0x18F638, 0x5D05CC,
        )

    def bridge(self, cpu, address, size, data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x5BE8C:
            return
        if address == sentinel + 0x10:
            cpu.reg_write(regs[0], int(self.playing[r0]))
        elif address == 0x40A58:
            assert r0 == root
            cpu.reg_write(regs[0], 1)
        elif address in (0x32BFCC, 0x18F638):
            cpu.reg_write(regs[0], 0)
        elif address == 0x1865F6:
            cpu.reg_write(regs[0], int(self.playing[r0]))
        elif address == 0x181A1C:
            put(r0, 3 + (0 if r1 == deck else 1), 5)
        elif address == 0x1CA1C0:
            assert r0 == root + 0x6D8
            put(r3, r1, r2, word(120), word(self.old_bpm), *words(0), *words(1_024))
            cpu.reg_write(regs[0], 1)
        elif address == 0x1C5F16:
            assert r0 == root + 0x6D8 and r2 == 1
            self.writes.append((single(get(r1 + 0xC)[0]), pair(*get(r1 + 0x18, 2))))
        elif address == 0x1820C8:
            assert r0 == self.selected and r2 == self.clock
            tick_high, metadata = get(sp, 2)
            self.routes.append(dict(route="clock", deck=get(r0 + 8)[0], tick=pair(r3, tick_high),
                                    bpm=single(get(metadata + 0xC)[0]),
                                    old_clock=single(get(r1 + 0x10)[0]), clock=single(get(r2 + 0x10)[0])))
            return
        elif address == 0x175C18:
            assert r0 == voice
            self.voice_calls.append("grid")
            return
        elif address == 0x176450:
            assert r0 == voice
            put(r3, *words(self.voice_tick))
            self.voice_calls.append("read-position")
        elif address == 0x176CD0:
            assert r0 == voice and r1 == self.clock
            self.voice_calls.append("schedule")
        elif address == 0x17BDD0:
            self.voice_calls.append("parked")
            self.parked_time = pair(*get(r2, 2))
        elif address == 0x17B118:
            self.voice_calls.append("update-old-voice")
        elif address in (0x17E948, 0x17ECD0):
            assert r2 == self.clock
            same_track = get(r1, 2) == (3 + (0 if r0 == deck else 1), 5)
            self.routes.append(dict(route="tempo" if address == 0x17E948 else "phase", deck=get(r0 + 8)[0],
                                    tick=pair(r3, get(sp)[0]), same_track=same_track,
                                    bpm=single(get(r1 + 0xC)[0]), clock=single(get(r2 + 0x10)[0])))
        elif address == 0x17FDE0:
            self.rate_updates.append((get(r0 + 8)[0], single(get(r1)[0])))
        elif address == 0x5D055C:
            cpu.reg_write(regs[0], word(pair(r0, r1)))
        elif address == 0x5D05CC:
            value = pair(r0, r1)
            remainder = abs(value) % abs(pair(r2, r3))
            for register, part in zip(regs, words(-remainder if value < 0 else remainder)):
                cpu.reg_write(register, part)
        elif address not in (0x17F468, 0x17FE44, 0x43D78, 0x490B0, 0x40B68, 0x614AE, 0x60AE8, 0x3B2290,
                             0x18E3B0, 0x176B7E, 0x17C8B8):
            return super().bridge(cpu, address, size, data)
        ret(cpu)

    def source_at(self, tick):
        result = root + 0x6800
        arm.ctl_flush_tb()
        call(0x176368, result, voice, *words(tick), patches={**conversions, 0x5D055C: self.bridge})
        return pair(*get(result, 2))

    def clock_tick_at_update(self):
        result = root + 0x6800
        arm.ctl_flush_tb()
        call(0x1737C8, result, self.clock, *words(self.output_frame), patches={**conversions, 0x5D055C: self.bridge})
        return pair(*get(result, 2))


def main():
    rows = []
    for side, playing, companion, old_bpm, master_bpm, loop in product(
        (0, 1), (False, True), ("stopped", "synced", "unsynced"), (96, 144), (108, 128), (False, True)
    ):
        replay = TapWriterReplay(side, playing, companion, old_bpm, master_bpm, loop)
        source_before = replay.source_at(replay.voice_tick)
        clock_before = replay.clock_tick_at_update()
        edge_offsets = (0x1C, 0x24)
        loop_before = [replay.source_at(pair(*get(replay.selected + offset, 2))) for offset in edge_offsets] if loop else []
        cue = pair(*get(replay.selected + 0x44, 2))
        for position in (2.125, 2.625, 3.125, 3.625):
            replay.tap(position)
        _, writes = replay.finish()
        assert writes == [(120, 0)], (side, companion, master_bpm, writes)
        clock, tick, bpm = get(replay.clock, 2), get(replay.clock + 8, 2), single(get(replay.clock + 0x10)[0])
        clock_after = replay.clock_tick_at_update()
        assert abs(clock_after - clock_before) <= 1
        trace = {}
        if companion == "synced":
            assert bpm == master_bpm
            assert [route["route"] for route in replay.routes] == ["tempo", "tempo"]
            assert [route["deck"] for route in replay.routes if route["same_track"]] == [side + 1]
        else:
            expected = single(word(master_bpm * single(word(120 / old_bpm))))
            assert bpm == expected, (side, playing, companion, old_bpm, master_bpm, bpm, expected)
            assert replay.routes == [dict(route="clock", deck=side + 1, tick=replay.update_tick,
                                          bpm=120, old_clock=master_bpm, clock=expected)]
            notified = [side + 1] if companion == "unsynced" else [1, 2]
            assert replay.rate_updates == [(deck_id, expected) for deck_id in notified]
            expected_calls = (["grid", "update-old-voice", "read-position", "schedule"] if playing
                              else ["grid", "read-position", "schedule", "parked"])
            assert replay.voice_calls == expected_calls
            if playing:
                source_after = replay.source_at(pair(*get(voice + 0x74, 2)))
                assert abs(source_after - source_before) < 611, (side, old_bpm, source_before, source_after)
                trace["voice_time"] = [source_before, source_after]
            else:
                assert replay.parked_time == cue
                trace["parked_time"] = cue
            if loop:
                loop_after = [replay.source_at(pair(*get(replay.selected + offset, 2))) for offset in edge_offsets]
                assert all(abs(new - old) < 611 for new, old in zip(loop_after, loop_before, strict=True))
                trace["loop_times"] = [loop_before, loop_after]
        rows.append(dict(side=side, playing=playing, companion=companion, old_bpm=old_bpm,
                         old_clock=master_bpm, clock=bpm, routes=replay.routes, loop=loop,
                         update_ticks=[clock_before, clock_after],
                         epoch=pair(*clock), epoch_tick=pair(*tick), writes=writes, rate_updates=replay.rate_updates,
                         **trace))
    print(json.dumps(rows, indent=2))


if __name__ == "__main__":
    main()
