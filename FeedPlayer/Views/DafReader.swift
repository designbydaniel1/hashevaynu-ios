import PDFKit
import SwiftUI

/// The daf in the player, two ways: large vowelled text, or the page as printed.
struct DafReader: View {
    enum Layout: String { case text, page }

    let reference: DafText.Reference
    let textSize: Int
    /// Full screen: the printed page with no frame round it.
    var edgeToEdge = false
    /// Room to start below buttons laid over the top.
    var topInset: CGFloat = 0
    /// Room the page leaves at each side until zoomed (the Dynamic Island).
    var sideInset: CGFloat = 0
    /// Show this one, whatever was chosen last.
    var fixed: Layout?
    /// The listener's last choice.
    @AppStorage("daf.layout") private var chosen = Layout.text

    private var layout: Layout { fixed ?? chosen }

    var body: some View {
        Group {
            switch layout {
            case .text:
                DafTextView(reference: reference, size: textSize)
                    .contentMargins(.top, topInset, for: .scrollContent)
                    .padding(.horizontal, edgeToEdge ? 12 : 0)
                    .pinchesTextSize()
                    .pinchTip()
            case .page:
                DafPagesView(reference: reference, edgeToEdge: edgeToEdge, topInset: topInset, sideInset: sideInset)
                    // The whole screen, so a zoomed page reaches every edge.
                    .ignoresSafeArea(edges: edgeToEdge ? .all : [])
                    .pinchTip()
            }
        }
        // The tip shows again after switching between text and page.
        .id(layout)
        .keepsScreenAwake()
    }
}

/// The printed page. Pinch to zoom. Credited in `DisclosuresView`.
private struct DafPagesView: View {
    let reference: DafText.Reference
    var edgeToEdge = false
    var topInset: CGFloat = 0
    var sideInset: CGFloat = 0
    @State private var document: PDFDocument?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 6) {
            if let document {
                PDFPages(document: document, fitted: edgeToEdge, topInset: topInset, sideInset: sideInset)
                    .clipShape(RoundedRectangle(cornerRadius: edgeToEdge ? 0 : 12))
                    .accessibilityLabel("The printed page. For VoiceOver, use Text.")
            } else if failed {
                VStack(spacing: 12) {
                    Text("Couldn’t load the page. Check your connection.")
                        .font(.subheadline).foregroundStyle(Color.appSecondary).multilineTextAlignment(.center)
                    Button("Try again") { attempt += 1 }.buttonStyle(.bordered)
                }
                .frame(maxHeight: .infinity)
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: Request(reference: reference, attempt: attempt)) {
            failed = false
            document = nil
            do {
                let loaded = try await DafPages.load(reference)
                if !Task.isCancelled { document = loaded }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private struct Request: Hashable { let reference: DafText.Reference; let attempt: Int }
}

private struct PDFPages: UIViewRepresentable {
    let document: PDFDocument
    /// Full screen: starts clear of the sides, and zooms from there.
    var fitted = false
    var topInset: CGFloat = 0
    var sideInset: CGFloat = 0

    func makeUIView(context: Context) -> PDFView {
        let view = fitted ? FittedPDFView() : PDFView()
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.pageBreakMargins = UIEdgeInsets(top: 0, left: 0, bottom: 8, right: 0)
        view.backgroundColor = .clear
        view.document = document
        if let page = view as? FittedPDFView { page.sideInset = sideInset }
        else { view.autoScales = true }
        inset(view, scrollToTop: true)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        (view as? FittedPDFView)?.sideInset = sideInset
        if view.document !== document {
            view.document = document
            if let page = view as? FittedPDFView { page.refit() }
            else { view.autoScales = true }
            inset(view, scrollToTop: true)
        } else {
            inset(view, scrollToTop: false)
        }
    }

    /// PDFView has no setting for this, so it goes on the scroll view inside it.
    private func inset(_ view: PDFView, scrollToTop: Bool) {
        let top = topInset
        DispatchQueue.main.async {
            guard let scroll = view.subviews.compactMap({ $0 as? UIScrollView }).first else { return }
            scroll.contentInsetAdjustmentBehavior = top > 0 || scroll.contentInset.top > 0 ? .never : .automatic
            guard scroll.contentInset.top != top || scrollToTop else { return }
            scroll.contentInset.top = top
            if top > 0 { scroll.contentOffset.y = -top }
        }
    }
}

/// Opens at a width that stays clear of the Dynamic Island; pinching goes on from there,
/// right out to the edges of the screen.
private final class FittedPDFView: PDFView {
    var sideInset: CGFloat = 0 { didSet { if sideInset != oldValue { refit() } } }
    /// The size it was last fitted to, so a zoom is only undone when the screen changes.
    private var size = CGSize.zero

    func refit() {
        size = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != size, bounds.width > sideInset * 2, document != nil else { return }
        let whole = scaleFactorForSizeToFit
        guard whole > 0 else { return }
        size = bounds.size
        let fit = whole * (bounds.width - sideInset * 2) / bounds.width
        autoScales = false
        minScaleFactor = fit * 0.5
        maxScaleFactor = fit * 6
        scaleFactor = fit
    }
}

/// The daf on the whole screen, turned sideways on iPhone so the lines are wider.
struct FullScreenDaf: View {
    let reference: DafText.Reference
    let textSize: Int
    /// The shiur to play from here; nil means whatever is playing.
    var episode: Episode?
    var source = PlaySource.feed
    var layout: DafReader.Layout?
    /// Hidden when there's nothing to play.
    var canPlay = true
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dismiss) private var dismiss
    @AppStorage("daf.layout") private var chosen = DafReader.Layout.text

    private var playing: Bool { (episode == nil || player.current?.id == episode?.id) && player.isPlaying }

    var body: some View {
        GeometryReader { g in
            // iPhone sideways has empty strips down both sides: the buttons go there, off the page.
            let gutters = min(g.safeAreaInsets.leading, g.safeAreaInsets.trailing) >= 44
            let onPaper = (layout ?? chosen) == .page
            ZStack(alignment: .top) {
                (onPaper ? Color.white : Color.appBackground).ignoresSafeArea()
                DafReader(reference: reference, textSize: textSize, edgeToEdge: true,
                          topInset: gutters ? 0 : 56 + (onPaper ? g.safeAreaInsets.top : 0),
                          sideInset: max(g.safeAreaInsets.leading, g.safeAreaInsets.trailing), fixed: layout)
                HStack {
                    if canPlay {
                        Button(action: toggle) {
                            // Headphones, as on the player's Listen button.
                            SwapIcon(name: playing ? "pause.fill" : "headphones")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                                .background(Color.appBlueFill, in: Circle())
                                .foregroundStyle(.white)
                        }
                        .accessibilityLabel(playing ? "Pause" : "Listen")
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline)
                            .frame(width: 44, height: 44)
                            // Dark enough to see on the white page and the dark one.
                            .background(.black.opacity(0.6), in: Circle())
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel("Close full screen")
                }
                .padding(.horizontal, gutters ? 8 : 16)
                .padding(.top, 8)
                .ignoresSafeArea(edges: gutters ? .horizontal : [])
            }
        }
        .onAppear { ScreenRotation.sideways(true) }
        .onDisappear { ScreenRotation.sideways(false) }
    }

    private func toggle() {
        if let episode, player.current?.id != episode.id { player.play(episode, from: source) }
        else { player.togglePlayPause() }
    }
}
