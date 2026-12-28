import SwiftUI
import WebKit

/// A shiur's video in YouTube's own embedded player, with YouTube's controls.
struct YouTubePlayer: UIViewRepresentable {
    let id: String
    /// Where to start, in seconds.
    let start: TimeInterval
    /// The video's position, about once a second.
    var onTime: (TimeInterval) -> Void
    /// The video started or was paused.
    var onPlaying: (Bool) -> Void
    /// YouTube can't play it here.
    var onError: () -> Void

    /// YouTube asks apps to say who they are with a web address made of the bundle id.
    /// Without it the player shows "Error 153".
    private static let origin = "https://\(Bundle.main.bundleIdentifier ?? "org.hashevaynu.app")"

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(context.coordinator, name: "player")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.scrollView.isScrollEnabled = false
        view.isOpaque = false
        view.backgroundColor = .black
        view.loadHTMLString(page, baseURL: URL(string: Self.origin))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) { context.coordinator.parent = self }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "player")
        view.loadHTMLString("", baseURL: nil)
    }

    private var page: String {
        """
        <!doctype html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p{width:100%;height:100%;border:0}</style>
        </head><body><div id="p"></div>
        <script>
        function send(m) { window.webkit.messageHandlers.player.postMessage(m); }
        var player;
        function onYouTubeIframeAPIReady() {
          player = new YT.Player('p', {
            width: '100%', height: '100%', videoId: '\(id)',
            playerVars: { playsinline: 1, autoplay: 1, rel: 0, start: \(Int(max(0, start))), origin: '\(Self.origin)' },
            events: {
              onReady: function (e) { e.target.playVideo(); },
              // 1: playing. 2: paused. 0: ended.
              onStateChange: function (e) { if (e.data >= 0 && e.data <= 2) send({ playing: e.data === 1 }); },
              onError: function (e) { send({ error: e.data }); }
            }
          });
          setInterval(function () {
            if (player && player.getPlayerState && player.getPlayerState() >= 0) send({ time: player.getCurrentTime() });
          }, 1000);
        }
        </script>
        <script src="https://www.youtube.com/iframe_api"></script>
        </body></html>
        """
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: YouTubePlayer
        init(_ parent: YouTubePlayer) { self.parent = parent }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if let time = body["time"] as? Double, time > 0 { parent.onTime(time) }
            if let playing = body["playing"] as? Bool { parent.onPlaying(playing) }
            // 100: removed or private. 101 and 150: not allowed outside YouTube.
            if let code = body["error"] as? Int, [100, 101, 150].contains(code) { parent.onError() }
        }

        /// The YouTube logo and title open YouTube, not a web page inside the player.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let leaves = action.targetFrame == nil
                || (action.targetFrame?.isMainFrame == true && action.navigationType == .linkActivated)
            if leaves, let url = action.request.url, url.isSecureWebLink {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
