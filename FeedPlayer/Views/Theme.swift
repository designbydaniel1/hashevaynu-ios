import SwiftUI
import UIKit

extension Color {
    /// Warm off-white in light mode, near-black in dark mode, instead of pure white.
    static let appBackground = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x0E / 255, green: 0x11 / 255, blue: 0x16 / 255, alpha: 1)
        : UIColor(red: 0xF8 / 255, green: 0xF6 / 255, blue: 0xF1 / 255, alpha: 1) })
    /// Cards and grouped rows sit a touch lighter than the background.
    static let appSurface = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x1A / 255, green: 0x1E / 255, blue: 0x25 / 255, alpha: 1)
        : UIColor(red: 0xFF / 255, green: 0xFD / 255, blue: 0xF9 / 255, alpha: 1) })
}

extension View {
    /// The app's off-white page background, for scroll views and lists.
    func appBackground() -> some View {
        scrollContentBackground(.hidden).background(Color.appBackground)
    }

    /// iOS 26 Liquid Glass in a shape, with a material fallback on earlier versions.
    @ViewBuilder func glass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.35), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        }
    }
}

extension Color {
    /// Brand blue for links, the selected tab and progress. Passes WCAG AA (4.5:1)
    /// on the off-white and dark backgrounds.
    static let appBlue = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x5F / 255, green: 0xA3 / 255, blue: 0xFF / 255, alpha: 1)
        : UIColor(red: 0x00 / 255, green: 0x62 / 255, blue: 0xE4 / 255, alpha: 1) })
}

extension Color {
    /// Brand blue for filled backgrounds (cards, Play buttons), the same in light and dark.
    /// White text on it is 5.4:1.
    static let appBlueFill = Color(red: 0x00 / 255, green: 0x62 / 255, blue: 0xE4 / 255)
}

extension Color {
    /// Secondary text (dates, lengths, counts, subtitles). The system grey is only
    /// 3.3:1 on the off-white background, so light mode uses a darker grey that is
    /// 5.3:1 or better on the background, cards and grey tiles (WCAG AA). Dark mode
    /// keeps the system grey, which already passes (6.3:1).
    static let appSecondary = Color(UIColor { $0.userInterfaceStyle == .dark
        ? .secondaryLabel
        : UIColor(red: 0x5E / 255, green: 0x5E / 255, blue: 0x63 / 255, alpha: 1) })
}

private struct IsWideKey: EnvironmentKey { static let defaultValue = false }
private struct IsTightWideKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True when the window is at least 700 pt across: iPad in either orientation
    /// and iPhone in landscape. Screens then put cards side by side and split lists
    /// into columns. Narrower (iPhone portrait, iPad Split View) keeps one column.
    /// Also true on the open iPhone Duo held upright (about 669 pt; see isTightWide).
    var isWide: Bool {
        get { self[IsWideKey.self] }
        set { self[IsWideKey.self] = newValue }
    }

    /// True only on the open iPhone Duo when it is under 900 pt across (held upright).
    /// The wide screens that need more room use fewer columns then. Every other
    /// iPhone and iPad keeps exactly the layouts it had.
    var isTightWide: Bool {
        get { self[IsTightWideKey.self] }
        set { self[IsTightWideKey.self] = newValue }
    }
}

private struct ProvidesWidthClass: ViewModifier {
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @State private var width: CGFloat = 0

    /// The open iPhone Duo is the only iPhone that is regular in both width and
    /// height (Apple: its inner display is regular in both dimensions). Other iPhones
    /// are compact in at least one, even the Pro Max in landscape.
    private var isOpenDuo: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && widthClass == .regular && heightClass == .regular
    }

    func body(content: Content) -> some View {
        content
            .environment(\.isWide, width >= 700 || isOpenDuo)
            .environment(\.isTightWide, isOpenDuo && width < 900)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { width = g.size.width }
                    .onChange(of: g.size.width) { _, w in width = w }
            })
    }
}

extension View {
    /// Measures the window and sets `isWide` and `isTightWide` for everything inside.
    func providesWidthClass() -> some View { modifier(ProvidesWidthClass()) }
}
