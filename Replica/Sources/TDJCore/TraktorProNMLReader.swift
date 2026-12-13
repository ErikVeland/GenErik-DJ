import Foundation

package enum TraktorProNMLReadError: LocalizedError, Equatable {
    case unsupportedCollection
    case invalidLocation
    case ambiguousLocation

    package var errorDescription: String? {
        switch self {
        case .unsupportedCollection: "Use a Traktor Pro 4 NML version 20 capture."
        case .invalidLocation: "Check that each Traktor entry has one complete location."
        case .ambiguousLocation: "Resolve the duplicate locations in the Traktor collection."
        }
    }
}

/// Retains the exact capture and the raw records needed to review future edits.
package struct TraktorProNMLDocument: Sendable {
    package struct Record: Sendable {
        package let raw: TraktorNMLElement
        package let locationKey: String
        package let nativeID: String?
        package let fileName: String

        var playlistKey: Data {
            let attributes = raw.children.first(where: { $0.name == "LOCATION" })?.attributes
            let key = ["VOLUME", "DIR", "FILE"].compactMap { attributes?[$0] }.joined()
            return Data(key.utf8)
        }

        fileprivate init(raw: TraktorNMLElement) throws {
            self.raw = raw
            let locations = raw.children.filter { $0.name == "LOCATION" }
            guard locations.count == 1, let fields = locations.first?.attributes,
                let volume = fields["VOLUME"], let directory = fields["DIR"],
                let filename = fields["FILE"], !filename.isEmpty
            else { throw TraktorProNMLReadError.invalidLocation }
            fileName = filename
            let location = [volume, directory, filename].map { "\($0.utf8.count):\($0)" }.joined()
            let locationKey = ExternalLibraryRevision(data: Data(location.utf8)).digest
            self.locationKey = locationKey
            if let audioID = raw.attributes["AUDIO_ID"], audioID.contains(where: { !$0.isWhitespace }) {
                nativeID = ExternalLibraryRevision(data: Data("\(locationKey):\(audioID)".utf8)).digest
            } else {
                nativeID = nil
            }
        }
    }

    package let source: Data
    package let sourceRevision: String
    package let summary: TraktorNMLReferenceSummary
    package let records: [Record]
    package let playlists: [TraktorProPlaylist]?

    package static func read(
        _ data: Data, includePlaylists: Bool = false, checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) throws -> Self {
        var records: [Record] = []
        var locations = Set<String>()
        var playlistSection: TraktorNMLElement?
        let capturePlaylists: ((TraktorNMLElement) throws -> Void)? =
            includePlaylists ? { playlistSection = $0 } : nil
        let summary = try TraktorNMLReferenceReader.scanPro4(
            data, checkCancellation: checkWorkAllowed, playlists: capturePlaylists
        ) { entry in
            let record = try Record(raw: entry)
            guard locations.insert(record.locationKey).inserted else { throw TraktorProNMLReadError.ambiguousLocation }
            records.append(record)
        }
        let playlists = try playlistSection.map {
            try TraktorProPlaylist.read($0, tracks: records, checkWorkAllowed: checkWorkAllowed)
        }
        let revision = ExternalLibraryRevision(data: data).digest
        try checkWorkAllowed()
        return .init(source: data, sourceRevision: revision, summary: summary, records: records, playlists: playlists)
    }
}

/// Maps preparation to existing track links after checking the current media revision.
package struct TraktorProNMLReader: ExternalLibraryReader {
    private let libraryID: String
    private let library: LibrarySnapshot
    private let links: [String: ExternalLibraryTrackLink]
    private let playlistIDs: Set<String>
    private let completeHotCueExport: Bool
    private let completeMemoryMarkExport: Bool
    private let externalMediaRevision: @Sendable (String) -> ExternalLibraryRevision?

    package init(
        state: ExternalLibrarySyncState, library: LibrarySnapshot, completeHotCueExport: Bool = false,
        completeMemoryMarkExport: Bool = false,
        externalMediaRevision: @escaping @Sendable (String) -> ExternalLibraryRevision?
    ) throws {
        guard state.kind == .traktorPro else { throw ExternalLibrarySyncStoreError.invalidState }
        libraryID = state.libraryID
        links = try state.validatedTrackLinks()
        playlistIDs = Set(state.collectionLinks?.playlists.map(\.identity.nativeID) ?? [])
        self.library = links.isEmpty ? library : library.preparingTrackLookup()
        self.completeHotCueExport = completeHotCueExport
        self.completeMemoryMarkExport = completeMemoryMarkExport
        self.externalMediaRevision = externalMediaRevision
    }

    package func read(_ data: Data) throws -> ExternalLibrarySnapshot {
        try read(TraktorProNMLDocument.read(data, includePlaylists: !playlistIDs.isEmpty))
    }

    package func read(
        _ document: TraktorProNMLDocument, checkWorkAllowed: () throws -> Void = {}
    ) throws -> ExternalLibrarySnapshot {
        let tracks = try document.records.compactMap { record -> ExternalLibraryTrackSnapshot? in
            try checkWorkAllowed()
            guard let id = record.nativeID else { return nil }
            var track = ExternalLibraryTrackSnapshot(identity: .init(libraryID: libraryID, nativeID: id))
            guard let link = links[id], link.matches(externalLocation: record.locationKey),
                let local = link.localTrack(in: library),
                externalMediaRevision(record.locationKey) == link.externalMediaRevision
            else { return track }
            track.mediaIdentity = .value(link.contentSHA256)
            let keys = record.raw.children.filter { $0.name == "MUSICAL_KEY" }
            if keys.count == 1, let code = keys.first?.attributes["VALUE"].flatMap(Int.init), (0..<24).contains(code) {
                track.key = .value(.init(tonic: code % 12, mode: code < 12 ? .major : .minor))
            }
            let marks = record.raw.children.filter { $0.name == "CUE_V2" }
            if let grid = Self.grid(marks, analysis: local.analysis) { track.beatGrid = .value(grid) }
            if completeHotCueExport || completeMemoryMarkExport, let slots = Self.slots(marks) {
                if completeHotCueExport, let cues = Self.cues(slots, analysis: local.analysis) {
                    track.cues = .value(cues)
                }
                if completeMemoryMarkExport, let memory = Self.memoryMarks(slots, analysis: local.analysis) {
                    track.memoryMarks = .value(memory)
                }
            }
            return track
        }
        let playlists = try mapPlaylists(document.playlists ?? [], tracks: tracks, checkWorkAllowed: checkWorkAllowed)
        return .init(
            kind: .traktorPro, libraryID: libraryID, sourceRevision: document.sourceRevision, tracks: tracks,
            playlists: playlists)
    }

    private func mapPlaylists(
        _ playlists: [TraktorProPlaylist], tracks: [ExternalLibraryTrackSnapshot], checkWorkAllowed: () throws -> Void
    ) throws -> [ExternalLibraryPlaylistSnapshot] {
        guard !playlists.isEmpty, !playlistIDs.isEmpty else { return [] }
        var verifiedTracks = Set<String>()
        for track in tracks {
            try checkWorkAllowed()
            if case .value = track.mediaIdentity { verifiedTracks.insert(track.identity.nativeID) }
        }
        return try playlists.compactMap { playlist in
            try checkWorkAllowed()
            guard playlistIDs.contains(playlist.nativeID) else { return nil }
            let identity = ExternalPlaylistIdentity(libraryID: libraryID, nativeID: playlist.nativeID)
            let parent: ExternalFieldState<String> = playlist.folderPath.isEmpty ? .cleared : .unknown
            var snapshot = ExternalLibraryPlaylistSnapshot(
                identity: identity, name: playlist.name, parentFolderID: parent)
            guard let members = playlist.members else { return snapshot }
            var order: [String] = []
            for member in members {
                try checkWorkAllowed()
                guard let id = member.trackID, verifiedTracks.contains(id) else { return snapshot }
                order.append(id)
            }
            snapshot.orderedTrackIDs = .value(order)
            return snapshot
        }
    }

    private struct GridMarker {
        let milliseconds: Double
        let frame: Double
        let bpm: Double

        init?(_ mark: TraktorNMLElement, analysis: AudioAnalysis, flexible: Bool) {
            let grids = mark.children.filter { $0.name == "GRID" }
            guard mark.attributes["TYPE"] == "4", let milliseconds = mark.attributes["START"].flatMap(Double.init),
                grids.count == 1, let grid = grids.first, let bpm = grid.attributes["BPM"].flatMap(Double.init),
                (20...BeatGridMap.fastestSupportedBPM).contains(bpm)
            else { return nil }
            let frame = milliseconds * analysis.sampleRate / 1000
            guard frame >= 0, frame < Double(analysis.frameCount) else { return nil }
            if flexible {
                guard mark.attributes["LEN"].flatMap(Double.init) == 0, grid.attributes.count == 1,
                    grid.children.isEmpty, grid.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { return nil }
            }
            self.milliseconds = milliseconds
            self.frame = frame
            self.bpm = bpm
        }

        /// Finds the whole beat count for a tempo zone with two known endpoints.
        func beats(to next: Self, sampleRate: Double) -> Double? {
            let elapsed = next.milliseconds - milliseconds
            let period = 60_000 / bpm
            let beats = (elapsed / period).rounded()
            // Allow one source frame and rounding of the archived single-precision values.
            let positionPrecision = Double(Float(milliseconds).ulp) + Double(Float(next.milliseconds).ulp)
            let longestPeriod = 60_000 / (bpm - Double(Float(bpm).ulp))
            let uncertainty = 1000 / sampleRate + positionPrecision + beats * (longestPeriod - period)
            guard beats >= 1, uncertainty < period / 2, abs(elapsed - beats * period) <= uncertainty else {
                return nil
            }
            return beats
        }
    }

    private static func grid(_ marks: [TraktorNMLElement], analysis: AudioAnalysis) -> ExternalLibraryBeatGrid? {
        let gridMarks = marks.filter { $0.attributes["TYPE"] == "4" || $0.children.contains { $0.name == "GRID" } }
        guard gridMarks.count < BeatGridMap.maximumAnchorCount else { return nil }
        let markers = gridMarks.compactMap { GridMarker($0, analysis: analysis, flexible: gridMarks.count > 1) }
            .sorted { $0.milliseconds < $1.milliseconds }
        guard markers.count == gridMarks.count, let first = markers.first, let last = markers.last else { return nil }
        if markers.count == 1 {
            return (try? BeatGrid(bpm: first.bpm, anchorFrame: first.frame, sampleRate: analysis.sampleRate))
                .map { .init(fixed: $0) }
        }

        var anchors = [BeatGridAnchor(beat: 0, frame: first.frame)]
        var beat = 0.0
        for (previous, marker) in zip(markers, markers.dropFirst()) {
            guard let distance = previous.beats(to: marker, sampleRate: analysis.sampleRate) else { return nil }
            beat += distance
            anchors.append(.init(beat: beat, frame: marker.frame))
        }
        // The final segment supplies the tempo after the last stored marker.
        let framesPerBeat = analysis.sampleRate * 60 / last.bpm
        let end = min(last.frame + framesPerBeat, Double(analysis.frameCount).nextDown)
        anchors.append(.init(beat: beat + (end - last.frame) / framesPerBeat, frame: end))
        let map = BeatGridMap(anchors: anchors, sampleRate: analysis.sampleRate)
        return try? ExternalLibraryBeatGrid(adaptive: map, frameCount: analysis.frameCount)
    }

    private static func slots(_ marks: [TraktorNMLElement]) -> [(Int, TraktorNMLElement)]? {
        let slots = marks.compactMap { mark -> (Int, TraktorNMLElement)? in
            guard let slot = mark.attributes["HOTCUE"].flatMap(Int.init), (-1..<8).contains(slot) else { return nil }
            return (slot, mark)
        }
        return slots.count == marks.count ? slots : nil
    }

    private static func cues(_ slots: [(Int, TraktorNMLElement)], analysis: AudioAnalysis) -> [Int: PerformanceCue]? {
        var result: [Int: PerformanceCue] = [:]
        for (slot, mark) in slots where slot >= 0 {
            guard let cue = cue(mark, analysis: analysis), cue.category != .grid,
                result.updateValue(cue, forKey: slot) == nil
            else {
                return nil
            }
        }
        return result.isEmpty ? nil : result
    }

    private static func memoryMarks(_ slots: [(Int, TraktorNMLElement)], analysis: AudioAnalysis) -> [PerformanceCue]? {
        var ordered: [Int: PerformanceCue] = [:]
        for (slot, mark) in slots where slot == -1 {
            guard let type = mark.attributes["TYPE"].flatMap(Int.init), (0...5).contains(type) else { return nil }
            if (1...4).contains(type) { continue }
            guard let order = mark.attributes["DISPL_ORDER"].flatMap(Int.init), order >= 0,
                let cue = cue(mark, analysis: analysis), ordered.updateValue(cue, forKey: order) == nil
            else { return nil }
        }
        return ordered.isEmpty ? nil : ordered.keys.sorted().compactMap { ordered[$0] }
    }

    private static func cue(_ mark: TraktorNMLElement, analysis: AudioAnalysis) -> PerformanceCue? {
        guard let type = mark.attributes["TYPE"].flatMap(Int.init),
            let start = frame(at: mark.attributes["START"], sampleRate: analysis.sampleRate)
        else { return nil }
        let name = mark.attributes["NAME"].flatMap { $0.isEmpty ? nil : $0 }
        let cue: PerformanceCue
        switch type {
        case 0, 4:
            guard Double(mark.attributes["LEN"] ?? "0") == 0 else { return nil }
            cue = .init(frame: start, kind: type == 4 ? .grid : .cue, sectionName: name)
        case 5:
            guard let length = frame(at: mark.attributes["LEN"], sampleRate: analysis.sampleRate) else { return nil }
            cue = .init(frame: start, loopEnd: start + length, kind: .loop, sectionName: name)
        default:
            return nil
        }
        return cue.fits(before: Double(analysis.frameCount)) ? cue : nil
    }

    private static func frame(at milliseconds: String?, sampleRate: Double) -> Double? {
        guard let value = milliseconds.flatMap(Double.init), value.isFinite else { return nil }
        return value * sampleRate / 1000
    }
}
