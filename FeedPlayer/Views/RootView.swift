import SwiftUI

struct RootView: View {
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AnnouncementStore.self) private var announcements
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(\.scenePhase) private var scenePhase
    @State private var nav = AppNavigation()
    @State private var wasInBackground = false
    /// "system", "light" or "dark", set by the Dark mode switch on the More tab.
    @AppStorage("theme") private var theme = "system"

    var body: some View {
        @Bindable var nav = nav
        TabView(selection: $nav.tab) {
            HomeView()
                .tabItem { Label("Shiurim", systemImage: "waveform") }
                .tag(AppNavigation.Tab.shiurim)
            DafView()
                .tabItem { Label("Daf", systemImage: "book") }
                .tag(AppNavigation.Tab.daf)
            SeriesListView()
                .tabItem { Label("Series", systemImage: "square.stack") }
                .tag(AppNavigation.Tab.series)
            SavedView()
                .tabItem { Label("Saved", systemImage: "bookmark") }
                .tag(AppNavigation.Tab.saved)
            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis.circle") }
                .tag(AppNavigation.Tab.more)
        }
        .tint(Color.appBlue)
        .modifier(GlassTabBar(showPlayer: $nav.showPlayer))
        // The player is a native bottom sheet: swipe down or tap the chevron to minimize.
        // You land back exactly where you were.
        .sheet(isPresented: $nav.showPlayer) { PlayerView() }
        .sheet(item: $nav.openAnnouncement) { AnnouncementDetailView(announcement: $0) }
        .fullScreenCover(isPresented: $nav.showSearch) { SearchView() }
        .environment(nav)
        .overlay { ToastOverlay() }
        .preferredColorScheme(theme == "dark" ? .dark : theme == "light" ? .light : nil)
        .task {
            async let a: Void = feed.refresh()
            async let b: Void = playlists.refresh()
            _ = await (a, b)
            syncAutoDownload()
        }
        // Check for a new shiur when the app comes back to the front.
        // iOS goes background -> inactive -> active, so remember the trip to the background.
        .onChange(of: scenePhase) { _, new in
            if new == .background { wasInBackground = true }
            guard new == .active, wasInBackground else { return }
            wasInBackground = false
            Task {
                async let a: Void = feed.refresh()
                async let b: Void = playlists.refresh()
                _ = await (a, b)
                syncAutoDownload()
            }
        }
        // A pull-to-refresh that finds a new shiur downloads it too.
        .onChange(of: Shiurim.all(feed: feed, playlists: playlists).first?.id) { syncAutoDownload() }
        .onChange(of: downloads.autoEnabled) { syncAutoDownload() }
        .task { await announcements.refresh() }
        // Screenshot mode for the build job: `-startTab daf`, `-demoPlayer YES`, `-demoSearch YES`.
        .task {
            let d = UserDefaults.standard
            switch d.string(forKey: "startTab") {
            case "daf": nav.tab = .daf
            case "series": nav.tab = .series
            case "saved": nav.tab = .saved
            case "more": nav.tab = .more
            default: break
            }
            if d.bool(forKey: "demoSearch") { nav.showSearch = true }
            // Screenshot mode: a little listening history so Continue listening, Saved and the map have content.
            if d.bool(forKey: "demoSeed") {
                try? await Task.sleep(for: .seconds(3))
                let recent = Shiurim.recent(feed: feed, playlists: playlists)
                let notDaf = recent.filter { !$0.title.localizedCaseInsensitiveContains("daf yomi") }
                for ep in notDaf.prefix(2) where !library.isSaved(ep) { library.toggleSaved(ep) }
                for ep in notDaf.dropFirst(2).prefix(3) { library.setPosition((ep.duration ?? 1200) * 0.4, for: ep) }
                if let daf = playlists.playlists.first(where: { $0.category == "daf" }) {
                    // Earlier dafim learned, the newest one left for today.
                    for ep in daf.episodes.dropFirst(2).prefix(6) { library.markFinished(ep) }
                }
            }
            if d.bool(forKey: "demoMap") { try? await Task.sleep(for: .seconds(3)); nav.demoMap = true }
            if d.bool(forKey: "demoSpeaker") { try? await Task.sleep(for: .seconds(3)); nav.demoSpeaker = true }
            if d.bool(forKey: "demoTopic") { try? await Task.sleep(for: .seconds(3)); nav.demoTopic = true }
            if d.bool(forKey: "demoPlayer") {
                try? await Task.sleep(for: .seconds(4))
                if let ep = Shiurim.recent(feed: feed, playlists: playlists).first { player.play(ep); nav.showPlayer = true }
            }
        }
        .task {
            NewShiurNotifier.schedule()
            // Ask once, a moment after the first launch, with the standard iOS prompt.
            guard !NewShiurNotifier.hasAsked else { return }
            try? await Task.sleep(for: .seconds(3))
            await NewShiurNotifier.requestPermission()
        }
    }

    /// Keep the newest shiur downloaded; older auto-downloads leave once two newer ones are out.
    private func syncAutoDownload() {
        downloads.syncAuto(with: Shiurim.all(feed: feed, playlists: playlists), playing: player.current)
    }
}

/// On iOS 26 the tab bar is Liquid Glass and the mini player rides in its
/// bottom accessory slot (only while something is playing).
private struct GlassTabBar: ViewModifier {
    @Environment(AudioPlayer.self) private var player
    @Binding var showPlayer: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: player.current != nil) { accessory }
        } else if #available(iOS 26, *) {
            content.tabViewBottomAccessory { accessory }
        } else {
            content
        }
    }

    private var accessory: some View {
        MiniPlayerView(style: .accessory)
            .contentShape(Rectangle())
            .onTapGesture { showPlayer = true }
    }
}

/// The off-white background on each tab, the search button at the top right,
/// plus (before iOS 26) a floating glass mini player above the tab bar.
struct MiniPlayerHost: ViewModifier {
    @Environment(AudioPlayer.self) private var player
    @Environment(AppNavigation.self) private var nav

    func body(content: Content) -> some View {
        let base = content
            .appBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { nav.showSearch = true } label: { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Search")
                }
            }
        if #available(iOS 26, *) {
            base
        } else {
            base.safeAreaInset(edge: .bottom) {
                ZStack {
                    if player.current != nil {
                        MiniPlayerView()
                            .onTapGesture { nav.showPlayer = true }
                            .transition(.toast)
                    }
                }
                .motion(Motion.toastOpen, value: player.current != nil)
            }
        }
    }
}

extension View {
    func withMiniPlayer() -> some View { modifier(MiniPlayerHost()) }
}
