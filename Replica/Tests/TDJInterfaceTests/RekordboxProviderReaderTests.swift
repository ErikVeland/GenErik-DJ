import Foundation
import Testing
import os

@testable import TDJCore
@testable import TDJInterface

private struct RekordboxProviderFixture {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let audio = Data(repeating: 0x55, count: 3 * 1_048_576 + 7)
    let reviewedLocation = "/Desktop/Music/One.wav"
    let unlinkedLocation = "/Desktop/Music/Two.wav"
    let library: LibrarySnapshot
    let state: ExternalLibrarySyncState

    var xml: URL { root.appendingPathComponent("collection.xml") }
    var reviewed: URL { root.appendingPathComponent("provider-one.wav") }
    var unused: URL { root.appendingPathComponent("provider-two.wav") }
    var mediaURLs: [String: URL] { [reviewedLocation: reviewed, unlinkedLocation: unused] }

    init() throws {
        let revision = ExternalLibraryRevision(data: audio)
        let track = try Track(
            title: "One", mediaFilename: "one.wav",
            analysis: .init(
                implementation: "fixture", configurationID: "fixture", contentSHA256: revision.digest,
                sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512, waveform: [],
                bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: []))
        var library = LibrarySnapshot()
        library.tracks = [track]
        self.library = library
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: "rk:provider", sourceRevision: "e1", tracks: [], playlists: [])
        state = .init(
            kind: common.kind, libraryID: common.libraryID, commonSnapshot: common, localRevision: "l1",
            externalRevision: common.sourceRevision,
            trackLinks: [
                .init(
                    identity: .init(libraryID: common.libraryID, nativeID: "101"), trackID: track.id,
                    contentSHA256: revision.digest, externalLocation: reviewedLocation, externalMediaRevision: revision)
            ])

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let collection = """
            <DJ_PLAYLISTS Version="1.0.0">
              <COLLECTION Entries="2">
                <TRACK TrackID="101" Location="file://\(reviewedLocation)">
                  <TEMPO Inizio="0.125" Bpm="120" Metro="4/4" Battito="1"/>
                  <POSITION_MARK Name="Hot" Type="0" Start="0.25" Num="0"/>
                  <POSITION_MARK Name="Loop" Type="4" Start="1" End="2" Num="-1"/>
                </TRACK>
                <TRACK TrackID="202" Location="file://\(unlinkedLocation)"/>
              </COLLECTION>
              <PLAYLISTS><NODE Type="0" Name="ROOT" Count="0"/></PLAYLISTS>
            </DJ_PLAYLISTS>
            """
        try Data(collection.utf8).write(to: xml)
        try audio.write(to: reviewed)
        try audio.write(to: unused)
    }
}

@Test func rekordboxProviderCreatesAReviewedLinkWithOnlyAgreedBaselineFields() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    var library = source.library
    let id = library.tracks[0].id
    let grid = try BeatGrid(bpm: 120, anchorFrame: 6_000, sampleRate: 48_000)
    library.tracks[0].preparation.grid = grid
    var performance = PerformancePreparation()
    performance.memoryMarksByTrack = [id: [.init(frame: 24_000, loopEnd: 72_000, kind: .loop)]]
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = RekordboxLinkSetup(access: access)
    let store = try ExternalLibrarySyncStore(root: source.root.appendingPathComponent("sync-state"))
    let preview = try await setup.prepare(
        export: source.xml, mediaByNativeID: ["101": source.reviewed], library: library, performance: performance,
        completeMemoryMarkExport: true, checkWorkAllowed: {})
    #expect(preview.matches.map(\.nativeID) == ["101"])
    #expect(preview.matches.map(\.localTrackID) == [id])
    #expect(try FileManager.default.contentsOfDirectory(atPath: store.root.path).isEmpty)

    let saved = try await setup.save(
        preview, in: store, library: library, performance: performance, checkWorkAllowed: {})
    #expect(saved.commonSnapshot.tracks.count == 1 && saved.trackLinks.count == 1)
    #expect(saved.commonSnapshot.tracks[0].beatGrid == .value(.init(fixed: grid)))
    #expect(saved.commonSnapshot.tracks[0].memoryMarks == .unknown)
    let reopened = try store.load(kind: .rekordbox, libraryID: saved.libraryID)
    #expect(reopened == saved)
    let external = try await RekordboxProviderReader(access: access).readSaved(
        state: saved, library: library, completeMemoryMarkExport: true, checkWorkAllowed: {})
    #expect(external.tracks.first?.mediaIdentity == .value(id))
    #expect(external.tracks.first?.memoryMarks != .unknown)
    await #expect(throws: RekordboxLinkSetupError.alreadyLinked) {
        try await setup.save(preview, in: store, library: library, performance: performance, checkWorkAllowed: {})
    }
}

@Test func rekordboxProviderRejectsUnmatchedAndAmbiguousInitialLinks() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = RekordboxLinkSetup(access: access)
    await #expect(throws: RekordboxLinkSetupError.ambiguousTrack) {
        try await setup.prepare(
            export: source.xml, mediaByNativeID: ["101": source.reviewed, "202": source.unused],
            library: source.library,
            performance: PerformancePreparation(), checkWorkAllowed: {})
    }
    await #expect(throws: RekordboxLinkSetupError.unmatchedTrack) {
        try await setup.prepare(
            export: source.xml, mediaByNativeID: ["999": source.reviewed], library: source.library,
            performance: PerformancePreparation(), checkWorkAllowed: {})
    }
    try Data(repeating: 0x11, count: source.audio.count).write(to: source.reviewed)
    await #expect(throws: RekordboxLinkSetupError.unmatchedTrack) {
        try await setup.prepare(
            export: source.xml, mediaByNativeID: ["101": source.reviewed], library: source.library,
            performance: PerformancePreparation(), checkWorkAllowed: {})
    }
}

@Test func rekordboxProviderRejectsAnInitialLinkReviewAfterTheExportChanges() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = RekordboxLinkSetup(access: access)
    let store = try ExternalLibrarySyncStore(root: source.root.appendingPathComponent("sync-state"))
    let preview = try await setup.prepare(
        export: source.xml, mediaByNativeID: ["101": source.reviewed], library: source.library,
        performance: PerformancePreparation(), checkWorkAllowed: {})
    let text = try String(contentsOf: source.xml, encoding: .utf8)
    try Data(text.replacingOccurrences(of: "0.125", with: "0.250").utf8).write(to: source.xml)
    await #expect(throws: RekordboxLinkSetupError.staleReview) {
        try await setup.save(
            preview, in: store, library: source.library, performance: PerformancePreparation(), checkWorkAllowed: {})
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: store.root.path).isEmpty)
}

@Test @MainActor func rekordboxProviderSettingsInspectSaveAndReopenSelectedLinks() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let workspace = try WorkspaceStore(root: source.root.appendingPathComponent("application"))
    try workspace.save(source.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = RekordboxLinkSettings(model: model, links: .init(access: access))
    #expect(try await setup.savedLinks().isEmpty)
    let inspected = try await setup.inspect(source.xml)
    #expect(inspected.records.map(\.id) == ["101", "202"])
    #expect(inspected.records.first?.title == "One.wav")
    let preview = try await setup.prepare(inspected, mediaByNativeID: ["101": source.reviewed])
    #expect(preview.matches.first?.localTrackID == source.library.tracks[0].id)
    #expect(try await setup.savedLinks().isEmpty)
    try await setup.save(preview)
    let reopened = RekordboxLinkSettings(model: model, links: .init(access: access))
    let saved = try await reopened.savedLinks()
    #expect(saved.map(\.title) == ["collection.xml"])
    #expect(saved.map(\.trackCount) == [1])
    #expect(try workspace.load(includeWaveforms: false).tracks.map(\.id) == source.library.tracks.map(\.id))
}

@Test @MainActor func rekordboxProviderSettingsRejectAnExportChangedAfterListingItsRecords() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let workspace = try WorkspaceStore(root: source.root.appendingPathComponent("application"))
    try workspace.save(source.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = RekordboxLinkSettings(model: model, links: .init(access: access))
    let inspected = try await setup.inspect(source.xml)
    let text = try String(contentsOf: source.xml, encoding: .utf8)
    try Data(text.replacingOccurrences(of: "0.125", with: "0.250").utf8).write(to: source.xml)
    await #expect(throws: RekordboxLinkSetupError.staleReview) {
        try await setup.prepare(inspected, mediaByNativeID: ["101": source.reviewed])
    }
    #expect(try await setup.savedLinks().isEmpty)
}

@Test(arguments: [true, false]) @MainActor func rekordboxProviderSettingsLinksExistingPlaylistsAndFolders(
    matchingOrder: Bool
) async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let workspace = try WorkspaceStore(root: source.root.appendingPathComponent("application"))
    try workspace.save(source.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let reader = RekordboxProviderReader(access: access)
    let settings = RekordboxLinkSettings(model: model, links: .init(access: access), reader: reader)

    let tree = """
        <NODE Type="0" Name="ROOT" Count="1">
          <NODE Type="0" Name="Música / 夜" Count="1">
            <NODE Type="1" Name="Private list" KeyType="0" Entries="2"><TRACK Key="101"/><TRACK Key="101"/></NODE>
          </NODE>
        </NODE>
        """
    let template = try String(contentsOf: source.xml, encoding: .utf8)
    let xml = Data(
        template.replacingOccurrences(of: "<NODE Type=\"0\" Name=\"ROOT\" Count=\"0\"/>", with: tree).utf8)
    try xml.write(to: source.xml)
    let report: [String: Any] = [
        "schema_version": 1, "xml_sha256": ExternalLibraryRevision(data: xml).digest,
        "playlists": [
            [
                "native_id": "list-1", "member_count": 2,
                "record_fingerprint": "ad363838619263f1978569fdb5fd404cc078be4635fc84a66784c5e7f9db241c",
                "path_fingerprint": "1aec8849d6887ffcabfd846cda060aab999c9e4d4a3b59d79d4691541ed96b8a",
            ]
        ],
        "folders": [
            [
                "native_id": "folder-a",
                "record_fingerprint": "fb9da195b2f419fbeeccd13d3bd8ce7a02a9853ba003d6751bac5c7c7ab3b186",
                "path_fingerprint": "c42a1978cf2772ef1511df07e187a867b87a0c8d9be4ff8c8e4ee0009128d1b2",
            ]
        ],
    ]
    let reportURL = source.root.appendingPathComponent("playlist-identities.json")
    try JSONSerialization.data(withJSONObject: report).write(to: reportURL)
    let inspectedTracks = try await settings.inspect(source.xml)
    let reviewedTracks = try await settings.prepare(inspectedTracks, mediaByNativeID: ["101": source.reviewed])
    try await settings.save(reviewedTracks)
    let links = try await settings.savedLinks()
    let libraryID = try #require(links.first?.id)
    let syncStore = try ExternalLibrarySyncStore(root: workspace.root.appendingPathComponent("external-library-sync"))
    let before = try syncStore.load(kind: .rekordbox, libraryID: libraryID)

    let trackID = source.library.tracks[0].id
    var local = CollectionPlaylists()
    let folderID = try local.addFolder(named: "Local folder")
    try local.add(trackIDs: [trackID], name: "Local set")
    let playlist = try #require(local.playlists.first)
    let localMembers = matchingOrder ? [trackID, trackID] : [trackID]
    try local.applyReviewedPlaylist(playlist, trackIDs: localMembers, parentFolderID: folderID)
    let localCollection = local
    try await model.collectionPlaylists.update { _, _ in localCollection }

    let folderReview = try await settings.inspectPlaylistLinks(libraryID: libraryID, reportURL: reportURL)
    #expect(folderReview.vendorFolders.first?.title == "Música / 夜")
    #expect(folderReview.localFolders.first?.title == "Local folder")
    try await settings.savePlaylistLink(folderReview, kind: .folder, nativeID: "folder-a", localID: folderID)
    await #expect(throws: ExternalLibraryPlaylistLinkError.staleReview) {
        try await settings.savePlaylistLink(folderReview, kind: .folder, nativeID: "folder-a", localID: folderID)
    }

    let review = try await settings.inspectPlaylistLinks(libraryID: libraryID, reportURL: reportURL)
    #expect(review.vendorPlaylists.first?.title == "Música / 夜 / Private list")
    #expect(review.localPlaylists.first?.title == "Local folder / Local set")
    #expect(review.vendorFolders.isEmpty)
    try (xml + Data("<!-- refreshed -->".utf8)).write(to: source.xml)
    await #expect(throws: RekordboxPlaylistIdentityError.staleExport) {
        try await settings.savePlaylistLink(review, kind: .playlist, nativeID: "list-1", localID: playlist.id)
    }
    try xml.write(to: source.xml)
    try await settings.savePlaylistLink(review, kind: .playlist, nativeID: "list-1", localID: playlist.id)
    let result = try syncStore.load(kind: .rekordbox, libraryID: libraryID)
    let saved = try #require(result)
    #expect(saved.trackLinks == before?.trackLinks)
    #expect(saved.commonSnapshot.tracks == before?.commonSnapshot.tracks)
    #expect(saved.collectionLinks?.playlists.first?.localID == playlist.id)
    let expectedOrder: ExternalFieldState<[String]> = matchingOrder ? .value(["101", "101"]) : .unknown
    #expect(saved.commonSnapshot.playlists.first?.orderedTrackIDs == expectedOrder)
    #expect(saved.commonSnapshot.playlists.first?.parentFolderID == .value("folder-a"))
    let next = try await settings.inspectPlaylistLinks(libraryID: libraryID, reportURL: reportURL)
    #expect(next.vendorPlaylists.isEmpty)
    #expect(model.collectionPlaylists.value == localCollection)

    let initial = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
    #expect(initial.localChanges.isEmpty)
    if !matchingOrder {
        #expect(initial.conflicts.map(\.field) == [.orderedTrackIDs])
        #expect(!initial.canApply)
        await #expect(throws: ExternalLibrarySettingsReviewError.unresolvedConflicts) {
            try await settings.apply(initial)
        }
        #expect(model.collectionPlaylists.value == localCollection)
        #expect(initial.conflicts.first?.canUseExternal == true)
        let placement = try await model.collectionPlaylists.folderChoices(for: playlist.id)
        try await model.collectionPlaylists.movePlaylist(try #require(placement.playlist), to: nil)
        await #expect(throws: ExternalLibraryLocalPlaylistSyncError.staleReview) {
            try await settings.useRekordboxValue(for: 0, in: initial)
        }
        let refreshed = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
        #expect(refreshed.conflicts.first?.canUseExternal == true)
        #expect(refreshed.externalChanges.map(\.field) == [.parentFolderID])
        try await settings.useRekordboxValue(for: 0, in: refreshed)
        #expect(model.collectionPlaylists.value.playlists.first?.trackIDs == [trackID, trackID])
        #expect(model.collectionPlaylists.value.playlists.first?.parentFolderID == nil)
        let checkpoint = try syncStore.load(kind: .rekordbox, libraryID: libraryID)
        #expect(checkpoint?.commonSnapshot.playlists.first?.orderedTrackIDs == .value(["101", "101"]))
        #expect(checkpoint?.commonSnapshot.playlists.first?.parentFolderID == .value("folder-a"))
        let pending = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
        #expect(pending.conflicts.isEmpty)
        #expect(pending.externalChanges.map(\.field) == [.parentFolderID])
        return
    }

    #expect(initial.conflicts.isEmpty)
    try await model.collectionPlaylists.update { collection, _ in
        let current = try #require(collection.playlists.first)
        var updated = collection
        try updated.applyReviewedPlaylist(current, trackIDs: current.trackIDs, parentFolderID: nil)
        return updated
    }
    let changed = Data(
        String(decoding: xml, as: UTF8.self)
            .replacingOccurrences(
                of: "Entries=\"2\"><TRACK Key=\"101\"/><TRACK Key=\"101\"/>",
                with: "Entries=\"1\"><TRACK Key=\"101\"/>"
            ).utf8)
    try changed.write(to: source.xml)
    var changedReport = report
    changedReport["xml_sha256"] = ExternalLibraryRevision(data: changed).digest
    var playlistRecords = try #require(changedReport["playlists"] as? [[String: Any]])
    playlistRecords[0]["member_count"] = 1
    changedReport["playlists"] = playlistRecords
    try JSONSerialization.data(withJSONObject: changedReport).write(to: reportURL)

    let reviewChange = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
    #expect(reviewChange.conflicts.isEmpty)
    #expect(reviewChange.canApply)
    #expect(reviewChange.localChanges.map(\.field) == [.orderedTrackIDs])
    #expect(reviewChange.localChanges.first?.value == "1. One")
    #expect(reviewChange.externalChanges.map(\.field) == [.parentFolderID])
    #expect(reviewChange.externalChanges.first?.value == "Root")
    try (changed + Data("<!-- refreshed -->".utf8)).write(to: source.xml)
    await #expect(throws: RekordboxPlaylistIdentityError.staleExport) {
        try await settings.apply(reviewChange)
    }
    #expect(model.collectionPlaylists.value.playlists.first?.trackIDs == [trackID, trackID])
    try changed.write(to: source.xml)
    try await settings.apply(reviewChange)
    let savedCollection = try CollectionPlaylists.load(
        from: workspace.root.appendingPathComponent("collection-playlists.json"))
    #expect(savedCollection.playlists.first?.id == playlist.id)
    #expect(savedCollection.playlists.first?.trackIDs == [trackID])
    #expect(savedCollection.playlists.first?.parentFolderID == nil)
    let checkpoint = try syncStore.load(kind: .rekordbox, libraryID: libraryID)
    #expect(checkpoint?.commonSnapshot.playlists.first?.orderedTrackIDs == .value(["101"]))
    #expect(checkpoint?.commonSnapshot.playlists.first?.parentFolderID == .value("folder-a"))
    let pending = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
    #expect(pending.localChanges.isEmpty)
    #expect(pending.externalChanges.map(\.field) == [.parentFolderID])
    #expect(!pending.canApply)

    let rootTree = """
        <NODE Type="0" Name="ROOT" Count="1">
          <NODE Type="1" Name="Private list" KeyType="0" Entries="1"><TRACK Key="101"/></NODE>
        </NODE>
        """
    let rootExport = Data(
        template.replacingOccurrences(of: "<NODE Type=\"0\" Name=\"ROOT\" Count=\"0\"/>", with: rootTree).utf8)
    try rootExport.write(to: source.xml)
    var rootReport = changedReport
    rootReport["xml_sha256"] = ExternalLibraryRevision(data: rootExport).digest
    playlistRecords[0]["path_fingerprint"] = "76bfa17ead99fb2b51bdc79aaae6c74d3c128b2fa45e83575b5708bf5904de19"
    rootReport["playlists"] = playlistRecords
    rootReport["folders"] = [] as [[String: String]]
    try JSONSerialization.data(withJSONObject: rootReport).write(to: reportURL)
    let matched = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
    #expect(matched.localChanges.isEmpty && matched.externalChanges.isEmpty)
    #expect(matched.canConfirmMatches)
    try await settings.apply(matched)
    let matchingCheckpoint = try syncStore.load(kind: .rekordbox, libraryID: libraryID)
    #expect(matchingCheckpoint?.commonSnapshot.playlists.first?.parentFolderID == .cleared)

    try changed.write(to: source.xml)
    try JSONSerialization.data(withJSONObject: changedReport).write(to: reportURL)
    let movement = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
    #expect(movement.canApply)
    #expect(movement.localChanges.map(\.field) == [.parentFolderID])
    #expect(movement.localChanges.first?.value == "Local folder")
    try await settings.apply(movement)
    #expect(model.collectionPlaylists.value.playlists.first?.parentFolderID == folderID)
}

@Test @MainActor func rekordboxProviderSettingsReviewsExactGridBeforeApplyingIt() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedGridReviewFixture(source)
    try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync")).save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    let review = try await settings.reviewGrids(libraryID: state.libraryID)
    #expect(review.canApply && review.conflicts.isEmpty)
    #expect(review.localChanges.map(\.field) == [.beatGrid])
    #expect(review.localChanges.first?.track.title == "One")
    #expect(review.localChanges.first?.value.contains("0.125 s") == true)
    let id = source.library.tracks[0].id
    #expect(try model.store.load(includeWaveforms: false).track(id: id)?.grid?.anchorFrame == 0)
    try await settings.apply(review)
    #expect(try model.store.load(includeWaveforms: false).track(id: id)?.grid?.anchorFrame == 6_000)
}

@Test @MainActor func rekordboxProviderSettingsReviewsAndConfirmsAnExactKey() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedGridReviewFixture(source, gridLocked: true)
    let store = try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync"))
    try store.save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    let xml = try String(contentsOf: source.xml, encoding: .utf8)
    let export = Data(xml.replacingOccurrences(of: #"TrackID="101""#, with: #"TrackID="101" Tonality="8A""#).utf8)
    try export.write(to: source.xml)
    let unknown = try await settings.reviewKeys(libraryID: state.libraryID, notation: .musical)
    #expect(unknown.hasVerifiedKeys == false)
    #expect(unknown.localChanges.isEmpty && !unknown.canApply)

    let review = try await settings.reviewKeys(libraryID: state.libraryID, notation: .camelot)
    #expect(review.hasVerifiedKeys == true)
    #expect(review.canApply && review.conflicts.isEmpty)
    #expect(review.localChanges.map(\.field) == [.key])
    #expect(review.localChanges.first?.value == "Am")
    let before = try #require(model.store.load(includeWaveforms: false).tracks.first)
    let cues = model.performance.cues
    model.loaded[.a] = before.id
    await #expect(throws: ExternalLibraryLocalPreparationSyncError.protectedKey) { try await settings.apply(review) }
    model.loaded[.a] = nil
    try await settings.apply(review)
    let saved = try #require(model.store.load(includeWaveforms: false).tracks.first)
    let key = MusicalKey(tonic: 9, mode: .minor)
    #expect(saved.preparation.correctedKey == key)
    #expect(saved.preparation.gridLocked && saved.grid == before.grid)
    #expect(model.performance.cues == cues)
    #expect(saved.keyGovernance?.events.last?.action == "preparationEdit")
    #expect(try Data(contentsOf: source.xml) == export)
    let confirmed = try store.load(kind: .rekordbox, libraryID: state.libraryID)
    #expect(confirmed?.commonSnapshot.tracks.first?.key == .value(key))
    #expect(confirmed?.commonSnapshot.tracks.first?.beatGrid == state.commonSnapshot.tracks.first?.beatGrid)
    let replay = try await settings.reviewKeys(libraryID: state.libraryID, notation: .camelot)
    #expect(!replay.canApply && replay.conflicts.isEmpty)
}

@Test @MainActor func rekordboxProviderSettingsConfirmsMatchingKeysOnAnExistingLink() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedGridReviewFixture(source, baselineKeyKnown: false)
    let store = try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync"))
    try store.save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    let xml = try String(contentsOf: source.xml, encoding: .utf8)
    let matching = xml.replacingOccurrences(of: #"TrackID="101""#, with: #"TrackID="101" Tonality="Bbm""#)
    try Data(matching.utf8).write(to: source.xml)
    let review = try await settings.reviewKeys(libraryID: state.libraryID, notation: .musical)
    #expect(review.canConfirmMatches && review.localChanges.isEmpty)
    #expect(try store.load(kind: .rekordbox, libraryID: state.libraryID) == state)
    let original = try Data(contentsOf: model.store.libraryURL)
    try await settings.apply(review)
    #expect(try Data(contentsOf: model.store.libraryURL) == original)
    #expect(
        try store.load(kind: .rekordbox, libraryID: state.libraryID)?.commonSnapshot.tracks.first?.key
            == .value(.init(tonic: 10, mode: .minor)))

    let workspace = try await model.service
    var local = try #require(model.library.tracks.first).preparation
    local.correctedKey = .init(tonic: 7, mode: .minor)
    _ = try await workspace.updatePreparation(trackID: source.library.tracks[0].id, preparation: local)
    let outgoing = try await settings.reviewKeys(libraryID: state.libraryID, notation: .musical)
    #expect(!outgoing.canApply && outgoing.externalChanges.map(\.field) == [.key])
    #expect(outgoing.externalChanges.first?.value == "Gm")
    try Data(matching.replacingOccurrences(of: "Bbm", with: "Am").utf8).write(to: source.xml)
    let conflict = try await settings.reviewKeys(libraryID: state.libraryID, notation: .musical)
    #expect(!conflict.canApply && conflict.conflicts.map(\.field) == [.key])
    await #expect(throws: ExternalLibrarySettingsReviewError.unresolvedConflicts) { try await settings.apply(conflict) }
    #expect(try model.store.load(includeWaveforms: false).tracks.first?.preparation.correctedKey == local.correctedKey)
    let candidate = try #require(conflict.conflicts.first)
    #expect(candidate.canUseExternal)
    try await settings.useRekordboxValue(for: candidate.id, in: conflict)
    let saved = try #require(model.store.load(includeWaveforms: false).tracks.first)
    #expect(saved.preparation.correctedKey == .init(tonic: 9, mode: .minor))
    #expect(saved.grid == local.grid)
    let after = try await settings.reviewKeys(libraryID: state.libraryID, notation: .musical)
    #expect(after.conflicts.isEmpty && after.localChanges.isEmpty)
}

@Test @MainActor func rekordboxProviderSettingsReviewsCueCoverageAndKeepsOutgoingChangesPending() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedCueReviewFixture(source)
    try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync")).save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    await #expect(throws: ExternalLibrarySettingsReviewError.coverageRequired) {
        try await settings.reviewCues(libraryID: state.libraryID, coverage: .init())
    }
    let coverage = ExternalLibraryCueCoverage(hotCues: true, memoryMarks: true)
    let id = source.library.tracks[0].id
    model.performance.cues[id]?[0]?.frame = 15_000
    let export = try Data(contentsOf: source.xml)
    let review = try await settings.reviewCues(libraryID: state.libraryID, coverage: coverage)
    #expect(review.canApply)
    #expect(review.localChanges.map(\.field) == [.memoryMarks])
    #expect(review.localChanges.first?.value.contains("1.000 s") == true)
    #expect(review.externalChanges.map(\.field) == [.cues])
    #expect(review.externalChanges.first?.value.contains("Slot 1") == true)
    try await settings.apply(review)
    #expect(model.performance.memoryMarksByTrack?[id]?.first?.frame == 48_000)
    #expect(try Data(contentsOf: source.xml) == export)
    let remaining = try await settings.reviewCues(libraryID: state.libraryID, coverage: coverage)
    #expect(remaining.localChanges.isEmpty && remaining.externalChanges.map(\.field) == [.cues])
}

@Test @MainActor func rekordboxProviderSettingsRequiresAChoiceForCompetingMemoryLoops() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedCueReviewFixture(source)
    try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync")).save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    let id = source.library.tracks[0].id
    let manual = PerformanceCue(frame: 4_800, kind: .cue, sectionName: "Manual")
    model.performance.memoryMarksByTrack?[id] = [manual]
    let review = try await settings.reviewCues(libraryID: state.libraryID, coverage: .init(memoryMarks: true))
    #expect(!review.canApply)
    #expect(review.conflicts.first?.field == .memoryMarks)
    #expect(review.conflicts.first?.local.contains("Manual") == true)
    #expect(review.conflicts.first?.external.contains("Loop") == true)
    await #expect(throws: ExternalLibrarySettingsReviewError.unresolvedConflicts) { try await settings.apply(review) }
    #expect(model.performance.memoryMarksByTrack?[id] == [manual])
    let conflict = try #require(review.conflicts.first)
    #expect(conflict.canUseExternal)
    let cues = model.performance.cues
    try await settings.useRekordboxValue(for: conflict.id, in: review)
    #expect(model.performance.memoryMarksByTrack?[id]?.first?.loopEnd == 96_000)
    #expect(model.performance.cues == cues)
    let remaining = try await settings.reviewCues(libraryID: state.libraryID, coverage: .init(memoryMarks: true))
    #expect(remaining.conflicts.isEmpty && remaining.localChanges.isEmpty)
}

@Test @MainActor func rekordboxProviderSettingsHotCueConflictKeepsIndependentSlots() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedCueReviewFixture(source)
    let store = try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync"))
    try store.save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    let id = source.library.tracks[0].id
    model.performance.cues[id]?[0]?.frame = 16_800
    let localOnly = PerformanceCue(frame: 48_000, kind: .cue, sectionName: "Local")
    model.performance.cues[id]?[2] = localOnly
    let marks = model.performance.memoryMarksByTrack
    let xml = try String(contentsOf: source.xml, encoding: .utf8)
    let original = #"<POSITION_MARK Name="Hot" Type="0" Start="0.25" Num="0"/>"#
    let changed = #"<POSITION_MARK Name="Hot" Type="0" Start="0.50" Num="0"/>"#
    let added = #"<POSITION_MARK Name="Vendor" Type="0" Start="0.75" Num="1"/>"#
    let export = Data(xml.replacingOccurrences(of: original, with: changed + added).utf8)
    try export.write(to: source.xml)
    let coverage = ExternalLibraryCueCoverage(hotCues: true, memoryMarks: true)
    let review = try await settings.reviewCues(libraryID: state.libraryID, coverage: coverage)
    let conflict = try #require(review.conflicts.first)
    #expect(conflict.field == .cues && conflict.canUseExternal)
    #expect(review.localChanges.map(\.field) == [.memoryMarks])
    try await settings.useRekordboxValue(for: conflict.id, in: review)

    let saved = try #require(model.performance.cues[id])
    #expect(saved[0]?.frame == 24_000 && saved[1]?.frame == 36_000)
    #expect(saved[2] == localOnly && saved[3]?.category == .grid)
    #expect(model.performance.memoryMarksByTrack == marks)
    #expect(try Data(contentsOf: source.xml) == export)
    let loaded = try store.load(kind: .rekordbox, libraryID: state.libraryID)
    let checkpoint = try #require(loaded)
    #expect(checkpoint.commonSnapshot.tracks.first?.cues == .value(saved.filter { $0.key < 2 }))
    let remaining = try await settings.reviewCues(libraryID: state.libraryID, coverage: coverage)
    #expect(remaining.conflicts.isEmpty)
    #expect(remaining.externalChanges.map(\.field) == [.cues])
    #expect(remaining.localChanges.map(\.field) == [.memoryMarks])
}

@Test @MainActor func rekordboxProviderSettingsRejectsAStaleOrUnverifiedConflictChoice() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, _, state, reader) = try await savedCueReviewFixture(source)
    let store = try ExternalLibrarySyncStore(root: model.store.root.appendingPathComponent("external-library-sync"))
    try store.save(state)
    let settings = RekordboxLinkSettings(model: model, reader: reader)
    let id = source.library.tracks[0].id
    let manual = PerformanceCue(frame: 4_800, kind: .cue)
    model.performance.memoryMarksByTrack?[id] = [manual]
    let coverage = ExternalLibraryCueCoverage(memoryMarks: true)
    let review = try await settings.reviewCues(libraryID: state.libraryID, coverage: coverage)
    let offered = try #require(review.conflicts.first)
    try Data(repeating: 0, count: source.audio.count).write(to: source.reviewed)
    await #expect(throws: ExternalLibraryCueReviewError.staleReview) {
        try await settings.useRekordboxValue(for: offered.id, in: review)
    }
    let unverified = try await settings.reviewCues(libraryID: state.libraryID, coverage: coverage)
    let blocked = try #require(unverified.conflicts.first)
    #expect(blocked.field == .mediaIdentity && !blocked.canUseExternal)
    await #expect(throws: ExternalLibrarySettingsReviewError.conflictValueUnavailable) {
        try await settings.useRekordboxValue(for: blocked.id, in: unverified)
    }
    #expect(model.performance.memoryMarksByTrack?[id] == [manual])
    #expect(try store.load(kind: .rekordbox, libraryID: state.libraryID) == state)
}

@MainActor private func savedGridReviewFixture(
    _ source: RekordboxProviderFixture, gridLocked: Bool = false, baselineKeyKnown: Bool = true
) async throws
    -> (ReplicaModel, ExternalLibrarySyncStore, ExternalLibrarySyncState, RekordboxProviderReader)
{
    let initial = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let key = MusicalKey(tonic: 10, mode: .minor)
    var library = source.library
    library.tracks[0].preparation = .init(grid: initial, correctedKey: key, gridIsManual: true)
    library.tracks[0].preparation.gridLocked = gridLocked
    let workspace = try WorkspaceStore(root: source.root.appendingPathComponent("application"))
    try workspace.save(library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    model.performance.cues[library.tracks[0].id] = [2: .init(frame: 12_000, kind: .cue)]
    let id = source.state.libraryID
    let mediaIdentity = ExternalFieldState.value(library.tracks[0].id)
    let baseline = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: id, sourceRevision: "common-grid",
        tracks: [
            .init(
                identity: .init(libraryID: id, nativeID: "101"), mediaIdentity: mediaIdentity,
                key: baselineKeyKnown ? .value(key) : .unknown,
                beatGrid: .value(.init(fixed: initial)), cues: .cleared)
        ], playlists: [])
    let pending = ExternalLibrarySyncState(
        kind: .rekordbox, libraryID: id, commonSnapshot: baseline, localRevision: "l1",
        externalRevision: baseline.sourceRevision, trackLinks: source.state.trackLinks)
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let reader = RekordboxProviderReader(access: access)
    let state = try await reader.authoriseSelectedFiles(
        export: source.xml, mediaByNativeID: ["101": source.reviewed], state: pending, checkWorkAllowed: {})
    let store = try ExternalLibrarySyncStore(root: source.root.appendingPathComponent("sync-state"))
    try store.save(state)
    return (model, store, state, reader)
}

@Test @MainActor func rekordboxProviderAppliesAndConfirmsSuccessiveReviewedGrids() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, store, state, reader) = try await savedGridReviewFixture(source)
    let id = source.library.tracks[0].id
    let cues = model.performance.cues
    let export = try Data(contentsOf: source.xml)
    let review = try await model.reviewSavedRekordboxPreparation(libraryID: state.libraryID, in: store, using: reader)
    #expect(review.proposal.conflicts.isEmpty && review.proposal.writes.map(\.target) == [.local])
    #expect(try model.store.load(includeWaveforms: false).track(id: id)?.grid?.anchorFrame == 0)

    try await model.applyReviewedRekordboxPreparation(review, using: reader)
    let saved = try model.store.load(includeWaveforms: false).track(id: id)
    #expect(saved?.grid?.anchorFrame == 6_000)
    #expect(model.library.track(id: id)?.preparation == saved?.preparation)
    #expect(model.performance.cues == cues)
    #expect(try Data(contentsOf: source.xml) == export)
    let confirmed = try store.load(kind: .rekordbox, libraryID: state.libraryID)
    let track = try #require(saved)
    let fixed = try #require(track.grid)
    #expect(confirmed?.commonSnapshot.tracks.first?.beatGrid == .value(.init(fixed: fixed)))
    #expect(confirmed?.commonSnapshot.tracks.first?.cues == .cleared)
    #expect(confirmed?.commonSnapshot.tracks.first?.key == state.commonSnapshot.tracks.first?.key)

    let xml = try String(contentsOf: source.xml, encoding: .utf8)
    let marker = #"<TEMPO Inizio="0.125" Bpm="120" Metro="4/4" Battito="1"/>"#
    let later = #"<TEMPO Inizio="4.125" Bpm="125" Metro="4/4" Battito="1"/>"#
    try Data(xml.replacingOccurrences(of: marker, with: marker + later).utf8).write(to: source.xml)
    let next = try await model.reviewSavedRekordboxPreparation(libraryID: state.libraryID, in: store, using: reader)
    #expect(next.proposal.conflicts.isEmpty && next.proposal.writes.map(\.target) == [.local])
    try await model.applyReviewedRekordboxPreparation(next, using: reader)
    let reopened = try model.store.load(includeWaveforms: false)
    let map = try #require(reopened.track(id: id)?.adaptiveMap)
    #expect(map.anchors.prefix(2).map(\.frame) == [6_000, 198_000])
    let updated = try store.load(kind: .rekordbox, libraryID: state.libraryID)
    let expected = try ExternalLibraryBeatGrid(adaptive: map)
    #expect(updated?.commonSnapshot.tracks.first?.beatGrid == .value(expected))
}

enum ReviewedGridInterruption: CaseIterable { case loadedTrack, changedExport }

@Test(arguments: ReviewedGridInterruption.allCases)
@MainActor func rekordboxProviderRejectsProtectedAndStaleAppGridReviews(change: ReviewedGridInterruption) async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, store, state, reader) = try await savedGridReviewFixture(source)
    let review = try await model.reviewSavedRekordboxPreparation(libraryID: state.libraryID, in: store, using: reader)
    let original = try Data(contentsOf: model.store.libraryURL)
    switch change {
    case .loadedTrack:
        let protection = model.gridSyncDeckProtection()
        model.loaded[.a] = source.library.tracks[0].id
        #expect(throws: WaveformWorkPaused.self) { try protection.check() }
        await #expect(throws: ExternalLibraryLocalPreparationSyncError.protectedGrid) {
            try await model.applyReviewedRekordboxPreparation(review, using: reader)
        }
    case .changedExport:
        let export = try String(contentsOf: source.xml, encoding: .utf8)
        try Data(export.replacingOccurrences(of: "0.125", with: "0.250").utf8).write(to: source.xml)
        await #expect(throws: ExternalLibraryPreparationReviewError.staleReview) {
            try await model.applyReviewedRekordboxPreparation(review, using: reader)
        }
    }
    #expect(try Data(contentsOf: model.store.libraryURL) == original)
    #expect(try store.load(kind: .rekordbox, libraryID: state.libraryID) == state)
}

@Test func rekordboxProviderReaderChecksOnlyReviewedMediaAndRejectsReplacement() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let opened = OSAllocatedUnfairLock(initialState: [URL]())
    let closed = OSAllocatedUnfairLock(initialState: [URL]())
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { url in
                opened.withLock { $0.append(url) }
                return true
            },
            stop: { url in closed.withLock { $0.append(url) } }))
    let reader = RekordboxProviderReader(access: access)
    let before = try await reader.read(
        at: fixture.xml, state: fixture.state, library: fixture.library, mediaURLs: fixture.mediaURLs,
        completeMemoryMarkExport: true, checkWorkAllowed: {})
    let tracks = before.tracks
    #expect(tracks.map(\.identity.nativeID) == ["101", "202"])
    #expect(tracks.first?.mediaIdentity == .value(fixture.library.tracks[0].id))
    #expect(tracks.first?.beatGrid != .unknown)
    #expect(
        tracks.first?.memoryMarks == .value([.init(frame: 48_000, loopEnd: 96_000, kind: .loop, sectionName: "Loop")]))
    #expect(tracks.last?.mediaIdentity == .unknown)
    #expect(opened.withLock { $0 } == [fixture.xml, fixture.reviewed])
    #expect(closed.withLock { $0 } == opened.withLock { $0 })
    #expect(try Data(contentsOf: fixture.reviewed) == fixture.audio)

    try Data(repeating: 0xaa, count: fixture.audio.count).write(to: fixture.reviewed, options: .atomic)
    let changed = try await reader.read(
        at: fixture.xml, state: fixture.state, library: fixture.library, mediaURLs: fixture.mediaURLs,
        completeMemoryMarkExport: true, checkWorkAllowed: {})
    #expect(changed.sourceRevision == before.sourceRevision)
    #expect(changed.tracks.first?.mediaIdentity == .unknown)
    #expect(changed.tracks.first?.memoryMarks == .unknown)
    try FileManager.default.removeItem(at: fixture.reviewed)
    let missing = try await reader.read(
        at: fixture.xml, state: fixture.state, library: fixture.library, mediaURLs: fixture.mediaURLs,
        checkWorkAllowed: {})
    #expect(missing.tracks.first?.mediaIdentity == .unknown)
}

@Test func rekordboxProviderReaderYieldsDuringMediaFingerprintAndReleasesScope() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let mediaChecks = OSAllocatedUnfairLock(initialState: Int?.none)
    let released = OSAllocatedUnfairLock(initialState: false)
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { url in
                if url == fixture.reviewed { mediaChecks.withLock { $0 = 0 } }
                return true
            },
            stop: { url in
                if url == fixture.reviewed { released.withLock { $0 = true } }
            }))
    let reader = RekordboxProviderReader(access: access)
    await #expect(throws: WaveformWorkPaused.self) {
        try await reader.read(
            at: fixture.xml, state: fixture.state, library: fixture.library, mediaURLs: fixture.mediaURLs,
            checkWorkAllowed: {
                let pause = mediaChecks.withLock { count in
                    guard let current = count else { return false }
                    count = current + 1
                    return current >= 5
                }
                if pause { throw WaveformWorkPaused() }
            })
    }
    #expect(released.withLock { $0 })
    #expect(try Data(contentsOf: fixture.reviewed) == fixture.audio)
}

@Test func rekordboxProviderFingerprintRejectsAFileReplacedDuringTheRead() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let checks = OSAllocatedUnfairLock(initialState: 0)
    let replacement = Data(repeating: 0xb2, count: fixture.audio.count)
    let access = CoordinatedExternalLibraryFileAccess()
    await #expect(throws: ExternalLibraryFileAccessError.sourceChanged) {
        try await access.fingerprint(at: fixture.reviewed) {
            let shouldReplace = checks.withLock { count in
                count += 1
                return count == 6
            }
            if shouldReplace { try replacement.write(to: fixture.reviewed, options: .atomic) }
        }
    }
    #expect(try Data(contentsOf: fixture.reviewed) == replacement)
}

@Test func rekordboxProviderReadRejectsAnOversizedDocumentBeforeParsing() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let handle = try FileHandle(forWritingTo: fixture.xml)
    try handle.truncate(atOffset: 32 * 1_048_576 + 1)
    try handle.close()
    let reader = RekordboxProviderReader()
    await #expect(throws: RekordboxXMLReadError.limitExceeded) {
        try await reader.read(
            at: fixture.xml, state: fixture.state, library: fixture.library, mediaURLs: fixture.mediaURLs,
            checkWorkAllowed: {})
    }
}

@Test func rekordboxProviderReopensSavedAccessAndRejectsAMovedExport() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let storeURL = fixture.root.appendingPathComponent("sync-state")
    let store = try ExternalLibrarySyncStore(root: storeURL)
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let state = try await RekordboxProviderReader(access: access).authoriseSelectedFiles(
        export: fixture.xml, mediaByNativeID: ["101": fixture.reviewed], state: fixture.state, checkWorkAllowed: {})
    try store.save(state)
    let loaded = try ExternalLibrarySyncStore(root: storeURL).load(kind: .rekordbox, libraryID: fixture.state.libraryID)
    let saved = try #require(loaded)
    let reopened = RekordboxProviderReader(access: access)
    let snapshot = try await reopened.readSaved(
        state: saved, library: fixture.library, completeMemoryMarkExport: true, checkWorkAllowed: {})
    #expect(snapshot.tracks.first?.mediaIdentity == .value(fixture.library.tracks[0].id))
    #expect(snapshot.tracks.first?.memoryMarks != .unknown)
    #expect(snapshot.tracks.last?.mediaIdentity == .unknown)

    let xml = try String(contentsOf: fixture.xml, encoding: .utf8)
    let edited = Data(xml.replacingOccurrences(of: "Name=\"Loop\"", with: "Name=\"Lift\"").utf8)
    let handle = try FileHandle(forWritingTo: fixture.xml)
    try handle.write(contentsOf: edited)
    try handle.close()
    let refreshed = try await reopened.readSaved(
        state: saved, library: fixture.library, completeMemoryMarkExport: true, checkWorkAllowed: {})
    #expect(refreshed.sourceRevision != snapshot.sourceRevision)
    #expect(
        refreshed.tracks.first?.memoryMarks
            == .value([.init(frame: 48_000, loopEnd: 96_000, kind: .loop, sectionName: "Lift")]))

    let moved = fixture.root.appendingPathComponent("moved.xml")
    try FileManager.default.moveItem(at: fixture.xml, to: moved)
    await #expect(throws: RekordboxProviderAccessError.savedExportUnavailable) {
        try await reopened.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    }
}

@Test func rekordboxProviderChecksPlaylistIdentityAcrossSavedExports() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let captureURL = fixture.root.appendingPathComponent("playlist-identities.json")
    let libraryID = fixture.state.libraryID
    let identity = ExternalPlaylistIdentity(libraryID: libraryID, nativeID: "list-1")
    let playlistFingerprint = "ad363838619263f1978569fdb5fd404cc078be4635fc84a66784c5e7f9db241c"
    let beforeFolder = "Música / 夜"
    let afterFolder = "Second folder"
    let folderFingerprints = [
        "folder-a": "fb9da195b2f419fbeeccd13d3bd8ce7a02a9853ba003d6751bac5c7c7ab3b186",
        "folder-b": "5995af231c62a32d35b6b38e5bda57c2ad20013f0810e8507bbabb57b1f701ea",
    ]
    let template = try String(contentsOf: fixture.xml, encoding: .utf8)
    func writeExport(folder: String) throws -> String {
        let root = """
            <NODE Type="0" Name="ROOT" Count="1">
              <NODE Type="0" Name="\(folder)" Count="1">
                <NODE Type="1" Name="Private list" KeyType="0" Entries="3">
                  <TRACK Key="101"/><TRACK Key="202"/><TRACK Key="101"/>
                </NODE>
              </NODE>
            </NODE>
            """
        let xml = Data(
            template.replacingOccurrences(of: "<NODE Type=\"0\" Name=\"ROOT\" Count=\"0\"/>", with: root).utf8)
        try xml.write(to: fixture.xml)
        return ExternalLibraryRevision(data: xml).digest
    }
    func writeCapture(xmlSHA: String, folderID: String, recordFingerprint: String, memberCount: Int = 3) throws {
        // These digests come from the native comparator's UTF-8 fixture.
        let before = folderID == "folder-a"
        let playlistPath =
            before
            ? "1aec8849d6887ffcabfd846cda060aab999c9e4d4a3b59d79d4691541ed96b8a"
            : "c82020e288a3670b2cfd9da3cf4b1ff11ace8a9ed8401d6d740bd4d55ec2ee1f"
        let folderPath =
            before
            ? "c42a1978cf2772ef1511df07e187a867b87a0c8d9be4ff8c8e4ee0009128d1b2"
            : "7cb59365526aec73c7ede8cd9604b1e4fca6fde10a8e946b312d884c4a5b009e"
        let json: [String: Any] = [
            "schema_version": 1, "xml_sha256": xmlSHA,
            "playlists": [
                [
                    "native_id": "list-1", "record_fingerprint": recordFingerprint,
                    "path_fingerprint": playlistPath, "member_count": memberCount,
                ]
            ],
            "folders": [
                [
                    "native_id": folderID, "record_fingerprint": try #require(folderFingerprints[folderID]),
                    "path_fingerprint": folderPath,
                ]
            ],
        ]
        try JSONSerialization.data(withJSONObject: json).write(to: captureURL)
    }

    let initialRevision = try writeExport(folder: beforeFolder)
    try writeCapture(xmlSHA: initialRevision, folderID: "folder-a", recordFingerprint: playlistFingerprint)
    let common = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: libraryID, sourceRevision: initialRevision, tracks: [],
        playlists: [.init(identity: identity, name: "Private list", parentFolderID: .value("folder-a"))])
    let state = ExternalLibrarySyncState(
        kind: .rekordbox, libraryID: libraryID, commonSnapshot: common, localRevision: "l1",
        externalRevision: initialRevision, trackLinks: fixture.state.trackLinks,
        collectionLinks: .init(
            playlists: [.init(identity: identity, localID: UUID(), recordFingerprint: playlistFingerprint)],
            folders: folderFingerprints.map {
                .init(nativeID: $0.key, localID: UUID(), recordFingerprint: $0.value)
            }))
    let reader = RekordboxProviderReader(access: .init(securityScope: .init(start: { _ in true }, stop: { _ in })))
    let authorised = try await reader.authoriseSelectedFiles(
        export: fixture.xml, mediaByNativeID: ["101": fixture.reviewed], state: state, checkWorkAllowed: {})
    let store = try ExternalLibrarySyncStore(root: fixture.root.appendingPathComponent("sync-state"))
    try store.save(authorised)
    let loaded = try store.load(kind: .rekordbox, libraryID: libraryID)
    let saved = try #require(loaded)

    func readCapture() async throws -> ExternalLibrarySnapshot {
        try await reader.readSaved(
            state: saved, library: fixture.library, playlistIdentityCaptureURL: captureURL, checkWorkAllowed: {})
    }
    let initial = try await readCapture()
    #expect(initial.playlists.first?.identity == identity)
    #expect(initial.playlists.first?.parentFolderID == .value("folder-a"))
    #expect(initial.playlists.first?.orderedTrackIDs == .value(["101", "202", "101"]))
    #expect(initial.tracks.first?.mediaIdentity == .value(fixture.library.tracks[0].id))
    let withoutCapture = try await reader.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    #expect(withoutCapture.playlists.isEmpty)

    let newRevision = try writeExport(folder: afterFolder)
    await #expect(throws: RekordboxPlaylistIdentityError.staleExport) { try await readCapture() }
    try writeCapture(xmlSHA: newRevision, folderID: "folder-b", recordFingerprint: playlistFingerprint)
    let moved = try await readCapture()
    #expect(moved.playlists.first?.identity == identity)
    #expect(moved.playlists.first?.parentFolderID == .value("folder-b"))
    #expect(moved.playlists.first?.orderedTrackIDs == initial.playlists.first?.orderedTrackIDs)

    try writeCapture(xmlSHA: newRevision, folderID: "folder-b", recordFingerprint: playlistFingerprint, memberCount: 2)
    await #expect(throws: RekordboxPlaylistIdentityError.invalidCapture) { try await readCapture() }
    try writeCapture(xmlSHA: newRevision, folderID: "folder-b", recordFingerprint: String(repeating: "a", count: 64))
    await #expect(throws: RekordboxPlaylistIdentityError.unverifiedRecord) { try await readCapture() }
}

@Test func rekordboxProviderRequiresFreshScopesAndLimitsSavedMediaToReviewedLinks() async throws {
    let fixture = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let revoked = OSAllocatedUnfairLock<URL?>(initialState: nil)
    let opened = OSAllocatedUnfairLock(initialState: [URL]())
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { url in
                opened.withLock { $0.append(url) }
                return revoked.withLock { $0?.standardizedFileURL.path != url.standardizedFileURL.path }
            }, stop: { _ in }))
    let reader = RekordboxProviderReader(access: access)
    await #expect(throws: ExternalLibrarySyncStoreError.invalidState) {
        try await reader.authoriseSelectedFiles(
            export: fixture.xml, mediaByNativeID: ["202": fixture.unused], state: fixture.state, checkWorkAllowed: {})
    }
    #expect(opened.withLock { $0.isEmpty })
    await #expect(throws: RekordboxProviderAccessError.savedExportUnavailable) {
        try await reader.readSaved(state: fixture.state, library: fixture.library, checkWorkAllowed: {})
    }
    #expect(opened.withLock { $0.isEmpty })

    let authorised = try await reader.authoriseSelectedFiles(
        export: fixture.xml, mediaByNativeID: ["101": fixture.reviewed], state: fixture.state, checkWorkAllowed: {})
    revoked.withLock { $0 = fixture.reviewed }
    let snapshot = try await reader.readSaved(
        state: authorised, library: fixture.library, completeMemoryMarkExport: true, checkWorkAllowed: {})
    #expect(snapshot.tracks.first?.mediaIdentity == .unknown)
    #expect(snapshot.tracks.first?.memoryMarks == .unknown)
    revoked.withLock { $0 = fixture.xml }
    await #expect(throws: RekordboxProviderAccessError.savedExportUnavailable) {
        try await reader.readSaved(state: authorised, library: fixture.library, checkWorkAllowed: {})
    }
}

@MainActor private func savedCueReviewFixture(_ source: RekordboxProviderFixture) async throws
    -> (ReplicaModel, ExternalLibrarySyncStore, ExternalLibrarySyncState, RekordboxProviderReader)
{
    let workspace = try WorkspaceStore(root: source.root.appendingPathComponent("application"))
    try workspace.save(source.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let audioID = source.library.tracks[0].id
    let libraryID = source.state.libraryID
    let old = PerformanceCue(frame: 24_000, loopEnd: 72_000, kind: .loop, sectionName: "Earlier")
    let hotCue = PerformanceCue(frame: 12_000, kind: .cue, sectionName: "Hot")
    model.performance.memoryMarksByTrack = [audioID: [old]]
    model.performance.cues[audioID] = [0: hotCue, 3: .init(frame: 0, kind: .grid)]
    let baseline = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: libraryID, sourceRevision: "common-export",
        tracks: [
            .init(
                identity: .init(libraryID: libraryID, nativeID: "101"), mediaIdentity: .value(audioID),
                key: .value(.init(tonic: 9, mode: .minor)), cues: .value([0: hotCue]), memoryMarks: .value([old])),
            .init(identity: .init(libraryID: libraryID, nativeID: "202"), mediaIdentity: .value("unlinked")),
        ], playlists: [])
    let state = ExternalLibrarySyncState(
        kind: baseline.kind, libraryID: libraryID, commonSnapshot: baseline, localRevision: "l1",
        externalRevision: baseline.sourceRevision, trackLinks: source.state.trackLinks)
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let reader = RekordboxProviderReader(access: access)
    let authorised = try await reader.authoriseSelectedFiles(
        export: source.xml, mediaByNativeID: ["101": source.reviewed], state: state, checkWorkAllowed: {})
    let store = try ExternalLibrarySyncStore(root: source.root.appendingPathComponent("sync-state"))
    try store.save(authorised)
    return (model, store, authorised, reader)
}

@Test(arguments: [0, 1]) @MainActor
func reviewedRekordboxHotCueSurvivesSectionPreparation(destinationSlot: Int) async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, store, baseline, reader) = try await savedCueReviewFixture(source)
    let track = source.library.tracks[0]
    let text = try String(contentsOf: source.xml, encoding: .utf8)
    let edited = text.replacingOccurrences(of: "Name=\"Hot\" Type=\"0\" Start=\"0.25\" Num=\"0\"", with:
        "Name=\"Bass entry\" Type=\"0\" Start=\"2.5\" Num=\"\(destinationSlot)\"")
    try Data(edited.utf8).write(to: source.xml)

    if destinationSlot == 0 { model.performance.sectionCueTracks = [track.id] }
    let review = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeHotCueExport: true)
    try #require(review.proposal.writes.map(\.target) == [.local])
    try await model.applyReviewedRekordboxCues(review, using: reader)
    let importedCue = PerformanceCue(frame: 120_000, kind: .cue, sectionName: "Bass entry")
    let expected = [destinationSlot: importedCue, 3: PerformanceCue(frame: 0, kind: .grid)]
    try #require(model.performance.cues[track.id] == expected)

    let end = Double(track.analysis.frameCount)
    let arrangement = TrackArrangement(
        sections: [.init(start: 48_000, end: end, role: .intro)], landmarks: [], musicalEnd: end, rhythmicEnd: nil)
    let cache = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: track.analysis.contentSHA256,
        configuration: track.analysis.configurationID, context: .init(track: track), arrangement: arrangement)
    try cache.write(to: model.arrangementURL(track.id))
    model.loaded[.a] = track.id
    await model.prepareArrangement(deck: .a)
    await model.performancePersistence.flush()
    let saved = try PerformancePreparation.load(from: model.store.root.appendingPathComponent("performance.json"))
    #expect(saved.cues[track.id] == expected)

    model.loaded[.a] = nil
    let replay = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeHotCueExport: true)
    #expect(replay.proposal.writes.isEmpty && replay.proposal.conflicts.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor func rekordboxProviderConfirmsConsecutiveIncomingLoopsAndRetainsOutgoingCues() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, store, baseline, reader) = try await savedCueReviewFixture(source)
    let audioID = source.library.tracks[0].id
    model.performance.cues[audioID]?[0]?.frame = 15_000
    let before = model.performance
    let bytes = try Data(contentsOf: source.xml)
    let review = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeHotCueExport: true,
        completeMemoryMarkExport: true)
    #expect(review.proposal.conflicts.isEmpty)
    #expect(review.proposal.writes.map(\.target) == [.local, .external])
    #expect(review.proposal.writes.first?.fields.beatGrid == .unknown)
    #expect(review.proposal.writes.first?.fields.key == .unknown)
    #expect(model.performance.memoryMarksByTrack == before.memoryMarksByTrack && model.performance.cues == before.cues)

    model.performance.freezeOnLoad = true
    try await model.applyReviewedRekordboxCues(review, using: reader)
    await model.performancePersistence.flush()
    let saved = try PerformancePreparation.load(from: model.store.root.appendingPathComponent("performance.json"))
    #expect(
        saved.memoryMarksByTrack?[audioID] == [.init(frame: 48_000, loopEnd: 96_000, kind: .loop, sectionName: "Loop")])
    #expect(saved.cues[audioID] == before.cues[audioID] && saved.freezeOnLoad)
    #expect(try Data(contentsOf: source.xml) == bytes)

    let checkpoint = try store.load(kind: .rekordbox, libraryID: baseline.libraryID)
    #expect(checkpoint?.commonSnapshot.tracks.first?.memoryMarks == .value(saved.memoryMarksByTrack?[audioID] ?? []))
    #expect(checkpoint?.commonSnapshot.tracks.first?.cues == baseline.commonSnapshot.tracks.first?.cues)
    #expect(checkpoint?.commonSnapshot.tracks.first?.key == baseline.commonSnapshot.tracks.first?.key)
    #expect(checkpoint?.commonSnapshot.tracks.last == baseline.commonSnapshot.tracks.last)
    #expect(
        checkpoint?.localRevision == baseline.localRevision && checkpoint?.externalRevision == baseline.externalRevision
    )

    let replay = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeHotCueExport: true,
        completeMemoryMarkExport: true)
    #expect(replay.proposal.writes.map(\.target) == [.external] && replay.proposal.conflicts.isEmpty)

    let text = try String(contentsOf: source.xml, encoding: .utf8)
    try Data(text.replacingOccurrences(of: "Name=\"Loop\"", with: "Name=\"Lift\"").utf8).write(to: source.xml)
    let next = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeHotCueExport: true,
        completeMemoryMarkExport: true)
    #expect(next.proposal.conflicts.isEmpty)
    #expect(next.proposal.writes.map(\.target) == [.local, .external])
    try await model.applyReviewedRekordboxCues(next, using: reader)
    let nextState = try store.load(kind: .rekordbox, libraryID: baseline.libraryID)
    #expect(
        nextState?.commonSnapshot.tracks.first?.memoryMarks
            == .value([
                .init(frame: 48_000, loopEnd: 96_000, kind: .loop, sectionName: "Lift")
            ]))
}

@Test @MainActor func rekordboxProviderRetainsTheCheckpointWhenThePerformanceSaveFails() async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, store, baseline, reader) = try await savedCueReviewFixture(source)
    let review = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeMemoryMarkExport: true)
    let destination = model.store.root.appendingPathComponent("performance.json")
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
    await #expect(throws: ExternalLibraryLocalCueSyncError.unverifiedSave) {
        try await model.applyReviewedRekordboxCues(review, using: reader)
    }
    #expect(try store.load(kind: .rekordbox, libraryID: baseline.libraryID) == baseline)

    try FileManager.default.removeItem(at: destination)
    model.savePerformance()
    let replay = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeMemoryMarkExport: true)
    #expect(replay.proposal.writes.isEmpty && replay.proposal.conflicts.isEmpty)
    try await model.applyReviewedRekordboxCues(replay, using: reader)
    let recovered = try store.load(kind: .rekordbox, libraryID: baseline.libraryID)
    #expect(
        recovered?.commonSnapshot.tracks.first?.memoryMarks
            == .value([
                .init(frame: 48_000, loopEnd: 96_000, kind: .loop, sectionName: "Loop")
            ]))
}

enum RekordboxReviewChange: CaseIterable { case xml, media, localCue, savedState }

@Test(arguments: RekordboxReviewChange.allCases)
@MainActor func rekordboxProviderRejectsAReviewAfterItsInputsChange(change: RekordboxReviewChange) async throws {
    let source = try RekordboxProviderFixture()
    defer { try? FileManager.default.removeItem(at: source.root) }
    let (model, store, baseline, reader) = try await savedCueReviewFixture(source)
    let review = try await model.reviewSavedRekordboxCues(
        libraryID: baseline.libraryID, in: store, using: reader, completeMemoryMarkExport: true)
    switch change {
    case .xml:
        let text = try String(contentsOf: source.xml, encoding: .utf8)
        try Data(text.replacingOccurrences(of: "Name=\"Loop\"", with: "Name=\"Lift\"").utf8).write(to: source.xml)
    case .media:
        try Data(repeating: 0x23, count: source.audio.count).write(to: source.reviewed)
    case .localCue:
        model.performance.memoryMarksByTrack?[source.library.tracks[0].id] = [.init(frame: 4_800, kind: .cue)]
    case .savedState:
        try store.save(
            .init(
                kind: baseline.kind, libraryID: baseline.libraryID, commonSnapshot: baseline.commonSnapshot,
                localRevision: "updated-common-state", externalRevision: baseline.externalRevision,
                trackLinks: baseline.trackLinks, documentBookmark: baseline.documentBookmark))
    }
    let current = model.performance
    await #expect(throws: ExternalLibraryCueReviewError.staleReview) {
        try await model.applyReviewedRekordboxCues(review, using: reader)
    }
    #expect(
        model.performance.memoryMarksByTrack == current.memoryMarksByTrack && model.performance.cues == current.cues)
    #expect(!FileManager.default.fileExists(atPath: model.store.root.appendingPathComponent("performance.json").path))
}
