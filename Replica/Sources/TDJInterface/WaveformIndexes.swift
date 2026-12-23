import Combine
import Foundation
import SwiftUI
import TDJCore
import os

private struct SnapshotWaveformIndexes: EnvironmentKey {
    static let defaultValue: [WaveformIndexKey: WaveformRangeIndex] = [:]
}
extension EnvironmentValues {
    var snapshotWaveformIndexes: [WaveformIndexKey: WaveformRangeIndex] {
        get { self[SnapshotWaveformIndexes.self] }
        set { self[SnapshotWaveformIndexes.self] = newValue }
    }
}

struct WaveformIndexKey: Hashable, Sendable {
    let content: String
    let implementation: String
    let configuration: String
    let binFrames: Int
    let frameCount: Int64
    let sampleRate: Double
    let count: Int

    init(_ track: Track) {
        self.init(track.analysis, nativeFingerprint: track.nativeAudioFingerprint)
    }

    init(_ analysis: AudioAnalysis, nativeFingerprint: String? = nil, binCount: Int? = nil) {
        if let nativeFingerprint, analysis.configurationID.hasPrefix("native-") {
            content = analysis.contentSHA256 + ":" + nativeFingerprint
        } else {
            content = analysis.contentSHA256
        }
        implementation = analysis.implementation
        configuration = analysis.configurationID
        binFrames = analysis.waveformFramesPerBin
        frameCount = analysis.frameCount
        sampleRate = analysis.sampleRate
        count = binCount ?? analysis.waveform.count
    }
    func hasSameSource(as other: Self) -> Bool {
        content == other.content && binFrames == other.binFrames
            && frameCount == other.frameCount && sampleRate == other.sampleRate
    }
}

/**
 * Keeps the drawing index alive after the shared cache evicts it.
 */
@MainActor final class WaveformDrawingIndex: ObservableObject {
    typealias Prepared = (key: WaveformIndexKey, index: WaveformRangeIndex)

    @Published private var revision: UInt64 = 0
    private(set) var prepared: Prepared?

    func retain(_ prepared: Prepared?, redraw: Bool = false) {
        self.prepared = prepared
        if redraw { revision &+= 1 }
    }
}

actor WaveformIndexes {
    static let shared = WaveformIndexes()
    private static let openingBins = 128
    private static let maximumViewportBins = 512

    nonisolated static func coversOpening(_ analysis: AudioAnalysis, visibleSeconds: Double) -> Bool {
        // The playhead is at frame zero. Keep one extra bin for interpolation at the right edge.
        let right = visibleSeconds * analysis.sampleRate / 2
        return right <= Double(openingBins - 1) * Double(analysis.waveformFramesPerBin)
    }

    /// Copies only the saved bins that the pending detail can draw without a full index.
    nonisolated static func savedOpening(for track: Track) -> Track? {
        let analysis = track.analysis
        guard analysis.waveformDecodedFrames == nil,
            coversOpening(analysis, visibleSeconds: WaveformLayers.defaultSeconds(bpm: nil))
        else { return nil }
        let bins = Array(analysis.waveform.prefix(openingBins))
        let frames = Int64(bins.count) * Int64(analysis.waveformFramesPerBin)
        return OpeningWaveformPreview(bins: bins, frames: frames, configuration: analysis.configurationID)
            .displayTrack(from: track)
    }

    nonisolated static func visible(
        _ analysis: AudioAnalysis, nativeFingerprint: String? = nil, prepared: (WaveformIndexKey, WaveformRangeIndex)?,
        snapshots: [WaveformIndexKey: WaveformRangeIndex] = [:], readyIndexes: WaveformIndexes? = nil,
        viewport: (left: Double, span: Double)? = nil
    ) -> WaveformRangeIndex {
        let key = WaveformIndexKey(analysis, nativeFingerprint: nativeFingerprint)
        if let index = snapshots[key] { return index }
        if let prepared, prepared.0 == key {
            return prepared.1
        }
        if let index = readyIndexes?.readyIndex(for: key) {
            return index
        }
        let previous = prepared.flatMap { $0.0.hasSameSource(as: key) ? $0.1 : nil }
        if let viewport, viewport.left.isFinite, viewport.span.isFinite, viewport.span > 0 {
            let bin = Double(max(1, analysis.waveformFramesPerBin))
            let count = Double(analysis.waveform.count)
            // Include one neighbouring bin on each edge for interpolation.
            let first = Int(max(0, min(count, floor(viewport.left / bin) - 1)))
            let end = Int(max(0, min(count, ceil((viewport.left + viewport.span) / bin) + 1)))
            if end > (previous?.count ?? openingBins), (1...maximumViewportBins).contains(end - first) {
                return WaveformRangeIndex(window: analysis.waveform[first..<end])
            }
        }
        return previous ?? WaveformRangeIndex(window: analysis.waveform.prefix(openingBins))
    }
    private let worker: DispatchQueue
    private struct SavedSource: Equatable {
        let reference: String
        let channels: Int

        init?(_ analysis: AudioAnalysis) {
            guard let reference = analysis.waveformReference, analysis.waveformDecodedFrames == nil else { return nil }
            self.reference = reference
            channels = analysis.channelCount
        }
    }
    private struct Cache {
        var indexes: [WaveformIndexKey: WaveformRangeIndex] = [:]
        var savedSources: [WaveformIndexKey: SavedSource] = [:]
        var order: [WaveformIndexKey] = []
        var bytes = 0

        mutating func insert(_ index: WaveformRangeIndex, for key: WaveformIndexKey, saved: SavedSource?, budget: Int) {
            while bytes + index.storageBytes > budget || order.count >= 8 {
                let evicted = order.removeFirst()
                bytes -= indexes.removeValue(forKey: evicted)?.storageBytes ?? 0
                savedSources[evicted] = nil
            }
            indexes[key] = index
            savedSources[key] = saved
            order.append(key)
            bytes += index.storageBytes
        }
    }
    private let cache = OSAllocatedUnfairLock(initialState: Cache())
    private var pending: [WaveformIndexKey: Task<WaveformRangeIndex, Never>] = [:]
    private var cacheGeneration: UInt64 = 0
    var cachedBytes: Int { cache.withLock { $0.bytes } }
    var pendingCount: Int { pending.count }
    private let budget = 16 * 1024 * 1024
    init(worker: DispatchQueue = DispatchQueue(label: "dj.waveform-index", qos: .background)) {
        self.worker = worker
    }
    func trimCache() {
        cacheGeneration &+= 1
        cache.withLock { $0 = Cache() }
    }

    /// Reads a matching index without waiting for the cache.
    nonisolated func readyIndex(for key: WaveformIndexKey) -> WaveformRangeIndex? {
        cache.withLockIfAvailable { $0.indexes[key] } ?? nil
    }

    /**
     * Reuses complete saved bins while the exact drawing index is in memory.
     */
    nonisolated func savedPreview(for track: Track) -> Track? {
        let analysis = track.analysis
        guard analysis.waveform.isEmpty, let saved = SavedSource(analysis),
            analysis.frameCount > 0, analysis.waveformFramesPerBin > 0,
            !analysis.configurationID.hasPrefix("native-") || track.nativeAudioFingerprint != nil,
            let count = Int(exactly: (analysis.frameCount - 1) / Int64(analysis.waveformFramesPerBin) + 1)
        else { return nil }
        let key = WaveformIndexKey(analysis, nativeFingerprint: track.nativeAudioFingerprint, binCount: count)
        let ready = cache.withLockIfAvailable { cache in
            cache.savedSources[key] == saved ? cache.indexes[key] : nil
        }
        guard let index = ready ?? nil else { return nil }
        var preview = track
        preview.analysis = analysis.replacingWaveform(index.bins)
        return preview
    }

    /**
     * Checks for a missing full index for a saved overview that fits the cache.
     */
    nonisolated func savedOverviewNeedsPreparation(for track: Track) -> Bool {
        let analysis = track.analysis
        let count = analysis.waveform.count
        guard analysis.waveformDecodedFrames == nil, count > Self.maximumViewportBins,
            WaveformRangeIndex.storageBytes(forBinCount: count) <= budget
        else { return false }
        return readyIndex(for: WaveformIndexKey(track)) == nil
    }

    func load(_ analysis: AudioAnalysis, nativeFingerprint: String? = nil) async -> WaveformRangeIndex {
        let key = WaveformIndexKey(analysis, nativeFingerprint: nativeFingerprint)
        if let result = cache.withLock({ $0.indexes[key] }) {
            return result
        }
        if let task = pending[key] {
            return await task.value
        }
        let generation = cacheGeneration
        let bins = analysis.waveform
        let task = Task { [worker] in
            await withCheckedContinuation { continuation in
                worker.async(qos: .background, flags: .enforceQoS) {
                    continuation.resume(returning: WaveformRangeIndex(bins))
                }
            }
        }
        pending[key] = task
        let result = await task.value
        pending[key] = nil
        if generation == cacheGeneration, result.storageBytes <= budget {
            cache.withLock { [budget] in $0.insert(result, for: key, saved: SavedSource(analysis), budget: budget) }
        }
        return result
    }
}
