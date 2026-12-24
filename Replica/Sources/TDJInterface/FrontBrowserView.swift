import SwiftUI
import TDJCore

private let deckBlue = PerformancePalette.cyan
private let surface = PerformancePalette.panel
private let selectedTeal = Color(red: 0.17, green: 0.45, blue: 0.5)

struct FrontBrowserView: View {
    @AppStorage(BrowserSettings.keyNotationKey) private var keyNotation = KeyNotation.openKey
    @Bindable var model: ReplicaModel
    var importAudio: () -> Void = {}
    var linkCollection: () -> Void = {}
    var requestedTab = BrowserListTab.songs
    var navigationID: UUID? = nil
    var destinationDeck: DeckID? = nil
    var fourDecks = false
    @State private var query = ""
    @State private var suggestionQuery = ""
    @State private var prepQuery = ""
    private var hasSearchQuery: Bool { query.contains { !$0.isWhitespace } }
    @State private var sort: CollectionSort? = .title
    @State private var reverseSort = false
    @FocusState private var searchFocused: Bool
    private var loadPair: LoadDeckTargets {
        let target = model.coverSuggestionReference == nil ? destinationDeck : model.suggestionDestination
        if fourDecks && (target == .c || target == .d) {
            return LoadDeckTargets(upper: .c, lower: .d)
        }
        return LoadDeckTargets()
    }

    private var libraryHeaderSwipe: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { value in
            switch LibraryHeaderSwipeAction.resolve(
                horizontal: value.translation.width, vertical: value.translation.height, searchFocused: searchFocused
            ) {
            case .none: break
            case .dismissKeyboard: searchFocused = false
            case .closeLibrary: model.browserVisible = false
            }
        }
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
    @State private var recommendations: [BrowserRecommendations.Match] = []
    private var visibleRecommendations: [BrowserRecommendations.Match] {
        let played = model.performedRecommendationIDs
        return recommendations.filter { !BrowserRecommendations.excludes($0.entry, identities: played) }
    }
    @State private var recommendationRefresh = UUID()
    @State private var recommendationSeed: LibraryBrowserEntry?
    @State private var recommendationDeck: DeckID?
    @State private var recommendationDestination: DeckID?
    @State private var layout = BrowserLayoutState(categoriesHidden: true)
    @State private var browserWidth = 0.0
    @State private var columnSizes = BrowserColumnSizingState()
    @Environment(\.performancePanelPortrait) private var portrait
    @Environment(\.touchSurfaceInterruption) private var touchInterruption
    @Environment(\.scenePhase) private var scenePhase
    private var leadingColumn: BrowserColumn { displayedSection == .playlists ? .playlists : .categories }
    @State private var section = BrowserSection.songs
    private var displayedSection: BrowserSection { hasSearchQuery || layout.tab != .songs ? .songs : section }
    private var showingSuggestions: Bool { showingLists && layout.tab == .suggestions }
    private var showingPrep: Bool { showingLists && layout.tab == .prep }
    private var showingLists: Bool { displayedSection == .songs || displayedSection == .playlists }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var sourcesFocused: Bool
    @AccessibilityFocusState private var detailsFocused: Bool
    @State private var newPlaylistPresented = false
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
    @State private var snapshotGroups = LibraryGroupSource.empty
    private var groupSource: LibraryGroupSource {
        if snapshotProjection != nil { return snapshotGroups }
        guard displayedRequest?.category == category else { return .empty }
        return projection?.groupSource ?? .empty
    }
    private var catalogueLoading: Bool {
        model.musicLibraryRefreshing || (model.musicLibraryCatalog == nil && model.musicLibraryError == nil)
    }
    private var groupSourceLoading: Bool {
        snapshotProjection == nil && (catalogueLoading || searching || displayedRequest?.category != category)
    }
    private var libraryPresentation: LibraryBrowserPresentation {
        .resolve(
            count: entryCount, catalogueReady: model.musicLibraryCatalog != nil,
            catalogueRefreshing: model.musicLibraryRefreshing, projecting: searching,
            requestReady: displayedRequest == request, hasQuery: hasSearchQuery, error: model.musicLibraryError)
    }
    private func visibleEntries(in range: Range<Int>) -> [LibraryBrowserEntry] {
        if let snapshotProjection { return snapshotProjection.tracks[range].map { LibraryBrowserEntry(track: $0) } }
        guard let projection else { return [] }
        return Array(projection.entries[range])
    }
    @State private var searching = true
    @State private var displayedRequest: LibraryBrowserRequest?
    private var request: LibraryBrowserRequest {
        .init(
            revision: model.library.revision, version: model.collectionPlaylists.version,
            catalogueVersion: model.musicLibraryCatalogVersion, query: query, sort: displayedSort, reversed: reverseSort,
            category: category, group: group, suggestionIDs: nil, hintsVersion: model.browserHintsVersion)
    }
    var body: some View { content }
    private var content: some View {
        VStack(spacing: 0) {
            searchBar
            if showingLists { listTabs }
            GeometryReader { geometry in
                let bounds = BrowserContentGeometry(width: geometry.size.width, height: geometry.size.height)
                ZStack(alignment: .leading) {
                    browserLists.allowsHitTesting(layout.categoriesHidden && layout.detailHidden).accessibilityHidden(
                        !layout.categoriesHidden || !layout.detailHidden)
                    if !layout.categoriesHidden || !layout.detailHidden {
                        Button {
                            closeDrawers()
                        } label: {
                            Color.black.opacity(0.4)
                        }.buttonStyle(.plain).accessibilityLabel("Close browser drawer")
                    }
                    HStack(spacing: 0) {
                        BrowserColumnContent(
                            width: layout.categoriesHidden ? 0 : columnSizes.geometry().leading.width,
                            minimum: leadingColumn.minimum, presented: !layout.categoriesHidden,
                            acceptsInput: !layout.categoriesHidden
                                && columnSizes.geometry().leading.width >= leadingColumn.minimum
                                && geometry.size.height >= 44, trailing: false
                        ) { sourceDrawer.background(PerformancePalette.panel) }
                        columnHandle(leadingColumn, edge: .leading, title: "SOURCES").frame(
                            width: layout.categoriesHidden ? 0 : 44
                        ).clipped().allowsHitTesting(!layout.categoriesHidden).accessibilityHidden(
                            layout.categoriesHidden
                        ).protectsFrontDeckSwipe()
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        columnHandle(.detail, edge: .trailing, title: "DETAILS").frame(
                            width: layout.detailHidden ? 0 : 44
                        ).clipped().allowsHitTesting(!layout.detailHidden).accessibilityHidden(layout.detailHidden)
                            .protectsFrontDeckSwipe()
                        BrowserColumnContent(
                            width: layout.detailHidden ? 0 : columnSizes.geometry().detail.width,
                            minimum: BrowserColumn.detail.minimum, presented: !layout.detailHidden,
                            acceptsInput: !layout.detailHidden
                                && columnSizes.geometry().detail.width >= BrowserColumn.detail.minimum
                                && geometry.size.height >= 250, trailing: true
                        ) {
                            detailPane(width: max(BrowserColumn.detail.minimum, columnSizes.geometry().detail.width))
                                .background(PerformancePalette.panel)
                        }
                    }
                }.frame(width: bounds.listArea.width, height: bounds.listArea.height).clipped().onAppear {
                    browserWidth = bounds.listArea.width
                    configureColumns(width: browserWidth)
                }.onChange(of: bounds.listArea.width) { _, width in
                    browserWidth = width
                    panes.dragChanged(translation: 0)
                    layout.hideDrawers()
                    configureColumns(width: width)
                }
            }
            if showingLists { selectedSongShelf }
        }.background(PerformancePalette.stage).animation(
            reduceMotion ? nil : .smooth(duration: 0.22), value: layout.tab
        ).animation(
            reduceMotion || columnSizes.isDragging ? nil : .smooth(duration: 0.22), value: layout.categoriesHidden
        ).animation(reduceMotion || columnSizes.isDragging ? nil : .smooth(duration: 0.22), value: layout.detailHidden)
            .onAppear { navigationID == nil ? handleBrowserPresentation() : handleRequestedNavigation() }.onChange(
                of: navigationID
            ) { _, _ in handleRequestedNavigation() }.onChange(of: destinationDeck) { _, deck in
                if layout.tab == .suggestions { captureRecommendationReference(destination: deck) }
            }.onChange(of: layout.categoriesHidden) { _, _ in syncColumnPresentation() }.onChange(
                of: layout.detailHidden
            ) { _, _ in syncColumnPresentation() }.onChange(of: leadingColumn) { _, _ in
                configureColumns(width: browserWidth)
            }.onChange(of: portrait) { _, _ in configureColumns(width: browserWidth) }.onChange(of: touchInterruption) {
                _, _ in cancelColumnDrags()
            }.onChange(of: scenePhase) { _, phase in if phase != .active { cancelColumnDrags() } }.onReceive(model.browserPresentationRequests) { _ in
                handleBrowserPresentation()
            }.task(id: recommendationKey) { await refreshRecommendations() }
            .onDisappear {
                playlistSave.cancel()
                cancelColumnDrags()
            }.onChange(of: adding) { _, presented in if !presented { playlistSave.cancel() } }.task {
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
            }.task(id: request) {
                let current = request
                searching = true
                do {
                    let librarySource = model.libraryReadSource()
                    let catalogSource = model.catalogReadSource()
                    let hints = model.browserHints
                    let result = try await LibraryBrowserProjection.build(
                        librarySource: librarySource, catalogSource: catalogSource,
                        suggestionIDs: current.suggestionIDs, search: current.query, sort: current.sort, reversed: current.reversed,
                        category: current.category, group: current.group, playlists: model.collectionPlaylists.value,
                        previous: projection,
                        hints: hints)
                    guard !Task.isCancelled, current == request else { return }
                    if current.resetsScroll(comparedTo: displayedRequest) { projectionToken = UUID() }
                    displayedRequest = current
                    projection = result
                    searching = false
                } catch is CancellationError {} catch {
                    searching = false
                    model.status = error.localizedDescription
                }
            }.sheet(isPresented: $adding) {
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
            }
    }
    private var browserLists: some View {
        ZStack {
            Group {
                if displayedSection == .settings {
                    SettingsBrowser(model: model, importAudio: importAudio, linkCollection: linkCollection)
                } else if displayedSection == .recordings {
                    RecordingsBrowser(model: model)
                } else if displayedSection == .history {
                    HistoryBrowser(model: model)
                } else {
                    listColumn
                }
            }.opacity(showingSuggestions || showingPrep ? 0 : 1).allowsHitTesting(!showingSuggestions && !showingPrep)
                .accessibilityHidden(showingSuggestions || showingPrep)
            suggestionsPane.opacity(showingSuggestions ? 1 : 0).allowsHitTesting(showingSuggestions)
                .accessibilityHidden(!showingSuggestions)
            prepPane.opacity(showingPrep ? 1 : 0).allowsHitTesting(showingPrep).accessibilityHidden(!showingPrep)
        }
    }
    private func songRow(_ entry: LibraryBrowserEntry, keyOK: Bool? = nil, tempoOK: Bool? = nil) -> some View {
        HStack(spacing: 12) {
            if selecting && layout.tab == .songs {
                Button {
                    if !selection.insert(entry.membershipID).inserted { selection.remove(entry.membershipID) }
                } label: {
                    Image(systemName: selection.contains(entry.membershipID) ? "checkmark.circle.fill" : "circle")
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("Select \(entry.title)")
            }
            Button {
                select(entry, fromRecommendation: keyOK != nil || tempoOK != nil)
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
                            Text(entry.title).font(.body.weight(.semibold)).foregroundStyle(PerformancePalette.text)
                                .lineLimit(1)
                            if entry.isMix { MixBadge(size: 12) }
                            LibraryGridEvidenceBadge(classification: entry.gridClassification)
                        }
                        Text(entry.artist).font(.subheadline).foregroundStyle(PerformancePalette.secondaryText)
                            .lineLimit(1)
                        if let keyOK, let tempoOK {
                            Text(
                                [keyOK ? "Key match" : nil, tempoOK ? "Tempo match" : nil].compactMap { $0 }.joined(
                                    separator: " · ")
                            ).font(.caption).foregroundStyle(PerformancePalette.secondaryText)
                        }
                        if !entry.canLoad, let item = entry.nativeItem {
                            Text(item.availability.message).font(.system(size: 10)).foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    if browserWidth >= 520 && layout.listShowsTempoAndKey {
                        HStack(spacing: 3) {
                            Image(systemName: "music.note")
                            Text(entry.key.map(keyNotation.format) ?? "—")
                        }.foregroundStyle(KeyColour.colour(entry.key)).frame(width: 70, alignment: .leading)
                        HStack(spacing: 3) {
                            Image(systemName: "waveform.path.ecg")
                            Text(entry.bpm.map { String(format: "%.1f", $0) } ?? "—")
                        }.foregroundStyle(PerformancePalette.text).frame(width: 90, alignment: .leading)
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(entry.key.map(keyNotation.format) ?? "—").foregroundStyle(KeyColour.colour(entry.key))
                            Text(entry.bpm.map { String(format: "%.1f", $0) } ?? "—").foregroundStyle(
                                PerformancePalette.secondaryText)
                        }.font(.system(size: 12).monospacedDigit())
                    }
                }.contentShape(Rectangle())
            }
            if (displayedSection == .playlists || hasSearchQuery) && entry.canLoad && !selecting {
                Menu {
                    ForEach(fourDecks ? DeckID.allCases : DeckID.primary, id: \.self) { deck in
                        BrowserDeckLoadMenuItem(model: model, deck: deck, entry: entry, revealImmediately: true)
                    }
                } label: {
                    Image(systemName: "arrow.down.to.line").frame(width: 44, height: 44)
                }.accessibilityLabel("Load \(entry.title)")
            }
        }.padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 64).background(
            model.selectedTrackID == entry.id ? selectedTeal.opacity(0.45) : Color.white.opacity(0.02)
        ).overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.6)).frame(height: 1) }
    }
    private func select(_ entry: LibraryBrowserEntry, fromRecommendation: Bool = false) {
        if !fromRecommendation { model.clearCoverSuggestionLoadScope() }
        if searchFocused {
            searchFocused = false
            model.dismissLibraryKeyboard()
        }
        model.selectedTrackID = entry.id
        selectedEntry = entry
        layout.showDetail()
    }
    /// Horizontal-only drag in global space, so the moving pane does not change the finger's reading.
    private func horizontalDrag(changed: @escaping (Double) -> Void, ended: @escaping (Double, Double) -> Void)
        -> some Gesture
    {
        DragGesture(minimumDistance: 10, coordinateSpace: .global).onChanged { value in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            changed(value.translation.width)
        }.onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            ended(value.translation.width, value.velocity.width)
        }
    }
    private func configureColumns(width: Double) {
        columnSizes.configure(width: width, portrait: portrait, leading: leadingColumn)
        syncColumnPresentation()
    }
    private func syncColumnPresentation() {
        for kind in BrowserColumn.allCases {
            let visible = kind == .detail ? !layout.detailHidden : kind == leadingColumn && !layout.categoriesHidden
            columnSizes.setPresented(kind, visible)
        }
    }
    private func cancelColumnDrags() { for kind in BrowserColumn.allCases { columnSizes.cancel(kind) } }
    private func columnHandle(_ kind: BrowserColumn, edge: TouchPanelEdge, title: String) -> some View {
        let visible = kind == .detail ? !layout.detailHidden : !layout.categoriesHidden
        return TouchPanelHandle(
            presented: visible, maximumExtent: columnSizes.maximum(kind),
            presentationID: columnSizes.presentationID(for: kind), edge: edge, title: title,
            accessibilityName: kind == .detail ? "Track details" : "Sources", toggle: { closeDrawers() },
            begin: {
                columnSizes.begin(kind)
                return true
            }, update: { columnSizes.update(kind, translation: $0) },
            end: { velocity in
                let reachedStop = columnSizes.end(kind, velocity: velocity)
                if !columnSizes.isPresented(kind) { closeDrawers() }
                if reachedStop { TactileFeedback.playPanelStop() }
            }, cancel: { columnSizes.cancel(kind) },
            adjust: { delta in
                columnSizes.adjust(kind, by: delta)
                if !columnSizes.isPresented(kind) { closeDrawers() }
            })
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
extension FrontBrowserView {
    private var activeQuery: Binding<String> {
        switch layout.tab {
        case .songs: return $query
        case .suggestions: return $suggestionQuery
        case .prep: return $prepQuery
        }
    }

    fileprivate var searchBar: some View {
        HStack(spacing: 10) {
            Button {
                TactileFeedback.selection(whenChanging: layout.categoriesHidden) {
                    layout.categoriesHidden ? layout.showCategories() : closeDrawers()
                }
            } label: {
                Image(systemName: "sidebar.left").frame(width: 44, height: 44)
            }.accessibilityLabel("Sources").accessibilityFocused($sourcesFocused)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(PerformancePalette.secondaryText)
                TextField(
                    "", text: activeQuery,
                    prompt: Text(
                        layout.tab == .songs ? "Search full library" : "Search \(layout.tab.rawValue.lowercased())")
                ).textFieldStyle(.plain).focused($searchFocused).foregroundStyle(PerformancePalette.text).accessibilityLabel(
                    layout.tab == .songs
                        ? "Search full library by song, artist, album or genre"
                        : "Search \(layout.tab.rawValue.lowercased())")
                    .onSubmit { BrowserSearchHistory.record(activeQuery.wrappedValue); searchFocused = false }
                BrowserSearchHistoryMenu { term in
                    BrowserSearchHistory.record(activeQuery.wrappedValue)
                    activeQuery.wrappedValue = term
                    BrowserSearchHistory.record(term)
                    searchFocused = false
                    model.dismissLibraryKeyboard()
                }
                if !activeQuery.wrappedValue.isEmpty {
                    Button {
                        BrowserSearchHistory.record(activeQuery.wrappedValue)
                        activeQuery.wrappedValue = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel("Clear search")
                }
            }.padding(.leading, 12).frame(minHeight: 44).background(Capsule().fill(PerformancePalette.sunken))
            if layout.tab == .songs && showingLists {
                Button(selecting ? "Done" : "Edit") {
                    selecting.toggle()
                    selection = []
                }.frame(minWidth: 44, minHeight: 44)
            }
            Button {
                model.browserVisible = false
            } label: {
                Image(systemName: "chevron.down").frame(width: 44, height: 44)
            }.accessibilityLabel("Return to decks")
        }.font(.subheadline.weight(.semibold)).foregroundStyle(PerformancePalette.text).padding(.horizontal, 12)
            .padding(.vertical, 4).background(PerformancePalette.panel).simultaneousGesture(libraryHeaderSwipe)
            .onChange(of: searchFocused) { _, focused in
                if !focused { BrowserSearchHistory.record(activeQuery.wrappedValue) }
            }
            .onReceive(model.browserLoadDismissals) { searchFocused = false }
            .onChange(of: model.browserVisible) { _, visible in if !visible { searchFocused = false } }
            .onDisappear { searchFocused = false }
    }

    fileprivate var listTabs: some View {
        HStack(spacing: 8) {
            ForEach(BrowserListTab.allCases, id: \.self) { tab in
                Button {
                    if tab == .suggestions
                        && (recommendationSeed == nil || recommendationDestination != destinationDeck)
                    {
                        captureRecommendationReference(destination: destinationDeck)
                    }
                    TactileFeedback.selection(whenChanging: layout.tab) { layout.selectTab(tab) }
                } label: {
                    Text(tab == .prep ? "Prep list (\(model.queuedIDs.count))" : tab.rawValue).font(
                        .subheadline.weight(.semibold)
                    ).lineLimit(1).frame(maxWidth: .infinity, minHeight: 44).background(
                        layout.tab == tab ? selectedTeal : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                }.accessibilityAddTraits(layout.tab == tab ? .isSelected : [])
            }
        }.foregroundStyle(PerformancePalette.text).padding(.horizontal, 12).background(PerformancePalette.panel)
    }

    fileprivate var sourceDrawer: some View {
        VStack(spacing: 0) {
            drawerHeader("Sources", source: true)
            ScrollView {
                VStack(spacing: 0) {
                    categoryColumn
                    Button {
                        newPlaylistPresented = true
                    } label: {
                        Label("New playlist", systemImage: "plus").frame(
                            maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }.padding(.horizontal, 22)
                    Divider()
                    sourceButton("Recordings", symbol: "recordingtape", target: .recordings)
                    sourceButton("History", symbol: "clock.fill", target: .history)
                }
            }
        }.alert("New playlist", isPresented: $newPlaylistPresented) {
            TextField("Name", text: $playlistName)
            Button("Create") { createEmptyPlaylist() }
            Button("Cancel", role: .cancel) { playlistName = "" }
        }
    }

    private func sourceButton(_ title: String, symbol: String, target: BrowserSection) -> some View {
        Button {
            open(target)
        } label: {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }.padding(.horizontal, 22)
    }

    private func drawerHeader(_ title: String, source: Bool) -> some View {
        GeometryReader { geometry in
            HStack {
                Text(title).font(.headline)
                Spacer()
                Image(systemName: source ? "chevron.left" : "chevron.right").accessibilityHidden(true)
                Button {
                    TactileFeedback.selection(whenChanging: source ? layout.categoriesHidden : layout.detailHidden) {
                        closeDrawers()
                    }
                } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("Close \(title.lowercased())")
            }.padding(.leading, 14).contentShape(Rectangle())
        }.frame(height: 44).background(PerformancePalette.frame).accessibilityAction(
            named: "Close \(title.lowercased())"
        ) { closeDrawers() }.protectsFrontDeckSwipe()
    }

    private func closeDrawers() {
        let wasSource = !layout.categoriesHidden
        layout.hideDrawers()
        if wasSource { sourcesFocused = true } else { detailsFocused = true }
    }

    private func open(_ target: BrowserSection) {
        BrowserSearchHistory.record(activeQuery.wrappedValue)
        query = ""
        layout.selectTab(.songs)
        section = target
        if target == .songs { panes.select(.songs) }
        if target == .playlists { panes.select(.playlists) }
        sourcesFocused = true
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

    private func select(category: CollectionCategory) {
        BrowserSearchHistory.record(activeQuery.wrappedValue)
        query = ""
        layout.selectTab(.songs)
        section = category == .playlists ? .playlists : .songs
        panes.select(category)
        if sort == nil { sort = .title }
        sourcesFocused = true
    }

    fileprivate var categoryColumn: some View {
        VStack(spacing: 0) {
            ForEach(CollectionCategory.allCases, id: \.self) { item in
                Button {
                    select(category: item)
                } label: {
                    Text(item.rawValue).font(.body.weight(.semibold)).foregroundStyle(PerformancePalette.text).frame(
                        maxWidth: .infinity, alignment: .leading
                    ).padding(.horizontal, 22).frame(height: 66).background(
                        category == item ? selectedTeal : Color.clear
                    ).overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.5)).frame(height: 1) }
                }.accessibilityAddTraits(category == item ? .isSelected : [])
            }
        }.background(PerformancePalette.frame.opacity(0.6))
    }

    fileprivate var listColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if !hasSearchQuery && panes.depth > 0 {
                    Button {
                        panes.back()
                    } label: {
                        Label(category.rawValue, systemImage: "chevron.left").frame(minHeight: 44)
                    }.foregroundStyle(deckBlue)
                } else {
                    Text(hasSearchQuery ? "All songs" : category.rawValue).font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 0)
                Menu {
                    BrowserSortMenuItems(selected: displayedSort,
                        showsPlaylistOrder: category == .playlists && !hasSearchQuery, select: selectSort)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: displayedSort?.symbolName ?? "music.note.list")
                        Text(displayedSort?.rawValue ?? "Playlist order")
                        if displayedSort != nil { Image(systemName: reverseSort ? "arrow.up" : "arrow.down") }
                        Image(systemName: "chevron.down")
                    }.font(.subheadline).frame(minHeight: 44)
                }.accessibilityLabel("Sort songs, \(displayedSort?.rawValue ?? "playlist order")")
                if selecting {
                    Button("Add to Playlist") { adding = true }.disabled(selection.isEmpty).frame(minHeight: 44)
                }
            }.padding(.horizontal, 12).background(PerformancePalette.panel).contentShape(Rectangle())
                .simultaneousGesture(
                    horizontalDrag(
                        changed: { translation in
                            guard !hasSearchQuery else { return }
                            panes.dragChanged(translation: translation)
                        },
                        ended: { translation, velocity in
                            guard !hasSearchQuery else { return }
                            _ = panes.dragEnded(translation: translation, velocity: velocity, width: browserWidth)
                        })
                ).protectsFrontDeckSwipe()
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    let drilled = !hasSearchQuery && panes.depth > 0
                    rootPane.offset(
                        x: drilled && !reduceMotion ? -geometry.size.width * 0.3 + panes.dragOffset * 0.3 : 0
                    ).allowsHitTesting(!drilled).accessibilityHidden(drilled)
                    if drilled {
                        songPane.background(PerformancePalette.stage).shadow(
                            color: .black.opacity(0.6), radius: 8, x: -4
                        ).offset(x: panes.dragOffset).transition(reduceMotion ? .identity : .move(edge: .trailing))

                    }
                }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading).clipped()
            }
            if let progress = model.analysisProgress {
                LibraryAnalysisFooter(model: model, progress: progress)
            }
        }
    }
    @ViewBuilder fileprivate var rootPane: some View {
        if hasSearchQuery {
            songPane
        } else if category == .songs {
            songPane
        } else {
            LibraryGroupList(
                title: category.rawValue, source: groupSource, selectedID: group, includesAll: false,
                loading: groupSourceLoading, counts: category == .playlists ? playlistCounts : [:]
            ) { chosen in
                guard let chosen else { return }
                if category == .playlists && group != chosen.id {
                    selectedEntry = nil
                    model.selectedTrackID = nil
                    layout.hideDrawers()
                }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { panes.open(group: chosen.id) }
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
                case .failed(let error): Text("Music library unavailable: \(error)").foregroundStyle(.secondary)
                case .noMatches: Text("No matching songs.").lineLimit(nil).foregroundStyle(.secondary)
                case .empty: Text("No songs available.").lineLimit(nil).foregroundStyle(.secondary)
                case .content: EmptyView()
                }
                Spacer()
            }.font(.subheadline).frame(maxWidth: .infinity)
        } else if snapshotProjection != nil {
            // ImageRenderer does not draw scroll views or lazy rows; snapshots list their few rows directly.
            VStack(spacing: 0) {
                ForEach(visibleEntries(in: 0..<entryCount)) { songRow($0).padding(.bottom, 1) }
                Spacer(minLength: 0)
            }
        } else {
            // LazyVStack renders each row as it scrolls into view. The earlier manual window
            // depended on scroll-offset preferences, which iPadOS 17 did not deliver while scrolling.
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.clear.frame(height: 0).id("librarySongsTop").accessibilityHidden(true)
                        ForEach(LibraryBrowserRows(count: entryCount).indices, id: \.self) { index in
                            if let entry = visibleEntries(in: index..<(index + 1)).first {
                                songRow(entry).padding(.bottom, 1).id(entry.id)
                                    .onAppear {
                                        if index % 8 == 0, let projection {
                                            model.warmBrowserArtwork(entries: projection.entries, around: index)
                                        }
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
                                projection.entries.contains { $0.id == id }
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
            }
        }
    }

    fileprivate func detailPane(width: Double) -> some View {
        VStack(spacing: 0) {
            drawerHeader("Track details", source: false)
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    let entry = currentSelection
                    DeckArtwork(
                        source: entry.flatMap {
                            ArtworkSource.track($0.track, item: $0.nativeItem, media: model.store.mediaDirectory)
                        }, placeholderSize: 40
                    ).frame(width: 112, height: 112).background(PerformancePalette.sunken).clipShape(
                        RoundedRectangle(cornerRadius: 3)
                    ).overlay { TrackHeadphoneIndicator(model: model, trackID: entry?.track?.id) }.padding(
                        .trailing, 14
                    ).frame(width: width >= 440 ? 126 : 0, alignment: .leading).clipped().accessibilityHidden(
                        width < 440)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(entry?.title ?? "Choose a song").font(.system(size: 18, weight: .bold)).lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if entry?.isMix == true { MixBadge(size: 14) }
                        }.foregroundStyle(PerformancePalette.text)
                        Text(entry?.artist ?? "").font(.system(size: 17)).foregroundStyle(
                            PerformancePalette.secondaryText
                        ).lineLimit(1)
                        let comment = [entry?.album, entry?.genre ?? nil].compactMap { $0 }.filter { !$0.isEmpty }
                            .joined(separator: " · ")
                        if !comment.isEmpty {
                            Text(comment).font(.system(size: 15)).foregroundStyle(
                                PerformancePalette.secondaryText.opacity(0.8)
                            ).lineLimit(1)
                        }
                        if let duration = entry?.nativeItem?.duration ?? entry?.track?.analysis.duration {
                            Text(String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60)).font(
                                .system(size: 15).monospacedDigit()
                            ).foregroundStyle(PerformancePalette.secondaryText)
                        }
                        Spacer(minLength: 4)
                        Button {
                            guard let entry else { return }
                            model.enqueue(entry.id)
                        } label: {
                            Image(systemName: "text.badge.plus").font(.system(size: 20)).frame(width: 48, height: 44)
                                .bevelPanel(cornerRadius: 4).foregroundStyle(
                                    entry.map { model.queuedIDs.contains($0.id) } == true
                                        ? deckBlue : PerformancePalette.text)
                        }.disabled(entry == nil).accessibilityLabel("Add to prep list")
                    }
                    Spacer(minLength: 0)
                    LoadSlider(tall: true, trackLoaderFeedback: true, selectionID: entry?.id,
                               currentSelectionRevision: { model.libraryTrackSelection.revision },
                               phase: { model.controlDisplay[$0].phase },
                               pulse: { model.libraryLoadBeatPulse($0) },
                               canLoadDeck: { model.libraryDeckCanLoad($0) },
                               diagnostic: { model.logAnalysis($0) }) { deck in
                        if let entry, model.selectedTrackID == entry.id {
                            model.loadLibraryEntry(entry, deck: deck, revealImmediately: true)
                        }
                    }.environment(\.loadDeckTargets, loadPair).id(
                        entry?.id
                    ).disabled(entry?.canLoad != true).padding(.leading, 14).protectsFrontDeckSwipe()
                }.padding(14).frame(height: TallLoadSliderMetrics.height + 8 + 28)
                if let entry = currentSelection { LibraryGridEvidenceDetail(classification: entry.gridClassification) }
            }
        }
    }

    fileprivate var suggestionsPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        recommendationDestination.map { "Suggestions for \($0.rawValue.uppercased())" } ?? "Suggestions"
                    ).font(.subheadline.weight(.semibold))
                    if let seed = recommendationSeed {
                        Text(
                            "Based on \(recommendationDeck.map { "\($0.rawValue.uppercased()): " } ?? "")\(seed.title)"
                        ).font(.caption).foregroundStyle(PerformancePalette.secondaryText).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    captureRecommendationReference()
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
                }.accessibilityLabel("Update suggestions from the current reference track")
            }.padding(.horizontal, 12).padding(.vertical, 6).background(PerformancePalette.panel)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if visibleRecommendations.isEmpty && (catalogueLoading || searching || displayedRequest != request) {
                        ProgressView("Loading library…").padding(24)
                    } else if visibleRecommendations.isEmpty {
                        Text(
                            recommendationSeed == nil
                                ? "Load or select a reference song, then update suggestions."
                                : "No matching tracks yet."
                        ).font(.subheadline).foregroundStyle(.secondary).padding(24)
                    } else if !visibleRecommendations.contains(where: { matchesSearch($0.entry, query: suggestionQuery) }) {
                        Text("No suggestions match this search.").lineLimit(nil).font(.subheadline).foregroundStyle(
                            .secondary
                        )
                        .padding(24)
                    } else {
                        ForEach(visibleRecommendations.filter { matchesSearch($0.entry, query: suggestionQuery) }) { match in
                            songRow(match.entry, keyOK: match.keyCompatible, tempoOK: match.tempoCompatible)
                        }
                    }
                }
            }
        }
    }

    fileprivate var prepPane: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if model.queuedIDs.isEmpty {
                    Text("Select a song and add it to the prep list.").lineLimit(nil).font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(24)
                } else if !prepQuery.isEmpty && !queuedEntries.contains(where: { matchesSearch($0, query: prepQuery) })
                {
                    Text("No prep songs match this search.").lineLimit(nil).font(.subheadline).foregroundStyle(
                        .secondary
                    ).padding(24)
                }
                ForEach(queuedEntries.filter { matchesSearch($0, query: prepQuery) }, id: \.id) { entry in
                    songRow(entry).contextMenu {
                        Button("Remove from prep list", role: .destructive) { model.dequeue(entry.id) }
                    }
                }
                ForEach(unavailableQueuedIDs, id: \.self) { queuedID in
                    HStack {
                        Text("Track unavailable in library").font(.subheadline)
                        Spacer()
                        Button("Remove") { model.dequeue(queuedID) }.frame(minHeight: 44).accessibilityLabel(
                            "Remove unavailable track from prep list")
                    }.padding(.horizontal, 12)
                }
            }
        }
    }

    private func matchesSearch(_ entry: LibraryBrowserEntry, query: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            [entry.title, entry.artist, entry.album, entry.genre ?? ""].contains {
                $0.localizedStandardContains(String(word))
            }
        }
    }

    private var coverLoadButtons: [DeckID] {
        [loadPair.upper, loadPair.lower]
    }

    fileprivate var selectedSongShelf: some View {
        Group {
            if let entry = currentSelection {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(entry.artist).font(.caption2).foregroundStyle(PerformancePalette.secondaryText).lineLimit(
                            1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(coverLoadButtons, id: \.self) { deck in
                        Button {
                            model.loadLibraryEntry(entry, deck: deck, revealImmediately: true)
                        } label: {
                            Text("Load \(deck.rawValue.uppercased())").font(.caption.weight(.bold)).frame(
                                minWidth: 60, minHeight: 44
                            ).bevelPanel(cornerRadius: 4)
                        }.disabled(!entry.canLoad || !model.libraryDeckCanLoad(deck)).protectsFrontDeckSwipe().accessibilityLabel(
                            "Load \(entry.title) on deck \(deck.rawValue.uppercased())")
                    }
                    Menu {
                        Button("Add to prep list") { model.enqueue(entry.id) }
                        Button("Track details and drag loader") {
                            TactileFeedback.selection(whenChanging: layout.detailHidden) { layout.showDetail() }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                    }.accessibilityLabel("Actions for \(entry.title)")
                }.padding(.horizontal, 8).padding(.vertical, 4)
            } else {
                Text(fourDecks ? "Select a song to load" : "Select a song to load A or B").font(.subheadline).foregroundStyle(
                    PerformancePalette.secondaryText
                ).frame(maxWidth: .infinity, minHeight: 44)
            }
        }.background(PerformancePalette.panel).overlay(alignment: .top) { Divider() }
    }

    private func handleRequestedNavigation() {
        guard navigationID != nil else { return }
        if !showingLists { section = .songs }
        if requestedTab == .suggestions { captureRecommendationReference(destination: destinationDeck) }
        layout.selectTab(requestedTab)
    }

    private func handleBrowserPresentation() {
        if let destination = model.suggestionDestination {
            captureRecommendationReference(destination: destination)
            layout.selectTab(.suggestions)
        } else if section != .playlists || layout.tab != .songs {
            layout.selectTab(.songs)
        }
    }

    private func captureRecommendationReference(destination: DeckID? = nil) {
        let coverTarget = model.coverSuggestionReference.flatMap { _ in model.suggestionDestination }
        let destination = coverTarget ?? destination ?? recommendationDestination
        let deck = model.recommendationSeedDeck(destination: destination)
        recommendationDeck = deck
        recommendationDestination = destination ?? deck.map { $0 == .a ? .b : .a }
        recommendationSeed = deck.flatMap { model.recommendationSeed(deck: $0) } ?? currentSelection
        recommendationRefresh = UUID()
    }

    fileprivate var queuedEntries: [LibraryBrowserEntry] {
        guard let projection else { return [] }
        var byID: [String: LibraryBrowserEntry] = [:]
        let wanted = Set(model.queuedIDs)
        for entry in projection.allEntries + projection.entries where wanted.contains(entry.id) {
            byID[entry.id] = entry
        }
        return model.queuedIDs.compactMap { byID[$0] }
    }
    private var unavailableQueuedIDs: [String] {
        guard projection != nil else { return [] }
        let availableIDs = Set(queuedEntries.map(\.id))
        return model.queuedIDs.filter { !availableIDs.contains($0) }
    }
    /// Selection does not change the reference. Loading or explicit updates refresh the result list.
    fileprivate var recommendationKey: String {
        let decks = DeckID.primary.map { model.loaded[$0] ?? "-" }.joined(separator: ",")
        return
            "\(recommendationSeed?.id ?? "-")|\(recommendationRefresh)|\(decks)|\(projectionToken)|\(model.collectionPlaylists.version)|\(model.browserHintsVersion)|\(model.recommendationPlaybackRevision)"
    }
    fileprivate func refreshRecommendations() async {
        guard let seed = recommendationSeed, let entries = projection?.allEntries else {
            recommendations = []
            return
        }
        let playbackRevision = model.recommendationPlaybackRevision
        let excluded = Set(model.loaded.values).union(model.performedRecommendationIDs)
        let matches = await Task.detached(priority: .utility) {
            BrowserRecommendations.matches(for: seed, in: entries, excluding: excluded)
        }.value
        guard !Task.isCancelled, playbackRevision == model.recommendationPlaybackRevision else { return }
        recommendations = matches
    }

    /// The tapped row, or the model's selection when the browser opens with one already chosen.
    fileprivate var currentSelection: LibraryBrowserEntry? {
        if let selectedEntry, selectedEntry.id == model.selectedTrackID { return selectedEntry }
        guard let id = model.selectedTrackID else { return nil }
        if let snapshotProjection {
            return snapshotProjection.tracks.first { $0.id == id }.map { LibraryBrowserEntry(track: $0) }
        }
        return projection?.allEntries.first { $0.id == id }
    }

}
