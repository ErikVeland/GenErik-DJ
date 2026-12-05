import Foundation
import TDJCore

struct DeckRecall: Codable, Equatable, Sendable {
    let trackID: String
    let title: String
    let artist: String

    init(_ track: Track) {
        trackID = track.id
        title = String(track.title.prefix(256))
        artist = String(track.artist.prefix(256))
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
    func recordDeckRecall(deck: DeckID, track: Track?) {
        let entry = track.map(DeckRecall.init)
        if pendingDeckRecall[deck] != nil { pendingDeckRecall[deck] = nil }
        guard savedDeckRecall[deck] != entry else { return }
        savedDeckRecall[deck] = entry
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
