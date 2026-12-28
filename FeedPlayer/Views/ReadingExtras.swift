import SwiftUI
import UIKit

extension View {
    /// Pinch to make the reading text larger or smaller; the lines re-wrap.
    func pinchesTextSize() -> some View { modifier(PinchTextSize()) }
    /// The same two changes for VoiceOver.
    func textSizeActions() -> some View { modifier(TextSizeActions()) }
    /// "Pinch to zoom", for a few seconds or until the screen is touched.
    func pinchTip() -> some View { modifier(PinchTip()) }
    func keepsScreenAwake() -> some View { modifier(ScreenAwake()) }
}

private struct PinchTextSize: ViewModifier {
    @AppStorage("daf.textSize") private var size = 2
    /// The size when the pinch began.
    @State private var start: Int?

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    let from = start ?? size
                    start = from
                    // One size for each quarter larger or smaller.
                    let steps = Int(log(max(value.magnification, 0.1)) / log(1.25))
                    let new = min(max(from + steps, 0), DafTextView.sizes.count - 1)
                    if new != size { size = new }
                }
                .onEnded { _ in start = nil }
        )
    }
}

private struct TextSizeActions: ViewModifier {
    @AppStorage("daf.textSize") private var size = 2

    func body(content: Content) -> some View {
        content
            .accessibilityAction(named: "Larger text") { size = min(size + 1, DafTextView.sizes.count - 1) }
            .accessibilityAction(named: "Smaller text") { size = max(size - 1, 0) }
    }
}

private struct PinchTip: ViewModifier {
    @State private var showing = true

    func body(content: Content) -> some View {
        content
            .overlay {
                if showing {
                    Text("Pinch to zoom")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.black.opacity(0.75), in: Capsule())
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .background(TouchWatcher { withAnimation { showing = false } })
                        .transition(.opacity)
                }
            }
            .task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { showing = false }
            }
    }
}

/// Reports the first touch anywhere in the window without taking it from what was touched.
private struct TouchWatcher: UIViewRepresentable {
    let onTouch: () -> Void

    func makeUIView(context: Context) -> Probe { Probe(onTouch: onTouch) }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        private let watcher: Watcher

        init(onTouch: @escaping () -> Void) {
            watcher = Watcher(onTouch: onTouch)
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            window?.removeGestureRecognizer(watcher)
            newWindow?.addGestureRecognizer(watcher)
        }
    }

    final class Watcher: UIGestureRecognizer {
        private let onTouch: () -> Void

        init(onTouch: @escaping () -> Void) {
            self.onTouch = onTouch
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            onTouch()
            state = .failed
        }
    }
}

/// The screen stays on while someone is reading along. Counted, because full screen
/// opens a second reader over the first.
private struct ScreenAwake: ViewModifier {
    @MainActor private static var readers = 0

    func body(content: Content) -> some View {
        content
            .onAppear {
                Self.readers += 1
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear {
                Self.readers = max(0, Self.readers - 1)
                UIApplication.shared.isIdleTimerDisabled = Self.readers > 0
            }
    }
}

/// Turns an iPhone sideways and holds it there, then lets it go again. iPad doesn't let
/// an app that supports split screen choose, so it stays as it's held.
@MainActor
enum ScreenRotation {
    private(set) static var held = false
    /// How the phone was turned before, to go back to.
    private static var before = UIInterfaceOrientationMask.portrait

    static var allowed: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return held ? .landscape : .allButUpsideDown
    }

    static func sideways(_ on: Bool) {
        guard UIDevice.current.userInterfaceIdiom == .phone,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        if on, !held {
            switch scene.effectiveGeometry.interfaceOrientation {
            case .landscapeLeft: before = .landscapeLeft
            case .landscapeRight: before = .landscapeRight
            default: before = .portrait
            }
        }
        held = on
        // Already sideways: stay that way up rather than flipping over.
        let target: UIInterfaceOrientationMask = !on ? before : before == .portrait ? .landscapeRight : before
        var controller = scene.keyWindow?.rootViewController
        while let c = controller {
            c.setNeedsUpdateOfSupportedInterfaceOrientations()
            controller = c.presentedViewController
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { _ in }
    }
}
