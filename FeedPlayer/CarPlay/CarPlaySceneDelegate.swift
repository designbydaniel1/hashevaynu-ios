import CarPlay
import Observation
import UIKit

/// The app on a car's screen. CarPlay draws Apple's own list and Now Playing
/// screens; this fills them with the same shiurim the phone shows.
///
/// Tabs: Shiurim (continue listening, latest), Daf Yomi (today's daf, masechtos),
/// Playlists, Saved. Choosing a shiur plays it and opens Now Playing.
/// Donate, More and announcements stay on the phone.
@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interface: CPInterfaceController?
    private let shiurimTab = CPListTemplate(title: "Shiurim", sections: [])
    private let dafTab = CPListTemplate(title: "Daf Yomi", sections: [])
    private let playlistsTab = CPListTemplate(title: "Playlists", sections: [])
    private let savedTab = CPListTemplate(title: "Saved", sections: [])
    private var images: [URL: UIImage] = [:]
    private var loading: [URL: [(UIImage) -> Void]] = [:]
    private var reloadPending = false

    private var player: AudioPlayer { AppServices.player }
    private var library: Library { AppServices.library }
    private var feed: FeedStore { AppServices.feed }
    private var playlists: PlaylistStore { AppServices.playlists }

    // MARK: Connect

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController) {
        interface = interfaceController
        setUpTab(shiurimTab, symbol: "headphones")
        setUpTab(dafTab, symbol: "book.pages")
        setUpTab(playlistsTab, symbol: "square.stack")
        setUpTab(savedTab, symbol: "bookmark")
        savedTab.emptyViewTitleVariants = ["No saved shiurim"]
        savedTab.emptyViewSubtitleVariants = ["Shiurim you save on your phone show here."]

        let tabs = CPTabBarTemplate(templates: [shiurimTab, dafTab, playlistsTab, savedTab])
        interfaceController.setRootTemplate(tabs, animated: false, completion: nil)
        setUpNowPlaying()
        reload()
        watchForChanges()

        // The car can start the app before the phone screen ever opens, so load fresh data here too.
        Task {
            async let a: Void = feed.refresh()
            async let b: Void = playlists.refresh()
            _ = await (a, b)
        }
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        interface = nil
    }

    private func setUpTab(_ tab: CPListTemplate, symbol: String) {
        tab.tabTitle = tab.title
        tab.tabImage = UIImage(systemName: symbol)
    }

    // MARK: Now Playing

    private static let rates: [Float] = [1, 1.25, 1.5, 1.75, 2, 0.75]

    private func setUpNowPlaying() {
        speedButton = CPNowPlayingPlaybackRateButton { [weak self] _ in
            guard let self else { return }
            let rates = Self.rates
            let i = rates.firstIndex(of: self.player.rate) ?? 0
            self.player.rate = rates[(i + 1) % rates.count]
        }
        updateNowPlayingButtons()
    }

    private var speedButton: CPNowPlayingPlaybackRateButton?

    /// The Save button can't change its picture, so it is made again when Saved changes.
    private func updateNowPlayingButtons() {
        guard let speedButton else { return }
        let saved = player.current.map { library.isSaved($0) } ?? false
        let save = CPNowPlayingImageButton(image: UIImage(systemName: saved ? "bookmark.fill" : "bookmark") ?? UIImage()) { [weak self] _ in
            guard let self, let ep = self.player.current else { return }
            self.library.toggleSaved(ep)
            self.updateNowPlayingButtons()
        }
        CPNowPlayingTemplate.shared.updateNowPlayingButtons([speedButton, save])
    }

    private func play(_ ep: Episode, from source: PlaySource = .feed) {
        player.play(ep, from: source)
        updateNowPlayingButtons()
        showNowPlaying()
    }

    private func showNowPlaying() {
        guard let interface, interface.topTemplate !== CPNowPlayingTemplate.shared else { return }
        interface.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
    }

    // MARK: Keep the lists current

    /// Rebuilds the lists when new shiurim arrive, something is saved, or another shiur starts.
    private func watchForChanges() {
        withObservationTracking {
            _ = feed.podcast?.episodes.count
            _ = playlists.playlists.count
            _ = library.saved.count
            _ = player.current?.id
            _ = player.isPlaying
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.interface != nil else { return }
                self.scheduleReload()
                self.watchForChanges()
            }
        }
    }

    private func scheduleReload() {
        guard !reloadPending else { return }
        reloadPending = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            reloadPending = false
            reload()
            updateNowPlayingButtons()
        }
    }

    private func reload() {
        shiurimTab.updateSections(shiurimSections())
        dafTab.updateSections(dafSections())
        playlistsTab.updateSections(playlistSections())
        savedTab.updateSections([CPListSection(items: library.saved.prefix(maxItems).map { row($0) })])
    }

    private var maxItems: Int { min(CPListTemplate.maximumItemCount, 60) }

    // MARK: Tabs

    private func shiurimSections() -> [CPListSection] {
        var sections: [CPListSection] = []
        let started = Array(Shiurim.all(feed: feed, playlists: playlists)
            .filter { (library.progress(for: $0) ?? 0) > 0 && (library.progress(for: $0) ?? 0) < 1 }
            .prefix(6))
        if !started.isEmpty {
            let placeholder = Self.placeholder
            let rowItem = CPListImageRowItem(text: "Continue listening",
                                             images: started.map { _ in placeholder })
            rowItem.listImageRowHandler = { [weak self] _, index, completion in
                if started.indices.contains(index) { self?.play(started[index]) }
                completion()
            }
            rowItem.handler = { [weak self] _, completion in
                if let first = started.first { self?.play(first) }
                completion()
            }
            var loaded = started.map { _ in placeholder }
            for (i, ep) in started.enumerated() {
                image(for: ep.imageURL) { img in
                    loaded[i] = img
                    rowItem.update(loaded)
                }
            }
            sections.append(CPListSection(items: [rowItem]))
        }
        let recent = Shiurim.recent(feed: feed, playlists: playlists)
        let latest = recent.isEmpty ? Shiurim.all(feed: feed, playlists: playlists) : recent
        sections.append(CPListSection(items: latest.prefix(maxItems).map { row($0) }, header: "Latest shiurim", sectionIndexTitle: nil))
        return sections
    }

    private func dafSections() -> [CPListSection] {
        let masechtos = playlists.playlists.filter { $0.category == "daf" }
        var sections: [CPListSection] = []
        if let today = masechtos.first?.episodes.max(by: { Shiurim.when($0) < Shiurim.when($1) }) {
            let item = row(today, from: .playlist)
            item.setText("Today’s Daf: " + today.title.replacingOccurrences(of: " (Daf Yomi)", with: ""))
            sections.append(CPListSection(items: [item]))
        }
        let rows = masechtos.prefix(maxItems).map { m in
            let item = CPListItem(text: m.shortName.isEmpty ? m.name : m.shortName, detailText: m.subtitle,
                                  image: Self.placeholder, accessoryImage: nil, accessoryType: .disclosureIndicator)
            image(for: m.artworkURL) { item.setImage($0) }
            item.handler = { [weak self] _, completion in
                self?.open(m, newestFirst: true)
                completion()
            }
            return item
        }
        sections.append(CPListSection(items: Array(rows), header: "Masechtos", sectionIndexTitle: nil))
        return sections
    }

    private func playlistSections() -> [CPListSection] {
        var budget = maxItems
        var sections: [CPListSection] = []
        for section in playlists.sections where section.id != "daf" {
            guard budget > 0, sections.count < CPListTemplate.maximumSectionCount else { break }
            let items = section.playlists.prefix(budget).map { p in
                let item = CPListItem(text: p.shortName.isEmpty ? p.name : p.shortName, detailText: p.subtitle,
                                      image: Self.placeholder, accessoryImage: nil, accessoryType: .disclosureIndicator)
                image(for: p.artworkURL) { item.setImage($0) }
                item.handler = { [weak self] _, completion in
                    self?.open(p, newestFirst: true)
                    completion()
                }
                return item
            }
            budget -= items.count
            sections.append(CPListSection(items: Array(items), header: section.title, sectionIndexTitle: nil))
        }
        return sections
    }

    /// One playlist or masechta, as its own list.
    private func open(_ series: Series, newestFirst: Bool) {
        let eps = newestFirst ? series.episodes.sorted { Shiurim.when($0) > Shiurim.when($1) } : series.episodes
        let list = CPListTemplate(title: series.shortName.isEmpty ? series.name : series.shortName,
                                  sections: [CPListSection(items: eps.prefix(maxItems).map { row($0, from: .series(series.id)) })])
        interface?.pushTemplate(list, animated: true, completion: nil)
    }

    // MARK: Rows

    private func row(_ ep: Episode, from source: PlaySource = .feed) -> CPListItem {
        let item = CPListItem(text: ep.title, detailText: Shiurim.meta(ep), image: Self.placeholder)
        item.playbackProgress = CGFloat(library.progress(for: ep) ?? 0)
        item.isPlaying = player.current?.id == ep.id && player.isPlaying
        item.playingIndicatorLocation = .trailing
        image(for: ep.imageURL) { item.setImage($0) }
        item.handler = { [weak self] _, completion in
            self?.play(ep, from: source)
            completion()
        }
        return item
    }

    // MARK: Artwork

    private static let placeholder: UIImage = {
        let config = UIImage.SymbolConfiguration(pointSize: 28, weight: .regular)
        return UIImage(systemName: "music.note", withConfiguration: config) ?? UIImage()
    }()

    /// Loads a cover once, sized for CarPlay, and hands it to everyone waiting for it.
    private func image(for url: URL?, apply: @escaping (UIImage) -> Void) {
        guard let url else { return }
        if let cached = images[url] { apply(cached); return }
        if loading[url] != nil { loading[url]?.append(apply); return }
        loading[url] = [apply]
        Task {
            var result: UIImage?
            if let (data, _) = try? await URLSession.shared.data(from: url), let img = UIImage(data: data) {
                let size = CPListItem.maximumImageSize
                let scale = max(size.width, size.height) * 3
                result = img.preparingThumbnail(of: CGSize(width: scale, height: scale)) ?? img
            }
            let waiting = loading[url] ?? []
            loading[url] = nil
            guard let result else { return }
            images[url] = result
            waiting.forEach { $0(result) }
        }
    }
}
