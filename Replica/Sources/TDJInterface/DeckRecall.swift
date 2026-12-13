import Foundation
import TDJCore

struct DeckRecall: Codable, Equatable, Sendable {
    struct State: Codable, Equatable, Sendable {
        struct Loop: Codable, Equatable, Sendable {
            let start: Double
            let end: Double

            func bounds(frameCount: Int64) -> Range<Double>? {
                guard start.isFinite, end.isFinite, start >= 0, end <= Double(frameCount), end - start >= 1
                else { return nil }
                return start..<end
            }
        }

        let audioIdentity: String
        let sourceFrame: Double
        let loop: Loop?
        let synced: Bool
        let keylock: Bool
        let fluxEnabled: Bool?

        init(track: Track, playback: DeckPlaybackSnapshot) {
            audioIdentity = track.nativePlaybackIdentity ?? track.analysis.contentSHA256
            sourceFrame = playback.loopRolling || playback.touchActive ? playback.continuingFrame : playback.sourceFrame
            loop = playback.loopEnd > playback.loopStart && !playback.loopRolling
                ? .init(start: playback.loopStart, end: playback.loopEnd) : nil
            synced = playback.synced
            keylock = playback.keylock
            fluxEnabled = playback.fluxEnabled
        }
    }

    let trackID: String
    let title: String
    let artist: String
    var state: State?

    init(_ track: Track, state: State? = nil) {
        trackID = track.id
        title = String(track.title.prefix(256))
        artist = String(track.artist.prefix(256))
        self.state = state
    }

    func state(for track: Track) -> State? {
        guard trackID == track.id,
            state?.audioIdentity == (track.nativePlaybackIdentity ?? track.analysis.contentSHA256)
        else { return nil }
        return state
    }

    static func read(from url: URL) -> [DeckID: Self] {
        guard let file = try? FileHandle(forReadingFrom: url) else { return [:] }
        defer { try? file.close() }
        let limit = 32 * 1024
        guard let data = try? file.read(upToCount: limit + 1), data.count <= limit else { return [:] }
        return (try? JSONDecoder().decode([DeckID: Self].self, from: data)) ?? [:]
    }
}

extension ReplicaModel {
    func recordDeckRecall(deck: DeckID, track: Track?, state: DeckRecall.State? = nil) {
        let entry = track.map { DeckRecall($0, state: state) }
        if pendingDeckRecall[deck] != nil { pendingDeckRecall[deck] = nil }
        guard savedDeckRecall[deck] != entry else { return }
        savedDeckRecall[deck] = entry
        saveDeckRecall()
    }

    func scheduleDeckRecallWrite() {
        guard deckRecallWriteTask == nil else { return }
        deckRecallWriteTask = Task(priority: .utility) { [weak self] in
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            self?.deckRecallWriteTask = nil
            self?.saveDeckRecall()
        }
    }

    func flushDeckRecallWrites() async {
        if deckRecallWriteTask != nil { saveDeckRecall() }
        await deckRecallWriter.flush()
    }

    private func saveDeckRecall() {
        deckRecallWriteTask?.cancel()
        deckRecallWriteTask = nil
        let url = deckRecallURL
        deckRecallWriter.enqueue(
            savedDeckRecall,
            write: { try JSONEncoder().encode($0).write(to: url, options: .atomic) },
            reportError: { [weak self] in self?.logAnalysis("Cannot save deck recall: \($0)") })
    }

    func startDeckRecall(visibleDecks: [DeckID]) {
        deckRecallTargets = visibleDecks
        if let recall = deckRecallAudio, !visibleDecks.contains(recall.deck) { recall.task.cancel() }
        scheduleDeckRecall()
    }

    func pauseDeckRecall() {
        deckRecallTargets = []
        deckRecallAudio?.task.cancel()
    }

    func interruptDeckRecall(replacing deck: DeckID) {
        if pendingDeckRecall[deck] != nil { pendingDeckRecall[deck] = nil }
        deckRecallAudio?.task.cancel()
    }

    func scheduleDeckRecall() {
        guard workspaceReady, !nativeMusic.closed, deckRecallAudio == nil, !deckRecallTargets.isEmpty,
            preparingTrack.isEmpty, !pendingDeckRecall.isEmpty,
            !playback.core.performanceWorkGate.isProtected
        else { return }
        for deck in deckRecallTargets {
            guard let recall = pendingDeckRecall[deck], !deckRecallAttempted.contains(deck) else { continue }
            guard let track = library.track(id: recall.trackID) else {
                deckRecallAttempted.insert(deck)
                reportTrackLoadFailure(deck: deck, title: recall.title, error: MusicLibraryError.missingAudio)
                continue
            }
            let native = needsNativePlaybackSource(track)
            if native && musicLibraryCatalog == nil && (!nativeMusic.wanted || musicLibraryRefreshing) { continue }
            let task = native
                ? loadNativeTrack(track, deck: deck, recalling: true)
                : loadPreparedTrack(
                    trackID: track.id, deck: deck, sourceURL: nil, nativeMetadata: nil, nativeLoadOwner: nil,
                    recalling: true)
            guard let task else {
                deckRecallAttempted.insert(deck)
                continue
            }
            deckRecallAudio = (deck, task)
            Task { [weak self] in
                await task.value
                guard let self else { return }
                if !task.isCancelled { deckRecallAttempted.insert(deck) }
                deckRecallAudio = nil
                scheduleDeckRecall()
            }
            return
        }
    }
}
