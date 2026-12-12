import CTDJTransport

struct SavedLoopKeylockPlan: Equatable, Sendable {
    private static let hop = UInt64(TDJ_KEYLOCK_CACHE_HOP)
    private static let overlap = UInt64(TDJ_KEYLOCK_CACHE_OVERLAP)
    private static let record = UInt64(TDJ_KEYLOCK_CACHE_RECORD)
    private static let capacity = UInt64(TDJ_SAVED_LOOP_CACHE_MAX_FRAMES)
    private static let postroll = Double(TDJ_KEYLOCK_CACHE_POSTROLL)

    let generation: UInt64
    let speed: Double
    let start: Double
    let end: Double
    let firstChunk: UInt64
    let frames: UInt64
    private let minimumFrames: UInt64

    init?(state: DeckPlaybackSnapshot, asset: PCMAsset) {
        guard state.keylock, state.loopEnabled, !state.loopRolling, state.adaptiveMap == nil, state.grooveSync == nil,
            state.performanceRate == 1, !state.braking, !asset.hasStems, asset.sampleRate == 44100,
            asset.frames < (1 << 50),
            state.loopStart >= 0, state.loopEnd - state.loopStart >= 1, state.loopEnd <= Double(asset.frames),
            (0.125...8).contains(state.speed), Float(state.speed) != 1
        else { return nil }
        let lead = tdj_prepared_hotcue_preroll(state.loopStart, asset.sampleRate, state.speed, true)
        let first = UInt64(lead / state.speed) / Self.hop
        let requiredUntil = UInt64((state.loopEnd / state.speed).rounded(.up)) + 2
        let minimum = requiredUntil - first * Self.hop
        guard minimum <= Self.capacity else { return nil }

        let playableUntil = (Double(asset.frames) / state.speed).rounded(.up)
        let desiredUntil = min(playableUntil, Double(requiredUntil)) + Self.postroll
        let desired = max(minimum, UInt64(desiredUntil) - first * Self.hop)
        let chunks = min((Self.capacity - Self.overlap) / Self.hop, (desired + Self.hop - 1) / Self.hop)
        generation = state.generation
        speed = state.speed
        start = state.loopStart
        end = state.loopEnd
        firstChunk = first
        frames = chunks * Self.hop + Self.overlap
        minimumFrames = minimum
    }

    func request(ticket: UInt64) -> tdj_saved_loop_cache_request {
        .init(ticket: ticket, generation: generation, first_frame: firstChunk * Self.hop, speed: speed, loop_start: start,
              loop_end: end)
    }

    func generate(asset: PCMAsset, check: () throws -> Void) throws -> (pcm: [Float], frames: UInt32)? {
        try check()
        guard let worker = tdj_keylock_cache_create(asset.frames, firstChunk, speed) else { return nil }
        defer { tdj_keylock_cache_destroy(worker) }
        let reader = Unmanaged.passRetained(try TransportPCMReader(asset))
        defer { reader.release() }
        var pcm = [Float](repeating: 0, count: Int(frames * 2))
        var filled: UInt64 = 0
        while filled + Self.record <= frames {
            try check()
            let result = pcm.withUnsafeMutableBufferPointer {
                tdj_keylock_cache_step(worker, TransportPCMReader.copy, reader.toOpaque(),
                                       $0.baseAddress! + Int(filled * 2))
            }
            if result == TDJ_KEYLOCK_CACHE_END { break }
            if result == TDJ_KEYLOCK_CACHE_RETRY { return nil }
            if result == TDJ_KEYLOCK_CACHE_READY { filled += Self.hop }
        }
        try check()
        let written = filled + Self.overlap
        guard filled > 0, written >= minimumFrames else { return nil }
        return (pcm, UInt32(written))
    }
}
