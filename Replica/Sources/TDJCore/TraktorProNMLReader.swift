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

    package static func read(
        _ data: Data, checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) throws -> Self {
        var records: [Record] = []
        var locations = Set<String>()
        let summary = try TraktorNMLReferenceReader.scanPro4(data, checkCancellation: checkWorkAllowed) { entry in
            let record = try Record(raw: entry)
            guard locations.insert(record.locationKey).inserted else { throw TraktorProNMLReadError.ambiguousLocation }
            records.append(record)
        }
        let revision = ExternalLibraryRevision(data: data).digest
        try checkWorkAllowed()
        return .init(source: data, sourceRevision: revision, summary: summary, records: records)
    }
}

/// Maps preparation to existing track links after checking the current media revision.
package struct TraktorProNMLReader: ExternalLibraryReader {
    private let libraryID: String
    private let library: LibrarySnapshot
    private let links: [String: ExternalLibraryTrackLink]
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
        self.library = links.isEmpty ? library : library.preparingTrackLookup()
        self.completeHotCueExport = completeHotCueExport
        self.completeMemoryMarkExport = completeMemoryMarkExport
        self.externalMediaRevision = externalMediaRevision
    }

    package func read(_ data: Data) throws -> ExternalLibrarySnapshot {
        try read(TraktorProNMLDocument.read(data))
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
            if let grid = Self.grid(marks, analysis: local.analysis) { track.beatGrid = .value(.init(fixed: grid)) }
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
        return .init(
            kind: .traktorPro, libraryID: libraryID, sourceRevision: document.sourceRevision, tracks: tracks,
            playlists: [])
    }

    private static func grid(_ marks: [TraktorNMLElement], analysis: AudioAnalysis) -> BeatGrid? {
        let markers = marks.filter { $0.attributes["TYPE"] == "4" || $0.children.contains { $0.name == "GRID" } }
        guard markers.count == 1, let marker = markers.first, marker.attributes["TYPE"] == "4",
            let frame = frame(at: marker.attributes["START"], sampleRate: analysis.sampleRate),
            frame >= 0, frame < Double(analysis.frameCount)
        else { return nil }
        let grids = marker.children.filter { $0.name == "GRID" }
        guard grids.count == 1, let bpm = grids.first?.attributes["BPM"].flatMap(Double.init),
            (20...BeatGridMap.fastestSupportedBPM).contains(bpm)
        else { return nil }
        return try? BeatGrid(bpm: bpm, anchorFrame: frame, sampleRate: analysis.sampleRate)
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
