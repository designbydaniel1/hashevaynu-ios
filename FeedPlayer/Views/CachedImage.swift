import SwiftUI
import UIKit

/// Downloads images once and keeps them in memory and on disk.
/// Stands in for AsyncImage, which cancels its download when a lazy grid or row
/// recycles the view and then never tries again, leaving the placeholder for good.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()

    /// NSCache is thread-safe; `inFlight` is guarded by `lock`.
    private let memory = NSCache<NSURL, UIImage>()
    private let lock = NSLock()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 200 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: config)
    }()

    func cached(_ url: URL) -> UIImage? { memory.object(forKey: url as NSURL) }

    func image(for url: URL) async -> UIImage? {
        if let hit = cached(url) { return hit }
        // One shared, unstructured download per URL: a view that disappears mid-load
        // does not cancel it, so the next view to ask gets the finished image.
        let task = download(url)
        let image = await task.value
        lock.withLock { inFlight[url] = nil }
        return image
    }

    private func download(_ url: URL) -> Task<UIImage?, Never> {
        lock.withLock {
            if let existing = inFlight[url] { return existing }
            let task = Task.detached(priority: .userInitiated) { [session, memory] () -> UIImage? in
                for attempt in 0..<3 {
                    if let (data, response) = try? await session.data(from: url),
                       (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
                       let image = UIImage(data: data)?.preparingForDisplay() {
                        memory.setObject(image, forKey: url as NSURL)
                        return image
                    }
                    try? await Task.sleep(nanoseconds: UInt64(400_000_000 * (attempt + 1)))
                }
                return nil
            }
            inFlight[url] = task
            return task
        }
    }
}

/// Scrolls a pushed screen to its top the first time it appears, but not when coming
/// back to it, so See all always opens at the start of the page.
struct OpensAtTop<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Color.clear.frame(height: 0).id("top")
                content()
            }
            .defaultScrollAnchor(.top)
            .startsAtTop(proxy)
        }
    }
}

extension View {
    /// For a pushed page's scroll view or list, whose first view has `.id("top")`:
    /// opens at that top, not wherever the layout settled. Pages opened from Search
    /// arrive while the keyboard is still going down; its height leaving the screen
    /// moved the page part way down. So it scrolls to the top again when the keyboard
    /// has gone (only in the page's first moments, never after the listener scrolls).
    func startsAtTop(_ proxy: ScrollViewProxy) -> some View { modifier(StartsAtTop(proxy: proxy)) }
}

private struct StartsAtTop: ViewModifier {
    let proxy: ScrollViewProxy
    @State private var openedAt: Date?

    func body(content: Content) -> some View {
        content
            .onAppear {
                // Coming back to the page keeps the listener's place.
                guard openedAt == nil else { return }
                openedAt = .now
                top()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                if let openedAt, Date.now.timeIntervalSince(openedAt) < 2 { top() }
            }
    }

    private func top() {
        proxy.scrollTo("top", anchor: .top)
        // Once more after this layout pass, which can still move the content.
        Task { @MainActor in proxy.scrollTo("top", anchor: .top) }
    }
}

/// Drop-in for AsyncImage(url:content:placeholder:), backed by ImageCache.
struct CachedImage<Content: View, Placeholder: View>: View {
    let url: URL?
    let content: (Image) -> Content
    let placeholder: () -> Placeholder
    @State private var image: UIImage?

    init(url: URL?, @ViewBuilder content: @escaping (Image) -> Content, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url
        self.content = content
        self.placeholder = placeholder
        // Show an image already in memory on the first frame, with no flash.
        _image = State(initialValue: url.flatMap { ImageCache.shared.cached($0) })
    }

    var body: some View {
        Group {
            if let image { content(Image(uiImage: image)) } else { placeholder() }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            if let hit = ImageCache.shared.cached(url) { image = hit; return }
            image = nil
            // Keep trying while the tile is on screen: a download that failed in the
            // rush at launch would otherwise leave the placeholder up for good.
            var wait: UInt64 = 2
            while !Task.isCancelled {
                if let loaded = await ImageCache.shared.image(for: url) { image = loaded; return }
                try? await Task.sleep(nanoseconds: wait * 1_000_000_000)
                wait = min(wait * 2, 30)
            }
        }
    }
}
