import Foundation
import Testing
#if os(macOS)
    import Darwin
#endif

@testable import TDJCore

#if os(macOS)
    private extension LibraryService {
        func sampledServiceClass() -> UInt32 { qos_class_self().rawValue }
    }

    @Test func libraryServiceKeepsAnalysisInTheBackgroundAndCapsInteractiveWorkAtUtility() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let service = try LibraryService(store: WorkspaceStore(root: root))
        func sample(_ priority: TaskPriority) async -> UInt32 {
            // Waiting on a task handle can raise its priority to that of the test.
            await withCheckedContinuation { reply in
                Task.detached(priority: priority) {
                    reply.resume(returning: await service.sampledServiceClass())
                }
            }
        }
        #expect(await sample(.background) == QOS_CLASS_BACKGROUND.rawValue)
        #expect(await sample(.utility) == QOS_CLASS_BACKGROUND.rawValue)
        #expect(await sample(.userInitiated) == QOS_CLASS_UTILITY.rawValue)
        #expect(await sample(.background) == QOS_CLASS_BACKGROUND.rawValue)
    }
#endif

private func indexedTrack(_ number: Int, title: String) throws -> Track {
    let analysis = AudioAnalysis(
        implementation: "index-test", configurationID: "index-test", contentSHA256: String(format: "%064x", number),
        sampleRate: 48000, frameCount: 48000, channelCount: 2, waveformFramesPerBin: 512, waveform: [], bpm: 120,
        beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    return try Track(title: title, mediaFilename: "index-test.wav", analysis: analysis)
}

private func indexedFixture() throws -> LibrarySnapshot {
    var snapshot = LibrarySnapshot()
    snapshot.revision = 9
    snapshot.tracks = [try indexedTrack(1, title: "First"), try indexedTrack(2, title: "Second")]
    return snapshot
}

@Test func preparedTrackLookupKeepsFirstDuplicateAndHandlesAbsentKey() throws {
    var raw = try indexedFixture()
    var duplicate = raw.tracks[0]
    duplicate.title = "Later duplicate"
    raw.tracks.append(duplicate)
    let prepared = raw.preparingTrackLookup()
    #expect(prepared.track(id: duplicate.id)?.title == "First")
    #expect(prepared.track(id: raw.tracks[1].id)?.title == "Second")
    #expect(prepared.track(id: "missing") == nil)
    #expect(prepared.tracks == raw.tracks)
}

@Test func preparedTrackLookupFindsEachSourceAndDropsOldPositionsAfterEdits() throws {
    var raw = try indexedFixture()
    let first = MusicLibrarySource(platform: .iosMusic, persistentID: "first")
    let alternate = MusicLibrarySource(platform: .iosMusic, persistentID: "alternate")
    let other = MusicLibrarySource(platform: .macMusic, persistentID: "first")
    raw.tracks[1].musicLibrarySources = [first, alternate]
    let id = raw.tracks[1].id
    for snapshot in [raw, raw.preparingTrackLookup()] {
        #expect(snapshot.trackIndex(for: first) == 1)
        #expect(snapshot.trackIndex(for: alternate) == snapshot.trackIndex(id: id))
        #expect(snapshot.trackIndex(for: other) == nil)
        var edited = snapshot
        edited.tracks.swapAt(0, 1)
        edited.tracks[0].musicLibrarySources = [alternate]
        #expect(edited.trackIndex(for: alternate) == 0)
        #expect(edited.trackIndex(for: first) == nil)
        #expect(edited.trackIndex(id: id) == 0)
        #expect(snapshot.trackIndex(for: first) == 1)
    }
}

@Test func preparedTrackLookupInvalidatesOnNestedEditReorderRemovalAndAppend() throws {
    let raw = try indexedFixture()
    let original = raw.preparingTrackLookup()
    var changed = original
    changed.tracks[1].title = "Edited"
    changed.tracks[1].preparation.correctedKey = .init(tonic: 4, mode: .minor)
    #expect(changed.track(id: raw.tracks[1].id)?.title == "Edited")
    #expect(changed.track(id: raw.tracks[1].id)?.preparation.correctedKey?.tonic == 4)
    changed.tracks.swapAt(0, 1)
    #expect(changed.track(id: raw.tracks[1].id)?.title == "Edited")
    changed.tracks.removeFirst()
    #expect(changed.track(id: raw.tracks[1].id) == nil)
    let third = try indexedTrack(3, title: "Third")
    changed.tracks.append(third)
    #expect(changed.track(id: third.id) == third)
    #expect(original.track(id: raw.tracks[1].id)?.title == "Second")
}

@Test func preparedTrackLookupRetainsPositionsButSignalsEditedRows() throws {
    let a = MusicLibrarySource(platform: .iosMusic, persistentID: "a")
    let b = MusicLibrarySource(platform: .iosMusic, persistentID: "b")
    var raw = try indexedFixture()
    raw.tracks[0].musicLibrarySources = [a, b]
    let base = raw.preparingTrackLookup()
    var revised = base
    var edit = base.tracks[0]
    edit.title = "Revised"
    revised.replaceTrack(at: 0, with: edit)
    #expect(!base.sharesIndexedTracks(with: revised))
    #expect(revised.sharesIndexedTracks(with: revised.preparingTrackLookup()))
    #expect(base.track(for: a)?.title == "First")
    #expect(revised.track(for: a)?.title == "Revised")
    #expect(revised.track(for: b) == edit)
    #expect(revised.track(id: edit.id) == edit)

    var relinked = revised
    edit.musicLibrarySources = [b]
    relinked.replaceTrack(at: 0, with: edit)
    #expect(!relinked.sharesIndexedTracks(with: relinked.preparingTrackLookup()))
    #expect(relinked.track(for: a) == nil)
    #expect(relinked.track(for: b) == edit)

    var replacement = try indexedTrack(3, title: "Different recording")
    replacement.musicLibrarySources = [a, b]
    revised.replaceTrack(at: 0, with: replacement)
    #expect(revised.track(id: edit.id) == nil)
    #expect(revised.track(id: replacement.id) == replacement)
    #expect(revised.track(for: a) == replacement)
}

@Test func preparedTrackLookupDoesNotChangeEqualityOrEncodedLibraryFields() throws {
    let raw = try indexedFixture()
    let prepared = raw.preparingTrackLookup()
    #expect(prepared == raw)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let originalData = try encoder.encode(raw)
    let preparedData = try encoder.encode(prepared)
    #expect(preparedData == originalData)
    let decoded = try JSONDecoder().decode(LibrarySnapshot.self, from: preparedData)
    #expect(decoded == raw)
    #expect(decoded.track(id: raw.tracks[1].id) == raw.tracks[1])
}

@Test func sameRevisionPreparedSnapshotsDoNotShareAnIndexForDifferentTracks() throws {
    let first = try indexedFixture().preparingTrackLookup()
    var second = LibrarySnapshot()
    second.revision = first.revision
    second.tracks = [try indexedTrack(3, title: "Other library")]
    second = second.preparingTrackLookup()
    #expect(second.track(id: first.tracks[0].id) == nil)
    #expect(first.track(id: second.tracks[0].id) == nil)
    #expect(second.track(id: second.tracks[0].id)?.title == "Other library")
}

@Test func unpreparedPublicSnapshotPreservesLookupSemantics() throws {
    var raw = try indexedFixture()
    #expect(raw.track(id: raw.tracks[1].id) == raw.tracks[1])
    raw.tracks.reverse()
    #expect(raw.track(id: raw.tracks[0].id) == raw.tracks[0])
    #expect(raw.track(id: "missing") == nil)
}
