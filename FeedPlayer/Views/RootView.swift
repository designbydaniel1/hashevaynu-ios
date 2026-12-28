import SwiftUI
import UIKit

struct RootView: View {
    @Environment(FeedStore.self) private var feed
    @Environment(PlaylistStore.self) private var playlists
    @Environment(AnnouncementStore.self) private var announcements
    @Environment(AudioPlayer.self) private var player
    @Environment(Library.self) private var library
    @State private var nav = AppNavigation()
    @State private var push = PushService.shared
    /// "system", "light" or "dark", set by the Dark mode switch on the More tab.
    @AppStorage("theme") private var theme = "system"
    @Environment(\.scenePhase) private var scenePhase

    private var scheme: ColorScheme? { theme == "dark" ? .dark : theme == "light" ? .light : nil }

    private func applyTheme() {
        let style: UIUserInterfaceStyle = theme == "dark" ? .dark : theme == "light" ? .light : .unspecified
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
                // Behind everything: never the system's pure black or white.
                window.backgroundColor = .appBackground
            }
        }
    }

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
        .providesWidthClass()
        .modifier(GlassTabBar(showPlayer: $nav.showPlayer))
        // The player is a native bottom sheet: swipe down or tap the chevron to minimize.
        // You land back exactly where you were.
        .sheet(isPresented: $nav.showPlayer) { PlayerView().modifier(LargePlayerSheet()).preferredColorScheme(scheme) }
        .sheet(item: $nav.openAnnouncement) { AnnouncementDetailView(announcement: $0).preferredColorScheme(scheme) }
        // Search fades in over everything (and out again), instead of sliding up as a sheet.
        .overlay {
            if nav.showSearch {
                SearchView().providesWidthClass()
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: nav.showSearch)
        .environment(nav)
        .overlay { ToastOverlay() }
        .preferredColorScheme(scheme)
        // The Dark mode switch also sets the window itself. preferredColorScheme alone
        // can leave the player sheet half in the old mode (white text on the light page
        // after switching back and forth), because the sheet's own colours follow the window.
        .onAppear {
            applyTheme()
            nav.restore(hasShiur: player.current != nil)
        }
        .onChange(of: theme) { applyTheme() }
        // Fresh data on launch, and each time the app comes back to the front.
        .task { await RefreshCenter.shared.refreshAll() }
        .task { player.preload() }
        .onChange(of: scenePhase) { old, phase in
            // Leaving the screen (or being swiped away): keep the place in the shiur and the app.
            if phase != .active {
                player.savePosition()
                nav.save()
            }
            if phase == .active && old == .background { Task { await RefreshCenter.shared.refreshAll() } }
        }
        // Screenshot mode for the build job: `-startTab daf`, `-demoPlayer YES`, `-demoSearch YES`.
        .task {
            let d = UserDefaults.standard
            // Screenshot mode: `-landscape YES` turns the app sideways for the landscape shots.
            if d.bool(forKey: "landscape"),
               let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
            }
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
            if d.bool(forKey: "demoSpeaker") { try? await Task.sleep(for: .seconds(3)); nav.seriesPath.append(Speaker.avi) }
            if d.bool(forKey: "demoTopic") { try? await Task.sleep(for: .seconds(3)); nav.seriesPath.append(Topic.all[1]) }
            // `-demoSeries "Parsha And Machshava"` opens that playlist's page (`YES`: the first featured one).
            if let name = d.string(forKey: "demoSeries") {
                try? await Task.sleep(for: .seconds(3))
                let lists = playlists.playlists.filter { $0.category != "daf" }
                if let s = lists.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
                    ?? lists.pinnedThenNewest().first {
                    nav.seriesPath.append(s)
                }
            }
            // `-demoSection YES` opens the first section's See all page.
            if d.bool(forKey: "demoSection") {
                try? await Task.sleep(for: .seconds(3))
                if let sec = playlists.sections.first(where: { $0.id != "daf" }) {
                    nav.seriesPath.append(SeriesSection(title: sec.title, items: sec.playlists))
                }
            }
            // `-demoMore donate` or `-demoMore notifications` opens that page on the More tab.
            switch d.string(forKey: "demoMore") {
            case "donate": nav.morePath = [.donate]
            case "notifications": nav.morePath = [.notifications]
            case "disclosures": nav.morePath = [.disclosures]
            default: break
            }
            if d.bool(forKey: "demoPlayer") {
                try? await Task.sleep(for: .seconds(4))
                // `-demoPlaylist Purim` plays the newest shiur in that playlist instead of the newest overall.
                let pick = d.string(forKey: "demoPlaylist").flatMap { name in
                    playlists.playlists.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?
                        .episodes.max { Shiurim.when($0) < Shiurim.when($1) }
                } ?? Shiurim.recent(feed: feed, playlists: playlists).first
                // `-demoDaf YES` plays today's daf, whose text the player then shows.
                let daf = d.bool(forKey: "demoDaf") || d.bool(forKey: "demoVideo") ? Shiurim.latestDaf(feed: feed, playlists: playlists) : nil
                if let ep = daf ?? pick { player.play(ep); nav.showPlayer = true }
            }
        }
        // Widgets open hashevaynu://daf/<track id> (today's daf) and hashevaynu://play/<SoundCloud track id>.
        .onOpenURL { url in Task { await open(url) } }
        // A tapped push notification (see PushService and DeepLink).
        .onChange(of: push.pending) { _, link in
            guard let link else { return }
            push.pending = nil
            Task { await open(link) }
        }
        .task {
            if let link = push.pending { push.pending = nil; await open(link) }
        }
        .task {
            NewShiurNotifier.schedule()
            // Ask once, a moment after the first launch, with the standard iOS prompt.
            guard !NewShiurNotifier.hasAsked else { return }
            try? await Task.sleep(for: .seconds(3))
            await PushService.requestPermission()
        }
    }
}

extension RootView {
    /// Opens a link from a widget or a push notification. If the shiur or playlist
    /// isn't in the downloaded data yet, refreshes once and tries again.
    func open(_ url: URL) async {
        guard let target = DeepLink(url) else { return }
        var found = resolve(target)
        // Not in the app's data yet (a widget can know a new shiur first), or a daf link
        // without an id that only found an older daf: load the newest data and look again.
        if target.needsData, found == nil || isOldDaf(target, found) {
            await RefreshCenter.shared.refreshAll()
            found = resolve(target) ?? found
        }
        if found == nil, case .todayDaf = target {
            // The widget's daf isn't anywhere the app can see: the newest daf it has.
            found = Shiurim.latestDaf(feed: feed, playlists: playlists).map(Resolved.episode)
        }
        switch (target, found) {
        case (.home, _):
            nav.tab = .shiurim
        case (.donate, _):
            nav.openDonate()
        case (_, .episode(let ep)?):
            // A daf carries on through the masechta; anything else through the feed.
            player.play(ep, from: Shiurim.isDaf(ep, playlists: playlists) ? .playlist : .feed)
            nav.showPlayer = true
        case (_, .playlist(let s)?):
            nav.openPlaylist(s)
        case (.web(let page), _), (.soundcloud(let page), .none):
            // A web page, or a SoundCloud page that isn't in the app's playlists.
            _ = await UIApplication.shared.open(page)
        default:
            break   // a shiur that isn't found: the app is open, that's all
        }
    }

    /// A plain hashevaynu://daf link that found a daf from before today: there may be a newer one.
    private func isOldDaf(_ target: DeepLink, _ found: Resolved?) -> Bool {
        guard case .todayDaf(nil) = target, case .episode(let ep)? = found else { return false }
        return !Calendar.current.isDateInToday(Shiurim.when(ep))
    }

    private enum Resolved { case episode(Episode), playlist(Series) }

    private func resolve(_ target: DeepLink) -> Resolved? {
        let all = Shiurim.all(feed: feed, playlists: playlists)
        switch target {
        case .todayDaf(let id?):
            // The exact daf the widget showed.
            return (all.first { $0.id == "tag:soundcloud,2010:tracks/\(id)" }).map(Resolved.episode)
        case .todayDaf(nil):
            return Shiurim.latestDaf(feed: feed, playlists: playlists).map(Resolved.episode)
        case .track(let id):
            return all.first { $0.id == "tag:soundcloud,2010:tracks/\(id)" }.map(Resolved.episode)
        case .playlist(let key):
            return playlists.playlists.first { $0.playlistID == key || $0.name.caseInsensitiveCompare(key) == .orderedSame }
                .map(Resolved.playlist)
        case .soundcloud(let page):
            let key = DeepLink.pageKey(page)
            if let s = playlists.playlists.first(where: { $0.link.map(DeepLink.pageKey) == key }) { return .playlist(s) }
            if let ep = all.first(where: { $0.link.map(DeepLink.pageKey) == key }) { return .episode(ep) }
            return nil
        default:
            return nil
        }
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
        MiniPlayerView(style: .accessory, onOpen: { showPlayer = true })
            .contentShape(Rectangle())
            .onTapGesture { showPlayer = true }
    }
}

/// The off-white background on each tab, the search button at the top right,
/// plus (before iOS 26) a floating glass mini player above the tab bar.
struct MiniPlayerHost: ViewModifier {
    @Environment(AudioPlayer.self) private var player
    @Environment(AppNavigation.self) private var nav
    @Environment(\.backToSearch) private var backToSearch

    func body(content: Content) -> some View {
        let base = content
            .appBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // Inside search (a playlist opened from the results), it goes back to search.
                    Button {
                        if let backToSearch { backToSearch() } else { nav.showSearch = true }
                    } label: { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Search")
                }
            }
        if #available(iOS 26, *) {
            base
        } else {
            base.safeAreaInset(edge: .bottom) {
                ZStack {
                    if player.current != nil {
                        MiniPlayerView(onOpen: { nav.showPlayer = true })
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

private struct BackToSearchKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

extension EnvironmentValues {
    /// Set by Search for the pages opened from its results: the search button there
    /// returns to the search field instead of opening search again (it is already open).
    var backToSearch: (@MainActor () -> Void)? {
        get { self[BackToSearchKey.self] }
        set { self[BackToSearchKey.self] = newValue }
    }
}

/// On iPad (iOS 18+) the player opens as a large page sheet, wide enough in
/// landscape for the side-by-side layout. iPhone keeps the normal sheet.
private struct LargePlayerSheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.presentationSizing(.page)
        } else {
            content
        }
    }
}
