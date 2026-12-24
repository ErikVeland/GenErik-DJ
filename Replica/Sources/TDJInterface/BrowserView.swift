import SwiftUI
import TDJCore
#if os(iOS)
    import UIKit
#endif

private let deckBlue = PerformancePalette.cyan
private let surface = PerformancePalette.panel
private let selectedTeal = Color(red: 0.17, green: 0.45, blue: 0.5)

// Observe visibility in the header and detail pane so closing the library leaves the song rows alone.
@MainActor private struct LibraryPaneContent<Content: View>: View {
    let makeContent: () -> Content
    var body: some View { makeContent() }
}

// Keep selection updates in the row background and the controller callback.
@MainActor struct LibraryRowBackground: View {
    let model: ReplicaModel
    let id: String
    #if os(macOS) && DEBUG
        static var replayRead: ((String) -> Void)?
    #endif

    var body: some View {
        #if os(macOS) && DEBUG
            Self.replayRead?(id)
        #endif
        return model.libraryTrackSelection[id] ? selectedTeal.opacity(0.45) : Color.white.opacity(0.02)
    }
}

@MainActor struct LibrarySelectionObserver: ViewModifier {
    let model: ReplicaModel
    let changed: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: model.selectedTrackID) { _, _ in changed() }
    }
}

private struct NativeCataloguePresentation: Equatable {
    let selection: Set<String>?
    let showsTempoAndKey: Bool
    let notation: KeyNotation
    let loadTargets: LoadDeckTargets?
}

private struct LibrarySongRowOptions: Equatable, Sendable {
    let selectionMark: Bool?
    let showsTempoAndKey: Bool
    let keyNotation: KeyNotation
    let loadTargets: LoadDeckTargets?
}

@MainActor private struct LibrarySongRow<Content: View>: View, Equatable {
    let modelID: ObjectIdentifier
    let projectionVersion: UUID
    let entryID: String
    let options: LibrarySongRowOptions
    let render: (LibrarySongRowOptions) -> Content

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.modelID == rhs.modelID && lhs.projectionVersion == rhs.projectionVersion
            && lhs.entryID == rhs.entryID && lhs.options == rhs.options
    }

    var body: some View { render(options) }
}

// Observe song requests here. A new registration can then start a refresh without rebuilding the browser.
@MainActor struct LibrarySongRequest: ViewModifier {
    let request: () -> LibraryBrowserRequest?
    let refresh: (LibraryBrowserRequest) async -> Void
    #if os(macOS) && DEBUG
        enum ReplayEvent { case started, published }
        static var replayEvent: ((LibraryBrowserRequest, ReplayEvent) -> Void)?
        static var replayKeepsClosedRequests = false
    #endif

    func body(content: Content) -> some View {
        let current = request()
        return content.task(id: current) {
            if let current { await refresh(current) }
        }
    }
}

struct BrowserView: View {
    #if os(macOS) && DEBUG
        static var replayBuildsRowsInline = false
        static var replaySongRowRead: ((String) -> Void)?
    #endif
    @AppStorage(BrowserSettings.keyNotationKey) private var keyNotation = KeyNotation.openKey
    @Bindable var model: ReplicaModel
    var importAudio: () -> Void = {}
    var linkCollection: () -> Void = {}
    var retainedLibrary: WorkspaceLibrary?
    @State private var query = ""
    private var hasSearchQuery: Bool { query.contains { !$0.isWhitespace } }
    @State private var sort: CollectionSort? = .title
    @State private var reverseSort = false
    @FocusState private var searchFocused: Bool
    @Environment(\.loadDeckTargets) private var rowLoadTargets

    var beginHeaderPull: (() -> Bool)?
    var updateHeaderPull: (Double) -> Void = { _ in }
    var finishHeaderPull: (Bool) -> Void = { _ in }
    @Environment(\.performanceDisplayFrames) private var displayFrames
    @State private var headerFrames = PanelDragFrames()
    @GestureState private var headerTouched = false
    @State private var ownsHeaderPull: Bool?

    private var libraryHeaderSwipe: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($headerTouched) { _, touched, _ in touched = true }
            .onChanged { value in
                guard let beginHeaderPull else { return }
                if ownsHeaderPull == nil {
                    ownsHeaderPull = value.translation.height > abs(value.translation.width)
                        && !searchFocused && beginHeaderPull()
                }
                if ownsHeaderPull == true {
                    headerFrames.move(to: max(0, value.translation.height), on: displayFrames, apply: updateHeaderPull)
                }
            }
            .onEnded { value in
                headerFrames.stop()
                let action = LibraryHeaderSwipeAction.resolve(
                    horizontal: value.translation.width, vertical: value.translation.height, searchFocused: searchFocused)
                if ownsHeaderPull == true {
                    finishHeaderPull(action == .closeLibrary)
                } else if action == .dismissKeyboard {
                    searchFocused = false
                } else if beginHeaderPull == nil && action == .closeLibrary {
                    model.browserVisible = false
                }
                ownsHeaderPull = nil
            }
    }

    private func cancelHeaderPull() {
        headerFrames.stop()
        if ownsHeaderPull == true { finishHeaderPull(false) }
        ownsHeaderPull = nil
    }

    private func selectSort(_ value: CollectionSort?) {
        reverseSort = value != nil && displayedSort == value ? !reverseSort : false
        sort = value
    }
    private var displayedSort: CollectionSort? { hasSearchQuery ? sort ?? .title : sort }
    @State private var panes = BrowserPaneStack()
    private var category: CollectionCategory { panes.category }
    private var group: String? { panes.group }
    @State private var selectedEntry: LibraryBrowserEntry?
    private struct RecommendationResult {
        let seed: LibraryBrowserEntry
        let tempo: Double?
        let matches: [BrowserRecommendations.Match]
    }
    @State private var recommendationResult: RecommendationResult?
    private struct IPadRecommendationLibrary: Equatable, Sendable {
        let revision: Int
        let catalogueVersion: UInt64
        let nativeCatalogIsCurrent: Bool
    }
    @State private var rankedIPadLibrary: IPadRecommendationLibrary?
    private var songRevision: Int {
        model.usesIPadRecommendationHistory ? model.browserTrackRevision : model.library.revision
    }
    private var currentIPadLibrary: IPadRecommendationLibrary {
        .init(revision: songRevision, catalogueVersion: model.musicLibraryCatalogVersion,
              nativeCatalogIsCurrent: model.musicLibraryAvailabilityCurrent)
    }
    private var visibleRecommendations: [BrowserRecommendations.Match] {
        let recommendations = recommendationResult?.matches ?? []
        if model.usesIPadRecommendationHistory {
            return rankedIPadLibrary == currentIPadLibrary ? recommendations : []
        }
        let played = model.performedRecommendationIDs
        return recommendations.filter { !BrowserRecommendations.excludes($0.entry, identities: played) }
    }
    @State private var layout = StandardBrowserLayoutState(categoriesHidden: true)
    @State private var section = BrowserSection.songs
    private var displayedSection: BrowserSection { hasSearchQuery ? .songs : section }
    @State private var newPlaylistPresented = false
    @State private var folderEdit: LibraryPlaylistFolderEditor.Action?
    @State private var detailTab = DetailTab.match
    enum DetailTab { case match, queue }
    private var displayedDetailTab: DetailTab { model.queuedIDs.isEmpty ? .match : detailTab }
    @State private var selecting = false
    @State private var selection = Set<String>()
    @State private var adding = false
    @State private var playlistName = ""
    @State private var playlistError: String?
    @Environment(\.snapshotCollectionProjection) private var snapshotProjection
    @State private var projection: LibraryBrowserProjection?
    @State private var projectionToken = UUID()
    @State private var playlistScrollRow: String?
    @State private var trackedPlaylist: String?
    @State private var playlistSave = LibraryBrowserPlaylistSave()
    private var entryCount: Int { snapshotProjection?.tracks.count ?? projection?.entries.count ?? 0 }
    private var libraryPresentation: LibraryBrowserPresentation {
        .resolve(
            count: entryCount, catalogueReady: model.musicLibraryCatalog != nil,
            catalogueRefreshing: model.musicLibraryRefreshing, projecting: searching,
            requestReady: displayedRequest == request, hasQuery: hasSearchQuery, error: model.musicLibraryError)
    }
    @State private var snapshotGroups = LibraryGroupSource.empty
    private var groupSource: LibraryGroupSource {
        if snapshotProjection != nil { return snapshotGroups }
        guard displayedRequest?.category == category else { return .empty }
        return projection?.groupSource ?? .empty
    }
    private var groupSourceLoading: Bool { snapshotProjection == nil && displayedRequest?.category != category }
    private func visibleEntries(in range: Range<Int>) -> [LibraryBrowserEntry] {
        if let snapshotProjection { return snapshotProjection.tracks[range].map { LibraryBrowserEntry(track: $0) } }
        guard let projection else { return [] }
        return Array(projection.entries[range])
    }
    @State private var searching = true
    @State private var displayedRequest: LibraryBrowserRequest?
    @State private var displayedLibraryGeneration: UInt64?
    private var request: LibraryBrowserRequest {
        .init(
            revision: songRevision, version: model.collectionPlaylists.version,
            catalogueVersion: model.musicLibraryCatalogVersion, query: query, sort: displayedSort, reversed: reverseSort,
            category: category, group: group, suggestionIDs: nil, hintsVersion: model.browserHintsVersion)
    }
    private var activeSongRequest: LibraryBrowserRequest? {
        guard let retainedLibrary, !model.browserVisible, retainedLibrary.isAtClosedStop,
              model.controlDisplay.hasActiveDeck else { return request }
        #if os(macOS) && DEBUG
            if LibrarySongRequest.replayKeepsClosedRequests { return request }
        #endif
        #if os(iOS)
            _ = model.s2BrowserRevision
            _ = model.s4MK3BridgeStatus
            if needsFactoryBrowser || !model.s2BrowserCommands.isEmpty { return request }
        #endif
        return nil
    }
    #if os(iOS)
        @State private var s2ScrollID: String?
        @State private var s2RowIndex: Int?
    #endif
    var body: some View {
        #if os(iOS)
            content.onChange(of: model.s2BrowserRevision, initial: true) { _, _ in receiveS2Browser() }
                .onChange(of: displayedRequest) { _, _ in receiveS2Browser() }
                .modifier(LibrarySelectionObserver(model: model, changed: publishFactoryBrowser))
                .onChange(of: model.receivingFactoryControllers) { _, _ in publishFactoryBrowser() }
                .onChange(of: model.s4MK3BridgeStatus) { _, _ in publishFactoryBrowser() }
        #else
            content
        #endif
    }
    private var content: some View {
        VStack(spacing: 0) {
            LibraryPaneContent { searchBar }
            GeometryReader { geometry in
                let available = max(0, geometry.size.width - 64)
                let categoryWidth = min(180, available * 0.3)
                let categoryVisible =
                    hasSearchQuery
                    ? 0
                    : max(
                        0,
                        min(
                            categoryWidth,
                            layout.categoriesHidden ? layout.categoryOffset : categoryWidth + layout.categoryOffset))
                let remaining = max(0, available - categoryVisible)
                let detailWidth = remaining / 2
                let detailVisible = max(
                    0, min(detailWidth, layout.detailHidden ? -layout.detailOffset : detailWidth - layout.detailOffset))
                HStack(spacing: 0) {
                    iconRail.frame(width: 64)
                    if displayedSection == .settings {
                        SettingsBrowser(model: model, importAudio: importAudio, linkCollection: linkCollection)
                    } else if displayedSection == .recordings {
                        RecordingsBrowser(model: model)
                    } else if displayedSection == .history {
                        HistoryBrowser(model: model)
                    } else if displayedSection == .playlists {
                        let showDetail = !layout.detailHidden
                        let columns = PlaylistBrowserColumns(available: available, showsDetail: showDetail)
                        playlistColumn.frame(width: columns.playlists).clipped()
                        listColumn.frame(width: columns.songs).clipped()
                        if showDetail {
                            LibraryPaneContent { detailPane(width: columns.detail, height: geometry.size.height) }
                                .frame(width: columns.detail, height: geometry.size.height, alignment: .topLeading)
                                .clipped()
                        }
                    } else {
                        if !hasSearchQuery && (!layout.categoriesHidden || layout.categoryOffset > 0) {
                            categoryColumn.frame(width: categoryWidth).offset(
                                x: layout.categoriesHidden
                                    ? -categoryWidth + categoryVisible : categoryVisible - categoryWidth
                            ).frame(width: categoryVisible, alignment: .leading).clipped().simultaneousGesture(
                                horizontalDrag(
                                    changed: { layout.dragCategories(translation: $0) },
                                    ended: { t, v in
                                        withAnimation(.smooth(duration: 0.22)) {
                                            _ = layout.endCategories(translation: t, velocity: v, width: categoryWidth)
                                        }
                                    }))
                        }
                        listColumn.frame(width: max(0, remaining - detailVisible)).clipped().overlay(
                            alignment: .leading
                        ) {
                            if !hasSearchQuery && layout.categoriesHidden {
                                Color.clear.frame(width: 18).contentShape(Rectangle()).gesture(
                                    horizontalDrag(
                                        changed: { layout.dragCategories(translation: $0) },
                                        ended: { t, v in
                                            withAnimation(.smooth(duration: 0.22)) {
                                                _ = layout.endCategories(
                                                    translation: t, velocity: v, width: categoryWidth)
                                            }
                                        }))
                            }
                        }.overlay(alignment: .trailing) {
                            if layout.detailHidden {
                                Color.clear.frame(width: 18).contentShape(Rectangle()).gesture(
                                    horizontalDrag(
                                        changed: { layout.dragDetail(translation: $0) },
                                        ended: { t, v in
                                            withAnimation(.smooth(duration: 0.22)) {
                                                _ = layout.endDetail(translation: t, velocity: v, width: detailWidth)
                                            }
                                        }))
                            }
                        }
                        if !layout.detailHidden || layout.detailOffset < 0 {
                            let height = geometry.size.height
                            LibraryPaneContent { detailPane(width: detailWidth, height: height) }.frame(
                                width: detailWidth, height: height, alignment: .topLeading
                            ).offset(x: detailWidth - detailVisible).frame(
                                width: detailVisible, alignment: .leading
                            ).clipped().contentShape(Rectangle()).overlay(alignment: .trailing) {
                                Color.clear.frame(width: BrowserDetailHeaderLayout.trailingInset).contentShape(Rectangle()).gesture(
                                    horizontalDrag(
                                        changed: { layout.dragDetail(translation: $0) },
                                        ended: { t, v in
                                            withAnimation(.smooth(duration: 0.22)) {
                                                _ = layout.endDetail(translation: t, velocity: v, width: detailWidth)
                                            }
                                        })
                                ).accessibilityLabel("Swipe to hide recommendations")
                            }
                        }
                    }
                }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading).clipped()
            }
        }.background(PerformancePalette.stage).onDisappear { playlistSave.cancel() }.onChange(of: adding) {
            _, presented in if !presented { playlistSave.cancel() }
        }.task {
            if let snapshotProjection {
                snapshotGroups = LibraryGroupSource(groups: snapshotProjection.groups, sortByName: false)
            }
            do {
                try await model.collectionPlaylists.load()
                playlistError = nil
            } catch is CancellationError {
            } catch {
                model.status = error.localizedDescription
                playlistError = error.localizedDescription
            }
        }.onReceive(model.browserPresentationRequests) { _ in
            // The library shortcut reopens the current playlist. Suggestions still open Songs.
            let preservesPlaylist = model.suggestionDestination == nil && (
                section == .playlists || (section == .songs &&
                    panes.keepsPlaylistOnLibraryReopen(showingSuggestions: false)))
            if preservesPlaylist {
                BrowserSearchHistory.record(query)
                query = ""
            } else {
                open(.songs)
            }
            if model.suggestionDestination != nil {
                detailTab = .match
                layout.showDetail()
            }
        }.modifier(LibrarySongRequest(request: { activeSongRequest }) { current in
            guard !Task.isCancelled, current == activeSongRequest, current != displayedRequest else { return }
            #if os(macOS) && DEBUG
                LibrarySongRequest.replayEvent?(current, .started)
            #endif
            if entryCount == 0 { searching = true }
            do {
                let generation = model.localCueInputGeneration
                let result: LibraryBrowserProjection
                if let projection, generation == displayedLibraryGeneration,
                   current.canFilterAllEntries(from: displayedRequest) {
                    result = try await projection.filteringAllEntries(
                        search: current.query, sort: current.sort, reversed: current.reversed)
                } else {
                    let librarySource = model.libraryReadSource()
                    let catalogSource = model.catalogReadSource()
                    let hints = model.browserHints
                    result = try await LibraryBrowserProjection.build(
                        librarySource: librarySource, catalogSource: catalogSource, suggestionIDs: current.suggestionIDs,
                        search: current.query, sort: current.sort, reversed: current.reversed, category: current.category, group: current.group,
                        playlists: model.collectionPlaylists.value, previous: projection, hints: hints)
                }
                guard !Task.isCancelled, current == activeSongRequest else { return }
                if current.resetsScroll(comparedTo: displayedRequest) { projectionToken = UUID() }
                displayedRequest = current
                displayedLibraryGeneration = generation
                projection = result
                searching = false
                #if os(macOS) && DEBUG
                    LibrarySongRequest.replayEvent?(current, .published)
                #endif
            } catch is CancellationError {} catch {
                guard !Task.isCancelled, current == activeSongRequest else { return }
                searching = false
                model.status = error.localizedDescription
            }
        }).sheet(isPresented: $adding) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Add to Playlist").font(.headline)
                if let playlistError { Text(playlistError).foregroundStyle(.red) }
                TextField("New playlist name", text: $playlistName).textFieldStyle(.roundedBorder)
                Button("Create Playlist") { savePlaylist() }.disabled(
                    playlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || playlistError != nil
                        || playlistSave.isSaving)
                LibraryGroupList(
                    title: "Playlists", source: projection?.playlistTargets ?? .empty, selectedID: nil,
                    includesAll: false, loading: projection == nil
                ) { group in if let group, let id = UUID(uuidString: group.id) { savePlaylist(id: id) } }.frame(
                    height: 260
                ).disabled(playlistError != nil || playlistSave.isSaving)
                Button("Cancel") {
                    playlistSave.cancel()
                    adding = false
                }
            }.padding(24).frame(minWidth: 320)
        }.sheet(item: $folderEdit) { action in
            LibraryPlaylistFolderEditor(action: action, playlists: model.collectionPlaylists)
        }
    }
    #if os(iOS)
        private var needsFactoryBrowser: Bool {
            model.s4MK3Bridge?.isReceiving == true
                || model.receivingFactoryControllers.contains(where: { [.d2, .s5, .s8].contains($0) })
        }

        private func publishFactoryBrowser() {
            guard needsFactoryBrowser else { return }
            guard snapshotProjection != nil || displayedRequest == request, entryCount > 0 else {
                model.factoryBrowserRows = []
                return
            }
            let selected = model.selectedTrackID
            let index: Int
            if let row = s2RowIndex, (0..<entryCount).contains(row),
                visibleEntries(in: row..<(row + 1)).first?.id == selected
            {
                index = row
            } else {
                index =
                    snapshotProjection?.tracks.firstIndex { $0.id == selected }
                    ?? projection?.rowIndex(for: selected) ?? 0
            }
            let start = max(0, min(index - 1, entryCount - 4))
            model.factoryBrowserRows = visibleEntries(in: start..<min(entryCount, start + 4)).map(\.title)
            model.factoryBrowserSelection = index - start
        }

        private func receiveS2Browser() {
            defer { publishFactoryBrowser() }
            guard !model.s2BrowserCommands.isEmpty else { return }
            if displayedSection != .songs && displayedSection != .playlists { open(.songs) }
            guard snapshotProjection != nil || displayedRequest == request else { return }
            func entry(at index: Int) -> LibraryBrowserEntry? {
                guard (0..<entryCount).contains(index) else { return nil }
                return visibleEntries(in: index..<(index + 1)).first
            }
            func selectedIndex() -> Int? {
                guard let id = model.selectedTrackID else { return nil }
                if let s2RowIndex, entry(at: s2RowIndex)?.id == id { return s2RowIndex }
                return snapshotProjection?.tracks.firstIndex { $0.id == id }
                    ?? projection?.rowIndex(for: id)
            }
            while !model.s2BrowserCommands.isEmpty {
                let command = model.s2BrowserCommands.removeFirst()
                switch command {
                case .move(let delta, groups: true):
                    let categories = CollectionCategory.allCases
                    let index = categories.firstIndex(of: category) ?? 0
                    let next = min(categories.count - 1, max(0, index + delta))
                    if next != index {
                        if categories[next] == .playlists { open(.playlists) }
                        else {
                            section = .songs
                            select(category: categories[next])
                        }
                        s2RowIndex = nil
                        if snapshotProjection == nil { return }
                    }
                case .move(let delta, groups: false):
                    guard entryCount > 0 else { continue }
                    let index = min(entryCount - 1, max(0, (selectedIndex() ?? (delta < 0 ? entryCount : -1)) + delta))
                    guard let selected = entry(at: index) else { continue }
                    s2RowIndex = index
                    select(selected)
                    s2ScrollID = selected.id
                case .openGroup:
                    if section == .playlists {
                        open(.songs)
                    } else {
                        open(.playlists)
                    }
                case .load(let deck):
                    guard let selected = entry(at: selectedIndex() ?? 0) else { continue }
                    model.loadLibraryEntry(selected, deck: deck, revealImmediately: true)
                case .prepare(let top):
                    guard let selected = entry(at: selectedIndex() ?? 0) else { continue }
                    model.enqueue(selected.id, atStart: top)
                case .sample(let slot):
                    guard let selected = entry(at: selectedIndex() ?? 0) else { continue }
                    model.loadS2Sample(selected, slot: slot)
                case .previewS3:
                    guard let selected = entry(at: selectedIndex() ?? 0) else { continue }
                    model.previewS3Entry(selected)
                }
            }
        }
    #endif

    private func songRowOptions(_ entry: LibraryBrowserEntry) -> LibrarySongRowOptions {
        .init(selectionMark: selecting ? selection.contains(entry.membershipID) : nil,
              showsTempoAndKey: layout.listShowsTempoAndKey, keyNotation: keyNotation,
              loadTargets: (displayedSection == .playlists || hasSearchQuery) && entry.canLoad && !selecting ? rowLoadTargets : nil)
    }

    private func songRow(_ entry: LibraryBrowserEntry, options: LibrarySongRowOptions) -> some View {
        #if os(macOS) && DEBUG
            Self.replaySongRowRead?(entry.id)
        #endif
        return HStack(spacing: 12) {
            if let checked = options.selectionMark {
                Button {
                    if !selection.insert(entry.membershipID).inserted { selection.remove(entry.membershipID) }
                } label: {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                }.accessibilityLabel("Select \(entry.title)")
            }
            Button {
                select(entry)
            } label: {
                HStack(spacing: 12) {
                    DeckArtwork(
                        source: ArtworkSource.track(
                            entry.track, item: entry.nativeItem, media: model.store.mediaDirectory), placeholderSize: 14
                    ).frame(width: 48, height: 48).background(PerformancePalette.sunken).clipShape(
                        RoundedRectangle(cornerRadius: 3)
                    ).overlay { TrackHeadphoneIndicator(model: model, trackID: entry.track?.id) }.accessibilityHidden(
                        true)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(entry.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(
                                PerformancePalette.text
                            ).lineLimit(1)
                            if entry.isMix { MixBadge(size: 12) }
                            LibraryGridEvidenceBadge(classification: entry.gridClassification)
                        }
                        Text(entry.artist).font(.system(size: 15)).foregroundStyle(PerformancePalette.secondaryText)
                            .lineLimit(1)
                        if !entry.canLoad, let item = entry.nativeItem {
                            Text(item.availability.message).font(.system(size: 10)).foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    if options.showsTempoAndKey {
                        HStack(spacing: 3) {
                            Image(systemName: "music.note")
                            Text(entry.key.map(options.keyNotation.format) ?? "—")
                        }.foregroundStyle(KeyColour.colour(entry.key)).frame(width: 70, alignment: .leading)
                        HStack(spacing: 3) {
                            Image(systemName: "waveform.path.ecg")
                            Text(entry.bpm.map { String(format: "%.1f", $0) } ?? "—")
                        }.foregroundStyle(PerformancePalette.text).frame(width: 90, alignment: .leading)
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(entry.key.map(options.keyNotation.format) ?? "—").foregroundStyle(KeyColour.colour(entry.key))
                            Text(entry.bpm.map { String(format: "%.1f", $0) } ?? "—").foregroundStyle(
                                PerformancePalette.secondaryText)
                        }.font(.system(size: 12).monospacedDigit())
                    }
                }.contentShape(Rectangle())
            }
            if let targets = options.loadTargets {
                Menu {
                    BrowserDeckLoadMenuItem(model: model, deck: targets.upper, entry: entry, revealImmediately: true)
                    BrowserDeckLoadMenuItem(model: model, deck: targets.lower, entry: entry, revealImmediately: true)
                } label: {
                    Image(systemName: "arrow.down.to.line").frame(width: 44, height: 44)
                }.accessibilityLabel("Load \(entry.title)")
            }
        }.padding(.horizontal, 12).frame(height: 57).background(
            LibraryRowBackground(model: model, id: entry.id)
        ).overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.6)).frame(height: 1) }
    }

    @ViewBuilder private func projectedSongRow(_ entry: LibraryBrowserEntry, version: UUID) -> some View {
        let options = songRowOptions(entry)
        #if os(macOS) && DEBUG
            if Self.replayBuildsRowsInline {
                songRow(entry, options: options)
            } else {
                retainedSongRow(entry, version: version, options: options)
            }
        #else
            retainedSongRow(entry, version: version, options: options)
        #endif
    }

    private func retainedSongRow(_ entry: LibraryBrowserEntry, version: UUID, options: LibrarySongRowOptions) -> some View {
        LibrarySongRow(modelID: ObjectIdentifier(model), projectionVersion: version, entryID: entry.id, options: options) {
            songRow(entry, options: $0)
        }.equatable()
    }
    private func select(_ entry: LibraryBrowserEntry, fromRecommendation: Bool = false) {
        if !fromRecommendation { model.clearCoverSuggestionLoadScope() }
        // The result is selected. Release the keyboard before the next Load contact.
        if searchFocused {
            searchFocused = false
            model.dismissLibraryKeyboard()
        }
        model.selectedTrackID = entry.id
        selectedEntry = entry
        if layout.detailHidden { withAnimation(.smooth(duration: 0.22)) { layout.showDetail() } }
    }
    /// Horizontal-only drag in global space, so the moving pane does not change the finger's reading.
    private func horizontalDrag(changed: @escaping (Double) -> Void, ended: @escaping (Double, Double) -> Void)
        -> some Gesture
    {
        DragGesture(minimumDistance: 10, coordinateSpace: .global).onChanged { value in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            changed(value.translation.width)
        }.onEnded { value in ended(value.translation.width, value.velocity.width) }
    }
    private func savePlaylist(id: UUID? = nil) {
        let selected = selection
        let name = playlistName
        let librarySource = model.libraryReadSource()
        let catalogSource = model.catalogReadSource()
        playlistSave.start(
            resolve: {
                try await LibraryBrowserProjection.selectedIDs(
                    selection: selected, librarySource: librarySource, catalogSource: catalogSource)
            },
            commit: { members in
                guard selection == selected else { return }
                try await model.collectionPlaylists.add(trackIDs: members, to: id, name: name)
                guard !Task.isCancelled, selection == selected else { return }
                adding = false
                selecting = false
                selection = []
                playlistName = ""
            }, failed: { error in model.status = error.localizedDescription })
    }
}

// MARK: Panes
extension BrowserView {
    fileprivate var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(PerformancePalette.secondaryText)
                TextField(
                    "", text: $query,
                    prompt: Text("Search full library").foregroundStyle(PerformancePalette.secondaryText)
                ).textFieldStyle(.plain).focused($searchFocused).foregroundStyle(PerformancePalette.text).accessibilityLabel(
                    "Search full library by song, artist, album or genre")
                    .onSubmit { BrowserSearchHistory.record(query); searchFocused = false }
                BrowserSearchHistoryMenu { term in
                    BrowserSearchHistory.record(query)
                    query = term
                    BrowserSearchHistory.record(term)
                    searchFocused = false
                    model.dismissLibraryKeyboard()
                }
            }.padding(.horizontal, 14).frame(maxWidth: 380).frame(height: 44).background(
                Capsule().fill(PerformancePalette.sunken)
            ).overlay(Capsule().strokeBorder(Color.black.opacity(0.7)))
            if hasSearchQuery {
                Text("All songs").foregroundStyle(PerformancePalette.secondaryText)
            }
            Spacer(minLength: 4)
            LibraryPaneContent {
                HStack(spacing: 4) {
                    LibraryDeckBadge(model: model, deck: rowLoadTargets.upper, showsPlayback: model.browserVisible)
                    LibraryDeckBadge(model: model, deck: rowLoadTargets.lower, showsPlayback: model.browserVisible)
                }
            }
            Button(selecting ? "Done" : "Edit") {
                selecting.toggle()
                selection = []
            }.frame(minWidth: 44, minHeight: 44)
            if selecting { Button("Add to Playlist") { adding = true }.disabled(selection.isEmpty) }
            Button {
                model.browserVisible = false
            } label: {
                Image(systemName: "chevron.down").frame(width: 44, height: 44)
            }.accessibilityLabel("Close songs")
        }.font(.system(size: 15, weight: .semibold)).foregroundStyle(PerformancePalette.text).padding(.horizontal, 14)
            .frame(height: 56).background(
                LinearGradient(
                    colors: [PerformancePalette.frame, PerformancePalette.panel], startPoint: .top, endPoint: .bottom)
            ).contentShape(Rectangle()).simultaneousGesture(libraryHeaderSwipe)
            .onChange(of: searchFocused) { _, focused in
                if !focused { BrowserSearchHistory.record(query) }
            }
            .onReceive(model.browserLoadDismissals) { searchFocused = false }
            .onChange(of: model.browserVisible) { _, visible in
                if !visible { searchFocused = false }
            }
            .onChange(of: headerTouched) { _, touched in if !touched { cancelHeaderPull() } }
            .onDisappear {
                searchFocused = false
                cancelHeaderPull()
            }
            .accessibilityAction(named: "Close songs") { model.browserVisible = false }
    }

    fileprivate var iconRail: some View {
        VStack(spacing: 14) {
            railButton("music.note", "Songs", active: displayedSection == .songs) { open(.songs) }
            railButton("music.note.list", "Playlists", active: displayedSection == .playlists) { open(.playlists) }
            railButton("recordingtape", "Recordings", active: displayedSection == .recordings) { open(.recordings) }
            railButton("clock.fill", "History", active: displayedSection == .history) { open(.history) }
            Spacer()
        }.padding(.vertical, 14).frame(maxHeight: .infinity).background(PerformancePalette.panel)
    }
    private func open(_ target: BrowserSection) {
        BrowserSearchHistory.record(query)
        query = ""
        if target == .playlists {
            guard section != .playlists else { return }
            selectedEntry = nil
            model.selectedTrackID = nil
            layout.hideDetail()
        }
        section = target
        if target == .songs { select(category: .songs) }
        if target == .playlists { select(category: .playlists) }
    }
    fileprivate var playlistColumn: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                #if os(iOS)
                    if UIDevice.current.userInterfaceIdiom == .pad { playlistFolderMenu }
                #endif
                Button {
                    newPlaylistPresented = true
                } label: {
                    Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
                        .bevelPanel(cornerRadius: 4)
                }.accessibilityLabel("New playlist")
            }.padding(.horizontal, 14).frame(height: 56).background(PerformancePalette.panel)
            LibraryGroupList(
                title: "Playlists", source: groupSource, selectedID: group, includesAll: false,
                loading: groupSourceLoading, counts: playlistCounts
            ) { chosen in
                guard let chosen else { return }
                if group != chosen.id {
                    selectedEntry = nil
                    model.selectedTrackID = nil
                    layout.hideDetail()
                }
                panes.open(group: chosen.id)
                selectSort(nil)
            }.padding(.horizontal, 10).padding(.top, 8)
        }.background(PerformancePalette.frame.opacity(0.6)).alert("New playlist", isPresented: $newPlaylistPresented) {
            TextField("Name", text: $playlistName)
            Button("Create") { createEmptyPlaylist() }
            Button("Cancel", role: .cancel) { playlistName = "" }
        }
    }

    private var playlistFolderMenu: some View {
        let selectedID = group.flatMap { UUID(uuidString: $0) }
        return Menu {
            Button("New folder", systemImage: "folder.badge.plus") { folderEdit = .create }
            Button("Move selected playlist", systemImage: "folder") {
                if let selectedID { folderEdit = .move(selectedID) }
            }.disabled(selectedID == nil)
        } label: {
            Image(systemName: "folder").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
                .bevelPanel(cornerRadius: 4)
        }.accessibilityLabel("Playlist folders")
    }

    private func createEmptyPlaylist() {
        let name = playlistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        playlistName = ""
        Task {
            do { try await model.collectionPlaylists.add(trackIDs: [], name: name) }
            catch { model.status = error.localizedDescription }
        }
    }
    private func railButton(_ symbol: String, _ label: String, active: Bool, action: @escaping () -> Void) -> some View
    {
        Button {
            TactileFeedback.selection(whenChanging: displayedSection, action)
        } label: {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(
                active ? Color.black : PerformancePalette.secondaryText
            ).frame(width: 46, height: 46).background(
                RoundedRectangle(cornerRadius: 6).fill(active ? deckBlue : Color.clear))
        }.accessibilityLabel(label)
    }
    private func select(category: CollectionCategory) {
        withAnimation(.smooth(duration: 0.25)) { panes.select(category) }
        if category == .playlists && sort == nil {} else if sort == nil { sort = .title }
    }

    fileprivate var categoryColumn: some View {
        VStack(spacing: 0) {
            ForEach(CollectionCategory.allCases, id: \.self) { item in
                Button {
                    TactileFeedback.selection(whenChanging: category) { select(category: item) }
                } label: {
                    Text(item.rawValue).font(.system(size: 19, weight: .semibold)).foregroundStyle(
                        PerformancePalette.text
                    ).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).frame(height: 66)
                        .background(category == item ? selectedTeal : Color.clear).overlay(alignment: .bottom) {
                            Rectangle().fill(Color.black.opacity(0.5)).frame(height: 1)
                        }
                }.accessibilityAddTraits(category == item ? .isSelected : [])
            }
            Spacer()
        }.background(PerformancePalette.frame.opacity(0.6))
    }

    fileprivate var listColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if !hasSearchQuery && panes.depth > 0 {
                    Button {
                        withAnimation(.smooth(duration: 0.25)) { panes.back() }
                    } label: {
                        Label(category.rawValue, systemImage: "chevron.left").font(.system(size: 15, weight: .semibold))
                    }.foregroundStyle(deckBlue)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        if !hasSearchQuery && category == .playlists {
                            Button { selectSort(nil) } label: {
                                Image(systemName: "music.note.list").font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(sort == nil ? Color.black : PerformancePalette.secondaryText)
                                    .frame(width: 44, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(sort == nil ? deckBlue : .clear))
                            }.accessibilityLabel("Sort by playlist order")
                        }
                        ForEach(CollectionSort.allCases, id: \.self) { item in
                            sortTab(item.symbolName, item.rawValue, item)
                        }
                    }
                    HStack(spacing: 4) {
                        sortTab(CollectionSort.title.symbolName, "Title", .title)
                        sortTab(CollectionSort.artist.symbolName, "Artist", .artist)
                    }
                    EmptyView()
                }
                Spacer(minLength: 0)
                Menu {
                    BrowserSortMenuItems(selected: displayedSort,
                        showsPlaylistOrder: !hasSearchQuery && category == .playlists, select: selectSort)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: displayedSort?.symbolName ?? "music.note.list")
                        if displayedSort != nil { Image(systemName: reverseSort ? "arrow.up" : "arrow.down") }
                        Image(systemName: "chevron.down")
                    }.font(.system(size: 15, weight: .medium)).foregroundStyle(PerformancePalette.text)
                        .frame(minHeight: 44)
                }.accessibilityLabel("Sorted by \(displayedSort?.rawValue ?? "playlist order")")
                if layout.listShowsTempoAndKey {
                    Button(selecting ? "Done" : "Edit") {
                        selecting.toggle()
                        selection = []
                    }.font(.system(size: 15, weight: .semibold)).padding(.horizontal, 12).frame(height: 36).bevelPanel(
                        cornerRadius: 4)
                }
            }.padding(.horizontal, 10).frame(height: 56).background(PerformancePalette.panel)
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    let drilled = !hasSearchQuery && panes.depth > 0 && section != .playlists
                    rootPane.offset(x: drilled ? -geometry.size.width * 0.3 + panes.dragOffset * 0.3 : 0)
                        .allowsHitTesting(!drilled)
                    if drilled {
                        songPane.background(PerformancePalette.stage).shadow(
                            color: .black.opacity(0.6), radius: 8, x: -4
                        ).offset(x: panes.dragOffset).transition(.move(edge: .trailing)).simultaneousGesture(
                            DragGesture(minimumDistance: 12, coordinateSpace: .global).onChanged { value in
                                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                                panes.dragChanged(translation: value.translation.width)
                            }.onEnded { value in
                                withAnimation(.smooth(duration: 0.22)) {
                                    _ = panes.dragEnded(
                                        translation: value.translation.width, velocity: value.velocity.width,
                                        width: geometry.size.width)
                                }
                            })
                    }
                }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading).clipped()
            }
            if let progress = model.analysisProgress {
                LibraryAnalysisFooter(model: model, progress: progress, showsProgress: false)
            }
        }
    }
    private func sortTab(_ symbol: String, _ label: String, _ value: CollectionSort) -> some View {
        Button {
            selectSort(value)
        } label: {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(
                displayedSort == value ? Color.black : PerformancePalette.secondaryText
            ).frame(width: 44, height: 44).background(
                RoundedRectangle(cornerRadius: 5).fill(displayedSort == value ? deckBlue : Color.clear))
        }.accessibilityLabel("Sort by \(label)")
    }

    @ViewBuilder fileprivate var rootPane: some View {
        if hasSearchQuery {
            songPane
        } else if section == .playlists {
            if group == nil {
                Text("Choose a playlist").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                songPane
            }
        } else if category == .songs {
            songPane
        } else {
            LibraryGroupList(
                title: category.rawValue, source: groupSource, selectedID: group, includesAll: false,
                loading: groupSourceLoading, counts: category == .playlists ? playlistCounts : [:]
            ) { chosen in
                guard let chosen else { return }
                withAnimation(.smooth(duration: 0.25)) { panes.open(group: chosen.id) }
                if category == .playlists { selectSort(nil) }
            }.padding(.horizontal, 10).padding(.top, 8)
        }
    }

    /// Song counts for Music library and collection playlists.
    fileprivate var playlistCounts: [String: Int] {
        var counts: [String: Int] = [:]
        for playlist in model.musicLibraryCatalog?.playlists ?? [] { counts[playlist.id] = playlist.itemIDs.count }
        return counts
    }

    @ViewBuilder fileprivate var songPane: some View {
        if entryCount == 0 {
            VStack {
                Spacer()
                switch libraryPresentation {
                case .loading: ProgressView("Loading library…")
                case .failed(let error): Text("Music library unavailable: \(error)")
                case .noMatches: Text("No matching songs.").lineLimit(nil)
                case .empty: Text("No songs available.").lineLimit(nil)
                case .content: EmptyView()
                }
                Spacer()
            }.font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        } else if snapshotProjection != nil {
            // ImageRenderer does not draw scroll views or lazy rows; snapshots list their few rows directly.
            VStack(spacing: 0) {
                ForEach(visibleEntries(in: 0..<entryCount)) { songRow($0, options: songRowOptions($0)).padding(.bottom, 1) }
                Spacer(minLength: 0)
            }
        } else if NativeCatalogueList<NativeCataloguePresentation, AnyView>.enabled, let projection {
            nativeSongPane(projection)
        } else {
            // LazyVStack renders each row as it scrolls into view. The earlier manual window
            // depended on scroll-offset preferences, which iPadOS 17 did not deliver while scrolling.
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.clear.frame(height: 0).id("librarySongsTop").accessibilityHidden(true)
                        ForEach(LibraryBrowserRows(count: entryCount).indices, id: \.self) { index in
                            if let projection, projection.entries.indices.contains(index) {
                                let entry = projection.entries[index]
                                projectedSongRow(entry, version: projection.version).padding(.bottom, 1).id(entry.id)
                                    .onAppear {
                                        if index % 8 == 0 { model.warmBrowserArtwork(entries: projection.entries, around: index) }
                                    }
                            } else {
                                Color.clear.frame(height: LibraryBrowserRowWindow.rowHeight)
                            }
                        }
                    }.scrollTargetLayout(isEnabled: displayedRequest?.playlistScrollID != nil)
                }.scrollDismissesKeyboard(.interactively)
                    .scrollPosition(id: $playlistScrollRow, anchor: .top)
                    .onChange(of: projectionToken, initial: true) { _, _ in
                        let playlist = displayedRequest?.playlistScrollID
                        trackedPlaylist = playlist
                        guard let playlist, let projection,
                            let id = model.playlistScrollHistory.restore(playlist, exists: { id in
                                projection.rowIndex(for: id) != nil
                            })
                        else {
                            playlistScrollRow = nil
                            reader.scrollTo("librarySongsTop", anchor: .top)
                            return
                        }
                        playlistScrollRow = id
                        reader.scrollTo(id, anchor: .top)
                    }
                    .onChange(of: playlistScrollRow) { _, row in
                        guard displayedRequest == request, let playlist = trackedPlaylist,
                            playlist == displayedRequest?.playlistScrollID, let row
                        else { return }
                        if row == "librarySongsTop", let first = projection?.entries.first?.id {
                            model.playlistScrollHistory.remember(first, in: playlist)
                        } else if row != "librarySongsTop" {
                            model.playlistScrollHistory.remember(row, in: playlist)
                        }
                    }
                    #if os(iOS)
                        .onChange(of: s2ScrollID) { _, id in
                            if let id { reader.scrollTo(id) }
                        }
                    #endif
            }
        }
    }

    private func nativeSongPane(_ projection: LibraryBrowserProjection) -> some View {
        let playlist = displayedRequest?.playlistScrollID
        let restore = playlist.flatMap { playlist in
            model.playlistScrollHistory.restore(playlist, exists: { projection.rowIndex(for: $0) != nil })
        }.flatMap { projection.rowIndex(for: $0) }
        #if os(iOS)
            let reveal = projection.rowIndex(for: s2ScrollID)
        #else
            let reveal: Int? = nil
        #endif
        let options = NativeCataloguePresentation(
            selection: selecting ? selection : nil, showsTempoAndKey: layout.listShowsTempoAndKey,
            notation: keyNotation, loadTargets: (displayedSection == .playlists || hasSearchQuery) && !selecting ? rowLoadTargets : nil)
        return NativeCatalogueList(
            count: projection.entries.count, rowHeight: LibraryBrowserRowWindow.rowHeight,
            projection: projection.version, revision: options, reset: projectionToken, restoredRow: restore,
            revealRow: reveal, onTop: { index in
                if self.projection?.version == projection.version {
                    model.warmBrowserArtwork(entries: projection.entries, around: index)
                }
                guard displayedRequest == request, let playlist, playlist == displayedRequest?.playlistScrollID,
                      self.projection?.version == projection.version,
                      projection.entries.indices.contains(index) else { return }
                model.playlistScrollHistory.remember(projection.entries[index].id, in: playlist)
            }, row: { index in
                let entry = projection.entries[index]
                return songRow(entry, options: .init(
                    selectionMark: options.selection.map { $0.contains(entry.membershipID) },
                    showsTempoAndKey: options.showsTempoAndKey, keyNotation: options.notation,
                    loadTargets: entry.canLoad ? options.loadTargets : nil
                )).padding(.bottom, 1)
                    .buttonStyle(.plain).foregroundStyle(PerformancePalette.text)
                    .environment(\.colorScheme, .dark).id(entry.id)
            })
    }

    fileprivate func detailPane(width: Double, height: Double) -> some View {
        let header = BrowserDetailHeaderLayout(width: width, height: height)
        let entry = displayedSelection
        let metadata = entry ?? retainedDetailSelection
        return VStack(alignment: .leading, spacing: 0) {
            detailHeader(entry: entry, metadata: metadata, layout: header)
            if let metadata { LibraryGridEvidenceDetail(classification: metadata.gridClassification) }
            LibraryPaneContent { detailRecommendations }
        }.background(PerformancePalette.panel).task(id: recommendationKey) { await refreshRecommendations() }
    }

    /// Keeps the song information while the closed tablet panel clips the detail pane.
    private var retainedDetailSelection: LibraryBrowserEntry? {
        guard let id = model.dismissedLibrarySelectionID, retainedLibrary?.isAtClosedStop == true else { return nil }
        return selection(for: id)
    }

    private func detailHeader(
        entry: LibraryBrowserEntry?, metadata: LibraryBrowserEntry?, layout: BrowserDetailHeaderLayout
    ) -> some View {
        HStack(alignment: layout.tallLoader ? .top : .center, spacing: 14) {
            if layout.showsArtwork {
                DeckArtwork(
                    source: metadata.flatMap {
                        ArtworkSource.track($0.track, item: $0.nativeItem, media: model.store.mediaDirectory)
                    }, placeholderSize: 40
                ).frame(width: BrowserDetailHeaderLayout.artworkWidth, height: BrowserDetailHeaderLayout.artworkWidth)
                    .background(PerformancePalette.sunken).clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay { TrackHeadphoneIndicator(model: model, trackID: entry?.track?.id) }
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(metadata?.title ?? "Choose a song").font(.system(size: 18, weight: .bold)).lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if metadata?.isMix == true { MixBadge(size: 14) }
                }.foregroundStyle(PerformancePalette.text)
                Text(metadata?.artist ?? "").font(.system(size: 17)).foregroundStyle(PerformancePalette.secondaryText)
                    .lineLimit(1)
                if layout.tallLoader {
                    let comment = [metadata?.album, metadata?.genre].compactMap { $0 }.filter { !$0.isEmpty }.joined(
                        separator: " · ")
                    if !comment.isEmpty {
                        Text(comment).font(.system(size: 15)).foregroundStyle(
                            PerformancePalette.secondaryText.opacity(0.8)
                        ).lineLimit(1)
                    }
                    if let duration = metadata?.nativeItem?.duration ?? metadata?.track?.analysis.duration {
                        Text(String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60)).font(
                            .system(size: 15).monospacedDigit()
                        ).foregroundStyle(PerformancePalette.secondaryText)
                    }
                    Spacer(minLength: 4)
                    detailPrepButton(entry)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !layout.tallLoader { detailPrepButton(entry) }
            LoadSlider(
                tall: layout.tallLoader, trackLoaderFeedback: true, selectionID: entry?.id,
                currentSelectionRevision: { model.libraryTrackSelection.revision },
                phase: { model.controlDisplay[$0].phase },
                pulse: { model.libraryLoadBeatPulse($0, in: retainedLibrary) },
                canLoadDeck: { model.libraryDeckCanLoad($0) },
                diagnostic: { model.logAnalysis($0) }
            ) { deck in
                guard let entry, model.selectedTrackID == entry.id else { return }
                model.loadLibraryEntry(entry, deck: deck, revealImmediately: true)
            }.disabled(entry?.canLoad != true).layoutPriority(1)
        }.padding(.leading, BrowserDetailHeaderLayout.leadingInset)
            .padding(.trailing, BrowserDetailHeaderLayout.trailingInset)
            .padding(.vertical, layout.tallLoader ? 14 : 0)
            .frame(height: layout.height)
    }

    private func detailPrepButton(_ entry: LibraryBrowserEntry?) -> some View {
        Button {
            guard let entry, model.selectedTrackID == entry.id else { return }
            model.enqueue(entry.id)
        } label: {
            Image(systemName: "text.badge.plus").font(.system(size: 20)).frame(width: 48, height: 44)
                .bevelPanel(cornerRadius: 4).foregroundStyle(
                    entry.map { model.queuedIDs.contains($0.id) } == true ? deckBlue : PerformancePalette.text)
        }.disabled(entry == nil).accessibilityLabel("Add to prep list")
    }

    private var detailRecommendations: some View {
        let recommendationSeed = recommendationResult?.seed
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.horizontal, 14)
            HStack(spacing: 8) {
                let label = model.coverSuggestionReference.flatMap { _ in model.suggestionDestination }.map { deck in
                    "Suggestions for \(deck.rawValue.uppercased())"
                } ?? recommendationSeed.map { "Rec for \($0.title)" } ?? "Recommendations"
                detailTabButton(label, .match)
                if !model.queuedIDs.isEmpty { detailTabButton("Prep list \(model.queuedIDs.count)", .queue) }
                Spacer()
                if displayedDetailTab == .match, let seed = recommendationSeed {
                    if model.coverSuggestionReference != nil {
                        Text(seed.title).lineLimit(1).accessibilityLabel("Based on \(seed.title)")
                    }
                    HStack(spacing: 3) {
                        Image(systemName: "music.note")
                        Text(seed.key.map(keyNotation.format) ?? "—")
                    }.foregroundStyle(KeyColour.colour(seed.key))
                    HStack(spacing: 3) {
                        Image(systemName: "waveform.path.ecg")
                        Text(recommendationResult?.tempo.map { String(format: "%.1f", $0) } ?? "—")
                    }
                }
            }.font(.system(size: 15).monospacedDigit()).foregroundStyle(PerformancePalette.secondaryText).padding(
                .horizontal, 14
            ).frame(height: 50)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if displayedDetailTab == .match {
                        if visibleRecommendations.isEmpty {
                            Text(
                                recommendationSeed == nil
                                    ? "Load or play a track to see recommendations." : "No matching tracks yet."
                            ).font(.system(size: 13)).foregroundStyle(.secondary).padding(14)
                        }
                        ForEach(visibleRecommendations) { match in
                            recommendationRow(match.entry, keyOK: match.keyCompatible, tempoOK: match.tempoCompatible)
                        }
                    } else if let projection {
                        let prep = projection.prepList(for: model.queuedIDs)
                        ForEach(prep.entries, id: \.id) { entry in
                            recommendationRow(entry, keyOK: false, tempoOK: false).contextMenu {
                                Button("Remove from prep list", role: .destructive) { model.dequeue(entry.id) }
                            }
                        }
                        ForEach(prep.unavailable, id: \.self) { queuedID in
                            HStack {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(
                                    PerformancePalette.secondaryText)
                                Text("Track unavailable in library").font(.system(size: 14)).foregroundStyle(
                                    PerformancePalette.secondaryText)
                                Spacer()
                                Button("Remove") { model.dequeue(queuedID) }.font(.system(size: 14, weight: .semibold))
                                    .accessibilityLabel("Remove unavailable track from prep list")
                            }.padding(.horizontal, 14).frame(height: 56)
                        }
                    }
                }
            }
        }
    }

    private func detailTabButton(_ title: String, _ tab: DetailTab) -> some View {
        Button {
            TactileFeedback.selection(whenChanging: displayedDetailTab) { detailTab = tab }
        } label: {
            Text(title).font(.system(size: tab == .match ? 18 : 15, weight: .bold)).foregroundStyle(
                displayedDetailTab == tab ? PerformancePalette.text : PerformancePalette.secondaryText
            ).lineLimit(1).truncationMode(.tail)
        }.accessibilityLabel(title)
    }
    private func recommendationRow(_ entry: LibraryBrowserEntry, keyOK: Bool, tempoOK: Bool) -> some View {
        Button {
            select(entry, fromRecommendation: displayedDetailTab == .match)
        } label: {
            HStack(spacing: 10) {
                DeckArtwork(
                    source: ArtworkSource.track(entry.track, item: entry.nativeItem, media: model.store.mediaDirectory),
                    placeholderSize: 12
                ).frame(width: 44, height: 44).background(PerformancePalette.sunken).clipShape(
                    RoundedRectangle(cornerRadius: 3)
                ).overlay { TrackHeadphoneIndicator(model: model, trackID: entry.track?.id) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(
                        PerformancePalette.text
                    ).lineLimit(1)
                    Text(entry.artist).font(.system(size: 14)).foregroundStyle(PerformancePalette.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                HStack(spacing: 2) {
                    Image(systemName: "music.note")
                    Text(entry.key.map(keyNotation.format) ?? "—")
                }.foregroundStyle(keyOK ? PerformancePalette.syncGreen : KeyColour.colour(entry.key))
                HStack(spacing: 2) {
                    Image(systemName: "waveform.path.ecg")
                    Text(entry.bpm.map { String(format: "%.1f", $0) } ?? "—")
                }.foregroundStyle(tempoOK ? PerformancePalette.syncGreen : PerformancePalette.secondaryText)
            }.font(.system(size: 14).monospacedDigit()).padding(.horizontal, 14).frame(height: 56).contentShape(
                Rectangle())
        }
    }
    /// Recomputes when a deck loads or starts playing, the destination changes, or the list or hints change.
    fileprivate var recommendationKey: String {
        if model.usesIPadRecommendationHistory, !model.browserVisible { return "hidden" }
        let decks = DeckID.allCases.map { "\(model.loaded[$0] ?? "-"):\(model.controlDisplay[$0].phase.active)" }
            .joined(separator: ",")
        let history = model.usesIPadRecommendationHistory
            ? "\(model.browserVisible):\(model.iPadRecommendationRevision)" : String(model.recommendationPlaybackRevision)
        let catalogue = displayedRequest?.catalogueVersion ?? 0
        let tempo = model.usesIPadRecommendationHistory
            ? model.iPadRecommendationTempo(
                for: model.recommendationSeedDeck(destination: model.suggestionDestination), seedTempo: nil) : nil
        let library = model.usesIPadRecommendationHistory ? currentIPadLibrary : nil
        let libraryKey = library.map {
            "\(displayedRequest?.revision ?? 0)|\($0.revision)|\($0.catalogueVersion)|\($0.nativeCatalogIsCurrent)"
        } ?? ""
        return "\(decks)|\(model.suggestionDestination?.rawValue ?? "-")|\(model.coverSuggestionReference?.rawValue ?? "-")|\(model.selectedTrackID ?? "")|\(projectionToken)|\(model.collectionPlaylists.version)|\(model.browserHintsVersion)|\(catalogue)|\(history)|\(tempo ?? 0)|\(libraryKey)"
    }
    fileprivate func refreshRecommendations() async {
        if model.usesIPadRecommendationHistory, !model.browserVisible { return }
        // Search selection must finish its keyboard and detail layout before ranking.
        if hasSearchQuery {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard !Task.isCancelled, model.browserVisible else { return }
        }
        let seedDeck = model.recommendationSeedDeck(destination: model.suggestionDestination)
        let seed =
            seedDeck.flatMap { model.recommendationSeed(deck: $0) }
            ?? (model.suggestionDestination == nil ? selection(for: model.selectedTrackID) : nil)
        guard let seed else {
            recommendationResult = nil
            return
        }
        let tempo = model.usesIPadRecommendationHistory
            ? model.iPadRecommendationTempo(for: seedDeck, seedTempo: seed.bpm) : seed.bpm
        if recommendationResult?.seed.id != seed.id || projection == nil {
            recommendationResult = .init(seed: seed, tempo: tempo, matches: [])
        }
        guard let projection else { return }
        if model.usesIPadRecommendationHistory {
            let library = currentIPadLibrary
            guard displayedRequest?.revision == library.revision,
                displayedRequest?.catalogueVersion == library.catalogueVersion else { return }
            await refreshIPadRecommendations(
                for: seed, entries: projection.allEntries, library: library,
                performanceTempo: tempo)
            return
        }
        let entries = projection.entries
        let playbackRevision = model.recommendationPlaybackRevision
        let excluded = Set(model.loaded.values).union(model.performedRecommendationIDs)
        let matches = await Task.detached(priority: .utility) {
            BrowserRecommendations.matches(for: seed, in: entries, excluding: excluded)
        }.value
        guard !Task.isCancelled, playbackRevision == model.recommendationPlaybackRevision else { return }
        recommendationResult = .init(seed: seed, tempo: tempo, matches: matches)
    }

    private func refreshIPadRecommendations(
        for seed: LibraryBrowserEntry, entries: [LibraryBrowserEntry], library: IPadRecommendationLibrary,
        performanceTempo: Double?
    ) async {
        let revision = model.iPadRecommendationRevision
        var loaded = Set(model.loaded.values)
        for deck in model.loaded.keys {
            if let track = model.track(deck) {
                loaded.formUnion(track.musicLibrarySources?.map(\.id) ?? [])
            }
        }
        let loadedIdentities = loaded
        let partner = model.iPadRecommendationPartner(for: seed)
        let recentLoads = model.iPadRecentRecommendationLoads
        let deviceAdditions = model.musicLibraryCatalog?.deviceAdditions ?? [:]
        let mediaDirectory = model.store.mediaDirectory
        while !Task.isCancelled {
            let now = Date()
            let work = Task.detached(priority: .utility) {
                BrowserRecommendations.iPadMatches(
                    for: seed, in: entries, loaded: loadedIdentities, partner: partner, recentLoads: recentLoads,
                    deviceAdditions: deviceAdditions, now: now, mediaDirectory: mediaDirectory,
                    nativeCatalogIsCurrent: library.nativeCatalogIsCurrent, performanceTempo: performanceTempo)
            }
            let matches = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard !Task.isCancelled, revision == model.iPadRecommendationRevision,
                library == currentIPadLibrary else { return }
            rankedIPadLibrary = library
            recommendationResult = .init(seed: seed, tempo: performanceTempo, matches: matches)
            let playExpiry = recentLoads.values.lazy
                .map { $0.addingTimeInterval(BrowserRecommendations.recentPlayWindow) }.filter { $0 > now }.min()
            let downloadExpiry = deviceAdditions.values.lazy
                .map { $0.addingTimeInterval(BrowserRecommendations.newDownloadWindow) }.filter { $0 > now }.min()
            let nextExpiry = [playExpiry, downloadExpiry].compactMap { $0 }.min()
            guard let nextExpiry else { return }
            do { try await Task.sleep(for: .seconds(max(0, nextExpiry.timeIntervalSinceNow))) } catch { return }
        }
    }

    /// Keeps the drawn row until the clipped browser opens again.
    private var displayedSelection: LibraryBrowserEntry? {
        selection(for: model.libraryTrackSelection.displayedID)
    }

    private func selection(for id: String?) -> LibraryBrowserEntry? {
        guard let id else { return nil }
        if let selectedEntry, selectedEntry.id == id { return selectedEntry }
        if let snapshotProjection {
            return snapshotProjection.tracks.first { $0.id == id }.map { LibraryBrowserEntry(track: $0) }
        }
        guard let projection, let index = projection.rowIndex(for: id) else { return nil }
        return projection.entries[index]
    }

}

private struct SnapshotCollectionProjectionKey: EnvironmentKey { static let defaultValue: CollectionProjection? = nil }
extension EnvironmentValues {
    var snapshotCollectionProjection: CollectionProjection? {
        get { self[SnapshotCollectionProjectionKey.self] }
        set { self[SnapshotCollectionProjectionKey.self] = newValue }
    }
}

/// Selected playlist tracks use the same detail and recommendation pane as Songs.
struct PlaylistBrowserColumns: Equatable {
    let playlists: Double
    let songs: Double
    let detail: Double

    init(available: Double, showsDetail: Bool) {
        let width = max(0, available)
        playlists = showsDetail ? min(180, width * 0.15) : width / 2
        detail = showsDetail ? (width - playlists) / 2 : 0
        songs = max(0, width - playlists - detail)
    }
}

@MainActor struct BrowserDeckLoadMenuItem: View {
    let model: ReplicaModel
    let deck: DeckID
    let entry: LibraryBrowserEntry
    let revealImmediately: Bool

    var body: some View {
        Button("Load to deck \(deck.rawValue.uppercased())") {
            model.clearCoverSuggestionLoadScope()
            model.loadLibraryEntry(entry, deck: deck, revealImmediately: revealImmediately)
        }.disabled(!model.libraryDeckCanLoad(deck))
    }
}
