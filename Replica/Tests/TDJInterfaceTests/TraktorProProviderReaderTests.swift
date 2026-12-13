import Foundation
import Testing
import os

@testable import TDJCore
@testable import TDJInterface

private struct TraktorProProviderFixture {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let audio = Data(repeating: 0x54, count: 3 * 1_048_576 + 17)
    let library: LibrarySnapshot
    let state: ExternalLibrarySyncState
    let nativeID: String
    let nml = Data(
        """
        <NML VERSION="20"><HEAD PROGRAM="Traktor Pro 4"/>
          <COLLECTION ENTRIES="2">
            <ENTRY TITLE="Reviewed" AUDIO_ID="pro-audio-a">
              <LOCATION VOLUME="Fixture" DIR="/:Music/:" FILE="one.wav"/>
              <CUE_V2 TYPE="4" START="250" LEN="0" HOTCUE="-1"><GRID BPM="126"/></CUE_V2>
              <CUE_V2 TYPE="5" START="1000" LEN="2000" HOTCUE="0" NAME="Saved loop"/>
            </ENTRY>
            <ENTRY TITLE="Unlinked" AUDIO_ID="pro-audio-b">
              <LOCATION VOLUME="Fixture" DIR="/:Music/:" FILE="two.wav"/>
            </ENTRY>
          </COLLECTION>
        </NML>
        """.utf8)

    var collection: URL { root.appendingPathComponent("collection.nml") }
    var reviewed: URL { root.appendingPathComponent("one.wav") }
    var unlinked: URL { root.appendingPathComponent("two.wav") }

    init() throws {
        let revision = ExternalLibraryRevision(data: audio)
        let track = try Track(
            title: "Reviewed", mediaFilename: "one.wav",
            analysis: .init(
                implementation: "fixture", configurationID: "fixture", contentSHA256: revision.digest,
                sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512, waveform: [],
                bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: []))
        var library = LibrarySnapshot()
        library.tracks = [track]
        self.library = library
        let document = try TraktorProNMLDocument.read(nml)
        let record = try #require(document.records.first)
        let id = try #require(record.nativeID)
        nativeID = id
        let common = ExternalLibrarySnapshot(
            kind: .traktorPro, libraryID: "tp:provider", sourceRevision: document.sourceRevision,
            tracks: [], playlists: [])
        state = .init(
            kind: .traktorPro, libraryID: common.libraryID, commonSnapshot: common, localRevision: "local",
            externalRevision: common.sourceRevision,
            trackLinks: [
                .init(
                    identity: .init(libraryID: common.libraryID, nativeID: id), trackID: track.id,
                    contentSHA256: revision.digest, externalLocation: record.locationKey,
                    externalMediaRevision: revision)
            ])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try nml.write(to: collection)
        try audio.write(to: reviewed)
        try audio.write(to: unlinked)
    }
}

@Test func traktorProProviderReaderReopensOnlyReviewedFilesAndRejectsReplacement() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let opened = OSAllocatedUnfairLock(initialState: [String]())
    let revoked = OSAllocatedUnfairLock(initialState: String?.none)
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { url in
                let name = url.lastPathComponent
                opened.withLock { $0.append(name) }
                return revoked.withLock { $0 != name }
            }, stop: { _ in }))
    let reader = TraktorProProviderReader(access: access)
    let inspected = try await reader.inspect(fixture.collection, checkWorkAllowed: {})
    #expect(inspected.records.count == 2)
    let unrelatedID = try #require(inspected.records.last?.nativeID)
    await #expect(throws: ExternalLibrarySyncStoreError.invalidState) {
        try await reader.authoriseSelectedFiles(
            collection: fixture.collection, mediaByNativeID: [unrelatedID: fixture.unlinked],
            state: fixture.state, checkWorkAllowed: {})
    }
    let authorised = try await reader.authoriseSelectedFiles(
        collection: fixture.collection, mediaByNativeID: [fixture.nativeID: fixture.reviewed],
        state: fixture.state, checkWorkAllowed: {})
    let store = try ExternalLibrarySyncStore(root: fixture.root.appendingPathComponent("sync"))
    try store.save(authorised)
    let loaded = try store.load(kind: .traktorPro, libraryID: authorised.libraryID)
    let saved = try #require(loaded)
    let reopened = TraktorProProviderReader(access: access)
    opened.withLock { $0.removeAll() }

    let snapshot = try await reopened.readSaved(
        state: saved, library: fixture.library, completeHotCueExport: true, checkWorkAllowed: {})
    #expect(snapshot.sourceRevision == ExternalLibraryRevision(data: fixture.nml).digest)
    #expect(opened.withLock { $0 } == ["collection.nml", "one.wav"])
    #expect(snapshot.tracks.first?.mediaIdentity == .value(fixture.library.tracks[0].id))
    #expect(
        snapshot.tracks.first?.cues
            == .value([0: .init(frame: 48_000, loopEnd: 144_000, kind: .loop, sectionName: "Saved loop")]))
    #expect(snapshot.tracks.last?.mediaIdentity == .unknown)
    #expect(try Data(contentsOf: fixture.collection) == fixture.nml)

    revoked.withLock { $0 = "one.wav" }
    let noAudio = try await reopened.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    #expect(noAudio.tracks.first?.mediaIdentity == .unknown && noAudio.tracks.first?.beatGrid == .unknown)
    revoked.withLock { $0 = "collection.nml" }
    await #expect(throws: TraktorProProviderAccessError.savedCollectionUnavailable) {
        try await reopened.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    }
    revoked.withLock { $0 = nil }

    try Data(repeating: 0x66, count: fixture.audio.count).write(to: fixture.reviewed)
    let replacement = try await reopened.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    #expect(replacement.tracks.first?.mediaIdentity == .unknown)

    let changed = String(decoding: fixture.nml, as: UTF8.self).replacingOccurrences(
        of: "pro-audio-a", with: "another-record")
    try Data(changed.utf8).write(to: fixture.collection)
    opened.withLock { $0.removeAll() }
    let changedRecord = try await reopened.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    #expect(changedRecord.tracks.first?.identity.nativeID != fixture.nativeID)
    #expect(opened.withLock { $0 } == ["collection.nml"])

    try FileManager.default.moveItem(at: fixture.collection, to: fixture.root.appendingPathComponent("moved.nml"))
    await #expect(throws: TraktorProProviderAccessError.savedCollectionUnavailable) {
        try await reopened.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    }
}

@Test func traktorProProviderReaderYieldsDuringMediaVerificationAndReleasesScope() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let mediaChecks = OSAllocatedUnfairLock(initialState: Int?.none)
    let released = OSAllocatedUnfairLock(initialState: false)
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { url in
                if url.lastPathComponent == "one.wav" { mediaChecks.withLock { $0 = 0 } }
                return true
            },
            stop: { url in
                if url.lastPathComponent == "one.wav" { released.withLock { $0 = true } }
            }))
    let reader = TraktorProProviderReader(access: access)
    let authorised = try await reader.authoriseSelectedFiles(
        collection: fixture.collection, mediaByNativeID: [fixture.nativeID: fixture.reviewed],
        state: fixture.state, checkWorkAllowed: {})
    mediaChecks.withLock { $0 = nil }
    released.withLock { $0 = false }

    await #expect(throws: WaveformWorkPaused.self) {
        try await reader.readSaved(
            state: authorised, library: fixture.library,
            checkWorkAllowed: {
                let pause = mediaChecks.withLock { count in
                    guard let value = count else { return false }
                    count = value + 1
                    return value >= 5
                }
                if pause { throw WaveformWorkPaused() }
            })
    }
    #expect(released.withLock { $0 })
    #expect(try Data(contentsOf: fixture.reviewed) == fixture.audio)
}

@Test func traktorProLinkSetupSavesOnlyVerifiedAgreementsAndReopens() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = TraktorProLinkSetup(access: access)
    let selection = try await setup.inspect(fixture.collection, checkWorkAllowed: {})
    #expect(selection.records.map(\.fileName) == ["one.wav", "two.wav"])
    var library = fixture.library
    let grid = try BeatGrid(bpm: 126, anchorFrame: 12_000, sampleRate: 48_000)
    library.tracks[0].preparation.grid = grid
    let review = try await setup.prepare(
        selection, mediaByNativeID: [fixture.nativeID: fixture.reviewed],
        library: library, performance: .init(), completeHotCueExport: true, checkWorkAllowed: {})
    #expect(review.matches.map(\.localTitle) == ["Reviewed"])
    #expect(review.matches.map(\.nativeID) == [fixture.nativeID])
    #expect(review.matches.map(\.fileName) == ["one.wav"])

    let store = try ExternalLibrarySyncStore(root: fixture.root.appendingPathComponent("sync"))
    #expect(try store.savedLinks(kind: .traktorPro, checkWorkAllowed: {}).isEmpty)
    let saved = try await setup.save(
        review, in: store, library: library, performance: .init(), checkWorkAllowed: {})
    let reloaded = try #require(try store.load(kind: .traktorPro, libraryID: saved.libraryID))
    #expect(reloaded == saved)
    #expect(saved.commonSnapshot.tracks.map(\.beatGrid) == [.value(.init(fixed: grid))])
    #expect(saved.commonSnapshot.tracks.map(\.cues) == [.unknown])
    let reread = try await TraktorProProviderReader(access: access).readSaved(
        state: reloaded, library: library, completeHotCueExport: true, checkWorkAllowed: {})
    #expect(
        reread.tracks.first?.cues
            == .value([
                0: .init(frame: 48_000, loopEnd: 144_000, kind: .loop, sectionName: "Saved loop")
            ]))
    await #expect(throws: TraktorProLinkSetupError.alreadyLinked) {
        try await setup.save(review, in: store, library: library, performance: .init(), checkWorkAllowed: {})
    }
    #expect(try store.load(kind: .traktorPro, libraryID: saved.libraryID) == saved)
    #expect(try Data(contentsOf: fixture.collection) == fixture.nml)
}

@Test func traktorProLinkSetupRejectsChangedSelectionsAndDuplicateAudio() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let setup = TraktorProLinkSetup(access: access)
    let selection = try await setup.inspect(fixture.collection, checkWorkAllowed: {})
    let otherID = try #require(selection.records.last?.id)

    await #expect(throws: TraktorProLinkSetupError.unmatchedTrack) {
        try await setup.prepare(
            selection, mediaByNativeID: [fixture.nativeID: fixture.unlinked],
            library: fixture.library, performance: .init(), checkWorkAllowed: {})
    }
    await #expect(throws: TraktorProLinkSetupError.ambiguousTrack) {
        try await setup.prepare(
            selection, mediaByNativeID: [fixture.nativeID: fixture.reviewed, otherID: fixture.unlinked],
            library: fixture.library, performance: .init(), checkWorkAllowed: {})
    }

    let review = try await setup.prepare(
        selection, mediaByNativeID: [fixture.nativeID: fixture.reviewed],
        library: fixture.library, performance: .init(), checkWorkAllowed: {})
    let store = try ExternalLibrarySyncStore(root: fixture.root.appendingPathComponent("sync"))
    try Data(repeating: 0x66, count: fixture.audio.count).write(to: fixture.reviewed)
    await #expect(throws: TraktorProLinkSetupError.staleReview) {
        try await setup.save(review, in: store, library: fixture.library, performance: .init(), checkWorkAllowed: {})
    }
    try fixture.audio.write(to: fixture.reviewed)
    try (fixture.nml + Data("\n".utf8)).write(to: fixture.collection)
    await #expect(throws: TraktorProLinkSetupError.staleReview) {
        try await setup.prepare(
            selection, mediaByNativeID: [fixture.nativeID: fixture.reviewed],
            library: fixture.library, performance: .init(), checkWorkAllowed: {})
    }
    await #expect(throws: TraktorProLinkSetupError.staleReview) {
        try await setup.save(review, in: store, library: fixture.library, performance: .init(), checkWorkAllowed: {})
    }
    #expect(try store.savedLinks(kind: .traktorPro, checkWorkAllowed: {}).isEmpty)
}

@Test @MainActor func traktorProSettingsReviewSaveAndCheckLinkedAccess() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let workspace = try WorkspaceStore(root: fixture.root.appendingPathComponent("application"))
    try workspace.save(fixture.library)
    let initialTracks = try workspace.load(includeWaveforms: false).tracks
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let revoked = OSAllocatedUnfairLock(initialState: String?.none)
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { url in revoked.withLock { $0 != url.lastPathComponent } },
            stop: { _ in }))
    let settings = TraktorProLinkSettings(model: model, access: access)
    #expect(try await settings.savedLinks().isEmpty)
    let collection = try await settings.inspect(fixture.collection)
    let preview = try await settings.prepare(collection, mediaByNativeID: [fixture.nativeID: fixture.reviewed])
    #expect(preview.matches.first?.localTitle == "Reviewed")
    #expect(try await settings.savedLinks().isEmpty)
    try await settings.save(preview)

    let reopened = TraktorProLinkSettings(model: model, access: access)
    let links = try await reopened.savedLinks()
    let link = try #require(links.first)
    #expect(links.map(\.title) == ["collection.nml"])
    #expect(try await reopened.checkSavedLink(link.id) == .init(available: 1, total: 1))

    revoked.withLock { $0 = fixture.reviewed.lastPathComponent }
    #expect(try await reopened.checkSavedLink(link.id) == .init(available: 0, total: 1))
    revoked.withLock { $0 = fixture.collection.lastPathComponent }
    await #expect(throws: TraktorProProviderAccessError.savedCollectionUnavailable) {
        try await reopened.checkSavedLink(link.id)
    }
    #expect(try workspace.load(includeWaveforms: false).tracks == initialTracks)
    #expect(try Data(contentsOf: fixture.collection) == fixture.nml)
}

@Test @MainActor func traktorProSettingsDefersLinkWorkWhilePreparingADeck() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let workspace = try WorkspaceStore(root: fixture.root.appendingPathComponent("application"))
    try workspace.save(fixture.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let opened = OSAllocatedUnfairLock(initialState: false)
    let access = CoordinatedExternalLibraryFileAccess(
        securityScope: .init(
            start: { _ in
                opened.withLock { $0 = true }
                return true
            }, stop: { _ in }))
    let settings = TraktorProLinkSettings(model: model, access: access)
    let selection = try await settings.inspect(fixture.collection)
    let preview = try await settings.prepare(selection, mediaByNativeID: [fixture.nativeID: fixture.reviewed])
    opened.withLock { $0 = false }
    model.preparingPlayback = [.a]

    await #expect(throws: WaveformWorkPaused.self) {
        try await settings.save(preview)
    }
    #expect(!opened.withLock { $0 })
    model.preparingPlayback = []
    #expect(try await settings.savedLinks().isEmpty)
}

@MainActor private func savedTraktorPreparationFixture(_ fixture: TraktorProProviderFixture) async throws
    -> (ReplicaModel, TraktorProLinkSettings, ExternalLibrarySavedLink)
{
    let nml = String(decoding: fixture.nml, as: UTF8.self).replacingOccurrences(
        of: #"<CUE_V2 TYPE="4""#, with: #"<MUSICAL_KEY VALUE="21"/><CUE_V2 TYPE="4""#)
    try Data(nml.utf8).write(to: fixture.collection)
    let workspace = try WorkspaceStore(root: fixture.root.appendingPathComponent("application"))
    try workspace.save(fixture.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let settings = TraktorProLinkSettings(
        model: model, access: .init(securityScope: .init(start: { _ in true }, stop: { _ in })))
    let selection = try await settings.inspect(fixture.collection)
    let review = try await settings.prepare(selection, mediaByNativeID: [fixture.nativeID: fixture.reviewed])
    try await settings.save(review)
    let links = try await settings.savedLinks()
    return (model, settings, try #require(links.first))
}

@Test @MainActor func traktorProSettingsAppliesVerifiedKeysAndFixedBeatGrids() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let (model, settings, link) = try await savedTraktorPreparationFixture(fixture)
    let original = try Data(contentsOf: fixture.collection)
    let trackID = try #require(fixture.library.tracks.first?.id)
    let key = MusicalKey(tonic: 9, mode: .minor)
    let cues = model.performance.cues

    let keys = try await settings.reviewKeys(libraryID: link.id)
    #expect(keys.hasVerifiedKeys == true && !keys.canApply)
    let keyChoice = try #require(keys.conflicts.first)
    #expect(keyChoice.field == .key && keyChoice.external == "Am" && keyChoice.canUseExternal)
    try await settings.useTraktorValue(for: keyChoice.id, in: keys)
    let keyed = try #require(model.store.load(includeWaveforms: false).track(id: trackID))
    #expect(keyed.preparation.correctedKey == key)
    #expect(keyed.grid == nil)

    let grids = try await settings.reviewGrids(libraryID: link.id)
    #expect(grids.hasVerifiedGrids == true && !grids.canApply)
    let gridChoice = try #require(grids.conflicts.first)
    #expect(gridChoice.field == .beatGrid && gridChoice.canUseExternal)
    model.loaded[.a] = trackID
    await #expect(throws: ExternalLibraryLocalPreparationSyncError.protectedGrid) {
        try await settings.useTraktorValue(for: gridChoice.id, in: grids)
    }
    model.loaded[.a] = nil
    try await settings.useTraktorValue(for: gridChoice.id, in: grids)
    let updated = try #require(model.store.load(includeWaveforms: false).track(id: trackID))
    #expect(updated.grid?.anchorFrame == 12_000 && updated.grid?.bpm == 126)
    #expect(updated.preparation.correctedKey == key && model.performance.cues == cues)
    let syncStore = try ExternalLibrarySyncStore(root: model.externalLibrarySyncDirectory)
    let checkpoint = try syncStore.load(kind: .traktorPro, libraryID: link.id)?.commonSnapshot.tracks.first
    #expect(checkpoint?.key == .value(key))
    let grid = try #require(updated.grid)
    #expect(checkpoint?.beatGrid == .value(.init(fixed: grid)))
    #expect(try Data(contentsOf: fixture.collection) == original)
    #expect(try await settings.reviewGrids(libraryID: link.id).canApply == false)

    let nextExport = String(decoding: original, as: UTF8.self).replacingOccurrences(
        of: #"BPM="126""#, with: #"BPM="128""#)
    try Data(nextExport.utf8).write(to: fixture.collection)
    let next = try await settings.reviewGrids(libraryID: link.id)
    #expect(next.canApply && next.localChanges.map(\.field) == [.beatGrid])
    try await settings.applyTrackReview(next)
    let refreshed = try #require(model.store.load(includeWaveforms: false).track(id: trackID))
    #expect(refreshed.grid?.bpm == 128 && refreshed.preparation.correctedKey == key)
}

@Test @MainActor func traktorProSettingsSavesAReviewedFlexibleBeatGrid() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let (model, settings, link) = try await savedTraktorPreparationFixture(fixture)
    let trackID = try #require(fixture.library.tracks.first?.id)
    let nml = try String(contentsOf: fixture.collection, encoding: .utf8).replacingOccurrences(
        of: #"BPM="126"/></CUE_V2>"#,
        with: #"BPM="120"/></CUE_V2><CUE_V2 TYPE="4" START="2250" LEN="0" HOTCUE="-1"><GRID BPM="150"/></CUE_V2>"#)
    let capture = Data(nml.utf8)
    try capture.write(to: fixture.collection)

    let review = try await settings.reviewGrids(libraryID: link.id)
    #expect(review.hasVerifiedGrids == true)
    let choice = try #require(review.conflicts.first)
    #expect(choice.field == .beatGrid && choice.canUseExternal)
    try await settings.useTraktorValue(for: choice.id, in: review)

    let persisted = try #require(model.store.load(includeWaveforms: false).track(id: trackID))
    let map = try #require(persisted.preparation.adaptiveMap)
    #expect(persisted.preparation.gridMode == .adaptive)
    #expect(map.frame(atBeat: 4) == 108_000 && map.frame(atBeat: 5) == 127_200)
    let syncStore = try ExternalLibrarySyncStore(root: model.externalLibrarySyncDirectory)
    let checkpoint = try syncStore.load(kind: .traktorPro, libraryID: link.id)?.commonSnapshot.tracks.first
    #expect(try checkpoint?.beatGrid == .value(.init(adaptive: map)))
    #expect(try Data(contentsOf: fixture.collection) == capture)
    #expect(try await settings.reviewGrids(libraryID: link.id).canApply == false)
}

@Test @MainActor func traktorProSettingsRejectsStaleAndUnverifiedGridReviews() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let (model, settings, link) = try await savedTraktorPreparationFixture(fixture)
    let review = try await settings.reviewGrids(libraryID: link.id)
    let choice = try #require(review.conflicts.first)
    #expect(choice.canUseExternal)
    let nml = try String(contentsOf: fixture.collection, encoding: .utf8).replacingOccurrences(
        of: #"BPM="126"/></CUE_V2>"#,
        with: #"BPM="126"/></CUE_V2><CUE_V2 TYPE="4" START="2000" LEN="0" HOTCUE="-1"><GRID BPM="130"/></CUE_V2>"#)
    try Data(nml.utf8).write(to: fixture.collection)
    await #expect(throws: ExternalLibraryPreparationReviewError.staleReview) {
        try await settings.useTraktorValue(for: choice.id, in: review)
    }
    let flexible = try await settings.reviewGrids(libraryID: link.id)
    #expect(flexible.hasVerifiedGrids == false)
    #expect(flexible.localChanges.isEmpty && flexible.externalChanges.isEmpty && !flexible.canApply)
    #expect(try model.store.load(includeWaveforms: false).tracks.first?.grid == nil)
}

private func traktorProPlaylistCapture(_ fixture: TraktorProProviderFixture, playlistID: String) -> Data {
    let nml = String(decoding: fixture.nml, as: UTF8.self).replacingOccurrences(
        of: "</NML>",
        with: """
            <PLAYLISTS><NODE TYPE="FOLDER" NAME="$ROOT"><SUBNODES COUNT="1">
              <NODE TYPE="PLAYLIST" NAME="Set"><PLAYLIST TYPE="LIST" UUID="\(playlistID)" ENTRIES="2">
                <ENTRY><PRIMARYKEY TYPE="TRACK" KEY="Fixture/:Music/:one.wav"/></ENTRY>
                <ENTRY><PRIMARYKEY TYPE="TRACK" KEY="Fixture/:Music/:one.wav"/></ENTRY>
              </PLAYLIST></NODE>
            </SUBNODES></NODE></PLAYLISTS></NML>
            """)
    return Data(nml.utf8)
}

@Test func traktorProProviderReadsSavedPlaylistOrderOnlyWithVerifiedMedia() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let playlistID = "0123456789abcdef0123456789abcdef"
    let nml = traktorProPlaylistCapture(fixture, playlistID: playlistID)
    try nml.write(to: fixture.collection)
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let reader = TraktorProProviderReader(access: access)
    let identity = ExternalPlaylistIdentity(libraryID: fixture.state.libraryID, nativeID: playlistID)
    let common = ExternalLibrarySnapshot(
        kind: .traktorPro, libraryID: fixture.state.libraryID, sourceRevision: fixture.state.externalRevision,
        tracks: [], playlists: [.init(identity: identity, name: "Set")])
    let state = ExternalLibrarySyncState(
        kind: .traktorPro, libraryID: common.libraryID, commonSnapshot: common,
        localRevision: fixture.state.localRevision, externalRevision: common.sourceRevision,
        trackLinks: fixture.state.trackLinks,
        collectionLinks: .init(playlists: [.init(identity: identity, localID: UUID())], folders: []))
    let authorised = try await reader.authoriseSelectedFiles(
        collection: fixture.collection, mediaByNativeID: [fixture.nativeID: fixture.reviewed],
        state: state, checkWorkAllowed: {})
    let store = try ExternalLibrarySyncStore(root: fixture.root.appendingPathComponent("sync"))
    try store.save(authorised)
    let saved = try #require(try store.load(kind: .traktorPro, libraryID: state.libraryID))
    let snapshot = try await reader.readSaved(
        state: saved, library: fixture.library, includePlaylists: true, checkWorkAllowed: {})
    #expect(snapshot.playlists.map(\.identity) == [identity])
    #expect(snapshot.playlists.map(\.orderedTrackIDs) == [.value([fixture.nativeID, fixture.nativeID])])
    let ordinaryRead = try await reader.readSaved(state: saved, library: fixture.library, checkWorkAllowed: {})
    #expect(ordinaryRead.playlists.isEmpty)

    try Data(repeating: 0x23, count: fixture.audio.count).write(to: fixture.reviewed)
    let unavailable = try await reader.readSaved(
        state: saved, library: fixture.library, includePlaylists: true, checkWorkAllowed: {})
    #expect(unavailable.playlists.map(\.orderedTrackIDs) == [.unknown])
    #expect(try Data(contentsOf: fixture.collection) == nml)
}

@Test @MainActor func traktorProSettingsLinksAndAppliesPlaylistOrderWithoutMovingThePlaylist() async throws {
    let fixture = try TraktorProProviderFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let playlistID = "0123456789abcdef0123456789abcdef"
    let nml = traktorProPlaylistCapture(fixture, playlistID: playlistID)
    try nml.write(to: fixture.collection)
    let workspace = try WorkspaceStore(root: fixture.root.appendingPathComponent("application"))
    try workspace.save(fixture.library)
    let model = try ReplicaModel(root: workspace.root, playback: PlaybackController(offline: true))
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let settings = TraktorProLinkSettings(model: model, access: access)
    let collection = try await settings.inspect(fixture.collection)
    let tracks = try await settings.prepare(collection, mediaByNativeID: [fixture.nativeID: fixture.reviewed])
    try await settings.save(tracks)
    let savedLinks = try await settings.savedLinks()
    let libraryID = try #require(savedLinks.first?.id)

    let trackID = fixture.library.tracks[0].id
    var local = CollectionPlaylists()
    let folderID = try local.addFolder(named: "Local folder")
    try local.add(trackIDs: [trackID], name: "Current set")
    let playlist = try #require(local.playlists.first)
    try local.applyReviewedPlaylist(playlist, trackIDs: [trackID], parentFolderID: folderID)
    let savedCollection = local
    try await model.collectionPlaylists.update { _, _ in savedCollection }

    let pair = try await settings.inspectPlaylistLinks(libraryID: libraryID)
    #expect(pair.vendorPlaylists.map(\.title) == ["Set"])
    #expect(pair.localPlaylists.map(\.title) == ["Local folder / Current set"])
    try (nml + Data("<!-- changed -->".utf8)).write(to: fixture.collection)
    await #expect(throws: ExternalLibraryPlaylistLinkError.staleReview) {
        try await settings.savePlaylistLink(pair, nativeID: playlistID, localID: playlist.id)
    }
    try nml.write(to: fixture.collection)
    try await settings.savePlaylistLink(pair, nativeID: playlistID, localID: playlist.id)
    let next = try await settings.inspectPlaylistLinks(libraryID: libraryID)
    #expect(next.vendorPlaylists.isEmpty && next.localPlaylists.isEmpty)
    #expect(model.collectionPlaylists.value == savedCollection)

    let review = try await settings.reviewPlaylists(libraryID: libraryID)
    #expect(review.conflicts.map(\.field) == [.orderedTrackIDs])
    let conflict = try #require(review.conflicts.first)
    #expect(conflict.canUseExternal)
    try await settings.applyPlaylistReview(review, acceptingConflict: conflict.id)
    let updated = try #require(model.collectionPlaylists.value.playlists.first)
    #expect(updated.id == playlist.id && updated.parentFolderID == folderID)
    #expect(updated.trackIDs == [trackID, trackID])
    let replay = try await settings.reviewPlaylists(libraryID: libraryID)
    #expect(replay.conflicts.isEmpty && replay.localChanges.isEmpty && replay.externalChanges.isEmpty)
    let syncStore = try ExternalLibrarySyncStore(root: workspace.root.appendingPathComponent("external-library-sync"))
    let link = try syncStore.load(kind: .traktorPro, libraryID: libraryID)
    #expect(link?.commonSnapshot.playlists.first?.orderedTrackIDs == .value([fixture.nativeID, fixture.nativeID]))
    #expect(link?.commonSnapshot.playlists.first?.parentFolderID == .unknown)
    #expect(try Data(contentsOf: fixture.collection) == nml)
}
