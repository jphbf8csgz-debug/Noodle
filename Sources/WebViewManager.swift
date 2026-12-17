import AppKit
import Foundation
import WebKit

@MainActor
protocol WebViewManagerDelegate: AnyObject {
    func webViewManager(_ manager: WebViewManager, didRequestNewTabWith url: URL)
    func webViewManagerDidUpdateNavigation(_ manager: WebViewManager)
    func webViewManager(_ manager: WebViewManager, didUpdateProgress progress: Double)
    func webViewManager(_ manager: WebViewManager, didUpdateTitle title: String)
    func webViewManager(_ manager: WebViewManager, didFailNavigation error: Error)
    func webViewManager(_ manager: WebViewManager, didDetectLoginPage errorMessage: String?)
    func webViewManagerDidRequestNativeLogin(_ manager: WebViewManager)
    func webViewManager(_ manager: WebViewManager, didUpdateUnreadCount count: Int)
}

private final class WeakScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: WebViewManager?

    init(target: WebViewManager) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }

        let total = body["total"] as? Int
        let rawCourses = body["courses"] as? [[String: String]]

        Task { @MainActor [weak self] in
            guard let target = self?.target else { return }
            switch action {
            case "openNativeLogin":
                target.handleBridgeOpenNativeLogin()
            case "updateUnreadCount":
                if let total {
                    target.handleBridgeUnreadCount(total)
                }
            case "updateCourses":
                if let rawCourses {
                    let parsed = rawCourses.compactMap { dict -> CachedCourse? in
                        guard let t = dict["title"], let u = dict["url"] else { return nil }
                        return CachedCourse(title: t, url: u)
                    }
                    if !parsed.isEmpty {
                        Preferences.shared.cachedCourses = parsed
                    }
                }
            default:
                break
            }
        }
    }
}

@MainActor
final class WebViewManager: NSObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    let downloadManager = DownloadManager()
    weak var delegate: WebViewManagerDelegate?

    private var kvoObservations: [NSKeyValueObservation] = []
    private var pendingCredentials: (username: String, password: String)?

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        let contentController = WKUserContentController()
        config.userContentController = contentController

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.allowsMagnification = true
        wv.pageZoom = Preferences.shared.pageZoom
        wv.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

        self.webView = wv
        super.init()

        contentController.add(WeakScriptMessageProxy(target: self), name: "hdaBridge")

        wv.navigationDelegate = self
        wv.uiDelegate = self

        installUserScripts()
        setupObservers()
    }

    func handleBridgeOpenNativeLogin() {
        delegate?.webViewManagerDidRequestNativeLogin(self)
    }

    func handleBridgeUnreadCount(_ count: Int) {
        delegate?.webViewManager(self, didUpdateUnreadCount: count)
    }

    func submitLogin(username: String, password: String) {
        let payload: [String: String] = ["u": username, "p": password]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: []),
              let json = String(data: data, encoding: .utf8) else { return }

        let js = "(function(){ var d = \(json); return window.__hdaWrapper ? window.__hdaWrapper.submitLogin(d.u, d.p) : false; })();"
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            Task { @MainActor in
                let submitted = (result as? Bool) ?? false
                if !submitted {
                    self?.pendingCredentials = (username, password)
                    self?.load(url: Preferences.loginURL)
                }
            }
        }
    }

    deinit {
        kvoObservations.removeAll()
    }

    private func cleanPageTitle(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffixes = [
            " | Moodlekurse der Hochschule Darmstadt",
            " - Moodlekurse der Hochschule Darmstadt",
            "Moodlekurse der Hochschule Darmstadt"
        ]
        for s in suffixes where t.hasSuffix(s) && t.count > s.count {
            t = String(t.dropLast(s.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        for prefix in ["Kursübersicht: ", "Course Overview: ", "Kursteil: ", "Course Section: "] {
            if t.hasPrefix(prefix) && t.count > prefix.count {
                t = String(t.dropFirst(prefix.count))
            }
        }
        return t.isEmpty ? "h_da Moodle" : t
    }

    private func setupObservers() {
        kvoObservations.append(webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
            Task { @MainActor in
                guard let self else { return }
                self.delegate?.webViewManager(self, didUpdateProgress: wv.estimatedProgress)
            }
        })

        kvoObservations.append(webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
            Task { @MainActor in
                guard let self else { return }
                let cleaned = self.cleanPageTitle(wv.title ?? "")
                self.delegate?.webViewManager(self, didUpdateTitle: cleaned)
            }
        })

        kvoObservations.append(webView.observe(\.url, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.delegate?.webViewManagerDidUpdateNavigation(self)
            }
        })

        kvoObservations.append(webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.delegate?.webViewManagerDidUpdateNavigation(self)
            }
        })

        kvoObservations.append(webView.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.delegate?.webViewManagerDidUpdateNavigation(self)
            }
        })

        kvoObservations.append(webView.observe(\.isLoading, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.delegate?.webViewManagerDidUpdateNavigation(self)
            }
        })
    }

    // MARK: - CSS / JS State Injection

    private func buildApplyStateScript() -> String {
        let prefs = Preferences.shared
        let payload: [String: Any] = [
            "clean": prefs.cleanCSSEnabled,
            "theme": prefs.effectiveCSSTheme,
            "focus": prefs.focusModeEnabled,
            "wide": prefs.wideLayoutEnabled,
            "baseCSS": prefs.bundledCleanCSS,
            "accentCSS": prefs.generatedAccentOverrideCSS,
            "customCSS": prefs.userCustomCSS
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: []),
              let json = String(data: data, encoding: .utf8) else {
            return ""
        }
        return "if (window.__hdaWrapper) { window.__hdaWrapper.applyState(\(json)); }"
    }

    func installUserScripts() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()

        let injectJS = Preferences.shared.bundledInjectJS
        if !injectJS.isEmpty {
            let bootScript = WKUserScript(
                source: injectJS,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            controller.addUserScript(bootScript)
        }

        let applyJS = buildApplyStateScript()
        if !applyJS.isEmpty {
            let stateScript = WKUserScript(
                source: applyJS,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            controller.addUserScript(stateScript)
        }
    }

    func syncAppearanceAndStylesLive() {
        installUserScripts()
        webView.pageZoom = Preferences.shared.pageZoom
        let applyJS = buildApplyStateScript()
        guard !applyJS.isEmpty else { return }
        webView.evaluateJavaScript(applyJS, completionHandler: nil)
    }

    // MARK: - Navigation Helpers

    func load(url: URL) {
        let request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30)
        webView.load(request)
    }

    func downloadCurrentResource() {
        guard let url = webView.url else { return }
        let request = URLRequest(url: url)
        webView.startDownload(using: request) { [weak self] download in
            MainActor.assumeIsolated {
                self?.downloadManager.attach(to: download)
            }
        }
    }

    func startDownload(of url: URL) {
        webView.startDownload(using: URLRequest(url: url)) { [weak self] download in
            MainActor.assumeIsolated {
                self?.downloadManager.attach(to: download)
            }
        }
    }

    private func looksLikeFileDownload(_ url: URL) -> Bool {
        let query = url.query?.lowercased() ?? ""
        if query.contains("forcedownload=1") { return true }
        let path = url.path.lowercased()
        return path.contains("/mod/folder/download_folder.php")
    }

    private func isInternalURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return true }
        if ["about", "blob", "data", "javascript"].contains(scheme) {
            return true
        }
        guard let host = url.host?.lowercased() else { return false }
        if host == "h-da.de" || host.hasSuffix(".h-da.de") {
            return true
        }
        if host.contains("shibboleth") || host.contains("dfn.de") || host.contains("aai.") {
            return true
        }
        return false
    }

    // MARK: - WKNavigationDelegate

    nonisolated func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        Task { @MainActor in
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }

            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }

            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            if isMainFrame && navigationAction.navigationType == .linkActivated {
                if !isInternalURL(url) {
                    NSWorkspace.shared.open(url)
                    decisionHandler(.cancel)
                    return
                }
                // Command-click or middle-click opens internal Moodle link in a new native Tab!
                if navigationAction.modifierFlags.contains(.command) || navigationAction.buttonNumber == 2 {
                    delegate?.webViewManager(self, didRequestNewTabWith: url)
                    decisionHandler(.cancel)
                    return
                }
            }

            decisionHandler(.allow)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) {
        Task { @MainActor in
            if let httpResponse = navigationResponse.response as? HTTPURLResponse {
                let disposition = (httpResponse.value(forHTTPHeaderField: "Content-Disposition") ?? "").lowercased()
                if disposition.contains("attachment") {
                    decisionHandler(.download)
                    return
                }
            }

            if !navigationResponse.canShowMIMEType {
                decisionHandler(.download)
                return
            }

            if let mime = navigationResponse.response.mimeType?.lowercased() {
                let forceDownloadMimes: Set<String> = [
                    "application/zip",
                    "application/x-zip-compressed",
                    "application/x-rar-compressed",
                    "application/x-7z-compressed",
                    "application/x-tar",
                    "application/gzip",
                    "application/octet-stream",
                    "application/msword",
                    "application/vnd.ms-excel",
                    "application/vnd.ms-powerpoint",
                    "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                    "application/vnd.openxmlformats-officedocument.presentationml.presentation"
                ]
                if forceDownloadMimes.contains(mime) {
                    decisionHandler(.download)
                    return
                }
            }

            decisionHandler(.allow)
        }
    }

    // WebKit fragt den Download-Delegate direkt nach diesem Callback nach dem Zielpfad.
    // Wird der Delegate erst asynchron (Task) gesetzt, ist er in diesem Moment noch nil
    // und WebKit bricht den Download stillschweigend ab. Deshalb synchron zuweisen –
    // WebKit ruft diese Delegate-Methoden immer auf dem Main Thread auf.
    nonisolated func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        MainActor.assumeIsolated {
            downloadManager.attach(to: download)
        }
    }

    nonisolated func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        MainActor.assumeIsolated {
            downloadManager.attach(to: download)
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            syncAppearanceAndStylesLive()
            delegate?.webViewManagerDidUpdateNavigation(self)

            if let creds = pendingCredentials {
                pendingCredentials = nil
                submitLogin(username: creds.username, password: creds.password)
                return
            }

            let js = "window.__hdaWrapper ? window.__hdaWrapper.getLoginPageInfo() : null"
            if let result = try? await webView.evaluateJavaScript(js),
               let info = result as? [String: Any] {
                let isLoginRoute = (info["isLoginRoute"] as? Bool) ?? false
                let hasForm = (info["hasForm"] as? Bool) ?? false
                let errorText = (info["errorText"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if isLoginRoute && hasForm {
                    delegate?.webViewManager(self, didDetectLoginPage: errorText?.isEmpty == false ? errorText : nil)
                }
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            let nsErr = error as NSError
            if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled { return }
            if nsErr.domain == "WebKitErrorDomain" && (nsErr.code == 102 || nsErr.code == 204) { return }
            delegate?.webViewManager(self, didFailNavigation: error)
        }
    }

    // MARK: - WKUIDelegate (Popups, File Upload, JS Alerts)

    nonisolated func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        Task { @MainActor in
            guard let url = navigationAction.request.url else { return }
            // Datei-Links mit target="_blank" (z. B. pluginfile.php?forcedownload=1)
            // direkt herunterladen statt einen leeren Tab zu öffnen.
            if isInternalURL(url) && looksLikeFileDownload(url) {
                startDownload(of: url)
                return
            }
            if isInternalURL(url) {
                delegate?.webViewManager(self, didRequestNewTabWith: url)
            } else {
                NSWorkspace.shared.open(url)
            }
        }
        return nil
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void
    ) {
        Task { @MainActor in
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = parameters.allowsDirectories
            panel.allowsMultipleSelection = parameters.allowsMultipleSelection
            panel.prompt = "Auswählen"

            if let window = webView.window {
                panel.beginSheetModal(for: window) { response in
                    completionHandler(response == .OK ? panel.urls : nil)
                }
            } else {
                let response = panel.runModal()
                completionHandler(response == .OK ? panel.urls : nil)
            }
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable () -> Void
    ) {
        Task { @MainActor in
            let alert = NSAlert()
            alert.messageText = "h_da Moodle"
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            if let window = webView.window {
                alert.beginSheetModal(for: window) { _ in completionHandler() }
            } else {
                alert.runModal()
                completionHandler()
            }
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        Task { @MainActor in
            let alert = NSAlert()
            alert.messageText = "h_da Moodle"
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Abbrechen")
            if let window = webView.window {
                alert.beginSheetModal(for: window) { response in
                    completionHandler(response == .alertFirstButtonReturn)
                }
            } else {
                let response = alert.runModal()
                completionHandler(response == .alertFirstButtonReturn)
            }
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (String?) -> Void
    ) {
        Task { @MainActor in
            let alert = NSAlert()
            alert.messageText = "h_da Moodle"
            alert.informativeText = prompt
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Abbrechen")

            let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            input.stringValue = defaultText ?? ""
            alert.accessoryView = input

            if let window = webView.window {
                alert.beginSheetModal(for: window) { response in
                    completionHandler(response == .alertFirstButtonReturn ? input.stringValue : nil)
                }
            } else {
                let response = alert.runModal()
                completionHandler(response == .alertFirstButtonReturn ? input.stringValue : nil)
            }
        }
    }
}
