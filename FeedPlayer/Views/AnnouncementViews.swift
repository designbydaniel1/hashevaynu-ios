import SwiftUI

/// The announcement tile: flyer, title, text and an optional call to action.
/// On the home screen it has an X; on the More tab it stays.
struct AnnouncementTile: View {
    let announcement: Announcement
    var dismissible = false
    /// In a list row (More tab): the list draws the background and corners.
    var inList = false
    @Environment(AnnouncementStore.self) private var store
    @Environment(AppNavigation.self) private var nav

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if let thumb = announcement.thumbnail {
                CachedImage(url: thumb) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
                    .frame(width: 84, height: min(112, 84 / max(announcement.imageAspect ?? 0.75, 0.5)))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 4) {
                if !dismissible {
                    Text("ANNOUNCEMENT").font(.caption2.weight(.bold)).tracking(1).foregroundStyle(Color.appBlue)
                }
                Text(announcement.title).font(.headline).lineLimit(3)
                if !announcement.body.isEmpty {
                    Text(announcement.body).font(.subheadline).foregroundStyle(Color.appSecondary)
                }
                if let cta = announcement.cta {
                    Button(cta.label) { AnnouncementDetailView.run(cta, nav: nav) }
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 16).frame(height: 34)
                        .background(Color.appBlueFill, in: Capsule())
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, dismissible ? 24 : 0)
        }
        .padding(12)
        .background(inList ? Color.clear : Color.appSurface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.secondary.opacity(inList ? 0 : 0.15)))
        .overlay(alignment: .topTrailing) {
            if dismissible {
                Button { withAnimation { store.dismiss(announcement) } } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Color.appSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide announcement")
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture { nav.openAnnouncement = announcement }
        .accessibilityAddTraits(.isButton)
    }
}

/// Tapping an announcement shows the whole flyer, with the call to action pinned at the bottom.
struct AnnouncementDetailView: View {
    let announcement: Announcement
    @Environment(AppNavigation.self) private var nav
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let image = announcement.image {
                        CachedImage(url: image) { $0.resizable().scaledToFit() } placeholder: {
                            Color.secondary.opacity(0.15).aspectRatio(announcement.imageAspect ?? 0.75, contentMode: .fit)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    Text(announcement.title).font(.title2.bold()).padding(.top, 10)
                    if !announcement.body.isEmpty {
                        Text(announcement.body).font(.body).foregroundStyle(Color.appSecondary)
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                if let cta = announcement.cta {
                    Button { Self.run(cta, nav: nav) } label: {
                        Text(cta.label).font(.headline).frame(maxWidth: .infinity).frame(height: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(Color.appBlueFill)
                    .padding(.horizontal, 20).padding(.bottom, 8)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close")
                }
            }
            .appBackground()
        }
        .presentationDragIndicator(.visible)
    }

    /// "donate" opens the app's Donate page; anything else opens the link.
    @MainActor static func run(_ cta: Announcement.CallToAction, nav: AppNavigation) {
        if cta.action == "donate" { nav.openDonate() }
        else if cta.url.isSecureWebLink { UIApplication.shared.open(cta.url) }
    }
}
