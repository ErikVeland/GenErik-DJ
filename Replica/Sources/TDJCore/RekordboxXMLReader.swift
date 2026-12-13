import Foundation

/// Maps capture records using existing library links and the decoded audio clock.
package struct RekordboxXMLReader: ExternalLibraryReader {
    package struct MediaLink: Sendable {
        let identity: String
        let sampleRate: Double
        let frameCount: Int64
        let completeHotCueExport: Bool
        let completeMemoryMarkExport: Bool

        package init(
            identity: String, sampleRate: Double, frameCount: Int64, completeHotCueExport: Bool = false,
            completeMemoryMarkExport: Bool = false
        ) {
            self.identity = identity
            self.sampleRate = sampleRate
            self.frameCount = frameCount
            self.completeHotCueExport = completeHotCueExport
            self.completeMemoryMarkExport = completeMemoryMarkExport
        }

        fileprivate var isValid: Bool {
            !identity.isEmpty && sampleRate.isFinite && sampleRate > 0 && frameCount > 0
        }

        fileprivate func frame(at seconds: Double, includesEnd: Bool = false) -> Double? {
            let frame = seconds * sampleRate
            let end = Double(frameCount)
            guard frame.isFinite, frame >= 0, includesEnd ? frame <= end : frame < end else { return nil }
            return frame
        }
    }

    private let libraryID: String
    private let keyNotation: KeyNotation?
    private let mediaLink: @Sendable (Int32, String) -> MediaLink?
    private let playlistID: @Sendable ([String]) -> String?
    private let folderID: @Sendable ([String]) -> String?

    package init(
        libraryID: String, keyNotation: KeyNotation?, mediaLink: @escaping @Sendable (Int32, String) -> MediaLink?,
        playlistID: @escaping @Sendable ([String]) -> String? = { _ in nil },
        folderID: @escaping @Sendable ([String]) -> String? = { _ in nil }
    ) {
        self.libraryID = libraryID
        self.keyNotation = keyNotation
        self.mediaLink = mediaLink
        self.playlistID = playlistID
        self.folderID = folderID
    }

    /// Resolves reviewed links using media revisions from the current provider capture.
    package init(
        state: ExternalLibrarySyncState, library: LibrarySnapshot, keyNotation: KeyNotation?,
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        playlistID: @escaping @Sendable ([String]) -> String? = { _ in nil },
        folderID: @escaping @Sendable ([String]) -> String? = { _ in nil },
        externalMediaRevision: @escaping @Sendable (String) -> ExternalLibraryRevision?
    ) throws {
        guard state.kind == .rekordbox else { throw ExternalLibrarySyncStoreError.invalidState }
        let links = try state.validatedTrackLinks()
        let library = links.isEmpty ? library : library.preparingTrackLookup()
        self.init(
            libraryID: state.libraryID, keyNotation: keyNotation,
            mediaLink: { id, location in
                guard let link = links[String(id)], link.matches(externalLocation: location),
                    let track = link.localTrack(in: library),
                    externalMediaRevision(location) == link.externalMediaRevision
                else { return nil }
                return .init(
                    identity: link.contentSHA256, sampleRate: track.analysis.sampleRate,
                    frameCount: track.analysis.frameCount, completeHotCueExport: completeHotCueExport,
                    completeMemoryMarkExport: completeMemoryMarkExport)
            }, playlistID: playlistID, folderID: folderID)
    }

    package func read(_ data: Data) throws -> ExternalLibrarySnapshot {
        try read(RekordboxXMLDocument.read(data))
    }

    package func read(_ document: RekordboxXMLDocument, checkWorkAllowed: () throws -> Void = {}) throws
        -> ExternalLibrarySnapshot
    {
        var trackIDs: [String: String] = [:]
        let tracks = try document.tracks.compactMap { track -> ExternalLibraryTrackSnapshot? in
            try checkWorkAllowed()
            guard let id = track.id else { return nil }
            let nativeID = String(id)
            trackIDs[track.location] = nativeID
            return mapTrack(track, id: id, nativeID: nativeID)
        }
        var seenPlaylistIDs = Set<String>()
        let playlists = try document.playlists.compactMap { playlist -> ExternalLibraryPlaylistSnapshot? in
            try checkWorkAllowed()
            guard let id = playlistID(playlist.path), !id.isEmpty, let name = playlist.path.last else { return nil }
            let identity = ExternalPlaylistIdentity(libraryID: libraryID, nativeID: id)
            guard seenPlaylistIDs.insert(id).inserted else {
                throw ExternalLibrarySyncError.duplicatePlaylistIdentity(identity)
            }
            let members = playlist.trackLocations.compactMap { trackIDs[$0] }
            let folder = Array(playlist.path.dropLast())
            let parent: ExternalFieldState<String>
            if folder.isEmpty {
                parent = .cleared
            } else if let id = folderID(folder), !id.isEmpty {
                parent = .value(id)
            } else {
                parent = .unknown
            }
            return .init(
                identity: identity, name: name, parentFolderID: parent,
                orderedTrackIDs: members.count == playlist.trackLocations.count ? .value(members) : .unknown)
        }
        return .init(
            kind: .rekordbox, libraryID: libraryID,
            sourceRevision: ExternalLibraryRevision(data: document.source).digest,
            tracks: tracks, playlists: playlists)
    }

    private func mapTrack(
        _ track: RekordboxXMLDocument.Track, id: Int32, nativeID: String
    ) -> ExternalLibraryTrackSnapshot {
        var record = ExternalLibraryTrackSnapshot(identity: .init(libraryID: libraryID, nativeID: nativeID))
        if let keyNotation, let rawKey = track.attributes["Tonality"], let key = try? keyNotation.parse(rawKey) {
            record.key = .value(key)
        }
        guard let link = mediaLink(id, track.location), link.isValid else { return record }
        record.mediaIdentity = .value(link.identity)
        if let grid = Self.grid(track.tempo, link: link) {
            record.beatGrid = .value(grid)
        }
        if let cues = Self.cues(track.marks, link: link) {
            record.cues = .value(cues)
        }
        if let memoryMarks = Self.memoryMarks(track.marks, link: link) {
            record.memoryMarks = .value(memoryMarks)
        }
        return record
    }

    private static func cues(_ marks: [RekordboxXMLDocument.Mark], link: MediaLink) -> [Int: PerformanceCue]? {
        guard link.completeHotCueExport else { return nil }
        var cues: [Int: PerformanceCue] = [:]
        for mark in marks where mark.slot >= 0 {
            guard (0..<8).contains(mark.slot), let cue = cue(mark, link: link) else { return nil }
            cues[mark.slot] = cue
        }
        // An export with no position records cannot establish a deliberate clear.
        return cues.isEmpty ? nil : cues
    }

    private static func memoryMarks(_ marks: [RekordboxXMLDocument.Mark], link: MediaLink) -> [PerformanceCue]? {
        guard link.completeMemoryMarkExport else { return nil }
        var result: [PerformanceCue] = []
        for mark in marks where mark.slot == -1 {
            guard let cue = cue(mark, link: link) else { return nil }
            result.append(cue)
        }
        return result.isEmpty ? nil : result
    }

    private static func cue(_ mark: RekordboxXMLDocument.Mark, link: MediaLink) -> PerformanceCue? {
        guard mark.type == 0 || mark.type == 4, let start = link.frame(at: mark.start) else { return nil }
        let end: Double?
        if mark.type == 4 {
            guard let seconds = mark.end, let loopEnd = link.frame(at: seconds, includesEnd: true), loopEnd > start
            else { return nil }
            end = loopEnd
        } else {
            end = nil
        }
        return .init(
            frame: start, loopEnd: end, kind: mark.type == 4 ? .loop : .cue,
            sectionName: mark.name.isEmpty ? nil : mark.name)
    }

    private static func grid(_ markers: [RekordboxXMLDocument.Tempo], link: MediaLink) -> ExternalLibraryBeatGrid? {
        guard markers.count < BeatGridMap.maximumAnchorCount,
            markers.allSatisfy({ $0.meter == "4/4" && (20...BeatGridMap.fastestSupportedBPM).contains($0.bpm) })
        else { return nil }
        let markers = markers.sorted { $0.start < $1.start }
        guard let first = markers.first, let firstFrame = link.frame(at: first.start) else { return nil }
        let downbeatOffset = (5 - first.beat) % 4
        if markers.count == 1 {
            let fixed = try? BeatGrid(
                bpm: first.bpm, anchorFrame: firstFrame, sampleRate: link.sampleRate, downbeatOffset: downbeatOffset)
            return fixed.map { ExternalLibraryBeatGrid(fixed: $0) }
        }

        var anchors = [BeatGridAnchor(beat: 0, frame: firstFrame)]
        var beat = 0.0
        for (previous, marker) in zip(markers, markers.dropFirst()) {
            guard let elapsedBeats = beatDistance(from: previous, to: marker), let frame = link.frame(at: marker.start)
            else { return nil }
            beat += elapsedBeats
            anchors.append(.init(beat: beat, frame: frame))
        }
        guard let last = markers.last, let lastAnchor = anchors.last else { return nil }
        // The final segment supplies the grid's tempo after the last vendor marker.
        let framesPerBeat = link.sampleRate * 60 / last.bpm
        let end = min(lastAnchor.frame + framesPerBeat, Double(link.frameCount).nextDown)
        anchors.append(.init(beat: beat + (end - lastAnchor.frame) / framesPerBeat, frame: end))
        let map = BeatGridMap(anchors: anchors, sampleRate: link.sampleRate, downbeatOffset: downbeatOffset)
        return try? ExternalLibraryBeatGrid(adaptive: map, frameCount: link.frameCount)
    }

    private static func beatDistance(
        from previous: RekordboxXMLDocument.Tempo, to marker: RekordboxXMLDocument.Tempo
    ) -> Double? {
        let elapsed = marker.start - previous.start
        let period = 60 / previous.bpm
        let beats = (elapsed / period).rounded()
        // Allow timestamp quantisation and the rounding of the reported BPM to two decimal places.
        let uncertainty = 0.001_001 + beats * (60 / (previous.bpm - 0.005) - period)
        guard beats.isFinite, beats >= 1, uncertainty < period / 2,
            abs(elapsed - beats * period) <= uncertainty,
            (Double(previous.beat - 1) + beats).truncatingRemainder(dividingBy: 4) == Double(marker.beat - 1)
        else { return nil }
        return beats
    }
}
