import SwiftUI
import UIKit

struct MoreView: View {
    @Environment(AnnouncementStore.self) private var announcements
    @Environment(AppNavigation.self) private var nav
    @Environment(DownloadStore.self) private var downloads
    @Environment(FeedStore.self) private var feed
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("theme") private var theme = "system"
    @State private var directionsChoice = false
    @Environment(\.isWide) private var wide

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: $nav.morePath) {
            Group {
                if wide {
                    // Wide windows: two columns of sections.
                    HStack(alignment: .top, spacing: 0) {
                        List {
                            supportSection
                            whatsappSection
                            downloadsSection
                            appearanceSection
                            feedbackSection
                        }
                        List {
                            contactSection
                            followSection
                        }
                    }
                } else {
                    List {
                        supportSection
                        whatsappSection
                        contactSection
                        downloadsSection
                        appearanceSection
                        followSection
                        feedbackSection
                    }
                }
            }
            .scrollContentBackground(.hidden)
            // Rows read as plain text, not blue links.
            .tint(.primary)
            .navigationTitle("More")
            .navigationDestination(for: AppNavigation.MoreRoute.self) { route in
                switch route { case .donate: DonateView() }
            }
            .withMiniPlayer()
        }
    }

    @ViewBuilder private var supportSection: some View {
        Section {
            ForEach(announcements.live) { a in
                AnnouncementTile(announcement: a)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            Button { nav.morePath.append(.donate) } label: { supportTile }
                .buttonStyle(.plain)
                .padding(.top, announcements.live.isEmpty ? 0 : 14)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
        .listRowSeparator(.hidden)
        .listSectionSpacing(12)

    }

    @ViewBuilder private var whatsappSection: some View {
        Section(header: Text("WhatsApp groups").foregroundStyle(Color.appSecondary)) {
            row("Announcements & Schedule", "Hashevaynu news and times", url: Links.announcementsWhatsApp)
            row("Daf Yomi", url: Links.dafWhatsApp)
            row("Mishnah Berurah Yomi", url: Links.mishnahBerurahWhatsApp)
        }
    }

    @ViewBuilder private var contactSection: some View {
        Section(header: Text("Contact").foregroundStyle(Color.appSecondary)) {
            row("Call", Links.phoneDisplay, url: Links.phone)
            row("Email", Links.zelleEmail, url: Links.email)
            row("Ask Rabbi Avi", "avizakutinsky@gmail.com", url: URL(string: "mailto:avizakutinsky@gmail.com")!)
            row("Simcha Hall Rentals", Links.hallPhoneDisplay, url: Links.hallPhone)
            Button { directionsChoice = true } label: { rowLabel("Directions", "144-49 72nd Drive, Flushing, NY 11367") }
                .confirmationDialog("Directions to Hashevaynu", isPresented: $directionsChoice) {
                    Button("Apple Maps") { UIApplication.shared.open(appleMaps) }
                    if UIApplication.shared.canOpenURL(googleMapsApp) {
                        Button("Google Maps") { UIApplication.shared.open(googleMapsApp) }
                    }
                }
        }
    }

    @ViewBuilder private var downloadsSection: some View {
        Section {
            Toggle("Auto-download new shiurim", isOn: Binding(
                get: { downloads.autoEnabled },
                set: { on in
                    downloads.autoEnabled = on
                    if on { downloads.autoDownload(latest: feed.podcast?.episodes ?? []) }
                    else { downloads.stopAuto() }
                }))
                .tint(.green)
            if downloads.autoEnabled {
                Toggle("Wi-Fi only", isOn: Binding(
                    get: { downloads.autoWiFiOnly },
                    set: { downloads.autoWiFiOnly = $0; restartAuto() }))
                    .tint(.green)
                Picker("Keep on this device", selection: Binding(
                    get: { downloads.autoKeep },
                    set: { downloads.autoKeep = $0; downloads.autoDownload(latest: feed.podcast?.episodes ?? []) })) {
                    ForEach(DownloadStore.keepChoices, id: \.self) { n in
                        Text(n == 1 ? "Latest shiur" : "Latest \(n)").tag(n)
                    }
                }
            }
        } header: {
            Text("Downloads").foregroundStyle(Color.appSecondary)
        } footer: {
            Text(downloads.autoEnabled
                 ? "The newest shiurim download on their own, so they play with no connection. Once you finish one, it's removed to save space. Shiurim you download yourself always stay."
                 : "Download the newest shiurim on their own, so they're ready with no connection.")
                .foregroundStyle(Color.appSecondary)
        }
    }

    /// Wi-Fi only changed: start the waiting downloads again with the new setting.
    private func restartAuto() {
        downloads.stopAuto()
        downloads.autoDownload(latest: feed.podcast?.episodes ?? [])
    }

    @ViewBuilder private var appearanceSection: some View {
        Section(header: Text("Appearance").foregroundStyle(Color.appSecondary)) {
            Toggle("Dark mode", isOn: Binding(
                get: { theme == "dark" || (theme == "system" && colorScheme == .dark) },
                set: { theme = $0 ? "dark" : "light" }))
                .tint(.green)
        }
    }

    @ViewBuilder private var followSection: some View {
        Section(header: Text("Follow").foregroundStyle(Color.appSecondary)) {
            row("SoundCloud", url: Links.soundcloud)
            row("Spotify", url: Links.spotify)
            row("Apple Podcasts", url: Links.applePodcasts)
            row("Instagram", url: Links.instagram)
            row("YouTube", url: Links.youtube)
        }
    }

    @ViewBuilder private var feedbackSection: some View {
        Section {
            Link(destination: URL(string: "mailto:designbydaniel@gmail.com?subject=Hashevaynu%20iOS%20app")!) {
                HStack(spacing: 12) {
                    Image(systemName: "text.bubble").font(.title3).foregroundStyle(Color.appBlue)
                        .frame(width: 40, height: 40)
                        .background(Color.appBlue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Send us feedback").font(.headline).foregroundStyle(.primary)
                        Text("Ideas, bugs or requests").font(.caption).foregroundStyle(Color.appSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                }
            }
        } footer: {
            VStack(spacing: 4) {
                Text("Hashevaynu for \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone") · Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                Link("App design by Daniel", destination: URL(string: "https://designbydaniel.com")!).underline()
            }
            .font(.caption).foregroundStyle(Color.appSecondary)
            .frame(maxWidth: .infinity).padding(.top, 14)
        }
    }

    private var appleMaps: URL { URL(string: "https://maps.apple.com/?daddr=Hashevaynu,+144-49+72nd+Drive,+Flushing,+NY+11367")! }
    private var googleMapsApp: URL { URL(string: "comgooglemaps://?daddr=144-49+72nd+Drive,+Flushing,+NY+11367")! }

    private var supportTile: some View {
        HStack(spacing: 14) {
            Image(systemName: "heart.fill").font(.title3)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Support Hashevaynu").font(.headline)
                Text("Partner with us in spreading Torah").font(.subheadline)
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 18))
    }

    private func row(_ title: String, _ detail: String? = nil, url: URL) -> some View {
        Link(destination: url) { rowLabel(title, detail) }
    }

    private func rowLabel(_ title: String, _ detail: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(Color.appSecondary) }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }
    }
}
