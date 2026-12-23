import AVFoundation
import ImageIO
import os
import SwiftUI
import TDJCore

#if os(iOS)
    import MediaPlayer
#endif

/// Load the prepared cover first, then Music library artwork, then embedded covers.
struct ArtworkSource: Hashable, Sendable {
    struct OpenedFile: Sendable {
        let url: URL
        let source: MusicLibrarySource
        let recording: PCMCache.Identity
    }

    var file: URL?
    var native: MusicLibrarySource?
    var asset: URL?
    var managedAsset: URL?
    var openedRecording: PCMCache.Identity?
    var isEmpty: Bool { file == nil && native == nil && asset == nil && managedAsset == nil }

    @MainActor static func track(
        _ track: Track?, item: MusicLibraryItem? = nil, openedFile: OpenedFile? = nil, media: URL
    ) -> ArtworkSource? {
        let source = ArtworkSource(
            file: track?.artworkFilename.map { media.appendingPathComponent($0, isDirectory: false) },
            native: item?.source ?? openedFile?.source ?? track?.musicLibrarySources?.first,
            asset: item?.assetURL ?? openedFile?.url,
            managedAsset: track.flatMap {
                $0.nativeLibraryOnly == true ? nil : media.appendingPathComponent($0.mediaFilename, isDirectory: false)
            }, openedRecording: openedFile?.recording)
        return source.isEmpty ? nil : source
    }
}

struct DeckArtwork: View {
    let source: ArtworkSource?
    var placeholderSize: CGFloat = 22
    init(url: URL?) { source = url.map { ArtworkSource(file: $0) } }
    init(source: ArtworkSource?, placeholderSize: CGFloat = 22) {
        self.source = source
        self.placeholderSize = placeholderSize
    }
    @State private var thumbnail: ArtworkThumbnail?
    @Environment(\.browserArtworkModel) private var browserModel
    var body: some View {
        Group {
            if let thumbnail, thumbnail.source == source {
                Image(decorative: thumbnail.image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "waveform").font(.system(size: placeholderSize)).foregroundStyle(
                    Color(red: 0.40, green: 0.57, blue: 0.98))
            }
        }.task(id: source) {
            thumbnail = nil
            guard let source else { return }
            let cache = ArtworkThumbnails.shared
            let loaded = await cache.load(source)
            guard !Task.isCancelled else { return }
            thumbnail = loaded
            guard loaded == nil, let browserModel else { return }
            // A visible placeholder can recover without requiring the user to leave this row.
            for delay in [3, 20] {
                do {
                    try await Task.sleep(for: .seconds(delay))
                    while !browserModel.canWarmBrowserArtwork {
                        guard browserModel.browserVisible else { return }
                        if let cached = await cache.cached(source) {
                            thumbnail = cached
                            return
                        }
                        try await Task.sleep(for: .milliseconds(500))
                    }
                    try Task.checkCancellation()
                    guard let gate = browserModel.browserArtworkReadPermission() else { continue }
                    let result = await cache.warm(source, whenIdle: gate)
                    try Task.checkCancellation()
                    if let result { thumbnail = result; return }
                } catch { return }
            }
        }
    }
}

struct ArtworkThumbnail: @unchecked Sendable {
    let source: ArtworkSource
    let image: CGImage
    init(source: ArtworkSource, image: CGImage) {
        self.source = source
        self.image = image
    }
    init(url: URL, image: CGImage) { self.init(source: .init(file: url), image: image) }
    var url: URL? { source.file }
}

actor ArtworkThumbnails {
    /// A screen of song rows plus both decks while scrolling.
    static let shared = ArtworkThumbnails(capacity: 256)
    private let worker = BackgroundFileWork(label: "org.generikdj.artwork-thumbnails")
    private let decode: @Sendable (URL) -> ArtworkThumbnail?
    private let capacity: Int
    init(capacity: Int = 32, decode: @escaping @Sendable (URL) -> ArtworkThumbnail? = ArtworkThumbnails.decodeThumbnail)
    {
        self.capacity = max(1, capacity)
        self.decode = decode
    }
    private var cache: [ArtworkSource: ArtworkThumbnail] = [:]
    private var order: [ArtworkSource] = []
    private struct Read {
        let demand: ReadDemand
        let task: Task<ArtworkThumbnail?, Never>
        let optional: Bool
    }
    private var pending: [ArtworkSource: Read] = [:]
    var pendingCount: Int { pending.count }

    /**
     * Shares one queued read until its last caller leaves or the worker starts it.
     */
    private final class ReadDemand: Sendable {
        private struct State {
            var readers = 1
            var started = false
            var foreground: Bool
        }
        private let state: OSAllocatedUnfairLock<State>
        init(foreground: Bool) { state = .init(initialState: .init(foreground: foreground)) }

        func join(foreground: Bool) -> Bool {
            state.withLock {
                guard $0.readers > 0 else { return false }
                $0.readers += 1
                $0.foreground = $0.foreground || foreground
                return true
            }
        }

        func leave() {
            state.withLock {
                if !$0.started || !$0.foreground { $0.readers -= 1 }
            }
        }

        func start(allowed: Bool) -> Bool {
            state.withLock {
                guard $0.readers > 0, $0.foreground || allowed else { return false }
                $0.started = true
                return true
            }
        }

        func mayContinue(allowed: Bool) -> Bool {
            state.withLock { $0.foreground || ($0.readers > 0 && allowed) }
        }
    }

    func cached(_ source: ArtworkSource) -> ArtworkThumbnail? { cache[source] }
    func load(_ url: URL) async -> ArtworkThumbnail? { await load(ArtworkSource(file: url)) }
    func load(_ source: ArtworkSource) async -> ArtworkThumbnail? {
        await read(source, gate: nil)
    }

    /// A speculative read never displaces a queued visible read or starts under transport load.
    func warm(_ source: ArtworkSource, whenIdle: @escaping @Sendable () -> Bool) async -> ArtworkThumbnail? {
        if let cached = cache[source] { return cached }
        guard whenIdle(), pending[source] == nil else { return nil }
        return await read(source, gate: whenIdle)
    }

    private func read(_ source: ArtworkSource, gate: (@Sendable () -> Bool)?) async -> ArtworkThumbnail? {
        if let cached = cache[source] { return cached }
        guard !Task.isCancelled else { return nil }
        let read: Read
        if let existing = pending[source], existing.demand.join(foreground: gate == nil) {
            read = existing
        } else {
            read = startRead(source, gate: gate)
            pending[source] = read
        }
        let result = await withTaskCancellationHandler {
            await read.task.value
        } onCancel: {
            read.demand.leave()
        }
        if pending[source]?.demand === read.demand {
            pending[source] = nil
            if let result {
                cache[source] = result
                order.append(source)
                if order.count > capacity { cache[order.removeFirst()] = nil }
            }
        }
        if result == nil, read.optional, gate == nil, !Task.isCancelled {
            return await self.read(source, gate: nil)
        }
        return result
    }

    private func startRead(_ source: ArtworkSource, gate: (@Sendable () -> Bool)?) -> Read {
        let demand = ReadDemand(foreground: gate == nil)
        let worker = self.worker
        let decode = self.decode
        let task = Task.detached(priority: .background) { () -> ArtworkThumbnail? in
            let initial: (image: CGImage?, assets: [URL])? = await worker.run {
                guard demand.start(allowed: gate?() ?? true) else { return nil }
                if let file = source.file, let decoded = decode(file) { return (decoded.image, []) }
                guard demand.mayContinue(allowed: gate?() ?? true) else { return nil }
                let native = Self.nativeArtwork(source.native)
                let matchesOpenedFile = source.openedRecording == nil || native.asset == nil
                    || native.asset == source.asset
                if matchesOpenedFile, let image = native.data.flatMap({ Self.thumbnail($0) }) { return (image, []) }
                let primary = matchesOpenedFile ? native.asset ?? source.asset : source.asset
                let assets = [primary, source.managedAsset].compactMap { url -> URL? in
                    guard let url, Self.canReadArtworkAsset(url) else { return nil }
                    return url
                }
                return (nil, assets)
            }
            guard let initial else { return nil }
            if let image = initial.image { return .init(source: source, image: image) }
            for url in initial.assets {
                guard demand.mayContinue(allowed: gate?() ?? true) else { return nil }
                if let data = await Self.embeddedArtwork(url),
                   let image = await worker.run({
                       demand.mayContinue(allowed: gate?() ?? true) ? Self.thumbnail(data) : nil
                   }) {
                    return .init(source: source, image: image)
                }
            }
            return nil
        }
        return Read(demand: demand, task: task, optional: gate != nil)
    }

    /**
     * Checks the prepared path before ImageIO opens it on the artwork worker.
     */
    static func decodeThumbnail(_ url: URL) -> ArtworkThumbnail? {
        guard !url.isFileURL || hasArtworkFile(url) else { return nil }
        return thumbnail(CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)).map {
            ArtworkThumbnail(source: .init(file: url), image: $0)
        }
    }

    private static func canReadArtworkAsset(_ url: URL) -> Bool {
        if url.isFileURL { return hasArtworkFile(url) }
        #if os(iOS)
            return url.scheme?.lowercased() == "ipod-library"
        #else
            return false
        #endif
    }

    private static func hasArtworkFile(_ url: URL) -> Bool {
        var directory = ObjCBool(false)
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && !directory.boolValue
    }

    static func thumbnail(_ data: Data) -> CGImage? { thumbnail(CGImageSourceCreateWithData(data as CFData, nil)) }
    static func thumbnail(_ source: CGImageSource?) -> CGImage? {
        guard let source else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 192,
            ] as CFDictionary)
    }
    /// Embedded cover art from ID3 APIC, MP4 covr or any common artwork key.
    static func embeddedArtwork(_ url: URL) async -> Data? {
        let asset = AVURLAsset(url: url)
        guard let formats = try? await asset.load(.availableMetadataFormats) else { return nil }
        var items = (try? await asset.load(.commonMetadata)) ?? []
        for format in formats { items += (try? await asset.loadMetadata(for: format)) ?? [] }
        let artwork =
            AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .commonIdentifierArtwork)
            + items.filter {
                [AVMetadataIdentifier.id3MetadataAttachedPicture, .iTunesMetadataCoverArt].contains($0.identifier)
            }
        for item in artwork { if let data = try? await item.load(.dataValue), !data.isEmpty { return data } }
        return nil
    }
    static func nativeArtwork(_ source: MusicLibrarySource?) -> (data: Data?, asset: URL?) {
        #if os(iOS)
            guard let source, source.platform == .iosMusic, let id = UInt64(source.persistentID),
                MPMediaLibrary.authorizationStatus() == .authorized
            else { return (nil, nil) }
            let query = MPMediaQuery.songs()
            query.addFilterPredicate(
                MPMediaPropertyPredicate(value: NSNumber(value: id), forProperty: MPMediaItemPropertyPersistentID))
            guard let item = query.items?.first(where: { $0.persistentID == id }) else { return (nil, nil) }
            let data = item.artwork?.image(at: CGSize(width: 192, height: 192))?.pngData()
            if !item.hasProtectedAsset, !item.isCloudItem, let url = item.assetURL,
                url.isFileURL || url.scheme?.lowercased() == "ipod-library"
            {
                return (data, url)
            }
            return (data, nil)
        #else
            return (nil, nil)
        #endif
    }
}

private struct BrowserArtworkModelKey: EnvironmentKey {
    static let defaultValue: ReplicaModel? = nil
}
extension EnvironmentValues {
    var browserArtworkModel: ReplicaModel? {
        get { self[BrowserArtworkModelKey.self] }
        set { self[BrowserArtworkModelKey.self] = newValue }
    }
}

/// Prefetch only a bounded window around the current rows, without publishing catalogue state.
@MainActor final class BrowserArtworkWarmup {
    static let windowSize = 24
    private var task: Task<Void, Never>?
    private var requested: [ArtworkSource] = []
    private var token = UUID()
    var hasPendingRequest: Bool { task != nil }

    func request(_ sources: [ArtworkSource], model: ReplicaModel) {
        var seen = Set<ArtworkSource>()
        let unique = Array(sources.filter { seen.insert($0).inserted }.prefix(Self.windowSize))
        guard !unique.isEmpty, task == nil || unique != requested else { return }
        cancel()
        requested = unique
        let owner = UUID()
        token = owner
        task = Task(priority: .background) { [weak self, weak model] in
            defer { if self?.token == owner { self?.task = nil } }
            do {
                try await Task.sleep(for: .milliseconds(220))
                for source in unique {
                    guard let model, model.browserVisible else { return }
                    while !model.canWarmBrowserArtwork {
                        guard model.browserVisible else { return }
                        try await Task.sleep(for: .milliseconds(500))
                    }
                    try Task.checkCancellation()
                    guard let gate = model.browserArtworkReadPermission() else { continue }
                    _ = await ArtworkThumbnails.shared.warm(source, whenIdle: gate)
                    try await Task.sleep(for: .milliseconds(30))
                }
            } catch { return }
        }
    }

    func cancel() {
        token = UUID()
        task?.cancel()
        task = nil
        requested = []
    }
}

extension ReplicaModel {
    var canWarmBrowserArtwork: Bool {
        browserVisible && !importing && preparingPlayback.isEmpty && nativeMusic.loadOwners.isEmpty
            && !playback.isRecording && !playback.recordingFinishing
            && !WaveformWork.isPaused(playback.core, scope: .stoppedDecks)
    }

    // The worker rechecks the gate just before each optional disk or metadata read.
    func browserArtworkReadPermission() -> (@Sendable () -> Bool)? {
        guard canWarmBrowserArtwork else { return nil }
        let core = playback.core, gate = browserArtworkGate
        gate.setProtected(false)
        return { !gate.isProtected && !WaveformWork.isPaused(core, scope: .stoppedDecks) }
    }

    func warmBrowserArtwork(entries: [LibraryBrowserEntry], around index: Int) {
        guard !controlDisplay.hasActiveDeck, canWarmBrowserArtwork, entries.indices.contains(index) else { return }
        let end = min(entries.count, index + BrowserArtworkWarmup.windowSize)
        let media = store.mediaDirectory
        let sources = entries[index..<end].compactMap {
            ArtworkSource.track($0.track, item: $0.nativeItem, media: media)
        }
        browserArtworkWarmup.request(sources, model: self)
    }
}
