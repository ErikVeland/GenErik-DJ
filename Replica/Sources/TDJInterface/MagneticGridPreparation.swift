import Foundation
import TDJCore

extension ReplicaModel {
    func cancelMagneticGridPreparation(deck: DeckID) {
        magneticGridPreparation.removeValue(forKey: deck)?.task.cancel()
        preparedMagneticGridEvents[deck] = nil
    }

    func scheduleMagneticGridPreparation(deck: DeckID) {
        guard let track = track(deck), let load = loadIdentity(deck), !preparingTrack.contains(deck),
            track.nativeSourceNeedsAnalysis != true, track.nativePlaybackIdentity != track.analysis.contentSHA256,
            preparedMagneticGridEvents[deck]?.load != load, magneticGridPreparation[deck]?.load != load
        else { return }
        cancelMagneticGridPreparation(deck: deck)
        let request = UUID()
        let modelStore = store
        let core = playback.core
        let task = Task(priority: .background) { [weak self] in
            defer {
                if self?.magneticGridPreparation[deck]?.request == request { self?.magneticGridPreparation[deck] = nil }
            }
            do {
                var events = try await MagneticGridEventCache.cached(track: track, store: modelStore)
                while events == nil {
                    try await WaveformWork.waitUntilIdle(core)
                    guard let self, self.loadIdentity(deck) == load else { return }
                    do {
                        if track.nativeLibraryOnly == true {
                            let catalog = self.catalogReadSource()
                            let sources = track.musicLibrarySources ?? []
                            let item = await self.nativeMusic.projection.run {
                                catalog?.withValue { $0.items.first { sources.contains($0.source) && $0.isOnDevice } }
                            }
                            try Task.checkCancellation()
                            guard let item, self.loadIdentity(deck) == load else { return }
                            try WaveformWork.check(core)
                            events = try await self.withNativeAudio(item) { prepared in
                                try await MagneticGridEventCache.prepare(track: track, store: modelStore, sourceURL: prepared.url) {
                                    try WaveformWork.check(core)
                                }
                            }
                        } else {
                            events = try await MagneticGridEventCache.prepare(track: track, store: modelStore) {
                                try WaveformWork.check(core)
                            }
                        }
                        break
                    } catch is WaveformWorkPaused {}
                }
                guard !Task.isCancelled, let self, self.loadIdentity(deck) == load,
                    self.magneticGridPreparation[deck]?.request == request, let events
                else { return }
                self.preparedMagneticGridEvents[deck] = (load, events)
            } catch is CancellationError {} catch {
                self?.logAnalysis("Magnetic beatgrid events unavailable for \(track.title): \(error.localizedDescription)")
            }
        }
        magneticGridPreparation[deck] = (load, request, task)
    }
}
