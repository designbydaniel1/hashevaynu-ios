import SwiftUI
import UIKit

/// Ways to give, from hashevaynu.org/donate.
struct DonateView: View {
    @Environment(ToastCenter.self) private var toasts
    private let address = "Hashevaynu, 144-49 72nd Drive, Flushing, NY 11367"

    @Environment(\.isWide) private var wide

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your donation makes you a partner in the important work we do.")
                    .font(.body).foregroundStyle(Color.appSecondary)
                if wide {
                    // Wide windows (iPad, landscape, the open iPhone Duo): two columns, like More.
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 12) { zelleCard; paypalCard }
                        VStack(spacing: 12) { checkCard; sponsorCard }
                    }
                } else {
                    zelleCard
                    paypalCard
                    checkCard
                    sponsorCard
                }
                Text("Hashevaynu is a 501(c)(3) non-profit, and all contributions are 100% tax-deductible (Tax ID 11-3295965).")
                    .font(.caption).foregroundStyle(Color.appSecondary).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.top, 8)
            }
            .padding()
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        // Links (PayPal, Call, Email) look and press exactly like the buttons
        // (Copy address, Copy Zelle email): the same plain style, text not blue.
        .buttonStyle(.plain)
        .tint(.primary)
        .navigationTitle("Donate")
        .withMiniPlayer()
    }

    private var zelleCard: some View {
        card {
                    Text("Donate with Zelle").font(.headline)
                    Text("Free and immediate").font(.caption).foregroundStyle(Color.appSecondary)
                    (Text("In your bank’s app, add our email: ") + Text(Links.zelleEmail).bold())
                        .font(.subheadline).foregroundStyle(Color.appSecondary)
                    primary("Copy Zelle email") {
                        UIPasteboard.general.string = Links.zelleEmail
                        toasts.show("Zelle email copied", symbol: "doc.on.doc.fill")
                    }
                }
    }

    private var paypalCard: some View {
        card {
                    Text("Credit card via PayPal").font(.headline)
                    Text("Opens PayPal").font(.caption).foregroundStyle(Color.appSecondary)
                    Text("PayPal keeps a small fee from each donation, and it can take a few days to reach us.")
                        .font(.footnote).foregroundStyle(Color.appSecondary)
                    Link(destination: Links.paypal) { secondaryLabel("Donate with PayPal") }
                }
    }

    private var checkCard: some View {
        card {
                    Text("Mail us a check").font(.headline)
                    (Text("Make checks payable to ") + Text("Hashevaynu").bold()).font(.subheadline).foregroundStyle(Color.appSecondary)
                    Text("Hashevaynu\n144-49 72nd Drive\nFlushing, NY 11367").font(.subheadline)
                    Button {
                        UIPasteboard.general.string = address
                        toasts.show("Address copied", symbol: "doc.on.doc.fill")
                    } label: { secondaryLabel("Copy address") }
                    .buttonStyle(.plain)
                }
    }

    private var sponsorCard: some View {
        card {
                    Text("Sponsor a shiur").font(.headline)
                    Text("Dedicate a shiur l’ilui nishmas a loved one, or as a zechus for parnassah, shidduchim, or a refuah sheleimah. Reach out to donate or sponsor.")
                        .font(.subheadline).foregroundStyle(Color.appSecondary)
                    HStack(spacing: 10) {
                        Link(destination: Links.phone) {
                            Text("Call Rabbi Zak").font(.headline).frame(maxWidth: .infinity).frame(height: 46)
                                .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(.white)
                        }
                        Link(destination: URL(string: "mailto:\(Links.zelleEmail)?subject=Sponsor%20a%20shiur")!) { secondaryLabel("Email us") }
                    }
                }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func primary(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.appBlueFill, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private func secondaryLabel(_ title: String) -> some View {
        Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 46)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            // Color.primary, not .primary: inside a Link, .primary takes the link's blue,
            // which on this grey fails contrast in dark mode.
            .foregroundStyle(Color.primary)
    }
}
