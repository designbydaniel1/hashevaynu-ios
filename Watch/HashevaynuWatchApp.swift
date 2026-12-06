import SwiftUI

@main
struct HashevaynuWatchApp: App {
    @State private var store: WatchStore
    @State private var player: WatchPlayer

    init() {
        let store = WatchStore()
        _store = State(initialValue: store)
        _player = State(initialValue: WatchPlayer(store: store))
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(store)
                .environment(player)
        }
    }
}
