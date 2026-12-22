import SwiftUI
import UIKit

/// Pull to refresh with the Hashevaynu mark instead of the standard spinner, and
/// "Updated 5:42 AM" above it. Every tab refreshes the whole app (RefreshCenter).
///
/// Use both: `.appRefreshable()` on the tab's scroll view or list, and
/// `.refreshHeader()` on its NavigationStack. The mark sits where iOS draws its spinner,
/// between the top bar and the large title, which moves down as the screen is pulled.
extension View {
    func appRefreshable() -> some View { modifier(AppRefreshable()) }
    func refreshHeader() -> some View { modifier(RefreshHeaderHost()) }
}

enum RefreshStyle {
    /// Hides the standard spinner everywhere (the mark replaces it). Call once at launch.
    @MainActor static func hideSystemSpinner() {
        UIRefreshControl.appearance().tintColor = .clear
    }
}

/// How far this tab is pulled down, and whether its refresh is running.
@MainActor @Observable
final class PullState {
    var pull: CGFloat = 0
    var refreshing = false
    /// A finger is on the screen, scrolling (iOS 18 and later).
    @ObservationIgnored var touching = false
}

private struct PullStateKey: EnvironmentKey {
    static let defaultValue: PullState? = nil
}

extension EnvironmentValues {
    fileprivate var pullState: PullState? {
        get { self[PullStateKey.self] }
        set { self[PullStateKey.self] = newValue }
    }
}

private struct AppRefreshable: ViewModifier {
    @Environment(\.pullState) private var state

    func body(content: Content) -> some View {
        content
            .modifier(PullReader(state: state))
            .refreshable {
                // The download carries on in the background and the screen closes soon after:
                // waiting for it here kept the page pulled open on a slow connection.
                // The mark spins briefly so the pull registered.
                state?.refreshing = true
                defer { state?.refreshing = false }
                Task { await RefreshCenter.shared.refreshAll() }
                try? await Task.sleep(for: .milliseconds(450))
                // Closing while the finger still holds the page down (a long pull) leaves it
                // stuck open, so wait for the finger to lift. Gives up after 10 seconds in
                // case the lift is never reported.
                for _ in 0..<200 where state?.touching == true && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
    }
}

/// Reads the pull distance and whether a finger is down (iOS 18 and later).
/// On iOS 17 the mark shows once the refresh starts.
private struct PullReader: ViewModifier {
    let state: PullState?

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { g in
                -(g.contentOffset.y + g.contentInsets.top)
            } action: { _, pull in
                let value = max(0, pull)
                if state?.pull != value { state?.pull = value }
            }
            .onScrollPhaseChange { _, phase in
                state?.touching = phase == .tracking || phase == .interacting
            }
        } else {
            content
        }
    }
}

private struct RefreshHeaderHost: ViewModifier {
    @State private var state = PullState()

    func body(content: Content) -> some View {
        content
            .environment(\.pullState, state)
            .overlay(alignment: .top) {
                RefreshIndicator(pull: state.pull, refreshing: state.refreshing)
                    // Just under the top bar, where the standard spinner would be.
                    .padding(.top, 50)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

struct RefreshIndicator: View {
    let pull: CGFloat
    let refreshing: Bool
    private var center: RefreshCenter { RefreshCenter.shared }

    var body: some View {
        // Fades in as the screen is pulled, turning with the finger; spins while loading.
        let shown = refreshing ? 1 : min(1, max(0, (pull - 12) / 44))
        VStack(spacing: 4) {
            if let text = center.updatedText {
                Text(text).font(.caption2.weight(.medium)).foregroundStyle(Color.appSecondary)
                    .lineLimit(1)
            }
            TimelineView(.animation(paused: !refreshing)) { context in
                let spin = refreshing ? context.date.timeIntervalSinceReferenceDate * 300 : 0
                Image("RefreshMark")
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: 26, height: 26)
                    .foregroundStyle(Color.appBlue)
                    .rotationEffect(.degrees(spin + Double(pull) * 3))
            }
        }
        .opacity(shown)
        .scaleEffect(0.7 + 0.3 * shown)
        .animation(.easeOut(duration: 0.2), value: refreshing)
    }
}
