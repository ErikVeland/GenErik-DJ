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

    init?(state: DeckPlaybackSnapshot, asset: PCMAsset, padCue: Double? = nil) {
        guard state.keylock, !state.loopRolling, state.adaptiveMap == nil, state.grooveSync == nil,
            state.performanceRate == 1, !state.braking, !asset.hasStems, asset.sampleRate == 44100,
            asset.frames < (1 << 50),
            (0.125...8).contains(state.speed), Float(state.speed) != 1
        else { return nil }
        let start = padCue ?? state.loopStart
        let end = padCue == nil ? state.loopEnd : 0
        guard start >= 0, start < Double(asset.frames),
            padCue != nil || (state.loopEnabled && end - start >= 1 && end <= Double(asset.frames))
        else { return nil }
        let lead = tdj_prepared_hotcue_preroll(start, asset.sampleRate, state.speed, true)
        let cacheSpeed = padCue == nil ? state.speed : Double(Float(state.speed))
        let cacheLead = lead / cacheSpeed
        let first = UInt64(padCue == nil ? cacheLead : cacheLead.rounded()) / Self.hop
        let requiredUntil = UInt64((max(start, end) / cacheSpeed).rounded(.up)) + 2
        let minimum = requiredUntil - first * Self.hop
        guard minimum <= Self.capacity else { return nil }

        let playableUntil = (Double(asset.frames) / state.speed).rounded(.up)
        let desiredUntil = min(playableUntil, Double(requiredUntil)) + Self.postroll
        let desired = max(minimum, UInt64(desiredUntil) - first * Self.hop)
        let chunks = padCue == nil
            ? min((Self.capacity - Self.overlap) / Self.hop, (desired + Self.hop - 1) / Self.hop)
            : UInt64(TDJ_FREEZE_PAD_CACHE_CHUNKS)
        generation = state.generation
        speed = state.speed
        self.start = start
        self.end = end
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
