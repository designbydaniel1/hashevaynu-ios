import SwiftUI

/// The Gemara in the player, in place of the artwork.
struct DafTextView: View {
    /// Text styles, so they also follow the phone's text size.
    static let sizes: [Font] = [.body, .title3, .title2, .title]

    let reference: DafText.Reference
    var size = 2
    @State private var amudim: [DafText.Amud] = []
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if failed {
                VStack(spacing: 12) {
                    Text("Couldn’t load the daf. Check your connection.")
                        .font(.subheadline).foregroundStyle(Color.appSecondary).multilineTextAlignment(.center)
                    Button("Try again") { attempt += 1 }.buttonStyle(.bordered)
                }
            } else if amudim.isEmpty {
                ProgressView()
            } else {
                text
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: Request(reference: reference, attempt: attempt)) {
            failed = false
            amudim = []
            do {
                let loaded = try await DafText.load(reference)
                if !Task.isCancelled { amudim = loaded }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private struct Request: Hashable { let reference: DafText.Reference; let attempt: Int }

    private var text: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ForEach(amudim, id: \.name) { amud in
                    Text("Daf \(amud.name)").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary)
                    ForEach(Array(amud.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(Self.sizes[min(max(size, 0), Self.sizes.count - 1)]).lineSpacing(8)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .environment(\.layoutDirection, .rightToLeft)
                    }
                }
                credit
            }
            .padding(.vertical, 8)
        }
        // A new daf starts at the top.
        .id(reference)
        // The screen stays on while someone is reading along.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// The licence asks for credit.
    private var credit: some View {
        VStack(spacing: 4) {
            Link("Text: William Davidson Edition, via Sefaria", destination: URL(string: "https://www.sefaria.org/texts/Talmud")!)
            Link("Licence: CC BY-NC", destination: URL(string: "https://creativecommons.org/licenses/by-nc/4.0/")!)
        }
        .font(.caption).padding(.top, 8)
    }
}
