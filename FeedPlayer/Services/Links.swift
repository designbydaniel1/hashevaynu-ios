import Foundation

/// Hashevaynu contact details and links (from hashevaynu.org).
enum Links {
    static let website = URL(string: "https://www.hashevaynu.org")!
    static let donate = URL(string: "https://www.hashevaynu.org/donate")!
    static let dedications = URL(string: "https://www.hashevaynu.org/dedications")!
    static let ask = URL(string: "https://www.hashevaynu.org/ask")!
    static let about = URL(string: "https://www.hashevaynu.org/about")!
    static let paypal = URL(string: "https://www.paypal.com/cgi-bin/webscr?cmd=_s-xclick&hosted_button_id=DTRNRQ9PSQR7N")!
    static let zelleEmail = "hashevaynu4u@gmail.com"

    static let announcementsWhatsApp = URL(string: "https://chat.whatsapp.com/L8jzrAuS89X3wQ9pT5zcR9")!
    static let mishnahBerurahWhatsApp = URL(string: "https://chat.whatsapp.com/KDwNUA3REVJI8Jo5Nk3KkG")!
    static let dafWhatsApp = URL(string: "https://chat.whatsapp.com/GQ7aFSgUHTTI7say5d1Tyc")!

    static let phoneDisplay = "646-591-7025"
    static let phone = URL(string: "tel:6465917025")!
    static let hallPhoneDisplay = "917-415-3536"
    static let hallPhone = URL(string: "tel:9174153536")!
    static let email = URL(string: "mailto:hashevaynu4u@gmail.com")!
    /// Assorted Halachos: a question for Rabbi Avi, subject filled in.
    static let askHalacha = URL(string: "mailto:avizakutinsky@gmail.com?subject=Assorted%20Halachos%20Question")!
    static let address = "144-49 72nd Dr, Flushing, NY 11367"
    static let maps = URL(string: "https://maps.apple.com/?q=Hashevaynu&address=144-49+72nd+Dr,+Flushing,+NY+11367")!

    static let youtube = URL(string: "https://www.youtube.com/@Hashevaynu")!
    static let instagram = URL(string: "https://www.instagram.com/hashevaynu4u")!
    static let spotify = URL(string: "https://open.spotify.com/show/27smcGB1c2EglhPtJs7N6X")!
    static let applePodcasts = URL(string: "https://podcasts.apple.com/us/podcast/hashevaynu-daf-yomi-shiurims/id1515644306")!
    /// More > Send us feedback: opens Mail with this address and subject filled in.
    static let feedback = URL(string: "mailto:hashevaynutech@gmail.com?subject=Hashevaynu%20app%20feedback")!

    /// What "Share the app" sends: the App Store page.
    static let shareApp = URL(string: "https://apps.apple.com/us/app/hashevaynu/id6842759388")!

    static let soundcloud = URL(string: "https://soundcloud.com/user-964674366-190790323")!
}
