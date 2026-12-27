import SwiftUI
import UIKit

struct MoreView: View {
    @Environment(AnnouncementStore.self) private var announcements
    @Environment(AppNavigation.self) private var nav
    @Environment(DownloadStore.self) private var downloads
    @Environment(FeedStore.self) private var feed
    @AppStorage("theme") private var theme = "system"
    @AppStorage("notify.enabled") private var notifyOn = true
    @AppStorage("notify.kind") private var notifyKind = NewShiurNotifier.Kind.all.rawValue
    @AppStorage("notify.everyUpload") private var notifyEvery = false
    @State private var directionsChoice = false
    /// The number waiting for "Are you sure?".
    @State private var call: PhoneCall?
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
            .alert("Call \(call?.name ?? "")?", isPresented: Binding(get: { call != nil }, set: { if !$0 { call = nil } }),
                   presenting: call) { call in
                Button("Cancel", role: .cancel) {}
                Button("Call") { UIApplication.shared.open(call.url) }
            } message: { call in
                Text("Are you sure you want to call \(call.number)?")
            }
            // Rows read as plain text, not blue links.
            .tint(.primary)
            .navigationTitle("More")
            .navigationDestination(for: AppNavigation.MoreRoute.self) { route in
                switch route {
                case .donate: DonateView()
                case .notifications: NotificationSettingsView()
                case .disclosures: DisclosuresView()
                }
            }
            .withMiniPlayer()
        }
    }

    /// The announcement and Support tiles are list sections of their own, so their
    /// corners are the same as every other group on this tab.
    @ViewBuilder private var supportSection: some View {
        ForEach(announcements.live) { a in
            Section {
                AnnouncementTile(announcement: a, inList: true)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.appSurface)
            }
            .listSectionSpacing(12)
        }
        Section {
            Button { nav.morePath.append(.donate) } label: { supportTile }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.appBlueFill)
        }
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
            callRow("Call", PhoneCall(name: "Hashevaynu", number: Links.phoneDisplay, url: Links.phone))
            row("Email", Links.zelleEmail, url: Links.email)
            row("Ask Rabbi Avi", "avizakutinsky@gmail.com", url: URL(string: "mailto:avizakutinsky@gmail.com")!)
            callRow("Simcha Hall Rentals", PhoneCall(name: "Simcha Hall Rentals", number: Links.hallPhoneDisplay, url: Links.hallPhone))
            row("Website", "hashevaynu.org", url: Links.website)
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
            NavigationLink(value: AppNavigation.MoreRoute.notifications) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notifications").foregroundStyle(.primary)
                    Text(notifySummary).font(.caption).foregroundStyle(Color.appSecondary)
                }
            }
        }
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

    /// "Once a day · All new shiurim", or "New shiurim off".
    private var notifySummary: String {
        guard notifyOn else { return "New shiurim off" }
        let kind = NewShiurNotifier.Kind(rawValue: notifyKind) ?? .all
        return "\(notifyEvery ? "Each upload" : "Once a day") · \(kind.label)"
    }

    /// Wi-Fi only changed: start the waiting downloads again with the new setting.
    private func restartAuto() {
        downloads.stopAuto()
        downloads.autoDownload(latest: feed.podcast?.episodes ?? [])
    }

    @ViewBuilder private var appearanceSection: some View {
        Section {
            // Automatic follows the iPhone's own Light/Dark setting (and its schedule).
            Picker("Appearance", selection: $theme) {
                Text("Automatic").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            Text("Appearance").foregroundStyle(Color.appSecondary)
        } footer: {
            Text(theme == "system" ? "Matches your \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")’s Light or Dark setting."
                 : theme == "dark" ? "Always dark." : "Always light.")
                .foregroundStyle(Color.appSecondary)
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
            Link(destination: Links.feedback) {
                actionTile("text.bubble", "Send us feedback", "Ideas, bugs or requests")
            }
            ShareLink(item: Links.shareApp, message: Text("Shiurim and Daf Yomi from Hashevaynu")) {
                actionTile("square.and.arrow.up", "Share the app", "Send Hashevaynu to a friend")
            }
            Button { nav.morePath.append(.disclosures) } label: {
                actionTile("info.circle", "Disclosures", "Sources, licenses and thanks")
            }
        } footer: {
            VStack(spacing: 8) {
                Text("Hashevaynu for \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone") · Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                    .font(.caption).foregroundStyle(Color.appSecondary)
                Link(destination: URL(string: "https://designbydaniel.com")!) {
                    Text("App design by Daniel").font(.footnote.bold()).foregroundStyle(Color.appBlue)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
            }
            .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 32)
        }
    }

    private func actionTile(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Color.appBlue)
                .frame(width: 40, height: 40)
                .background(Color.appBlue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(Color.appSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.appSecondary)
        }
        .contentShape(Rectangle())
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
            Image(systemName: "chevron.right").font(.subheadline.bold())
        }
        .foregroundStyle(.white)
        .padding(16)
        .contentShape(Rectangle())
    }

    private struct PhoneCall {
        let name: String, number: String, url: URL
    }

    private func callRow(_ title: String, _ phone: PhoneCall) -> some View {
        Button { call = phone } label: { rowLabel(title, phone.number) }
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
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.appSecondary)
        }
    }
}
