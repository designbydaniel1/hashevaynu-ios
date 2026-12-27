import PDFKit
import SwiftUI

/// The daf in the player, two ways: large vowelled text, or the page as printed.
struct DafReader: View {
    enum Layout: String { case text, page }

    let reference: DafText.Reference
    let textSize: Int
    /// The listener's last choice.
    @AppStorage("daf.layout") private var layout = Layout.text

    var body: some View {
        VStack(spacing: 10) {
            Picker("Daf layout", selection: $layout) {
                Text("Text").tag(Layout.text)
                Text("Tzuras HaDaf").tag(Layout.page)
            }
            .pickerStyle(.segmented)
            switch layout {
            case .text: DafTextView(reference: reference, size: textSize)
            case .page: DafPagesView(reference: reference)
            }
        }
        // The screen stays on while someone is reading along.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

/// The printed page. Pinch to zoom.
private struct DafPagesView: View {
    let reference: DafText.Reference
    @State private var document: PDFDocument?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 6) {
            if let document {
                PDFPages(document: document)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("The printed page. For VoiceOver, use Text.")
                credit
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

    /// The licence asks for these names and its terms.
    private var credit: some View {
        VStack(spacing: 2) {
            Text("Scans courtesy of [Shas.org](https://shas.org/dafviewer), [HebrewBooks.org](https://www.hebrewbooks.org/shas) and Moznaim (הוצאת ח. וגשל)")
            Text("Free, non-commercial use: [HebrewBooks licence](https://web.archive.org/web/20101028043253/http://hebrewbooks.org/media/terms.html)")
        }
        .font(.caption2).foregroundStyle(Color.appSecondary).multilineTextAlignment(.center)
    }
}

private struct PDFPages: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.pageBreakMargins = UIEdgeInsets(top: 0, left: 0, bottom: 8, right: 0)
        view.backgroundColor = .clear
        view.document = document
        view.autoScales = true
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document {
            view.document = document
            view.autoScales = true
        }
    }
}
