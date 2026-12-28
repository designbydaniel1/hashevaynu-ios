import SwiftUI

/// Which row is open. Only one is at a time, as in Mail.
@Observable final class SwipedRows {
    static let shared = SwipedRows()
    var open: UUID?
    @ObservationIgnored var dragging = false
    @ObservationIgnored var lastDrag = Date.distantPast

    /// True while a swipe is finishing, so lifting the finger doesn't count as a tap.
    var blocksTap: Bool { dragging || Date().timeIntervalSince(lastDrag) < 0.25 }
}

/// A row that slides right to show round-ended buttons with their names underneath,
/// like iOS Mail. Let go part way and they stay open; swipe all the way across and
/// the first one runs.
struct RowSwipe: ViewModifier {
    struct Action {
        let title: String
        let symbol: String
        let tint: Color
        let run: () -> Void
    }

    let actions: [Action]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var id = UUID()
    @State private var offset: CGFloat = 0
    /// Where the row was when this drag began: closed (0) or open.
    @State private var start: CGFloat = 0
    /// Decided at the start of each drag, so vertical scrolling is left alone.
    @State private var horizontal: Bool?
    @State private var rowWidth: CGFloat = 0
    /// Goes back to false even when the scroll view takes the touch away.
    @GestureState private var touching = false

    private let slot: CGFloat = 72
    private let gap: CGFloat = 14
    private var openWidth: CGFloat { slot * CGFloat(actions.count) + gap }
    private var fullMark: CGFloat { max(openWidth + 50, rowWidth * 0.6) }
    private var full: Bool { horizontal == true && offset >= fullMark }
    private var settle: Animation { .spring(response: 0.42, dampingFraction: 0.86) }

    func body(content: Content) -> some View {
        content
            .background {
                // The row lifts into a rounded card as it moves.
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
                    .padding(.horizontal, -10)
                    .opacity(min(offset / 30, 1))
            }
            // While open, a tap on the row only closes it.
            .overlay {
                if offset > 0 {
                    Color.clear.contentShape(Rectangle()).onTapGesture { close() }
                        .accessibilityHidden(true)
                }
            }
            .offset(x: offset)
            .background(alignment: .leading) { buttons.accessibilityHidden(true) }
            .background { watcher }
            .simultaneousGesture(drag)
            .onChange(of: touching) { _, now in if !now { end(predicted: nil) } }
            .onChange(of: SwipedRows.shared.open) { _, open in
                if open != id, offset != 0, horizontal == nil { slide(to: 0) }
            }
            .onDisappear { offset = 0; horizontal = nil }
            .sensoryFeedback(.impact(weight: .medium), trigger: full) { _, now in now }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { v in
                if horizontal == nil {
                    horizontal = abs(v.translation.width) > abs(v.translation.height) * 1.5
                        && (v.translation.width > 0 || offset > 0)
                    start = offset
                    if horizontal == true { SwipedRows.shared.open = id }
                }
                guard horizontal == true else { return }
                SwipedRows.shared.dragging = true
                // Stays under the finger; there is nothing on the other side.
                offset = max(start + v.translation.width, 0)
            }
            .onEnded { v in end(predicted: start + v.predictedEndTranslation.width) }
    }

    /// Finger up (or the touch was taken away, with no predicted end).
    private func end(predicted: CGFloat?) {
        guard let wasHorizontal = horizontal else { return }
        let runFirst = predicted != nil && full
        horizontal = nil
        guard wasHorizontal else { return }
        SwipedRows.shared.dragging = false
        SwipedRows.shared.lastDrag = Date()
        if runFirst {
            actions.first?.run()
            slide(to: 0)
        } else {
            // A quick flick counts for where it was heading.
            slide(to: (predicted ?? offset) > openWidth / 2 ? openWidth : 0)
        }
    }

    private func slide(to x: CGFloat) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : settle) { offset = x }
    }

    private func close() { slide(to: 0) }

    /// Measures the row, and closes it once the page scrolls.
    private var watcher: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { rowWidth = geo.size.width }
                .onChange(of: geo.size.width) { _, w in rowWidth = w }
                .onChange(of: geo.frame(in: .global).minY) { _, _ in
                    if offset != 0, horizontal != true { close() }
                }
        }
    }

    @ViewBuilder private var buttons: some View {
        if offset > 0 {
            HStack(spacing: 0) {
                ForEach(actions.indices, id: \.self) { button($0) }
            }
            .animation(reduceMotion ? nil : settle, value: full)
        }
    }

    private func button(_ i: Int) -> some View {
        let action = actions[i]
        // Each one grows and fades in as the row uncovers it.
        let shown: CGFloat = min(max((offset - slot * CGFloat(i)) / slot, 0), 1)
        // Past the open position they stretch; all the way, the first takes over.
        let extra: CGFloat = max(offset - openWidth, 0)
        let stretched: CGFloat = slot + extra / CGFloat(actions.count)
        let width: CGFloat = full ? (i == 0 ? max(offset - gap, slot) : 0) : stretched
        return Button {
            action.run()
            close()
        } label: {
            VStack(spacing: 4) {
                Capsule()
                    .fill(action.tint)
                    .frame(width: max(width - 10, 0), height: 44)
                    .overlay {
                        Image(systemName: action.symbol)
                            .font(.title3.weight(.semibold)).foregroundStyle(.white)
                    }
                Text(action.title)
                    .font(.caption2).foregroundStyle(Color.appSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: width)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(reduceMotion ? 1 : 0.5 + 0.5 * shown)
        .opacity(full && i > 0 ? 0 : Double(shown))
    }
}

extension View {
    func rowSwipe(_ actions: [RowSwipe.Action]) -> some View {
        modifier(RowSwipe(actions: actions))
    }
}
