import Foundation
import SwiftUI
import TDJCore

private struct SnapshotBandWaveforms: EnvironmentKey { static let defaultValue: [String: BandWaveform] = [:] }
extension EnvironmentValues {
    /// ImageRenderer does not run view tasks; snapshots supply band waveforms directly.
    var snapshotBandWaveforms: [String: BandWaveform] {
        get { self[SnapshotBandWaveforms.self] }
        set { self[SnapshotBandWaveforms.self] = newValue }
    }
}

/// Builds detailed band waveforms off the UI thread. Retention is bounded by bytes and track count.
actor BandWaveforms {
    static let shared = BandWaveforms()
    private var cache: [String: BandWaveform] = [:]
    private var order: [String] = []
    private let byteBudget: Int
    private var cacheGeneration: UInt64 = 0
    private(set) var cachedBytes = 0
    var cachedCount: Int { cache.count }
    init(byteBudget: Int = 32 * 1024 * 1024) { self.byteBudget = max(0, byteBudget) }

    func retain(_ result: BandWaveform, trackID: String) {
        let bytes = result.levels.reduce(0) { $0 + $1.count * MemoryLayout<BandWaveform.Bin>.stride }
        guard bytes <= byteBudget else { return }
        if let old = cache.removeValue(forKey: trackID) {
            cachedBytes -= old.levels.reduce(0) { $0 + $1.count * MemoryLayout<BandWaveform.Bin>.stride }
            order.removeAll { $0 == trackID }
        }
        while cachedBytes + bytes > byteBudget || order.count >= 4 {
            guard !order.isEmpty else { break }
            if let old = cache.removeValue(forKey: order.removeFirst()) {
                cachedBytes -= old.levels.reduce(0) { $0 + $1.count * MemoryLayout<BandWaveform.Bin>.stride }
            }
        }
        cache[trackID] = result
        order.append(trackID)
        cachedBytes += bytes
    }

    func trimCache() {
        cacheGeneration &+= 1
        cache.removeAll()
        order.removeAll()
        cachedBytes = 0
    }
    private struct Pending {
        let token: UUID
        let cacheGeneration: UInt64
        let task: Task<BandWaveform?, Never>
        var readers: Set<UUID>
    }
    private var pending: [String: Pending] = [:]
    var pendingReaderCount: Int { pending.values.reduce(0) { $0 + $1.readers.count } }

    static func cacheURL(track: Track, store: WorkspaceStore) -> URL {
        store.root.appendingPathComponent("PlaybackCache", isDirectory: true).appendingPathComponent(
            track.id + "-stereo-f32-v1.pcm")
    }

    static func hasCompleteCache(at url: URL, frameCount: Int64) -> Bool {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } == frameCount * 8
    }

    /// Waits up to `patience` idle seconds for the playback cache, then builds.
    func load(track: Track, store: WorkspaceStore, core: SampleTransport, patience: Double = 30) async -> BandWaveform? {
        if let cached = cache[track.id] { return cached }
        let reader = UUID()
        if var work = pending[track.id] {
            work.readers.insert(reader)
            pending[track.id] = work
            return await result(work, trackID: track.id, reader: reader)
        }
        let url = Self.cacheURL(track: track, store: store)
        let rate = track.analysis.sampleRate
        let frames = track.analysis.frameCount
        let scope: WaveformWork.Scope = track.nativeLibraryOnly == true ? .stoppedDecks : .performance
        let task = Task.detached(priority: .background) { () -> BandWaveform? in
            var waited = 0.0
            while !Task.isCancelled {
                do {
                    try await WaveformWork.waitUntilIdle(core, scope: scope)
                    if track.nativeLibraryOnly != true, !Self.hasCompleteCache(at: url, frameCount: frames) {
                        _ = try await PCMCache.prepareAsync(
                            track: track, store: store, checkWorkAllowed: { try WaveformWork.check(core) })
                    }
                    while !Self.hasCompleteCache(at: url, frameCount: frames) {
                        try await WaveformWork.waitUntilIdle(core, scope: scope)
                        guard waited < patience else { return nil }
                        try await Task.sleep(for: .milliseconds(250))
                        if !WaveformWork.isPaused(core, scope: scope) { waited += 0.25 }
                    }
                    try await WaveformWork.waitUntilIdle(core, scope: scope)
                    return try BandWaveform.load(pcm: url, sampleRate: rate) { try WaveformWork.check(core, scope: scope) }
                } catch is WaveformWorkPaused {
                    continue
                } catch { return nil }
            }
            return nil
        }
        let work = Pending(token: UUID(), cacheGeneration: cacheGeneration, task: task, readers: [reader])
        pending[track.id] = work
        return await result(work, trackID: track.id, reader: reader)
    }
    private func result(_ work: Pending, trackID: String, reader: UUID) async -> BandWaveform? {
        await withTaskCancellationHandler {
            let result = await work.task.value
            if pending[trackID]?.token == work.token {
                pending[trackID] = nil
                if let result, work.cacheGeneration == cacheGeneration {
                    retain(result, trackID: trackID)
                }
            }
            return Task.isCancelled ? nil : result
        } onCancel: {
            Task { await self.cancel(trackID: trackID, token: work.token, reader: reader) }
        }
    }
    private func cancel(trackID: String, token: UUID, reader: UUID) {
        guard var work = pending[trackID], work.token == token else { return }
        work.readers.remove(reader)
        if work.readers.isEmpty {
            work.task.cancel()
            pending[trackID] = nil
        } else {
            pending[trackID] = work
        }
    }
}
