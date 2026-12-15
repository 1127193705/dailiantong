import SwiftUI
import WebKit
import UIKit
import UniformTypeIdentifiers

@main
struct DailiantongApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

final class WebViewStore: ObservableObject {
    let webView: WKWebView
    private var didLoad = false
    init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.websiteDataStore = .default()
        let ua = config.applicationNameForUserAgent ?? ""
        config.applicationNameForUserAgent = "\(ua) DailiantongApp/1.0"
        webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
    }
    func loadIfNeeded(_ url: URL) {
        guard !didLoad else { return }
        didLoad = true
        webView.load(URLRequest(url: url))
    }
}

struct ContentView: View {
    @StateObject private var store = WebViewStore()
    @State private var isLoading = false
    @State private var progress: Double = 0
    @State private var canGoBack = false
    @State private var canGoForward = false
    private let homeURL = URL(string: "https://m.dailiantong.com/#/pages/notice/notice")!

    var body: some View {
        NavigationView {
            ZStack(alignment: .top) {
                WebView(webView: store.webView,
                        isLoading: $isLoading,
                        progress: $progress,
                        canGoBack: $canGoBack,
                        canGoForward: $canGoForward)
                    .ignoresSafeArea(.keyboard)
                if isLoading && progress < 1.0 {
                    ProgressView(value: progress).progressViewStyle(.linear).frame(height: 2)
                }
            }
            .navigationTitle("通知")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { if store.webView.canGoBack { store.webView.goBack() } }
                        label: { Image(systemName: "chevron.left") }
                        .disabled(!canGoBack)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { store.webView.reload() } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { store.loadIfNeeded(homeURL) }
    }
}

struct WebView: UIViewRepresentable {
    let webView: WKWebView
    @Binding var isLoading: Bool
    @Binding var progress: Double
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.addObserver(context.coordinator, forKeyPath: "estimatedProgress", options: .new, context: nil)
        webView.addObserver(context.coordinator, forKeyPath: "canGoBack", options: .new, context: nil)
        webView.addObserver(context.coordinator, forKeyPath: "canGoForward", options: .new, context: nil)
        return webView
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.removeObserver(coordinator, forKeyPath: "estimatedProgress")
        uiView.removeObserver(coordinator, forKeyPath: "canGoBack")
        uiView.removeObserver(coordinator, forKeyPath: "canGoForward")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: WebView
        init(_ parent: WebView) { self.parent = parent }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation n: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = true }
        }
        func webView(_ webView: WKWebView, didFinish n: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = false; self.parent.progress = 1.0 }
        }
        func webView(_ webView: WKWebView, didFail n: WKNavigation!, withError e: Error) {
            DispatchQueue.main.async { self.parent.isLoading = false }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
            DispatchQueue.main.async { self.parent.isLoading = false }
        }

        override func observeValue(forKeyPath kp: String?, of obj: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
            guard let kp = kp else { return }
            DispatchQueue.main.async {
                switch kp {
                case "estimatedProgress": self.parent.progress = self.parent.webView.estimatedProgress
                case "canGoBack": self.parent.canGoBack = self.parent.webView.canGoBack
                case "canGoForward": self.parent.canGoForward = self.parent.webView.canGoForward
                default: break
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor nav: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = nav.request.url else { decisionHandler(.allow); return }
            let scheme = url.scheme?.lowercased() ?? ""
            if ["tel","mailto","sms","weixin","alipay","alipays"].contains(scheme) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage msg: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let a = UIAlertController(title: nil, message: msg, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler() })
            rootVC()?.present(a, animated: true)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage msg: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let a = UIAlertController(title: nil, message: msg, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            a.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
            rootVC()?.present(a, animated: true)
        }

        func webView(_ webView: WKWebView, createWebViewWith cfg: WKWebViewConfiguration, for nav: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if nav.targetFrame == nil { webView.load(nav.request) }
            return nil
        }

        func webView(_ webView: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
            picker.allowsMultipleSelection = p.allowsMultipleSelection
            picker.delegate = DocumentPickerBridge.shared
            DocumentPickerBridge.shared.onPick = { urls in completionHandler(urls) }
            rootVC()?.present(picker, animated: true)
        }

        private func rootVC() -> UIViewController? {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first(where: { $0.isKeyWindow })?.rootViewController
        }
    }
}

final class DocumentPickerBridge: NSObject, UIDocumentPickerDelegate {
    static let shared = DocumentPickerBridge()
    var onPick: (([URL]?) -> Void)?
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        onPick?(urls); onPick = nil
    }
    func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) {
        onPick?(nil); onPick = nil
    }
}
