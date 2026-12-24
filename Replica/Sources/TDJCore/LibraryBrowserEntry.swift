import Foundation

public struct LibraryBrowserEntry: Sendable, Identifiable {
    public let id: String
    public let membershipID: String
    public let nativeItem: MusicLibraryItem?
    // A Music row without a prepared track needs only an empty reference.
    private final class PreparedTrack: Sendable {
        let value: Track
        init(_ value: Track) { self.value = value }
    }
    private let prepared: PreparedTrack?
    public var track: Track? { prepared?.value }
    public var gridClassification: TrackGridClassification {
        track.map(TrackGridClassification.init(track:)) ?? .unanalysed
    }
    public let title: String
    public let artist: String
    public let album: String
    public let genre: String?
    public let key: MusicalKey?
    public let bpm: Double?
    public var duration: Double? {
        CollectionSort.validDuration(track?.analysis.duration) ?? CollectionSort.validDuration(nativeItem?.duration)
    }
    let energyLevel: Int?
    public let canLoad: Bool
    /// Longer than the mix threshold, shown with a mix icon.
    public let isMix: Bool

    private let hint: BrowserPreparationHint?
    public init(nativeItem: MusicLibraryItem, track: Track? = nil, hint: BrowserPreparationHint? = nil) {
        let id = nativeItem.id
        self.init(id: id, membershipID: id, nativeItem: nativeItem, prepared: track.map(PreparedTrack.init), hint: hint)
    }
    public init(track: Track, nativeItem: MusicLibraryItem? = nil, hint: BrowserPreparationHint? = nil) {
        self.init(id: track.id, membershipID: track.id, nativeItem: nativeItem, prepared: PreparedTrack(track), hint: hint)
    }
    public func withOccurrenceID(_ id: String) -> Self {
        Self(id: id, membershipID: membershipID, nativeItem: nativeItem, prepared: prepared, hint: hint)
    }

    func localRecommendationEntry(mediaDirectory: URL, nativeCatalogIsCurrent: Bool) -> Self? {
        let files = FileManager.default
        if nativeCatalogIsCurrent, let nativeItem, nativeItem.isOnDevice, let url = nativeItem.assetURL,
            !url.isFileURL || files.isReadableFile(atPath: url.path)
        {
            return self
        }
        guard let track, track.nativeLibraryOnly != true,
            files.isReadableFile(atPath: mediaDirectory.appendingPathComponent(track.mediaFilename).path)
        else { return nil }
        if nativeItem?.isOnDevice == true {
            return Self(id: id, membershipID: membershipID, nativeItem: nil, prepared: prepared, hint: hint)
        }
        return self
    }

    private init(
        id: String, membershipID: String, nativeItem: MusicLibraryItem?, prepared: PreparedTrack?, hint: BrowserPreparationHint?
    ) {
        self.hint = hint
        self.id = id
        self.membershipID = membershipID
        self.nativeItem = nativeItem
        self.prepared = prepared
        let track = prepared?.value
        title = nativeItem?.title ?? track?.title ?? ""
        artist = nativeItem?.artist ?? track?.artist ?? ""
        album = nativeItem?.album ?? track?.album ?? ""
        genre = nativeItem?.genre ?? track?.genre
        // Prepared values win; collection or first-minute results fill the rest.
        key = track?.key ?? hint?.key
        bpm = track?.bpm ?? hint?.bpm
        energyLevel = (track?.analysis.musicalEnergy?.level ?? hint?.energyLevel).flatMap {
            (0...10).contains($0) ? $0 : nil
        }
        isMix =
            hint?.isMix == true || NativeAnalysisPlan.isMix(duration: nativeItem?.duration ?? track?.analysis.duration)
        canLoad = (track != nil && track?.nativeLibraryOnly != true) || nativeItem?.isOnDevice == true
    }
}
