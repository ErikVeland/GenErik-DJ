import CoreGraphics
import Foundation
import ImageIO
@testable import TDJCore
import Testing

@testable import TDJInterface

@Test @MainActor func artworkFilePathsDoNotInspectDirectoryContents() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "d", count: 64),
        sampleRate: 44_100, frameCount: 441_000, channelCount: 2, waveformFramesPerBin: 441,
        waveform: [], bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    var track = try Track(title: "Song", mediaFilename: "song.wav", analysis: analysis)
    track.artworkFilename = "cover.png"
    let expected = try #require(ArtworkSource.track(track, media: root))
    for name in ["song.wav", "cover.png"] {
        try FileManager.default.createDirectory(at: root.appendingPathComponent(name, isDirectory: true),
                                                withIntermediateDirectories: true)
    }
    let actual = try #require(ArtworkSource.track(track, media: root))
    #expect(actual == expected)
    #expect(actual.file?.hasDirectoryPath == false && actual.managedAsset?.hasDirectoryPath == false)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_ARTWORK_REPLAY"] != nil))
@MainActor func artworkReplayUsingSavedLibrary() throws {
    let path = try #require(ProcessInfo.processInfo.environment["TDJ_ARTWORK_REPLAY"])
    let tracks = try JSONDecoder().decode(LibrarySnapshot.self, from: Data(contentsOf: URL(fileURLWithPath: path))).tracks
    let media = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: media) }
    var paths = 0
    var times = [Double]()
    for _ in 0..<8 {
        let started = ProcessInfo.processInfo.systemUptime
        for track in tracks {
            let source = ArtworkSource.track(track, media: media)
            if source?.file != nil { paths += 1 }
            if source?.managedAsset != nil { paths += 1 }
        }
        times.append((ProcessInfo.processInfo.systemUptime - started) * 1_000)
    }
    print("Artwork sources tracks=\(tracks.count) filePathsPerPass=\(paths / times.count) ms=\(times)")
    #expect(paths > 0)
}

@Test @MainActor func browserArtworkQueuesNewPrefetchOnlyWhenIdle() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
    let item = MusicLibraryItem(
        source: .init(platform: .macMusic, persistentID: "artwork-test"), title: "Song", artist: "",
        assetURL: root.appendingPathComponent("song.m4a"), availability: .available)
    let entries = [LibraryBrowserEntry(nativeItem: item, track: nil)]
    model.browserVisible = true
    model.importing = true
    model.warmBrowserArtwork(entries: entries, around: 0)
    #expect(!model.browserArtworkWarmup.hasPendingRequest)

    model.importing = false
    model.warmBrowserArtwork(entries: entries, around: 0)
    #expect(model.browserArtworkWarmup.hasPendingRequest)
    model.browserVisible = false
    #expect(!model.browserArtworkWarmup.hasPendingRequest)
    await model.finishForShutdown()
}

@Test func artworkIsDownsampledAndConcurrentRequestsReuseDecodedThumbnail() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
    defer { try? FileManager.default.removeItem(at: url) }
    let cache = ArtworkThumbnails()
    #expect(await cache.load(url) == nil)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    #expect(await cache.load(url) == nil)
    try FileManager.default.removeItem(at: url)
    let context = try #require(
        CGContext(
            data: nil, width: 1024, height: 512, bitsPerComponent: 8, bytesPerRow: 4096,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let source = try #require(context.makeImage())
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, source, nil)
    #expect(CGImageDestinationFinalize(destination))
    async let first = cache.load(url)
    async let second = cache.load(url)
    let (a, b) = await (first, second)
    let image = try #require(a?.image)
    #expect(image.width == 192 && image.height == 96)
    #expect(image === b?.image)
    let reused = await cache.load(url)
    #expect(image === reused?.image)
}

@Test @MainActor func headerArtworkSharesResultsAndTracksLogoEdits() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let header = HeaderArtwork(root: root)
    await header.prepare(personalised: true)
    let mark = try #require(header.standard)
    #expect(mark.image.width == 192 && mark.image.height == 192)
    #expect(header.custom == nil)
    let source = try #require(mark.url)
    let destination = root.appendingPathComponent("custom-dj-logo", isDirectory: false)
    try FileManager.default.copyItem(at: source, to: destination)
    await header.prepare(personalised: true)
    #expect(header.custom == nil)
    try await header.replace(with: source)
    let custom = try #require(header.custom)
    #expect(custom.url == destination)
    let anotherSession = HeaderArtwork(root: root)
    await anotherSession.prepare(personalised: false)
    #expect(anotherSession.standard?.image === mark.image)
    #expect(anotherSession.custom == nil)
    async let about: Void = anotherSession.prepare(personalised: true)
    async let deck: Void = anotherSession.prepare(personalised: true)
    _ = await (about, deck)
    let saved = try #require(anotherSession.custom)
    #expect(saved.image.width == 192)
    let invalid = root.appendingPathComponent("empty")
    try Data().write(to: invalid)
    do {
        try await header.replace(with: invalid)
        Issue.record("The app accepted an empty logo file.")
    } catch HeaderArtwork.ImportError.unsupported {}
    #expect(header.custom?.image === custom.image)
    #expect(try Data(contentsOf: destination) == Data(contentsOf: source))
    try await header.replace(with: nil)
    try await header.replace(with: nil)
    await header.prepare(personalised: true)
    #expect(header.custom == nil && !FileManager.default.fileExists(atPath: destination.path))
    await anotherSession.prepare(personalised: true)
    #expect(anotherSession.custom?.image === saved.image)
}
