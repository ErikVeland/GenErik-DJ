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
            let loaded = await ArtworkThumbnails.shared.load(source)
            guard !Task.isCancelled else { return }
            thumbnail = loaded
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
        }
        private let state = OSAllocatedUnfairLock(initialState: State())

        func join() -> Bool {
            state.withLock {
                guard $0.readers > 0 else { return false }
                $0.readers += 1
                return true
            }
        }

        func leave() {
            state.withLock {
                if !$0.started { $0.readers -= 1 }
            }
        }

        func start() -> Bool {
            state.withLock {
                guard $0.readers > 0 else { return false }
                $0.started = true
                return true
            }
        }
    }

    func load(_ url: URL) async -> ArtworkThumbnail? { await load(ArtworkSource(file: url)) }
    func load(_ source: ArtworkSource) async -> ArtworkThumbnail? {
        if let cached = cache[source] { return cached }
        guard !Task.isCancelled else { return nil }
        let read: Read
        if let existing = pending[source], existing.demand.join() {
            read = existing
        } else {
            read = startRead(source)
            pending[source] = read
        }
        let result = await withTaskCancellationHandler {
            await read.task.value
        } onCancel: {
            read.demand.leave()
        }
        guard pending[source]?.demand === read.demand else { return result }
        pending[source] = nil
        if let result {
            cache[source] = result
            order.append(source)
            if order.count > capacity { cache[order.removeFirst()] = nil }
        }
        return result
    }

    private func startRead(_ source: ArtworkSource) -> Read {
        let demand = ReadDemand()
        let worker = self.worker
        let decode = self.decode
        let task = Task.detached(priority: .background) { () -> ArtworkThumbnail? in
            let initial: (image: CGImage?, assets: [URL])? = await worker.run {
                guard demand.start() else { return nil }
                if let file = source.file, let decoded = decode(file) { return (decoded.image, []) }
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
                if let data = await Self.embeddedArtwork(url), let image = await worker.run({ Self.thumbnail(data) }) {
                    return .init(source: source, image: image)
                }
            }
            return nil
        }
        return Read(demand: demand, task: task)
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
