"""Replay TDJ1 playing Hotcues and unity-rate prepared-loop preview releases."""

from collections import deque
from itertools import product
from math import ceil, floor
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R8, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, sentinel, stack, voice, voices
from arm_stored_loop_recall import controller, cue, cue_list, write_pair


def call(address, *args):
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    for reg, value in zip(regs, args):
        arm.reg_write(reg, value)
    arm.emu_start(address | 1, sentinel, count=200000)
    assert arm.reg_read(UC_ARM_REG_PC) == sentinel


engine = 0x1010000
renderer, old_renderer, media, sound = range(0x1020000, 0x1024000, 0x1000)
resume_renderer = 0x1024000
prior_renderer = 0x1025000
pcm = 0x1030000
arm.mem_map(engine, 0x40000)
ctx, left, right, output_position, output_clock = range(0x1040000, 0x1045000, 0x1000)
scratch_left, scratch_right = ctx + 0x400, ctx + 0x800
resample_left, resample_right = 0x1045000, 0x1046000
seek_at = root + 0x8000
timeline = seek_at + 0x10
engine_clock = seek_at + 0x30
track_id, source_id, slot_id = 1, 7, 2
time_per_beat = 5_000_000
sample_rate = 44100
loop_start, loop_end = 44100, 66150
adapter_addresses = {
    0x173830, 0x174BC8, 0x176368, 0x176C00, 0x1790E8, 0x179524, 0x17A688, 0x17DC78, 0x1810F0,
    0x186E1A, 0x186E5E, 0x186EF0, 0x187FD0,
    0x18DC7E, 0x18F24A, 0x18F5BE,
    0x190F88, 0x191480, 0x191574, 0x19158A, 0x1947EC, 0x194A3E, 0x1954C4, 0x195896, 0x19592E,
    0x197D3E, 0x197DA6, 0x20BE78, 0x20C0BA, 0x20C160, 0x290A60, 0x290B82, 0x291178,
    0x292BA2, 0x2A168, 0x32C02C, 0x32D996, 0x33129C, 0x3312FE, 0x33164A, 0x331A7C,
    0x3A136A, 0x3A1752, 0x3B2558, 0x3B2974, 0x3B2AD0, 0x42EE18, 0xA5B3C,
    0x5D01EC, 0x5D045C, 0x5D047C, 0x5D04CC, 0x5D050C, 0x5D051C, 0x5D054C,
    0x5D055C, 0x5D05CC, 0x5D0F9C,
}


def check_prepared_preview(calls, reads, record, seek, delay, audio, block_frames):
    launch_beat = 79424
    put(engine_clock, delay, 0, launch_beat, 0, 0x42F00000)
    put(voice + 0x1C4, engine_clock, engine)
    put(voice + 0x124, 0x3F800000)
    put(stack, 2 * beat, 0, 3 * beat, 0, -100 * beat, -1)
    call(0x179638, voice, engine_clock, launch_beat, 0)
    assert calls[0][0] == "install"
    assert pair(*calls[0][1][5:7]) == delay
    assert pair(*calls[0][1][9:11]) == loop_start
    assert (pair(*calls[0][1][11:13]), pair(*calls[0][1][13:15])) == (loop_start, loop_end)
    assert get(renderer + 0xC, 2) == (loop_start - 255, 0)
    assert arm.mem_read(voice + 0x144, 1) == b"\0"

    for callback in range(max(10, ceil((delay + 512) / block_frames))):
        frame = block_frames * callback
        if audio is None:
            put(ctx + 0x28, frame, 0)
            call(0x194C40, renderer, ctx, 0, 0)
        else:
            capture_audio_block(audio, frame, block_frames=block_frames)
        if callback == 0 and delay >= block_frames + 255:
            assert not reads
    assert reads and reads[0][0] == loop_start - 255, (delay, reads)
    assert pair(*get(output_position, 2)) > loop_start
    assert arm.mem_read(voice + 0x144, 1) == b"\0"

    put(controller, deck, 0, 2)
    put(controller + 0xD8, 0)
    put(deck, deck + 0x200)
    put(deck + 0x20C, 0x17F275, 0x181929)
    put(cue_list, cue)
    put(deck + 0x54, cue_list, cue_list + 4)
    arm.mem_write(cue, record)
    arm.mem_write(deck + 0xC2, b"\1")
    put(message, 0xA6)
    release_timing = root + 0x8510
    put(release_timing, engine_clock, launch_beat, 0)
    write_pair(engine + 0x1C20, pair(*get(output_position, 2)))
    call(0x373EC, controller, message, release_timing)
    assert get(controller + 0xD8) == (0xFFFFFFFF,)
    assert pair(*get(deck + 0x44, 2)) == seek
    assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
    assert arm.mem_read(deck + 0x15, 1) == b"\1"
    assert arm.mem_read(deck + 0xC1, 2) == b"\0\0"
    return {"first_read": reads[0][0], "parked_time": pair(*get(deck + 0x44, 2)),
            "loop_beats": [pair(*get(deck + offset, 2)) / beat for offset in (0x1C, 0x24)]}


def render_until(renderer_address, start, end, block):
    for frame in range(start, end, block):
        put(ctx + 0x28, frame, 0)
        call(0x194C40, renderer_address, ctx, 0, 0)


def check_prepared_play_release(calls, reads, record, seek, sync, flux, delay, callbacks, prior_playback, span,
                                slicing_lift, launch_phase, audio, outgoing_audio, block, voice_rate):
    origin = 430080
    frames_per_beat = sample_rate // 2
    clock_bpm, = unpack("<f", pack("<f", 120 * voice_rate if sync else 120))
    clock_frames_per_beat = sample_rate * 60 / clock_bpm
    launch = origin + delay
    launch_beat = 20 * beat if prior_playback and sync else 79424
    if launch_phase is not None:
        launch_beat = 20 * beat + launch_phase
    prepared_end = loop_start + round(span * frames_per_beat / beat)
    position_slot = engine + 0x1C20
    clock_slot = engine + 0x3C20
    clock_word, = unpack("<I", pack("<f", clock_bpm))
    put(engine_clock, launch, 0, launch_beat, 0, clock_word)
    put(engine_clock + 0x24, origin, 0)
    put(voice + 0x1C4, engine_clock, engine)
    rate_word, = unpack("<I", pack("<f", voice_rate))
    put(voice + 0x124, rate_word)
    voice_rate, = unpack("<f", pack("<I", rate_word))
    source_lead = int(unpack("<f", pack("<f", 255 / voice_rate))[0])

    # Use the actual table: its +0x18 release report writes two 64-bit values.
    # The larger display report at 0x17f468 has a different layout.
    deck_vtable = 0x7A2B70
    assert get(deck_vtable + 0xC, 4) == (0x17F275, 0x181929, 0x181339, 0x17F3FD)
    put(deck, deck_vtable, engine_clock)
    put(controller, deck, 0, 2)
    put(controller + 0xD8, 0)
    put(cue_list, cue)
    put(deck + 0x54, cue_list, cue_list + 4)
    arm.mem_write(cue, record)
    put(ctx + 0x38, position_slot, clock_slot)
    if prior_playback:
        start = origin - 4096
        stop = origin - 1024
        put(engine_clock + 0x24, start, 0)
        put(stack, 7 * beat, 0, 0)
        prior_beat = launch_beat + round((start - launch) * beat / clock_frames_per_beat)
        call(0x1791E0, voice, engine_clock, prior_beat, 0)
        arm.mem_write(deck + 0xC1, b"\1")
        render_until(prior_renderer, start, stop, block)
        stop_beat = launch_beat + round((stop - launch) * beat / clock_frames_per_beat)
        put(engine_clock + 0x24, stop, 0)
        call(0x181928, deck, engine_clock, stop_beat, 0)
        assert arm.mem_read(deck + 0xC1, 2) == b"\0\0"
        assert arm.mem_read(voice + 0x4C, 1) == b"\0"
        put(engine_clock + 0x24, origin, 0)
        reads.clear()
        calls.clear()
    prior_position = pair(*get(position_slot, 2))
    prior_stamp = pair(*get(clock_slot, 2))
    if prior_playback:
        assert prior_stamp == stop and prior_position > 7 * frames_per_beat

    put(deck + 0x24, 2 * beat + span, 0)
    write_pair(deck + 0x3C, round(seek * beat / time_per_beat))
    write_pair(deck + 0x44, seek)
    put(stack, 0, 0, 0, 0, 0)
    call(0x180D28, deck, engine_clock, launch_beat, 0)
    descriptor = calls[0][1]
    assert calls[0][0] == "install" and pair(*descriptor[5:7]) == launch
    assert (pair(*descriptor[9:11]), pair(*descriptor[11:13]), pair(*descriptor[13:15])) == (
        loop_start, loop_start, prepared_end,
    )
    assert arm.mem_read(deck + 0xC1, 2) == b"\0\1"
    assert arm.mem_read(deck + 0xF1, 1) == b"\0"
    assert arm.mem_read(voice + 0x144, 1) == b"\0"

    if slicing_lift is not None:
        check_slicing_play_release(calls, reads, origin, launch, launch_beat, callbacks, slicing_lift, span, sync, flux)
        return

    now = origin + callbacks * block
    render_until(renderer, origin, now, block)
    rendered = pair(*get(position_slot, 2))
    last_stamp = pair(*get(clock_slot, 2))
    fresh = last_stamp >= origin
    if fresh:
        assert rendered >= loop_start - source_lead and reads[0][0] == loop_start - source_lead, (rendered, reads[:1])
    else:
        assert not reads and (rendered, last_stamp) == (prior_position, prior_stamp)
    put(engine_clock + 0x24, now, 0)
    release_beat = launch_beat + round((now - launch) * beat / clock_frames_per_beat)
    release_timing = root + 0x8510
    put(release_timing, engine_clock, release_beat, 0)
    put(message, 0xA6)
    call(0x36EBC, controller, engine_clock, release_timing + 4)
    assert arm.mem_read(deck + 0xC1, 2) == b"\1\0"
    previous_requests = len(calls)
    call(0x373EC, controller, message, release_timing)
    assert arm.mem_read(deck + 0xC1, 2) == b"\1\0"
    assert get(controller + 0xD8) == (0xFFFFFFFF,)
    assert arm.mem_read(deck + 0x15, 1) == bytes((not flux,))
    release_calls = calls[previous_requests:]
    if not flux:
        assert not release_calls
        assert get(deck + 0x1C, 4) == (2 * beat, 0, 2 * beat + span, 0)
        if audio is not None:
            for frame in range(now, max(now, launch) + 1024, block):
                capture_audio_block(audio, frame, renderer, block)
            return {"lift": now - origin, "source": None, "deadline": None, "fresh_report": fresh}
        print(f"sync={sync} flux={flux} delay={delay} callbacks={callbacks} loop=retained")
        return

    resume, install, route = release_calls
    label, deadline_beat, source_beat = resume
    assert label == "resume unlooped"
    assert install[0] == "install" and route == ("loop", 0, 0, 0)
    descriptor = install[1]
    deadline = pair(*descriptor[5:7])
    source = pair(*descriptor[9:11])
    assert abs(deadline - (launch + (deadline_beat - launch_beat) * clock_frames_per_beat / beat)) <= 1
    assert abs(source - source_beat * frames_per_beat / beat) <= 1
    if sync:
        assert deadline_beat == ((release_beat + beat - 1) // beat) * beat
        if fresh:
            reported = rendered / frames_per_beat
            rounded = round(reported * beat) / beat
            expected = ceil(rounded) if span > 0x998 else floor(rounded)
            assert source_beat == expected * beat, (source_beat, expected)
        elif prior_playback:
            assert source < 0
    else:
        assert abs(now + 512 - deadline) <= frames_per_beat / beat + 1, (deadline, now)
        if fresh or prior_playback:
            expected = rendered + (deadline - last_stamp) * voice_rate
            assert abs(source - expected) <= 9, (source, expected, rendered, deadline, last_stamp)
    if audio is not None:
        assert pair(*get(resume_renderer + 0xC, 2)) == source - source_lead
        settled_cursor = None
        settled_at = 0
        if source >= 0:
            for frame in range(now, max(now, deadline) + 1024, block):
                capture_audio_block(outgoing_audio, frame, renderer, block)
                capture_audio_block(audio, frame, resume_renderer, block, add=True)
                if settled_cursor is None and frame >= deadline + 384:
                    settled_cursor = pair(*get(resume_renderer + 0xC, 2))
                    settled_at = frame
        result = {"lift": now - origin, "source": source, "deadline": deadline - origin, "fresh_report": fresh,
                  "report_frame": rendered, "report_clock": last_stamp - origin if last_stamp else None}
        if settled_cursor is not None and frame > settled_at:
            result["replacement_rate"] = (pair(*get(resume_renderer + 0xC, 2)) - settled_cursor) / (frame - settled_at)
        return result
    if fresh:
        assert get(resume_renderer + 0xC, 2) == (source - source_lead, 0)
        previous_reads = len(reads)
        render_until(resume_renderer, now, deadline + 2 * block, block)
        assert reads[previous_reads][0] == source - source_lead
        assert pair(*get(position_slot, 2)) > source
    print(f"sync={sync} flux={flux} delay={delay} callbacks={callbacks} loop=exited "
          f"prior={prior_playback} span={span} fresh={fresh} rendered={rendered} stamp={last_stamp} "
          f"deadline={deadline} source={source}")


def check_slicing_play_release(calls, reads, origin, launch, launch_beat, callbacks, lift_after, span, sync, flux):
    block = 128
    frames_per_beat = sample_rate // 2
    put(controller + 8, 9)
    call(0x17E550, deck, 1)
    play = origin + callbacks * block
    render_until(renderer, origin, play, block)
    position_slot = engine + 0x1C20
    clock_slot = engine + 0x3C20
    report = pair(*get(position_slot, 2))
    stamp = pair(*get(clock_slot, 2))
    if play >= launch:
        assert report == loop_start + play - launch + 1 and stamp == play
    elif stamp >= origin:
        assert report == loop_start and stamp == play
    else:
        assert not reads
    # Voice registration sets the running flag before the first source report.
    assert arm.mem_read(voice + 0x4C, 1) == b"\1"

    timing = root + 0x8510

    def set_clock(output_frame):
        now = launch_beat + round((output_frame - launch) * beat / frames_per_beat)
        put(engine_clock + 0x24, output_frame, 0)
        put(timing, engine_clock, now, 0)
        return now

    play_beat = set_clock(play)
    before_play = len(calls)
    call(0x36EBC, controller, engine_clock, timing + 4)
    assert arm.mem_read(deck + 0xC1, 2) == b"\1\0"
    assert arm.mem_read(deck + 0xF1, 1) == b"\1"
    anchor = pair(*get(deck + 0xFC, 2))
    assert pair(*get(deck + 0x110, 2)) == play_beat
    assert len(calls) == before_play
    projected_at_play = report + play - stamp
    assert abs(anchor - projected_at_play * beat / frames_per_beat) <= 1

    lift = play + lift_after * block
    render_until(renderer, play, lift, block)
    before_lift = pair(*get(position_slot, 2))
    lift_beat = set_clock(lift)
    before_release = len(calls)
    put(message, 0xA6)
    call(0x373EC, controller, message, timing)
    assert arm.mem_read(deck + 0xC1, 2) == b"\1\0"
    assert arm.mem_read(deck + 0x15, 1) == b"\1"
    assert get(controller + 0xD8) == (0xFFFFFFFF,)
    assert get(deck + 0x1C, 4) == (2 * beat, 0, 2 * beat + span, 0)
    if not flux:
        assert len(calls) == before_release
        end = max(lift, launch) + block
        render_until(renderer, lift, end, block)
        assert pair(*get(clock_slot, 2)) == end
        assert reads[0][0] == loop_start - 255
        return

    install, route = calls[before_release:]
    assert install[0] == "install" and route == ("loop", 0, 0, 0)
    descriptor = install[1]
    deadline = pair(*descriptor[5:7])
    source = pair(*descriptor[9:11])
    assert abs(deadline - lift) <= frames_per_beat / beat
    projected = anchor + lift_beat - play_beat
    half_beat = beat // 2
    difference = (lift_beat - projected + half_beat // 2) % half_beat - half_beat // 2
    if sync and abs(difference) < 0.0125 * beat:
        projected += difference
    expected = loop_start + (projected - 2 * beat) % span * frames_per_beat / beat
    assert abs(source - expected) <= 1 + frames_per_beat / beat, (source, expected)
    assert (pair(*descriptor[11:13]), pair(*descriptor[13:15])) == (
        loop_start, loop_start + round(span * frames_per_beat / beat),
    )
    assert get(resume_renderer + 0xC, 2) == (source - 255, 0)
    previous_reads = len(reads)
    render_until(resume_renderer, lift, lift + 4 * block, block)
    assert reads[previous_reads][0] == source - 255
    assert loop_start <= pair(*get(position_slot, 2)) <= pair(*descriptor[13:15])
    print(f"sync={sync} span={span} report={report}@{stamp} anchor={anchor}@{play_beat} "
          f"play_delta={play - launch} lift_delta={lift - launch} "
          f"before={before_lift} resume={source} deadline_delta={deadline - lift}")


def replay(loop, seek, sync, flux, *, preview_cue=None, delay=0, play_release_callbacks=None,
           prior_playback=False, span=beat, slicing_lift=None, launch_phase=None, audio=None,
           preview_launch=None, capture_frames=512, source_frames=1_000_000, pcm_sample=None,
           playback_rate=1.0, prepared_rate=1.0, outgoing_audio=None, block_frames=128, playing_callbacks=5):
    arm.mem_write(root, bytes(0x9000))
    arm.mem_write(engine, bytes(0x39000))
    put(deck + 0x30, voices, voices + 4)
    put(voices, voice)
    put(voice + 4, track_id, source_id)
    put(voice + 0x1C8, engine)
    if preview_cue is None and preview_launch is None:
        put(voice + 0x100, 1, 1)
    arm.mem_write(deck + 0x14, bytes((sync, loop, flux)))
    if loop:
        put(deck + 0x1C, 2 * beat, 0, 3 * beat, 0)
        put(voice + 0x1B4, 2 * beat, 0, 3 * beat, 0)
        if preview_cue is None:
            arm.mem_write(voice + 0x144, b"\1")
    put(engine, engine_clock)
    if play_release_callbacks is None:
        put(engine + 0x18, renderer, old_renderer)
    elif prior_playback:
        put(engine + 0x18, prior_renderer, renderer, resume_renderer, old_renderer)
    else:
        put(engine + 0x18, renderer, resume_renderer, old_renderer)
    put(engine + 0xC18 + track_id * 4, media)
    put(engine + 0x6C34, slot_id)
    put(engine + 0x418, sound)
    put(media + 0x20, 77)
    put(pcm + 0x4010, 77)
    put(sound + 0x24, 0)
    put(sound + 8, 0, 0xFFFFFFFF, 0, 0xFFFFFFFF)
    put(sound + 0x54, 0, 0, source_frames, 0)
    put(sound + 0x50, sample_rate)
    put(pcm + 0x4014, 0)
    put(old_renderer + 0x1C0, 1)
    put(old_renderer + 0x1A8, track_id)
    put(old_renderer + 0x4C, pcm)
    arm.mem_write(old_renderer + 4, b'\1')
    write_pair(seek_at, seek)
    write_pair(timeline, 200000)
    calls, trace, reads = [], deque(maxlen=30), []
    put(output_position, 0, 0)
    put(output_clock, 0, 0)
    # The native caller at 0x190016 stores the frame count before the output timestamp.
    put(ctx + 0x20, block_frames, 0)
    put(ctx, left, right)
    put(ctx + 8, left, ctx + 0x100)
    put(ctx + 0x100, left, right)
    put(ctx + 0x10, 0x1000, 0, left, right)
    put(ctx + 0x30, left, right)
    put(ctx + 0x38, output_position, output_clock)
    rate_word, = unpack("<I", pack("<f", playback_rate))
    put(ctx + 0x44, rate_word, 1, 0x3F800000)
    if audio is not None:
        # A slower read must keep its input intact while the output expands.
        put(ctx, scratch_left, scratch_right, resample_left, resample_right)
        put(voice + 0xFC, 0x3F800000)
        call(0x18DBDE, renderer + 0x78)
        # Neutral coefficients for the renderer's two output filters.
        put(renderer + 0x134, 1 << 24)
        put(renderer + 0x160, 1 << 24)
        if play_release_callbacks is not None:
            call(0x18DBDE, resume_renderer + 0x78)
            put(resume_renderer + 0x134, 1 << 24)
            put(resume_renderer + 0x160, 1 << 24)

    # Supply source lookup, synthetic PCM and platform arithmetic adapters.
    # Run the archived voice replacement, registration, seek queue, and render callback.
    allocation = root + 0x8600
    sample = pcm_sample if pcm_sample is not None else tagged_pcm

    def bridge(cpu, address, _size, _data):
        nonlocal allocation
        if address not in adapter_addresses:
            return
        trace.append(hex(address))
        r0, r1, r2, r3 = (cpu.reg_read(r) for r in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address in (0x1954C4, 0x195896, 0x19592E):
            cpu.reg_write(UC_ARM_REG_R8, root)
            return
        if address == 0x197DA6:
            first = pair(r1, r2)
            reads.append((first, pair(r3, get(sp)[0])))
            dest = get(sp + 16)[0]
            if audio is None:
                cpu.mem_write(dest, pack("<f", 0.2) * r3)
            else:
                cpu.mem_write(dest, pack(f"<{r3}i", *(round(sample(i) * (1 << 24)) for i in range(first, first + r3))))
                cpu.reg_write(regs[0], 1)
        elif address == 0x290A60 and audio is not None:
            cpu.mem_write(r3, bytes(cpu.mem_read(r0, r1 * 4)))
        elif address == 0x290B82 and audio is not None:
            return
        elif address in (0x176368, 0x176C00):
            scale = time_per_beat / beat if address == 0x176368 else beat / time_per_beat
            write_pair(r0, round(pair(r2, r3) * scale))
        elif address in (0x5D054C, 0x5D055C, 0x5D050C, 0x5D051C, 0x5D04CC, 0x5D05CC):
            if address == 0x5D054C:
                value = unpack("<q", pack("<d", pair(r0, r1)))[0]
            elif address == 0x5D055C:
                value = unpack("<I", pack("<f", pair(r0, r1)))[0]
            elif address == 0x5D050C:
                value = int(unpack("<d", pack("<II", r0, r1))[0])
            elif address == 0x5D051C:
                value = int(unpack("<f", pack("<I", r0))[0])
            else:
                numerator = pair(r0, r1)
                divisor = abs(pair(r2, r3))
                value = abs(numerator) % divisor if address == 0x5D05CC else abs(numerator) // divisor
                if numerator < 0:
                    value = -value
            cpu.reg_write(regs[0], value & 0xFFFFFFFF)
            cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
        elif address == 0x186EF0:
            if audio is None:
                put(r2, 0x3E4CCCCD)
            else:
                # Affine test PCM has the same value under cubic and linear interpolation.
                fraction, = unpack("<f", pack("<I", r1))
                before, after = unpack("<2f", cpu.mem_read(r0 + 4, 8))
                cpu.mem_write(r2, pack("<f", before + (after - before) * fraction))
        elif address == 0x5D0F9C:
            cpu.mem_write(r0, bytes([r1 & 255]) * r2)
        elif address in (0x20C0BA, 0x20C160) and slicing_lift is not None:
            return
        elif address == 0x174BC8:
            cpu.reg_write(regs[0], 0x42F00000)
        elif address == 0x173830 and play_release_callbacks is not None:
            return
        elif address in (0x33164A, 0x173830, 0x19158A, 0x18DC7E, 0x20BE78):
            cpu.reg_write(regs[0], 0)
        elif address in (0x186E5E, 0x33129C):
            # Supply the settled resampling rate in place of a smoothing history.
            cpu.reg_write(regs[0], rate_word)
        elif address == 0x292BA2:
            cpu.reg_write(regs[0], 0x3F800000)
        elif address == 0x191574:
            put(r2, sound)
            cpu.reg_write(regs[0], int(r1 == 0))
        elif address == 0x191480:
            put(r2, pcm, media)
            cpu.reg_write(regs[0], int(r1 == 0))
        elif address == 0x18F24A:
            calls.append(("install", get(r1, 0x84 // 4)))
            return
        elif address == 0x1790E8:
            calls.append(("resume unlooped", pair(r2, r3), pair(*get(sp, 2))))
            return
        elif address == 0x1947EC:
            assert r0 in (renderer, old_renderer, resume_renderer, prior_renderer)
            put(r0 + 0x4C, r1)
        elif address == 0x194A3E:
            calls.append(("loop", r1, pair(r2, r3), pair(*get(sp, 2))))
            return
        elif address == 0x32C02C:
            put(r0, get(r0)[0] + 1)
        elif address == 0x32D996:
            assert r1 == 0x27
            put(r2, 0)
            cpu.reg_write(regs[0], 1)
        elif address == 0x20C160:
            put(r2, r2 + 8, 0)
            write_pair(r3, 0)
        elif address == 0x5D01EC:
            cpu.reg_write(regs[0], allocation)
            allocation += 0x40
        elif address not in (
            0x179524, 0x17A688, 0x17DC78, 0x186E1A, 0x187FD0, 0x18F5BE, 0x190F88, 0x197D3E,
            0x1810F0, 0x20C0BA, 0x290A60, 0x290B82, 0x291178, 0x2A168, 0x3312FE, 0x331A7C,
            0x3A136A, 0x3A1752, 0x3B2558, 0x3B2974, 0x3B2AD0, 0x42EE18, 0xA5B3C,
            0x5D045C, 0x5D047C,
        ):
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        if preview_launch is not None:
            launch, launch_beat, source_beat = preview_launch
            put(engine_clock, launch, 0, launch_beat, 0, 0x42F00000)
            put(voice + 0x124, 0x3F800000)
            put(voice + 0x1C4, engine_clock, engine)
            put(stack, source_beat, 0, 0)
            call(0x1791E0, voice, engine_clock, launch_beat, 0)
            assert calls[0][0] == "install" and pair(*calls[0][1][5:7]) == launch
            assert abs(pair(*calls[0][1][9:11]) - source_beat * 22050 / beat) <= 1
            retain_audio(audio, launch + capture_frames)
            return
        if play_release_callbacks is not None:
            return check_prepared_play_release(
                calls, reads, preview_cue, seek, sync, flux, delay, play_release_callbacks, prior_playback, span,
                slicing_lift, launch_phase, audio, outgoing_audio, block_frames, prepared_rate,
            )
        if preview_cue is not None:
            return check_prepared_preview(calls, reads, preview_cue, seek, delay, audio, block_frames)
        event_frame = 0
        if outgoing_audio is not None:
            assert audio is not None and 64 <= block_frames <= 128
            put(engine + 0x18, old_renderer, renderer)
            put(old_renderer + 4, 0)
            put(voice + 0x100, 0, 0)
            put(voice + 0x1C4, engine_clock, engine)
            call(0x18DBDE, old_renderer + 0x78)
            put(old_renderer + 0x134, 1 << 24)
            put(old_renderer + 0x160, 1 << 24)
            # Settle the first voice's fade before seeking on the same audio clock.
            write_pair(seek_at, round(46300 * 10_000_000 / sample_rate))
            put(stack, 0, 0)
            call(0x1806F4, deck, timeline, seek_at, 0)
            event_frame = ceil(512 / block_frames) * block_frames
            warm_audio = []
            for frame in range(0, event_frame, block_frames):
                capture_audio_block(warm_audio, frame, old_renderer, block_frames)
            assert warm_audio[-1] != 0
            calls.clear()
            reads.clear()
            write_pair(seek_at, seek)
            put(engine_clock + 0x24, event_frame, 0)
        requested = round(seek * sample_rate / 10_000_000)
        entry = loop_start if loop and not loop_start <= requested <= loop_end else requested
        put(stack, 0, 0)
        call(0x1806F4, deck, timeline, seek_at, 0)
        assert calls[0][0] == "install"
        assert pair(*calls[0][1][9:11]) == entry
        assert calls[1:] == ([("loop", 1, loop_start, loop_end)] if loop else [("loop", 1, 0, 0)])
        assert arm.mem_read(old_renderer + 6, 1) == b"\1"
        assert pair(*get(renderer + 0x214, 2)) == requested
        assert pair(*get(renderer + 0xC, 2)) == entry - 255

        cursor, reported = [], []
        for frame in range(event_frame, event_frame + playing_callbacks * block_frames, block_frames):
            if audio is None:
                put(ctx + 0x28, frame, 0)
                call(0x194C40, renderer, ctx, 0, 0)
            elif outgoing_audio is not None:
                read_index = len(reads)
                capture_audio_block(outgoing_audio, frame, old_renderer, block_frames)
                del reads[read_index:]
                capture_audio_block(audio, frame, renderer, block_frames, add=True)
            else:
                capture_audio_block(audio, frame, renderer, block_frames)
            cursor.append(pair(*get(renderer + 0xC, 2)))
            reported.append(pair(*get(output_position, 2)))
        preroll = entry - 255
        read_count = floor(block_frames * playback_rate + 0.5) + 4
        first_read = preroll + ceil(max(0, -preroll) / read_count) * read_count
        assert reads[0] == (first_read, read_count), reads
        assert get(renderer + 0x200, 2) == (1, 0)
        if block_frames != 128 or playing_callbacks != 5:
            assert outgoing_audio is not None
        elif playback_rate != 1:
            assert not loop and preroll >= 0
            for callback, position in enumerate(cursor, start=1):
                assert abs(position - (preroll + callback * 128 * playback_rate)) < 1, cursor
        elif loop and requested == loop_end:
            assert cursor[1] == loop_end + 1 and cursor[2] == loop_start + 129, cursor
            assert cursor[-1] == loop_start + 385, cursor
        elif loop and requested == 66106:
            assert cursor[2] >= loop_end and loop_start <= cursor[3] < loop_end, cursor
            assert any(loop_start <= start < loop_start + 512 for start, _ in reads), reads
        elif preroll >= 0 and (not loop or entry + 385 < loop_end):
            assert cursor[-1] == entry + 385, cursor
        if audio is None:
            print(f"loop={loop} sync={sync} flux={flux} cue={requested} entry={entry} "
                  f"first_read={reads[0][0]} final_cursor={cursor[-1]}")
        return {
            "entry": entry, "first_read": first_read, "reads": reads,
            "cursors": cursor, "reported_positions": reported,
        }
    except Exception:
        print(f"loop={loop} sync={sync} flux={flux} seek={seek} pc={arm.reg_read(UC_ARM_REG_PC):#x}")
        print("Recent ARM addresses:", list(trace))
        print("Renderer requests:", calls)
        raise
    finally:
        arm.hook_del(hook)


def tagged_pcm(frame):
    return 0.125 + frame * (2 ** -20)


def capture_audio_block(audio, frame, selected=renderer, block_frames=128, *, add=False):
    scratch = (scratch_left, scratch_right, resample_left, resample_right)
    buffers = scratch if add else (left, right) + scratch
    for channel in buffers:
        arm.mem_write(channel, bytes(block_frames * 4))
    put(ctx + 0x28, frame, 0)
    call(0x194C40, selected, ctx, 0, 0)
    outputs = [unpack(f"<{block_frames}i", arm.mem_read(channel, block_frames * 4)) for channel in (left, right)]
    assert outputs[0] == outputs[1]
    audio.extend(sample / (1 << 24) for sample in outputs[0])


def retain_audio(audio, end):
    for frame in range(0, end, 128):
        capture_audio_block(audio, frame)


if __name__ == "__main__":
    from arm_native_stored_loop import create_restored_cue

    seeks = (5_000_059, 10_000_000, 12_500_059, 14_990_000, 15_000_000, 20_000_059)
    cases = list(product((False, True), seeks, (False, True), (False, True)))
    for loop, seek, sync, flux in cases:
        replay(loop, seek, sync, flux)
    print(f"{len(cases)} archived playing seek and source-read cases passed")
    previews = list(product((2 * beat + beat // 4, 4 * beat), (False, True), (False, True), (0, 512)))
    for cue_start, sync, flux, delay in previews:
        record, seek, _ = create_restored_cue(0, cue_start, cue_start + beat)
        replay(True, seek, sync, flux, preview_cue=record, delay=delay)
    print(f"{len(previews)} archived stopped prepared-loop preview and park cases passed")
    handoffs = list(product((2 * beat + beat // 4, 4 * beat), (False, True), (False, True), (512, 2048), (False, True)))
    for cue_start, sync, flux, delay, audible in handoffs:
        record, seek, _ = create_restored_cue(0, cue_start, cue_start + beat)
        callbacks = delay // 128 + 6 if audible else 0
        replay(True, seek, sync, flux, preview_cue=record, delay=delay, play_release_callbacks=callbacks)
    print(f"{len(handoffs)} archived prepared-loop Play and lift requests passed")
    prior_cases = list(product((False, True), (512, 2048), (None, -2, -1, 6), (beat // 2, beat)))
    record, seek, _ = create_restored_cue(0, 4 * beat, 5 * beat)
    for sync, delay, callback_offset, span in prior_cases:
        callbacks = 0 if callback_offset is None else delay // 128 + callback_offset
        replay(
            True, seek, sync, True, preview_cue=record, delay=delay, play_release_callbacks=callbacks,
            prior_playback=True, span=span,
        )
    print(f"{len(prior_cases)} archived lift cases after a prior stopped voice passed")

    slicing_cases = list(product((False, True), (False, True), (512, 2048), (beat // 2, beat), (0, 6, 85, 170)))
    for sync, flux, delay, span, lift_after in slicing_cases:
        record, seek, _ = create_restored_cue(0, 2 * beat, 2 * beat + span)
        replay(
            True, seek, sync, flux, preview_cue=record, delay=delay, play_release_callbacks=delay // 128 + 6,
            span=span, slicing_lift=lift_after,
        )
    print(f"{len(slicing_cases)} archived Loop Slicer Play and lift renderer cases passed")

    phase_cases = list(product((False, True), (-53, -52, -51, -50, -20, 0, 20, 50, 51, 52, 53)))
    record, seek, _ = create_restored_cue(0, 2 * beat, 3 * beat)
    for sync, phase in phase_cases:
        replay(
            True, seek, sync, True, preview_cue=record, delay=512, play_release_callbacks=10,
            slicing_lift=6, launch_phase=phase,
        )
    print(f"{len(phase_cases)} archived Loop Slicer half-beat correction cases passed")

    pending_cases = list(product(
        (False, True), (False, True), (False, True), (512, 2048, 17664),
        ((None, 0), (None, 3), (-2, 0), (-1, 0), (-1, 4)),
    ))
    for sync, flux, prior, delay, (play_offset, lift_after) in pending_cases:
        callbacks = 0 if play_offset is None else delay // 128 + play_offset
        replay(
            True, seek, sync, flux, preview_cue=record, delay=delay, play_release_callbacks=callbacks,
            prior_playback=prior, slicing_lift=lift_after, launch_phase=0,
        )
    print(f"{len(pending_cases)} archived pending Loop Slicer Play and lift cases passed")
