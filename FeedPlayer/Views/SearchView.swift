import SwiftUI

/// Search: opens with the keyboard up. The scope switch and browse tiles sit
/// at the top; the search field and close button sit just above the keyboard.
/// Tapping a browse tile or topic narrows the results in place (shown as a chip),
/// and typing searches within it.
struct SearchView: View {
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AppNavigation.self) private var nav
    @State private var query = ""
    @State private var scope = Scope.all
    @State private var filter: Filter?
    @FocusState private var focused: Bool
    @State private var path = NavigationPath()
    @Environment(\.isWide) private var wide

    enum Scope: String, CaseIterable { case all = "All", shiurim = "Shiurim", playlists = "Playlists" }

    /// What the results are narrowed to.
    enum Filter: Hashable {
        case category(id: String, title: String)
        case topic(Topic)
        case speakers
        case speaker(Speaker)

        var title: String {
            switch self {
            case .category(_, let title): return title
            case .topic(let t): return t.name
            case .speakers: return "Speakers"
            case .speaker(let sp): return sp.name
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { _ in
            ScrollView {
                Color.clear.frame(height: 0).id("top")
                VStack(alignment: .leading, spacing: 0) {
                    Picker("Search in", selection: $scope) {
                        ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal).padding(.bottom, 14)
                    if let filter { chip(filter) }
                    if filter == nil && !isSearching {
                        browse
                        Text("Topics").font(.title3.bold()).padding(.horizontal).padding(.top, 22).padding(.bottom, 10)
                        TopicGrid(topics: TopicIndex.ranked(in: playlists)) { t in narrow(to: .topic(t)) }
                            .padding(.horizontal)
                    } else { results }
                }
                .padding(.bottom, 20)
            }
            // A new scope or filter builds a fresh scroll view, so it starts at the top
            // (scrolling the old one raced the content change and stopped mid-page).
            // Same when typing starts: the results replace the browse page in a fresh
            // scroll view, so they show from the top instead of where browsing left off.
            // Each new letter too: scrolling the old scroll view to the top raced the
            // new results' layout and could stop part way down, so it is never reused.
            .id(ResetKey(scope: scope, filter: filter, query: query.trimmingCharacters(in: .whitespaces).lowercased()))
            .defaultScrollAnchor(.top)
            }
            // Scrolling puts the keyboard away; tapping the field brings it back.
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) { searchBar }
            .navigationDestination(for: Series.self) { SeriesDetailView(series: $0).id($0) }
            .navigationDestination(for: Topic.self) { TopicView(topic: $0).id($0) }
            .navigationDestination(for: Speaker.self) { SpeakerView(speaker: $0).id($0) }
            .toolbar(.hidden, for: .navigationBar)
            .appBackground()
            // Keyboard up as soon as search opens. Focus set during the fade-in can be
            // dropped, so try again until the field has it.
            .task {
                // Screenshot mode: `-demoQuery daf` opens with those results.
                if let q = UserDefaults.standard.string(forKey: "demoQuery") { query = q }
                for delay in [0, 150, 400] {
                    try? await Task.sleep(for: .milliseconds(delay))
                    if focused || !path.isEmpty { break }
                    focused = true
                }
            }
            // Opening a playlist or speaker puts the keyboard away first, so the new
            // page opens at its top instead of shifting as the keyboard leaves.
            .onChange(of: path.count) { if !path.isEmpty { focused = false } }
        }
        // The search button on a playlist or speaker opened from here: back to the results.
        .environment(\.backToSearch) {
            path = NavigationPath()
            focused = true
        }
    }

    private struct ResetKey: Hashable { let scope: Scope; let filter: Filter?; let query: String }

    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.appSecondary)
                TextField(filter.map { "Search in \($0.title)" } ?? "Shiurim, dafim, playlists", text: $query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.appSecondary) }
                        .accessibilityLabel("Clear text")
                }
            }
            .padding(.horizontal, 16).frame(height: 52)
            .contentShape(Capsule())
            // Anywhere on the bar, not just the text, opens the keyboard again.
            .onTapGesture { focused = true }
            .glass(in: Capsule())
            Button { focused = false; nav.showSearch = false } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 52, height: 52)
            }
            .foregroundStyle(.primary)
            .glass(in: Circle())
            .accessibilityLabel("Close search")
        }
        .padding(.horizontal, 14).padding(.bottom, 8)
    }

    private struct Tile: Identifiable { let id: String; let title: String; let color: Color; let symbol: String }
    private var tiles: [Tile] {
        [Tile(id: "daf", title: "Daf Yomi", color: .appBlueFill, symbol: "book"),
         Tile(id: "halacha", title: "Halacha", color: Color(hex: "#0F6B5C")!, symbol: "text.page"),
         Tile(id: "machshava", title: "Machshava & Mussar", color: Color(hex: "#4C3A8C")!, symbol: "lightbulb"),
         Tile(id: "yomtov", title: "Yomim Tovim", color: Color(hex: "#B4531A")!, symbol: "flame"),
         Tile(id: "gemara", title: "Gemara", color: Color(hex: "#1F5F8B")!, symbol: "books.vertical"),
         Tile(id: "speakers", title: "Speakers", color: Color(hex: "#475569")!, symbol: "mic")]
    }

    private var browse: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: wide ? 3 : 2), spacing: 12) {
            ForEach(tiles) { t in
                Button { narrow(to: t.id == "speakers" ? .speakers : .category(id: t.id, title: t.title)) } label: {
                    ZStack(alignment: .bottomLeading) {
                        t.color
                        Image(systemName: t.symbol).font(.system(size: 44, weight: .light))
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(12)
                        Text(t.title).font(.headline).foregroundStyle(.white).padding(14)
                    }
                    .frame(height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }

    private func narrow(to f: Filter) {
        withAnimation(.snappy) { filter = f }
    }

    /// "Showing: Halacha ✕" — tap the chip to go back to everything.
    private func chip(_ f: Filter) -> some View {
        HStack(spacing: 8) {
            Text("Showing").font(.subheadline).foregroundStyle(Color.appSecondary)
            Button { withAnimation(.snappy) { filter = nil } } label: {
                HStack(spacing: 6) {
                    Text(f.title).font(.subheadline.weight(.semibold))
                    Image(systemName: "xmark").font(.caption.weight(.bold))
                }
                .padding(.horizontal, 14).frame(height: 34)
                .background(Color.appBlueFill, in: Capsule()).foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(f.title) filter")
            .accessibilityHint("Removes the filter")
            Spacer()
        }
        .padding(.horizontal).padding(.bottom, 14)
    }

    /// The playlists and shiurim a filter allows, before the typed text is applied.
    private func scoped(_ all: [Episode]) -> (lists: [Series], shiurim: [Episode]) {
        switch filter {
        case nil:
            return (playlists.playlists, all)
        case .category(let id, _):
            let lists = playlists.playlists.filter { $0.category == id }
            return (lists, episodes(of: lists))
        case .topic(let t):
            let hits = TopicIndex.hits(t, in: playlists)
            var seen = Set<String>()
            let lists = hits.map(\.playlist).filter { seen.insert($0.id).inserted }
            return (lists, hits.map(\.episode))
        case .speaker(let sp):
            let lists = playlists.playlists.filter(sp.owns)
            return (lists, episodes(of: lists))
        case .speakers:
            return ([], [])
        }
    }

    private func episodes(of lists: [Series]) -> [Episode] {
        var seen = Set<String>()
        return lists.flatMap(\.episodes).filter { seen.insert($0.id).inserted }.sorted { Shiurim.when($0) > Shiurim.when($1) }
    }

    /// Ignores capitals, accents and the kind of apostrophe ("V’Sein" finds "V'Sein").
    private func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
    }

    /// Every typed word is in the text, in any order.
    private func matches(_ text: String, _ q: String) -> Bool {
        let text = fold(text)
        return fold(q).split(separator: " ").allSatisfy { text.contains($0) }
    }

    /// Shiurim whose description has every typed word in one line or numbered point, with
    /// that line. Leaves out those already found by title.
    private func mentioned(_ q: String, in all: [Episode], besides found: [Episode]) -> [(episode: Episode, line: String)] {
        guard q.count >= 3 else { return [] }
        let words = fold(q).split(separator: " ")
        let skip = Set(found.map(\.id))
        // Playlist copies may not carry the description yet; the feed's do.
        var live: [String: String] = [:]
        for ep in feed.podcast?.episodes ?? [] { live[ep.id] = ep.summary }
        return all.compactMap { ep in
            guard !skip.contains(ep.id) else { return nil }
            var full = ep
            if full.summary.isEmpty { full.summary = live[ep.id] ?? "" }
            let line = full.noteLines.first { line in
                let text = fold(line)
                return words.allSatisfy { text.contains($0) }
            }
            return line.map { (ep, $0) }
        }
    }

    @ViewBuilder private var results: some View {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let base = scoped(filter == nil ? Shiurim.all(feed: feed, playlists: playlists) : [])
        let lists = q.isEmpty ? base.lists : base.lists.filter { matches($0.name, q) }
        let shiurim = q.isEmpty ? base.shiurim : base.shiurim.filter { matches($0.title, q) }
        let mentions = scope == .playlists ? [] : mentioned(q, in: base.shiurim, besides: shiurim)
        // Topics only when searching everything; a filter already picked the subject.
        let topics = filter != nil ? [] : TopicIndex.ranked(in: playlists).filter { $0.name.lowercased().contains(q) }
        let speakers = filter == .speakers ? Speaker.all.filter { q.isEmpty || $0.name.lowercased().contains(q) } : []
        if !speakers.isEmpty {
            Text("SPEAKERS").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal)
            ForEach(speakers) { sp in
                Button { narrow(to: .speaker(sp)) } label: {
                    HStack(spacing: 12) {
                        CachedImage(url: sp.photo) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.2) }
                            .frame(width: 44, height: 44).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sp.name).font(.headline)
                            Text("\(playlists.playlists.filter(sp.owns).count) playlists").font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "line.3.horizontal.decrease").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        if case .speaker(let sp) = filter {
            NavigationLink(value: sp) {
                Label("About \(sp.name)", systemImage: "person.crop.circle")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.appBlue)
            }
            .padding(.horizontal).padding(.bottom, 10)
        }
        if scope != .shiurim && !topics.isEmpty {
            Text("TOPICS").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal)
            ForEach(topics) { t in
                Button { narrow(to: .topic(t)) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.name).font(.headline)
                            Text("Topic · \(TopicIndex.count(t, in: playlists).formatted()) shiurim").font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "line.3.horizontal.decrease").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)
        }
        if scope != .shiurim && !lists.isEmpty {
            Text("PLAYLISTS · \(lists.count)").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal)
            ForEach(lists.prefix(filter == nil ? 12 : 60)) { s in
                NavigationLink(value: s) {
                    HStack(spacing: 12) {
                        PlaylistTile(series: s, size: 48)
                        VStack(alignment: .leading) {
                            Text(s.name).font(.headline).lineLimit(2)
                            Text(s.subtitle).font(.caption).foregroundStyle(Color.appSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.appSecondary)
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        if scope != .playlists && !shiurim.isEmpty {
            Text("SHIURIM · \(shiurim.count.formatted())").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal).padding(.top, 14)
            ForEach(shiurim.prefix(40)) { EpisodeRow(episode: $0).padding(.horizontal) }
        }
        if !mentions.isEmpty {
            Text("IN DESCRIPTIONS · \(mentions.count.formatted())").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary).padding(.horizontal).padding(.top, 14)
            ForEach(mentions.prefix(40), id: \.episode.id) { hit in
                VStack(alignment: .leading, spacing: 2) {
                    EpisodeRow(episode: hit.episode)
                    Text(hit.line).font(.subheadline).foregroundStyle(Color.appSecondary).lineLimit(3)
                        .padding(.leading, 68).padding(.bottom, 8)
                }
                .padding(.horizontal)
            }
        }
        if lists.isEmpty && shiurim.isEmpty && mentions.isEmpty && topics.isEmpty && speakers.isEmpty {
            ContentUnavailableView.search(text: query).padding(.top, 40)
        }
    }
}
