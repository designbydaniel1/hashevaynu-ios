import SwiftUI

/// A masechta's daf map: every daf from 2 to the last, showing what you've
/// learned, started, not yet listened to, and what hasn't been uploaded yet.
struct MasechtaMapView: View {
    private let playlist: Series
    @Environment(FeedStore.self) private var feed
    /// The playlist plus newer dafim from the feed.
    private var series: Series { Shiurim.withFeed(playlist, feed: feed) }

    init(series: Series) { playlist = series }
    @Environment(Library.self) private var library
    @Environment(AudioPlayer.self) private var player
    @State private var selected: Int?
    /// The daf whose page is filling the screen.
    @State private var viewing: Viewing?
    /// Its menu, to open again on the way back.
    @State private var returnTo: Int?
    @Environment(AppNavigation.self) private var nav
    @Environment(VideoStore.self) private var videos
    @AppStorage("daf.textSize") private var textSize = 2

    private struct Viewing: Identifiable {
        let id: Int
        let reference: DafText.Reference
    }
    @Environment(\.isWide) private var wide
    /// The open iPhone Duo held upright: a narrower side panel and 7 dafim across
    /// (the iPhone count), so each daf stays about 42 pt.
    @Environment(\.isTightWide) private var tight
    /// iPhone in landscape: short screen, so a smaller progress ring.
    @Environment(\.verticalSizeClass) private var heightClass

    private var name: String { series.shortName.isEmpty ? series.name : series.shortName }

    /// Daf number -> shiur for that daf.
    private var byDaf: [Int: Episode] {
        var map: [Int: Episode] = [:]
        for ep in series.episodes { if let d = DafYomi.daf(in: ep.title), map[d] == nil { map[d] = ep } }
        return map
    }

    private var lastDaf: Int { DafYomi.lastDaf(name) ?? max(byDaf.keys.max() ?? 2, 2) }
    /// The newest uploaded daf, outlined like "today".
    private var latestDaf: Int? {
        series.episodes.max { Shiurim.when($0) < Shiurim.when($1) }.flatMap { DafYomi.daf(in: $0.title) }
    }

    enum DafState { case learned, started(Double), notYet, coming }

    private func state(_ d: Int) -> DafState {
        guard let ep = byDaf[d] else { return .coming }
        guard let p = library.progress(for: ep) else { return .notYet }
        return p >= 1 ? .learned : .started(p)
    }

    var body: some View {
        let dafim = Array(2...lastDaf)
        let learned = dafim.filter { if case .learned = state($0) { return true }; return false }.count
        let started = dafim.compactMap { d -> Int? in if case .started = state(d) { return d }; return nil }
        ScrollViewReader { proxy in
        Group {
            if wide {
                // Wide windows: progress and the tapped daf in a panel beside a wider map.
                HStack(alignment: .top, spacing: 24) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            header(learned: learned, total: dafim.count, started: started)
                            legend
                        }
                        .padding(.vertical)
                    }
                    .frame(width: tight ? 260 : heightClass == .compact ? 280 : 340)
                    // Room around the grid so the rings on the edge dafim aren't cut off.
                    ScrollView { grid(dafim, columns: tight ? 7 : 11).padding(6).padding(.vertical) }
                }
                .padding(.horizontal)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header(learned: learned, total: dafim.count, started: started)
                        legend
                        grid(dafim, columns: 7)
                    }
                    .padding()
                }
            }
        }
        // Out here rather than in the menu, so turning the phone can't close it.
        .fullScreenCover(item: $viewing, onDismiss: {
            guard let d = returnTo else { return }
            returnTo = nil
            // Once the phone has turned back: the same place on the map, menu open.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                proxy.scrollTo(d, anchor: .center)
                try? await Task.sleep(for: .milliseconds(100))
                selected = d
            }
        }) { v in
            FullScreenDaf(reference: v.reference, textSize: textSize, episode: byDaf[v.id],
                          source: .series(series.id), layout: .page, canPlay: byDaf[v.id] != nil)
        }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .withMiniPlayer()
    }

    private func grid(_ dafim: [Int], columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(dafim, id: \.self) { d in
                // The tapped daf opens its menu: a bottom sheet on iPhone, a popover
                // pointing at the daf where there's room (iPad).
                Button { selected = selected == d ? nil : d } label: { cell(d) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Daf \(d), \(label(state(d)))")
                    .popover(isPresented: Binding(get: { selected == d }, set: { if !$0, selected == d { selected = nil } })) {
                        DafMenu(title: "\(name) \(d)a–\(d)b", episode: byDaf[d], series: series.id,
                                viewDaf: viewDaf(d), playVideo: playVideo(d)) { selected = nil }
                            .presentationCompactAdaptation(.sheet)
                    }
            }
        }
    }

    /// Nil where there's no printed page to show (Shekalim).
    private func viewDaf(_ d: Int) -> (() -> Void)? {
        guard let ref = DafText.reference(in: "\(name) \(d)"), DafPages.has(ref) else { return nil }
        return {
            selected = nil
            returnTo = d
            // The menu has to be gone before another screen can open.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                viewing = Viewing(id: d, reference: ref)
            }
        }
    }

    /// Nil when the daf has no video, which hides the row.
    private func playVideo(_ d: Int) -> (() -> Void)? {
        guard let ep = byDaf[d], videos.videoID(for: ep) != nil else { return nil }
        return {
            selected = nil
            // The player opens on its Video tab, from where the audio had got to.
            UserDefaults.standard.set("video", forKey: "player.mode")
            player.play(ep, from: .series(series.id))
            player.pause()
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                nav.showPlayer = true
            }
        }
    }

    private var ring: CGFloat { heightClass == .compact ? 68 : 92 }

    private func header(learned: Int, total: Int, started: [Int]) -> some View {
        let pct = total > 0 ? Double(learned) / Double(total) : 0
        return HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 9)
                Circle().trim(from: 0, to: pct).stroke(Color.appBlue, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int((pct * 100).rounded()))%").font(.title3.bold())
                    .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 10)
                    // Inside a fixed ring: grows with text size up to the size that fits.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .padding(5)
            .frame(width: ring, height: ring)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(heightClass == .compact ? .title.bold() : .largeTitle.bold())
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text("\(learned) of \(total) dafim learned").font(.headline)
                if let first = started.first {
                    Text("\(started.count) started · resume daf \(first)").font(.subheadline).foregroundStyle(Color.appSecondary)
                }
            }
        }
    }

    private var legend: some View {
        // One row when it fits; with big text, two rows of two (never a word split).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { legendItems }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                GridRow { learnedItem; startedItem }
                GridRow { notYetItem; comingItem }
            }
        }
        .font(.caption).foregroundStyle(Color.appSecondary)
    }

    @ViewBuilder private var legendItems: some View { learnedItem; startedItem; notYetItem; comingItem }
    private var learnedItem: some View { legendItem("Learned") { Circle().fill(Color.appBlueFill) } }
    private var startedItem: some View {
        legendItem("Started") { Circle().trim(from: 0, to: 0.5).fill(Color.appBlueFill).background(Circle().fill(Color.secondary.opacity(0.2))) }
    }
    private var notYetItem: some View { legendItem("Not yet") { Circle().fill(Color.secondary.opacity(0.2)) } }
    private var comingItem: some View {
        legendItem("Coming") { Circle().strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [2, 2])) }
    }

    private func legendItem<S: View>(_ text: String, @ViewBuilder _ swatch: () -> S) -> some View {
        HStack(spacing: 5) { swatch().frame(width: 12, height: 12); Text(text).lineLimit(1).fixedSize() }
    }

    @ViewBuilder private func cell(_ d: Int) -> some View {
        let st = state(d)
        ZStack {
            switch st {
            case .learned:
                Circle().fill(Color.appBlueFill)
            case .started(let p):
                Circle().fill(Color.secondary.opacity(0.15))
                Circle().trim(from: 0, to: p).stroke(Color.appBlueFill, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(2)
            case .notYet:
                Circle().fill(Color.secondary.opacity(0.15))
            case .coming:
                Circle().strokeBorder(Color.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }
            Text("\(d)").font(.subheadline.weight(.bold))
                // Numbers sit in fixed circles (7 across): they grow with text size only
                // as far as "142" still fits, then shrink a little rather than turn to "…".
                .lineLimit(1).minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(isLearned(st) ? .white : (isComing(st) ? Color.appSecondary : .primary))
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            if d == selected { Circle().stroke(Color.primary, lineWidth: 2.5).padding(-3) }
            else if d == latestDaf { Circle().stroke(Color.appBlue, lineWidth: 2.5).padding(-3) }
        }
    }

    private func isLearned(_ s: DafState) -> Bool { if case .learned = s { return true }; return false }
    private func isComing(_ s: DafState) -> Bool { if case .coming = s { return true }; return false }

    private func label(_ s: DafState) -> String {
        switch s {
        case .learned: return "learned"
        case .started(let p): return "\(Int(p * 100))% listened"
        case .notYet: return "not started yet"
        case .coming: return "not uploaded yet"
        }
    }
}

/// Daf Yomi facts: how many dafim each masechta has, and the daf in a shiur title.
enum DafYomi {
    private static let last: [String: Int] = [
        "brachos": 64, "berachos": 64, "shabbos": 157, "eiruvin": 105, "eruvin": 105, "pesachim": 121, "shekalim": 22,
        "yoma": 88, "succah": 56, "sukkah": 56, "beitzah": 40, "roshhashana": 35, "roshhashanah": 35, "taanis": 31,
        "megillah": 32, "moedkatan": 29, "chagigah": 27, "yevamos": 122, "kesubos": 112, "nedarim": 91, "nazir": 66,
        "sota": 49, "sotah": 49, "gittin": 90, "kiddushin": 82, "babakamma": 119, "bavakamma": 119,
        "babametziah": 119, "bavametzia": 119, "babametzia": 119, "bavabasra": 176, "babasra": 176, "sanhedrin": 113,
        "makkos": 24, "shavuos": 49, "shevuos": 49, "avodahzara": 76, "avodahzarah": 76, "horayos": 14,
        "zevachim": 120, "menachos": 110, "chullin": 142, "bechoros": 61, "eirachin": 34, "arachin": 34,
        "temurah": 34, "kerisus": 28, "kereisos": 28, "meilah": 22, "niddah": 73
    ]

    static func lastDaf(_ masechta: String) -> Int? {
        last[masechta.lowercased().filter(\.isLetter)]
    }

    /// "Eirachin 12a-12b (Daf Yomi)" -> 12
    static func daf(in title: String) -> Int? {
        guard let r = title.range(of: #"\b(\d{1,3})[ab]?\b"#, options: .regularExpression) else { return nil }
        return Int(title[r].filter(\.isNumber))
    }
}
