import Foundation
import TDJCore

extension ReplicaModel {
    func applyGridWaveformTap(_ beats: Int, deck: DeckID) {
        guard beats != 0, let trackID = loaded[deck], let saved = grid(deck) else { return }
        let fittingDeck = pendingMagneticGridFits[deck] != nil ? deck : DeckID.allCases.first {
            loaded[$0] == trackID && pendingMagneticGridFits[$0] != nil
        }
        if let fittingDeck {
            pendingMagneticGridFits[fittingDeck]?.waveformTaps.append(beats)
            return
        }
        let edited = GridWaveformTap.applying(beats, to: saved)
        if edited != saved { saveGrid(edited, deck: deck, edit: .phase) }
    }

    @discardableResult func cancelPendingMagneticGridFit(deck: DeckID) -> (preview: BeatGrid, edit: BeatGridEdit)? {
        guard let pending = pendingMagneticGridFits.removeValue(forKey: deck) else { return nil }
        pending.task.cancel()
        playback.endMagneticGridFit(deck: deck, grid: nil)
        if gridGestureDraft[deck] == pending.preview { gridGestureDraft[deck] = nil }
        let preview = pending.waveformTaps.reduce(pending.preview) { GridWaveformTap.applying($1, to: $0) }
        return (preview, pending.edit)
    }

    func startPreparedMagneticGridFit(
        deck: DeckID, guideStart: Double, preview: BeatGrid, saved: BeatGrid, edit: BeatGridEdit
    ) -> Bool {
        guard let load = loadIdentity(deck), let track = track(deck),
            let source = preparedMagneticGridEvents[deck],
            source.load == load
        else { return false }
        cancelPendingMagneticGridFit(deck: deck)
        let content = track.analysis.contentSHA256
        let destinations = Set(DeckID.allCases.filter { loaded[$0] == track.id })
        playback.beginMagneticGridFit(deck: deck, destinations: destinations)
        let request = UUID()
        if gridGestureDraft[deck] != preview { gridGestureDraft[deck] = preview }
        let task = Task(priority: .userInitiated) { [weak self] in
            let fit = try? await source.events.fit(guideStart: guideStart, preview: preview, saved: saved, edit: edit)
            guard !Task.isCancelled, let self, let pending = self.pendingMagneticGridFits[deck],
                pending.request == request
            else { return }
            self.pendingMagneticGridFits[deck] = nil
            if self.gridGestureDraft[deck] == preview { self.gridGestureDraft[deck] = nil }
            guard self.loadIdentity(deck) == load, self.track(deck)?.analysis.contentSHA256 == content,
                self.grid(deck) == saved, self.canEditGrid(deck), self.timing(deck)?.adaptive == nil
            else {
                self.playback.endMagneticGridFit(deck: deck, grid: nil)
                self.refreshPlayback()
                return
            }
            let fitted = fit ?? preview
            let grid = pending.waveformTaps.reduce(fitted) { GridWaveformTap.applying($1, to: $0) }
            let resolvedEdit: BeatGridEdit = fitted == saved ? .phase : (fit == nil ? edit : .tempoFit)
            if grid != saved { self.saveGrid(grid, deck: deck, edit: resolvedEdit) }
            self.playback.endMagneticGridFit(deck: deck, grid: grid)
            self.refreshPlayback()
        }
        pendingMagneticGridFits[deck] = (request, preview, edit, [], task)
        return true
    }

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
