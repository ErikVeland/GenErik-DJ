"""Replay TDJ1's explicit Sync and re-align controller requests."""

from itertools import product
import json
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, get, pair, put, regs, root
from arm_rendered_live_sync import LiveSyncMixer, SOURCE_BPMS
from arm_scratch_release_cache import CLOCK, words
from compare_key_lock import ArchiveStretch, float_word, word_float

MIX_CLOCK = root + 0xA98
PLAYING_QUERY = 0x7FF100


class SyncButton(LiveSyncMixer):
    def __init__(self, archive):
        super().__init__(archive)
        archive.imports[0x5D027C] = lambda *_: 0
        for address in (PLAYING_QUERY, 0x40A58, 0x181A40, 0x181BA0, 0x40B68, 0x416E8, 0x181CA8,
                        0x614AE, 0x17FD90, 0x43D78, 0x181A1C, 0x32BFCC, 0x3315F2, 0x16FCA2,
                        0x1CA1C0, 0x17FDA8, 0x42EE18):
            arm.hook_add(UC_HOOK_CODE, self.controller, begin=address, end=address)

    def bridge(self, cpu, address, size, context):
        if address != 0x17E498:
            super().bridge(cpu, address, size, context)

    def controller(self, cpu, address, _size, _context):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == PLAYING_QUERY:
            cpu.reg_write(regs[0], int(self.playing[self.players.index(r0)]))
        elif address == 0x40A58:
            assert r0 == root and get(r1)[0] in (0, 1)
            cpu.reg_write(regs[0], int(self.playing[get(r1)[0]]))
        elif address == 0x181A40:
            flags = get(cpu.reg_read(UC_ARM_REG_SP), 2)
            assert r1 == MIX_CLOCK
            self.routes.append(("set", self.players.index(r0), pair(r2, r3), *flags))
            return
        elif address == 0x181BA0:
            assert r1 == MIX_CLOCK
            self.routes.append(("reschedule", self.players.index(r0), pair(*get(r2, 2))))
            return
        elif address == 0x40B68:
            assert r0 == root
            self.routes.append(("set_reference", r1, r2, r3, get(cpu.reg_read(UC_ARM_REG_SP))[0]))
            return
        elif address == 0x416E8:
            assert r0 == root
            self.routes.append(("reference_tempo", word_float(r1)))
        elif address == 0x181CA8:
            assert r2 == MIX_CLOCK
            self.routes.append(("reference_position", self.players.index(r0), pair(*get(r1, 2))))
            return
        elif address == 0x16FCA2:
            offset, = unpack("<d", pack("<II", r3, get(cpu.reg_read(UC_ARM_REG_SP))[0]))
            self.routes.append(("rebase_clock", pair(r1, r2), offset))
        elif address == 0x17FDA8:
            cpu.reg_write(regs[0], float_word(SOURCE_BPMS[self.players.index(r0)]))
        elif address == 0x1CA1C0:
            assert r1 in (1, 2)
            bpm = float_word(SOURCE_BPMS[r1 - 1])
            put(r3, r1, r2, bpm, bpm, *words(0), *words(0))
            cpu.reg_write(regs[0], 1)
        elif address == 0x17FD90:
            put(r1, float_word(SOURCE_BPMS[self.players.index(r0)]))
            cpu.reg_write(regs[0], 1)
        elif address == 0x43D78:
            assert r0 == root
            self.routes.append(("set_tempo", get(r1)[0], word_float(get(r2)[0])))
        elif address == 0x181A1C:
            put(r0, self.players.index(r1) + 1, 0)
        elif address == 0x32BFCC:
            cpu.reg_write(regs[0], 0)
        else:
            assert address in (0x614AE, 0x3315F2, 0x42EE18)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def press(self, selected, request, peer_playing, peer_synced, peer_phase, tempo, locked, running_clock):
        engine, event, _, _ = self.prepare(tempo, locked)
        return self.press_prepared(engine, event, selected, request, peer_playing, peer_synced, peer_phase,
                                   tempo, locked, running_clock)

    def connect_players(self, engine, event, selected, initial_sync, peer_playing, peer_synced, peer_phase,
                        running_clock):
        arm.mem_write(MIX_CLOCK, bytes(arm.mem_read(CLOCK, 0x30)))
        put(root + 0x804, *words(4 * beat))
        put(root + 0x800, int(running_clock))
        put(root + 0x34, *words(event))
        put(root + 0x90C, 0x80)
        put(engine, MIX_CLOCK)
        allocate = self.archive.allocate
        table, vtable = allocate(8), allocate(0x20)
        put(root + 0x7F4, table, table + 8)
        put(vtable + 0xC, PLAYING_QUERY | 1)
        self.players, self.playing, self.routes = [], [True, True], []
        self.playing[selected ^ 1] = peer_playing
        for index, owner in enumerate(self.voices):
            player, slot = allocate(0x400), allocate(0x10)
            self.players.append(player)
            put(owner + 0x1C4, MIX_CLOCK)
            put(table + 4 * index, slot)
            put(slot, player, owner)
            put(player, vtable, 0, index, index)
            put(player + 0x30, slot + 4, slot + 8)
            arm.mem_write(player + 0x14, bytes((initial_sync if selected == index else peer_synced,)))
            arm.mem_write(player + 0x1A4, bytes((peer_phase and index != selected,)))

    def press_prepared(self, engine, event, selected, request, peer_playing, peer_synced, peer_phase,
                       tempo, locked, running_clock):
        initial_sync, enabled = request
        self.connect_players(engine, event, selected, initial_sync, peer_playing, peer_synced, peer_phase, running_clock)
        self.recording = True
        self.issue_request(selected, enabled)
        self.recording = False
        assert self.routes[0] == ("set", selected, 4 * beat, enabled, 1), self.routes
        assert arm.mem_read(self.players[selected] + 0x14, 1) == bytes((enabled,))
        assert arm.mem_read(self.players[selected ^ 1] + 0x14, 1) == bytes((peer_synced,))
        peer_is_reference = peer_playing and peer_synced
        if enabled and not peer_is_reference:
            assert ("reference_position", selected, 4 * beat) in self.routes
            assert ("reference_tempo", SOURCE_BPMS[selected]) in self.routes
            assert not any(route[0] == "reschedule" for route in self.routes)
        else:
            assert ("reschedule", selected, 4 * beat) in self.routes
            assert all(group == selected + 1 for group, _ in self.retirements)
            assert self.retirements[-1][1] - event in range(505, 514)
        return dict(deck=selected, initial_sync=initial_sync, enable=enabled, peer_playing=peer_playing, peer_sync=peer_synced,
                    peer_phase_flag=peer_phase, tempo=tempo, key_lock=locked, running_clock=running_clock, routes=self.routes,
                    deadlines=[unpack("<q", command[0x14:0x1C])[0] - event
                               for command in self.descriptors], retirements=self.retirements)

    def issue_request(self, selected, enabled):
        self.archive.call(0x5D6CA, root, selected, enabled)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = SyncButton(archive)
        requests = ((False, True), (True, True), (True, False))
        states = (False, True)
        for values in product((0, 1), requests, states, states, states, (96, 150), states, states):
            print(json.dumps(replay.press(*values)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
