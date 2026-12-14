import AppIntents

/// The play button on the Hashevaynu widgets. As an audio intent it runs inside
/// the app, so the shiur starts playing without opening the app.
/// This file is built into the app and the widget extension.
struct PlayShiurIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play shiur"
    static var description = IntentDescription("Plays a Hashevaynu shiur.")

    /// The SoundCloud track id.
    @Parameter(title: "Shiur") var trackID: String

    init() {}
    init(trackID: String) { self.trackID = trackID }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if MAIN_APP
        let id = "tag:soundcloud,2010:tracks/\(trackID)"
        let player = AppServices.player
        func find() -> Episode? {
            Shiurim.all(feed: AppServices.feed, playlists: AppServices.playlists).first { $0.id == id }
        }
        // A daf carries on through its masechta, as it does in the app.
        func start(_ ep: Episode) {
            player.play(ep, from: Shiurim.isDaf(ep, playlists: AppServices.playlists) ? .playlist : .feed)
        }
        if player.current?.id == id {
            player.togglePlayPause()
        } else if let ep = find() {
            start(ep)
        } else {
            // The widget can know a new shiur before the app does: load the feed, then play.
            await RefreshCenter.shared.refreshAll()
            if let ep = find() { start(ep) }
        }
        #endif
        return .result()
    }
}
