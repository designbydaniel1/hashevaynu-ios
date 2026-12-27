import SwiftUI

/// More > Disclosures: whose work the daf in the player is, with thanks, and the terms it comes with.
/// The licences ask for these credits, so keep them here if the player's text or pages stay.
struct DisclosuresView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Thank you").font(.title3.bold())
                    Text("Learning the daf in this app is possible because of the people who made these texts and pages free for everyone. We’re grateful for their work, and for the Torah learned through it.")
                        .foregroundStyle(Color.appSecondary)
                }
                .padding(.vertical, 4)
            }
            Section {
                row("Sefaria", "Thank you for opening the Talmud to everyone, online and free.", "https://www.sefaria.org/texts/Talmud")
                row("Licence: CC BY-NC 4.0", "William Davidson Edition: Koren Publishers and Rabbi Adin Even-Israel Steinsaltz, vowels by Dicta", "https://creativecommons.org/licenses/by-nc/4.0/")
            } header: { title("Text") }
            Section {
                row("HebrewBooks.org", "Thank you for preserving and sharing the scanned pages.", "https://www.hebrewbooks.org/shas")
                row("Shas.org", "Thank you for making every daf easy to reach.", "https://shas.org/dafviewer")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Moznaim (הוצאת ח. וגשל)")
                    Text("Thank you for the edition these pages come from.").font(.caption).foregroundStyle(Color.appSecondary)
                }
                row("Licence: HebrewBooks", "Scanned Shas, redistributed free for non-commercial, educational use", "https://web.archive.org/web/20101028043253/http://hebrewbooks.org/media/terms.html")
            } header: { title("Tzuras HaDaf") } footer: {
                Text("The text and pages are free here, for learning only. They may not be sold or used commercially.")
                    .foregroundStyle(Color.appSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .tint(.primary)
        .navigationTitle("Disclosures")
        .navigationBarTitleDisplayMode(.inline)
        .withMiniPlayer()
    }

    private func title(_ text: String) -> some View { Text(text).foregroundStyle(Color.appSecondary) }

    private func row(_ name: String, _ detail: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(Color.appSecondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(Color.appSecondary)
            }
            .contentShape(Rectangle())
        }
    }
}
