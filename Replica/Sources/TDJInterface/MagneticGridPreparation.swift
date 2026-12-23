import Foundation
import TDJCore

enum MagneticGridFollowUp: Equatable {
    case origin(FixedGridOriginEdit)
    case release(interval: Double, leftTicks: Double, preview: BeatGrid?)
}

extension ReplicaModel {
    func applyFixedGridOriginEdit(_ edit: FixedGridOriginEdit, deck: DeckID) {
        guard let trackID = loaded[deck], let saved = grid(deck) else { return }
        let fittingDeck = pendingMagneticGridFits[deck] != nil ? deck : DeckID.allCases.first {
            loaded[$0] == trackID && pendingMagneticGridFits[$0] != nil
        }
        if let fittingDeck {
            pendingMagneticGridFits[fittingDeck]?.followUps.append(.origin(edit))
            return
        }
        let edited = edit.applying(to: saved)
        if edited != saved { saveGrid(edited, deck: deck, edit: .phase) }
    }

    @discardableResult func cancelPendingMagneticGridFit(deck: DeckID) -> (preview: BeatGrid, edit: BeatGridEdit)? {
        guard let pending = pendingMagneticGridFits.removeValue(forKey: deck) else { return nil }
        pending.task.cancel()
        playback.endMagneticGridFit(deck: deck, grid: nil)
        if gridGestureDraft[deck] == pending.preview { gridGestureDraft[deck] = nil }
        let preview = pending.followUps.reduce(pending.preview) { grid, action in
            if case let .origin(edit) = action { return edit.applying(to: grid) }
            return grid
        }
        return (preview, pending.edit)
    }

    func startPreparedMagneticGridFit(
        deck: DeckID, guide: MagneticGridGuide, preview: BeatGrid, saved: BeatGrid, edit: BeatGridEdit,
        lookupCachedEvents: Bool = false
    ) -> Bool {
        guard let load = loadIdentity(deck), let track = track(deck) else { return false }
        let prepared = preparedMagneticGridEvents[deck]
        let cached = prepared?.load == load ? prepared?.events : nil
        guard cached != nil || lookupCachedEvents else { return false }
        cancelPendingMagneticGridFit(deck: deck)
        let content = track.analysis.contentSHA256
        let destinations = Set(DeckID.allCases.filter { loaded[$0] == track.id })
        playback.beginMagneticGridFit(deck: deck, destinations: destinations)
        let request = UUID()
        if gridGestureDraft[deck] != preview { gridGestureDraft[deck] = preview }
        let modelStore = store
        let task = Task(priority: .userInitiated) { [weak self] in
            let events: PreparedMagneticGridEvents?
            if let cached {
                events = cached
            } else {
                events = try? await MagneticGridEventCache.cached(track: track, store: modelStore)
            }
            let fit = try? await events?.fit(guide: guide, preview: preview, saved: saved)
            var grid = fit ?? preview
            var resolvedEdit: BeatGridEdit = fit == saved ? .phase : (fit == nil ? edit : .beatFixTempo)
            var index = 0
            while !Task.isCancelled, let pending = self?.pendingMagneticGridFits[deck],
                pending.request == request, index < pending.followUps.count
            {
                let action = pending.followUps[index]
                index += 1
                switch action {
                case let .origin(origin):
                    grid = origin.applying(to: grid)
                case let .release(interval, left, draft):
                    let guides = (left: left, right: left + FixedGridOriginEdit.waveformTicks(for: 4, bpm: grid.bpm))
                    if GridPhaseRelease.usesMagneticFit(interval: interval, guides: guides) {
                        let guide = MagneticGridGuide(leftTicks: guides.left, rightTicks: guides.right, edit: .phase)
                        if let result = try? await events?.fit(guide: guide, preview: draft ?? grid, saved: grid),
                            result != grid
                        {
                            grid = result
                            resolvedEdit = .beatFixTempo
                        }
                    } else {
                        grid = FixedGridOriginEdit.phaseDrag(ticks: interval).applying(to: grid)
                    }
                }
            }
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

    func scheduleMagneticGridPreparation(deck: DeckID, waitForNativeGridEditing: Bool = false) {
        guard !nativeMusic.closed, let track = track(deck), let load = loadIdentity(deck), !preparingTrack.contains(deck),
            track.nativeSourceNeedsAnalysis != true, track.nativePlaybackIdentity != track.analysis.contentSHA256,
            preparedMagneticGridEvents[deck]?.load != load, magneticGridPreparation[deck]?.load != load
        else { return }
        cancelMagneticGridPreparation(deck: deck)
        let request = UUID()
        let modelStore = store
        let core = playback.core
        let needsEditorOnCacheMiss = waitForNativeGridEditing && track.nativeLibraryOnly == true
        let task = Task(priority: .background) { [weak self] in
            defer {
                if self?.magneticGridPreparation[deck]?.request == request { self?.magneticGridPreparation[deck] = nil }
            }
            do {
                var events = try await MagneticGridEventCache.cached(track: track, store: modelStore)
                while events == nil {
                    guard !needsEditorOnCacheMiss || self?.editing.contains(deck) == true else { return }
                    try await WaveformWork.waitUntilIdle(core)
                    guard let self, self.loadIdentity(deck) == load,
                        !needsEditorOnCacheMiss || self.editing.contains(deck)
                    else { return }
                    do {
                        if track.nativeLibraryOnly == true {
                            let sources = track.musicLibrarySources ?? []
                            let item = self.musicLibraryCatalog?.firstDownload(matching: sources)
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
