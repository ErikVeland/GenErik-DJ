import AVFoundation
import CTDJTransport
import Foundation

/// One audio producer and one serial file consumer. Lifetime follows the transport.
public final class RecordingBuffer: @unchecked Sendable {
    private let pointer: OpaquePointer
    public init(capacity: UInt32) throws {
        guard let pointer = tdj_recording_create(capacity) else { throw TransportError.allocation }
        self.pointer = pointer
    }
    var nativeAudioRenderPointer: OpaquePointer { pointer }
    deinit { tdj_recording_destroy(pointer) }
    func start() { tdj_recording_start(pointer) }
    package func armStart() { tdj_recording_arm_start(pointer) }
    func startArmed() { tdj_recording_start_armed(pointer) }
    package func requestStop() { tdj_recording_request_stop(pointer) }
    func stop() { tdj_recording_stop(pointer) }
    public var hasFailed: Bool { tdj_recording_failed(pointer) }
    public var isCapturing: Bool { tdj_recording_is_capturing(pointer) }
    func markWriteFailure() { tdj_recording_mark_failed(pointer) }
    public var capturedFrames: UInt64 { tdj_recording_captured(pointer) }
    public var droppedFrames: UInt64 { tdj_recording_dropped(pointer) }
    func capture(frames: UInt32, left: UnsafePointer<Float>, right: UnsafePointer<Float>) {
        tdj_recording_push(pointer, frames, left, right)
    }
    func read(into buffer: AVAudioPCMBuffer) -> UInt32 {
        let channels = buffer.floatChannelData!
        let count = tdj_recording_read(pointer, buffer.frameCapacity, channels[0], channels[1])
        buffer.frameLength = count
        return count
    }
}

public enum RecordingError: Error, LocalizedError {
    case overflow(UInt64)
    case empty, sizeLimit, tracklistOverflow
    public var errorDescription: String? {
        switch self {
        case .overflow(let frames):
            "Recording could not keep up with audio (\(frames) lost frames). The incomplete AIFF was retained."
        case .empty: "No audio was recorded."
        case .sizeLimit: "Recording reached the AIFF file size limit. The incomplete file was retained."
        case .tracklistOverflow: "The tracklist exceeded its capacity. The incomplete AIFF was retained."
        }
    }
}

/// File, timer and counters belong to writerQueue. Call finish once per recording.
public final class SetRecorder: @unchecked Sendable {
    public let url: URL
    public var hasFailed: Bool { ring.hasFailed }
    private var partialURL: URL
    private var partURL: URL
    private let maximumPartFrames: Int64
    private var partFrames: Int64 = 0
    private struct Part {
        let url: URL
        let partial: URL
        let start: Int64
        let frames: Int64
    }
    private var parts: [Part] = []
    private let ring: RecordingBuffer
    private let writerQueue: DispatchQueue
    private var file: AIFFWriter?
    private var finished = false
    private let buffer: AVAudioPCMBuffer
    private var timer: DispatchSourceTimer?
    private var failure: Error?
    private var frames: Int64 = 0
    private var hasSignal = false
    private let sampleRate: Double
    private var pendingLocation: String?
    private let namingSuffix: String
    private struct TrackMetadata {
        var artist = ""
        var title = ""
        var guid: UInt64?
    }
    private var trackMetadata: [String: TrackMetadata] = [:]

    public convenience init(directory: URL, sampleRate: Double, buffer ring: RecordingBuffer, location: String = "")
        throws
    {
        try self.init(directory: directory, sampleRate: sampleRate, buffer: ring, location: location, startArmed: false)
    }
    package convenience init(directory: URL, sampleRate: Double, buffer ring: RecordingBuffer, location: String,
                             startArmed: Bool) throws
    {
        try self.init(
            directory: directory, sampleRate: sampleRate, buffer: ring, location: location,
            writerQueue: DispatchQueue(label: "org.generikdj.set-recording", qos: .utility, autoreleaseFrequency: .workItem),
            startArmed: startArmed)
    }
    init(directory: URL, sampleRate: Double, buffer ring: RecordingBuffer, location: String, writerQueue: DispatchQueue,
         maximumPartFrames: Int64 = (Int64(UInt32.max) - 16 * 1024 * 1024) / 6, startArmed: Bool = false)
        throws
    {
        guard maximumPartFrames >= 8192, maximumPartFrames <= (Int64(UInt32.max) - 4096) / 6 else {
            throw RecordingError.sizeLimit
        }
        self.maximumPartFrames = maximumPartFrames
        self.writerQueue = writerQueue
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let suffix = " - \(formatter.string(from: Date())) - \(UUID().uuidString.prefix(8))"
        namingSuffix = suffix
        let name = Self.filenameLocation(location) + suffix
        url = directory.appendingPathComponent(name + ".aiff")
        partURL = url
        partialURL = directory.appendingPathComponent(name + ".incomplete.aiff")
        self.ring = ring
        self.sampleRate = sampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192)
        else { throw TransportError.allocation }
        self.buffer = buffer
        file = try AIFFWriter(url: partialURL, format: format)
        let timer = DispatchSource.makeTimerSource(queue: writerQueue)
        timer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100), leeway: .milliseconds(20))
        timer.setEventHandler { [weak self] in self?.drain() }
        self.timer = timer
        if startArmed { ring.startArmed() }
        else { ring.start() }
        timer.resume()
    }
    deinit {
        timer?.cancel()
        if !finished { ring.stop() }
    }

    static func filenameLocation(_ location: String) -> String {
        let allowed = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:"))
        let cleaned = location.components(separatedBy: allowed).joined(separator: " ").trimmingCharacters(
            in: .whitespacesAndNewlines)
        var bounded = String.UnicodeScalarView()
        var locationBytes = 0
        var nonstarters = 0
        for scalar in cleaned.decomposedStringWithCanonicalMapping.prefix(100).unicodeScalars {
            if scalar.properties.canonicalCombiningClass.rawValue == 0 {
                nonstarters = 0
            } else {
                guard nonstarters < 30 else { continue }
                nonstarters += 1
            }
            let count = scalar.utf8.count
            guard locationBytes + count <= 180 else { break }
            bounded.append(scalar)
            locationBytes += count
        }
        return bounded.isEmpty ? "Unknown Location" : String(bounded).precomposedStringWithCanonicalMapping
    }

    /// Order a metadata edit before finalization without touching the capture ring or open part.
    public func setLocation(_ location: String) {
        writerQueue.async { [self] in
            guard !finished else { return }
            pendingLocation = Self.filenameLocation(location)
        }
    }

    func publishedURL(for part: URL, location: String) -> URL {
        let suffix = part.deletingPathExtension().lastPathComponent
            .dropFirst(url.deletingPathExtension().lastPathComponent.count)
        return url.deletingLastPathComponent()
            .appendingPathComponent(location + namingSuffix + suffix + ".aiff")
    }

    private func drain(finishing: Bool = false) {
        // Keep timer work bounded. A stopped producer leaves a finite final backlog.
        var batches = 0
        while finishing || batches < 64 {
            batches += 1
            let count = ring.read(into: buffer)
            guard count > 0 else { return }
            if failure == nil {
                do {
                    if partFrames > 0, partFrames + Int64(count) > maximumPartFrames { try rotatePart() }
                    try autoreleasepool { try file?.write(buffer) }
                    frames += Int64(count)
                    partFrames += Int64(count)
                    if !hasSignal {
                        let channels = buffer.floatChannelData!
                        let left = channels[0]
                        let right = channels[1]
                        hasSignal = (0..<Int(count)).contains { frame in
                            (left[frame].isFinite && left[frame] != 0) ||
                                (right[frame].isFinite && right[frame] != 0)
                        }
                    }
                } catch {
                    failure = error
                    ring.stop()
                    ring.markWriteFailure()
                }
            }
        }
    }
    private func closePart() throws {
        try file?.close()
        file = nil
        if partFrames > 0 {
            parts.append(.init(url: partURL, partial: partialURL, start: frames - partFrames, frames: partFrames))
            partFrames = 0
        }
    }

    private func rotatePart() throws {
        try closePart()
        let base = url.deletingPathExtension().lastPathComponent
        let name = base + String(format: "-part-%03d", parts.count + 1)
        partURL = url.deletingLastPathComponent().appendingPathComponent(name + ".aiff")
        partialURL = url.deletingLastPathComponent().appendingPathComponent(name + ".incomplete.aiff")
        file = try AIFFWriter(url: partialURL, format: buffer.format)
    }

    /// Close capture immediately. Finish before reusing the recording buffer.
    public func stopCapture() { ring.requestStop() }
    public func registerTrack(deck: UInt32, generation: UInt64, artist: String, title: String, guid: UInt64? = nil) {
        writerQueue.async { [self] in
            guard !finished else { return }
            trackMetadata["\(deck):\(generation)"] = .init(artist: artist, title: title, guid: guid)
        }
    }
    private func qualifiedTracks() -> [(frame: UInt64, metadata: TrackMetadata, guid: UInt64)]? {
        let pointer = ring.nativeAudioRenderPointer
        guard !tdj_recording_tracklist_overflowed(pointer) else { return nil }
        var tracks: [(frame: UInt64, metadata: TrackMetadata, guid: UInt64, order: UInt32)] = []
        for index in 0..<tdj_recording_tracklist_count(pointer) {
            var event = tdj_recorded_track()
            guard tdj_recording_tracklist_entry(pointer, index, &event),
                let metadata = trackMetadata["\(event.deck):\(event.generation)"], let guid = metadata.guid
            else { return nil }
            tracks.append((event.frame, metadata, guid, event.observation_order))
        }
        tracks.sort { $0.order < $1.order }
        return tracks.map { ($0.frame, $0.metadata, $0.guid) }
    }
    private func trackLine(frame: UInt64, artist: String, title: String) -> String {
        let seconds = Int(Double(frame) / sampleRate)
        let cleanArtist = artist.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(
            in: .whitespaces)
        let cleanTitle = title.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(
            in: .whitespaces)
        return String(
            format: "%02d:%02d:%02d - %@ - %@", seconds / 3600, (seconds / 60) % 60, seconds % 60,
            cleanArtist.isEmpty ? "Unknown Artist" : cleanArtist, cleanTitle.isEmpty ? "Unknown Track" : cleanTitle)
    }
    public func finish() async throws -> URL { try await finish(onWriterEnqueued: {}) }
    func finish(onWriterEnqueued: @Sendable () -> Void) async throws -> URL {
        stopCapture()
        return try await withCheckedThrowingContinuation { continuation in
            writerQueue.async(qos: .utility, flags: .enforceQoS) { [self] in
                timer?.cancel()
                timer = nil
                // Join an accepted sample copy on the writer, before the final drain.
                ring.stop()
                drain(finishing: true)
                do { try closePart() } catch { if failure == nil { failure = error } }
                file = nil
                finished = true
                do {
                    if let failure { throw failure }
                    if ring.droppedFrames > 0 { throw RecordingError.overflow(ring.droppedFrames) }
                    if tdj_recording_tracks_overflowed(ring.nativeAudioRenderPointer) {
                        throw RecordingError.tracklistOverflow
                    }
                    guard hasSignal else {
                        for partial in parts.isEmpty ? [partialURL] : parts.map(\.partial) {
                            try FileManager.default.removeItem(at: partial)
                        }
                        throw RecordingError.empty
                    }
                    var events: [(frame: UInt64, deck: UInt32, artist: String, title: String)] = []
                    for index in 0..<tdj_recording_track_count(ring.nativeAudioRenderPointer) {
                        var event = tdj_recorded_track()
                        guard tdj_recording_track(ring.nativeAudioRenderPointer, index, &event) else { continue }
                        let metadata = trackMetadata["\(event.deck):\(event.generation)"] ?? .init()
                        events.append((event.frame, event.deck, metadata.artist, metadata.title))
                    }
                    events.sort { $0.frame == $1.frame ? $0.deck < $1.deck : $0.frame < $1.frame }
                    let location = pendingLocation
                    let publishedBase = location.map { publishedURL(for: url, location: $0) } ?? url
                    let publishParts = parts.map { part in
                        (part, location.map { publishedURL(for: part.url, location: $0) } ?? part.url)
                    }
                    for (part, destination) in publishParts {
                        let start = UInt64(part.start)
                        let end = UInt64(part.start + part.frames)
                        let current = events.filter { $0.frame >= start && $0.frame < end }
                        var carried: [UInt32: (artist: String, title: String)] = [:]
                        for event in events where event.frame < start { carried[event.deck] = (event.artist, event.title) }
                        for event in current where event.frame == start { carried[event.deck] = nil }
                        var lines = carried.keys.sorted().compactMap { deck in
                            carried[deck].map { trackLine(frame: 0, artist: $0.artist, title: $0.title) }
                        }
                        lines += current.map { trackLine(frame: $0.frame - start, artist: $0.artist, title: $0.title) }
                        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
                        try text.write(to: destination.deletingPathExtension().appendingPathExtension("txt"), atomically: true, encoding: .utf8)
                    }
                    if parts.count > 1 {
                        let lines = events.map { trackLine(frame: $0.frame, artist: $0.artist, title: $0.title) }
                        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
                        let timeline = publishedBase.deletingPathExtension().appendingPathExtension("session.txt")
                        try text.write(to: timeline, atomically: true, encoding: .utf8)
                    }
                    let qualified = qualifiedTracks()
                    for (part, destination) in publishParts {
                        do { try FileManager.default.moveItem(at: part.partial, to: destination) } catch {
                            try? FileManager.default.removeItem(at: destination.deletingPathExtension().appendingPathExtension("txt"))
                            throw error
                        }
                        if let qualified {
                            let start = UInt64(part.start)
                            let end = start + UInt64(part.frames)
                            let rows = qualified.filter { $0.frame >= start && $0.frame < end }.map { event in
                                RecordingTracklist.XMLRow(
                                    seconds: UInt64(Double(event.frame - start) / sampleRate),
                                    artist: event.metadata.artist, title: event.metadata.title, guid: event.guid)
                            }
                            let xml = destination.deletingPathExtension().appendingPathExtension("xml")
                            try? RecordingTracklist.xml(rows).write(to: xml, options: .atomic)
                        }
                    }
                    continuation.resume(returning: publishedBase)
                } catch { continuation.resume(throwing: error) }
            }
            onWriterEnqueued()
        }
    }
    public static func savedRecordings(in directory: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return recordingURLs(in: files)
    }
    public static func savedRecordingSnapshot(in directory: URL)
        -> (recordings: [URL], tracklists: [URL: URL], interrupted: [URL])
    {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        let recordings = recordingURLs(in: files)
        let sidecarNames = Set(
            files.filter {
                $0.pathExtension == "txt"
                    && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            }.map(\.lastPathComponent))
        let tracklists = Dictionary(
            uniqueKeysWithValues: recordings.compactMap { audio -> (URL, URL)? in
                let sidecar = audio.deletingPathExtension().appendingPathExtension("txt")
                let regular =
                    sidecarNames.contains(sidecar.lastPathComponent)
                    || (try? sidecar.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                return regular ? (audio, sidecar) : nil
            })
        return (recordings, tracklists, interruptedRecordingURLs(in: files))
    }
    private static func recordingURLs(in files: [URL]) -> [URL] {
        files.filter {
            $0.pathExtension == "aiff" && !$0.lastPathComponent.hasSuffix(".incomplete.aiff")
                && !$0.lastPathComponent.hasPrefix(".recording-recovery-")
        }.sorted {
            $0.lastPathComponent > $1.lastPathComponent
        }
    }
}

// Explicit AIFF container selection avoids AVAudioFile's default AIFC container.
private final class AIFFWriter {
    private var file: ExtAudioFileRef?
    init(url: URL, format: AVAudioFormat) throws {
        var output = AudioStreamBasicDescription(
            mSampleRate: format.sampleRate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsBigEndian | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 6, mFramesPerPacket: 1, mBytesPerFrame: 6, mChannelsPerFrame: 2, mBitsPerChannel: 24,
            mReserved: 0)
        try check(ExtAudioFileCreateWithURL(url as CFURL, kAudioFileAIFFType, &output, nil, 0, &file))
        do {
            var client = format.streamDescription.pointee
            try check(
                ExtAudioFileSetProperty(
                    file!, kExtAudioFileProperty_ClientDataFormat,
                    UInt32(MemoryLayout<AudioStreamBasicDescription>.size), &client))
        } catch {
            if let file { ExtAudioFileDispose(file) }
            file = nil
            throw error
        }
    }
    deinit { if let file { ExtAudioFileDispose(file) } }
    func write(_ buffer: AVAudioPCMBuffer) throws {
        try check(ExtAudioFileWrite(file!, buffer.frameLength, buffer.audioBufferList))
    }
    func close() throws {
        guard let file else { return }
        self.file = nil
        try check(ExtAudioFileDispose(file))
    }
    private func check(_ status: OSStatus) throws {
        if status != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
