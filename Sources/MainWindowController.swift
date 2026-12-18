import AppKit
import Foundation
import WebKit

private extension NSToolbarItem.Identifier {
    static let navBackForward = NSToolbarItem.Identifier("hda.navBackForward")
    static let reload = NSToolbarItem.Identifier("hda.reload")
    static let quickSwitcher = NSToolbarItem.Identifier("hda.quickSwitcher")
    static let quickNav = NSToolbarItem.Identifier("hda.quickNav")
    static let login = NSToolbarItem.Identifier("hda.login")
    static let cleanCSS = NSToolbarItem.Identifier("hda.cleanCSS")
    static let theme = NSToolbarItem.Identifier("hda.theme")
    static let settings = NSToolbarItem.Identifier("hda.settings")
    static let openInBrowser = NSToolbarItem.Identifier("hda.openInBrowser")
}

private final class BackdropDismissView: NSView {
    var onMouseDown: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onMouseDown?()
    }
}

@MainActor
final class MainWindowController: NSWindowController, NSToolbarDelegate, NSWindowDelegate, WebViewManagerDelegate, DownloadManagerDelegate, NSSearchFieldDelegate {

    let webManager = WebViewManager()
    var onRequestNewTab: ((URL, NSWindow?) -> Void)?
    var onWindowClosed: ((MainWindowController) -> Void)?
    var onUnreadCountUpdated: ((Int) -> Void)?

    // Toolbar controls
    private var backForwardControl: NSSegmentedControl!
    private var reloadButton: NSButton!
    private var quickNavControl: NSSegmentedControl!
    private var cleanCSSButton: NSButton!
    private var themeButton: NSButton!

    // Progress Bar
    private let progressBar = NSView()
    private var progressWidthConstraint: NSLayoutConstraint!

    // Find Bar (⌘F)
    private let findContainer = NSVisualEffectView()
    private let findField = NSSearchField()
    private var lastSearchQuery: String = ""

    // Quick Switcher (⌘K)
    private let switcherBackdrop = BackdropDismissView()
    private let quickSwitcherView = QuickSwitcherView(frame: .zero)

    // Download / Status Toast
    private let toastContainer = NSVisualEffectView()
    private let toastIcon = NSImageView()
    private let toastTitle = NSTextField(labelWithString: "")
    private let toastSubtitle = NSTextField(labelWithString: "")
    private let toastOpenButton = NSButton()
    private let toastRevealButton = NSButton()
    private let toastCloseButton = NSButton()
    private var toastHideWorkItem: DispatchWorkItem?
    private var lastDownloadedURL: URL?

    private var prefsObserver: NSObjectProtocol?
    private var activeLoginSheet: LoginSheetController?
    private var dismissedAutoLoginForCurrentPage = false

    init(initialURL: URL = Preferences.baseURL, isPrimaryWindow: Bool = true, loadImmediately: Bool = true) {
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 840),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 780, height: 540)
        window.title = "h_da Moodle"
        window.tab.title = "h_da Moodle"
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "HdaMoodleBrowserTab"
        window.isReleasedWhenClosed = false
        if isPrimaryWindow {
            window.setFrameAutosaveName("HdaMoodleMainWindow")
        }
        window.center()

        super.init(window: window)
        window.delegate = self

        webManager.delegate = self
        webManager.downloadManager.delegate = self

        setupToolbar()
        setupContentLayout()
        setupFindBar()
        setupQuickSwitcher()
        setupDownloadToast()
        updateToolbarStates()

        prefsObserver = NotificationCenter.default.addObserver(
            forName: Preferences.changedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.webManager.syncAppearanceAndStylesLive()
                self?.progressBar.layer?.backgroundColor = Preferences.shared.currentAccentNSColor.cgColor
                self?.updateToolbarStates()
            }
        }

        if loadImmediately {
            webManager.load(url: initialURL)
        }
    }

    /// Zeigt eine native Status-Seite (z. B. „Verbinde mit h_da-VPN…“) statt einer weißen Fläche.
    func showConnectionStatus(title: String, message: String, isWorking: Bool) {
        webManager.showStatusPage(title: title, message: message, isWorking: isWorking)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let obs = prefsObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // Native macOS "+" tab bar button support
    @objc override func newWindowForTab(_ sender: Any?) {
        onRequestNewTab?(Preferences.shared.startPage.url, window)
    }

    // MARK: - Toolbar Setup

    private func setupToolbar() {
        let toolbar = NSToolbar(identifier: "HdaMoodleToolbarV2")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window?.toolbar = toolbar
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .navBackForward,
            .reload,
            .quickSwitcher,
            .flexibleSpace,
            .quickNav,
            .flexibleSpace,
            .login,
            .cleanCSS,
            .theme,
            .settings,
            .openInBrowser
        ]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)

        switch itemIdentifier {
        case .navBackForward:
            let images = [
                NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Zurück")!,
                NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Vorwärts")!
            ]
            let seg = NSSegmentedControl(images: images, trackingMode: .momentary, target: self, action: #selector(handleBackForward(_:)))
            seg.segmentStyle = .separated
            seg.setWidth(32, forSegment: 0)
            seg.setWidth(32, forSegment: 1)
            seg.setEnabled(false, forSegment: 0)
            seg.setEnabled(false, forSegment: 1)
            backForwardControl = seg
            item.view = seg
            item.label = "Navigation"
            item.toolTip = "Zurück / Vorwärts (⌘[ / ⌘])"

        case .reload:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Neu laden")!,
                target: self,
                action: #selector(handleReloadOrStop(_:))
            )
            btn.bezelStyle = .texturedRounded
            reloadButton = btn
            item.view = btn
            item.label = "Neu laden"
            item.toolTip = "Seite neu laden (⌘R)"

        case .quickSwitcher:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Kurs-Switcher")!,
                target: self,
                action: #selector(toggleQuickSwitcher)
            )
            btn.bezelStyle = .texturedRounded
            item.view = btn
            item.label = "Schnellsuche"
            item.toolTip = "Kurs-Switcher & Schnellbefehle (⌘K)"

        case .quickNav:
            let labels = ["Dashboard", "Kurse", "Kalender", "Nachrichten", "Motion Pictures"]
            let seg = NSSegmentedControl(labels: labels, trackingMode: .selectOne, target: self, action: #selector(handleQuickNav(_:)))
            seg.segmentStyle = .texturedRounded
            quickNavControl = seg
            item.view = seg
            item.label = "Schnellzugriff"
            item.toolTip = "Direkt zu Dashboard (⌘2), Kursen (⌘3), Kalender (⌘4), Nachrichten (⌘5) oder den Motion-Pictures-Kursen (⌘7)"

        case .login:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "key.fill", accessibilityDescription: "Anmelden mit Apple Passwörtern")!,
                target: self,
                action: #selector(presentNativeLoginSheet)
            )
            btn.bezelStyle = .texturedRounded
            item.view = btn
            item.label = "Anmelden"
            item.toolTip = "Anmelden mit Apple Passwörtern (⌘⇧L)"

        case .cleanCSS:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Clean CSS")!,
                target: self,
                action: #selector(toggleCleanCSS)
            )
            btn.bezelStyle = .texturedRounded
            cleanCSSButton = btn
            item.view = btn
            item.label = "Clean CSS"
            item.toolTip = "Aufgeräumtes CSS ein-/ausschalten (⌘⇧C)"

        case .theme:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "Design")!,
                target: self,
                action: #selector(cycleThemeMode)
            )
            btn.bezelStyle = .texturedRounded
            themeButton = btn
            item.view = btn
            item.label = "Design"
            item.toolTip = "Design wechseln: System / Hell / Dunkel"

        case .settings:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Einstellungen")!,
                target: self,
                action: #selector(openSettingsWindow)
            )
            btn.bezelStyle = .texturedRounded
            item.view = btn
            item.label = "Einstellungen"
            item.toolTip = "Einstellungen & Akzentfarbe öffnen (⌘,)"

        case .openInBrowser:
            let btn = NSButton(
                image: NSImage(systemSymbolName: "safari", accessibilityDescription: "Im Browser öffnen")!,
                target: self,
                action: #selector(openCurrentURLInBrowser)
            )
            btn.bezelStyle = .texturedRounded
            item.view = btn
            item.label = "Browser"
            item.toolTip = "Aktuelle Seite im Standardbrowser öffnen (⌘⇧O)"

        default:
            return nil
        }

        return item
    }

    // MARK: - Content Layout

    private func setupContentLayout() {
        guard let contentView = window?.contentView else { return }

        let webView = webManager.webView
        webView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(webView)

        progressBar.wantsLayer = true
        progressBar.layer?.backgroundColor = Preferences.shared.currentAccentNSColor.cgColor
        progressBar.alphaValue = 0
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(progressBar)

        progressWidthConstraint = progressBar.widthAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            progressBar.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor),
            progressBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 2.5),
            progressWidthConstraint
        ])
    }

    // MARK: - Quick Switcher (⌘K)

    private func setupQuickSwitcher() {
        guard let contentView = window?.contentView else { return }

        switcherBackdrop.wantsLayer = true
        switcherBackdrop.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.18).cgColor
        switcherBackdrop.isHidden = true
        switcherBackdrop.translatesAutoresizingMaskIntoConstraints = false
        switcherBackdrop.onMouseDown = { [weak self] in
            self?.hideQuickSwitcher()
        }

        quickSwitcherView.isHidden = true
        quickSwitcherView.translatesAutoresizingMaskIntoConstraints = false
        quickSwitcherView.onDismiss = { [weak self] in
            self?.hideQuickSwitcher()
        }
        quickSwitcherView.onSelect = { [weak self] item, openInNewTab in
            guard let self else { return }
            self.hideQuickSwitcher()
            switch item.action {
            case .openURL(let url):
                if openInNewTab {
                    self.onRequestNewTab?(url, self.window)
                } else {
                    self.webManager.load(url: url)
                }
            case .openSettings:
                SettingsWindowController.shared.show()
            case .toggleCleanCSS:
                self.toggleCleanCSS()
            case .cycleTheme:
                self.cycleThemeMode()
            }
        }

        contentView.addSubview(switcherBackdrop)
        contentView.addSubview(quickSwitcherView)

        NSLayoutConstraint.activate([
            switcherBackdrop.topAnchor.constraint(equalTo: contentView.topAnchor),
            switcherBackdrop.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            switcherBackdrop.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            switcherBackdrop.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            quickSwitcherView.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor, constant: 42),
            quickSwitcherView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            quickSwitcherView.widthAnchor.constraint(equalToConstant: 560),
            quickSwitcherView.heightAnchor.constraint(equalToConstant: 370)
        ])
    }

    @objc func toggleQuickSwitcher() {
        if quickSwitcherView.isHidden {
            showQuickSwitcher()
        } else {
            hideQuickSwitcher()
        }
    }

    func showQuickSwitcher() {
        hideFindBar()
        quickSwitcherView.reloadCatalog()
        switcherBackdrop.isHidden = false
        quickSwitcherView.isHidden = false
        quickSwitcherView.focusSearchField(in: window)
    }

    func hideQuickSwitcher() {
        switcherBackdrop.isHidden = true
        quickSwitcherView.isHidden = true
        window?.makeFirstResponder(webManager.webView)
    }

    // MARK: - In-Page Find Bar (⌘F)

    private func setupFindBar() {
        guard let contentView = window?.contentView else { return }

        findContainer.material = .hudWindow
        findContainer.blendingMode = .withinWindow
        findContainer.state = .active
        findContainer.wantsLayer = true
        findContainer.layer?.cornerRadius = 10
        findContainer.layer?.borderWidth = 1
        findContainer.layer?.borderColor = NSColor.separatorColor.cgColor
        findContainer.isHidden = true
        findContainer.translatesAutoresizingMaskIntoConstraints = false

        findField.placeholderString = "Auf Seite suchen…"
        findField.delegate = self
        findField.target = self
        findField.action = #selector(findNext)
        findField.translatesAutoresizingMaskIntoConstraints = false

        let prevBtn = NSButton(
            image: NSImage(systemSymbolName: "chevron.up", accessibilityDescription: "Vorheriges")!,
            target: self,
            action: #selector(findPrevious)
        )
        prevBtn.bezelStyle = .inline
        prevBtn.isBordered = false
        prevBtn.translatesAutoresizingMaskIntoConstraints = false

        let nextBtn = NSButton(
            image: NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Nächstes")!,
            target: self,
            action: #selector(findNext)
        )
        nextBtn.bezelStyle = .inline
        nextBtn.isBordered = false
        nextBtn.translatesAutoresizingMaskIntoConstraints = false

        let closeBtn = NSButton(
            image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Schließen")!,
            target: self,
            action: #selector(hideFindBar)
        )
        closeBtn.bezelStyle = .inline
        closeBtn.isBordered = false
        closeBtn.translatesAutoresizingMaskIntoConstraints = false

        findContainer.addSubview(findField)
        findContainer.addSubview(prevBtn)
        findContainer.addSubview(nextBtn)
        findContainer.addSubview(closeBtn)
        contentView.addSubview(findContainer)

        NSLayoutConstraint.activate([
            findContainer.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor, constant: 12),
            findContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            findContainer.heightAnchor.constraint(equalToConstant: 40),

            findField.leadingAnchor.constraint(equalTo: findContainer.leadingAnchor, constant: 10),
            findField.centerYAnchor.constraint(equalTo: findContainer.centerYAnchor),
            findField.widthAnchor.constraint(equalToConstant: 210),

            prevBtn.leadingAnchor.constraint(equalTo: findField.trailingAnchor, constant: 6),
            prevBtn.centerYAnchor.constraint(equalTo: findContainer.centerYAnchor),
            prevBtn.widthAnchor.constraint(equalToConstant: 24),

            nextBtn.leadingAnchor.constraint(equalTo: prevBtn.trailingAnchor, constant: 2),
            nextBtn.centerYAnchor.constraint(equalTo: findContainer.centerYAnchor),
            nextBtn.widthAnchor.constraint(equalToConstant: 24),

            closeBtn.leadingAnchor.constraint(equalTo: nextBtn.trailingAnchor, constant: 4),
            closeBtn.trailingAnchor.constraint(equalTo: findContainer.trailingAnchor, constant: -8),
            closeBtn.centerYAnchor.constraint(equalTo: findContainer.centerYAnchor),
            closeBtn.widthAnchor.constraint(equalToConstant: 24)
        ])
    }

    @objc func showFindBar() {
        if !quickSwitcherView.isHidden {
            hideQuickSwitcher()
        }
        findContainer.isHidden = false
        window?.makeFirstResponder(findField)
        findField.selectText(nil)
    }

    @objc func hideFindBar() {
        findContainer.isHidden = true
        lastSearchQuery = ""
        webManager.webView.evaluateJavaScript("window.getSelection().removeAllRanges();", completionHandler: nil)
        window?.makeFirstResponder(webManager.webView)
    }

    @objc func findNext() {
        performFind(backwards: false)
    }

    @objc func findPrevious() {
        performFind(backwards: true)
    }

    private func performFind(backwards: Bool) {
        let query = findField.stringValue
        guard !query.isEmpty else { return }
        lastSearchQuery = query
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = false
        config.wraps = true
        webManager.webView.find(query, configuration: config) { _ in }
    }

    func controlTextDidChange(_ obj: Notification) {
        if let field = obj.object as? NSSearchField, field === findField {
            if field.stringValue.isEmpty {
                webManager.webView.evaluateJavaScript("window.getSelection().removeAllRanges();", completionHandler: nil)
            } else {
                performFind(backwards: false)
            }
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            hideFindBar()
            return true
        }
        return false
    }

    // MARK: - Download Toast

    private func setupDownloadToast() {
        guard let contentView = window?.contentView else { return }

        toastContainer.material = .hudWindow
        toastContainer.blendingMode = .withinWindow
        toastContainer.state = .active
        toastContainer.wantsLayer = true
        toastContainer.layer?.cornerRadius = 12
        toastContainer.layer?.borderWidth = 1
        toastContainer.layer?.borderColor = NSColor.separatorColor.cgColor
        toastContainer.isHidden = true
        toastContainer.translatesAutoresizingMaskIntoConstraints = false

        toastIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        toastIcon.translatesAutoresizingMaskIntoConstraints = false

        toastTitle.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        toastTitle.lineBreakMode = .byTruncatingMiddle
        toastTitle.translatesAutoresizingMaskIntoConstraints = false

        toastSubtitle.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        toastSubtitle.textColor = .secondaryLabelColor
        toastSubtitle.lineBreakMode = .byTruncatingTail
        toastSubtitle.translatesAutoresizingMaskIntoConstraints = false

        toastOpenButton.title = "Öffnen"
        toastOpenButton.bezelStyle = .rounded
        toastOpenButton.controlSize = .small
        toastOpenButton.target = self
        toastOpenButton.action = #selector(openLastDownloadedFile)
        toastOpenButton.translatesAutoresizingMaskIntoConstraints = false

        toastRevealButton.title = "Finder"
        toastRevealButton.bezelStyle = .rounded
        toastRevealButton.controlSize = .small
        toastRevealButton.target = self
        toastRevealButton.action = #selector(revealLastDownloadedFile)
        toastRevealButton.translatesAutoresizingMaskIntoConstraints = false

        toastCloseButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Schließen")
        toastCloseButton.bezelStyle = .inline
        toastCloseButton.isBordered = false
        toastCloseButton.target = self
        toastCloseButton.action = #selector(hideDownloadToast)
        toastCloseButton.translatesAutoresizingMaskIntoConstraints = false

        toastContainer.addSubview(toastIcon)
        toastContainer.addSubview(toastTitle)
        toastContainer.addSubview(toastSubtitle)
        toastContainer.addSubview(toastOpenButton)
        toastContainer.addSubview(toastRevealButton)
        toastContainer.addSubview(toastCloseButton)
        contentView.addSubview(toastContainer)

        NSLayoutConstraint.activate([
            toastContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),
            toastContainer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
            toastContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 420),

            toastIcon.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 12),
            toastIcon.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            toastIcon.widthAnchor.constraint(equalToConstant: 24),
            toastIcon.heightAnchor.constraint(equalToConstant: 24),

            toastTitle.topAnchor.constraint(equalTo: toastContainer.topAnchor, constant: 10),
            toastTitle.leadingAnchor.constraint(equalTo: toastIcon.trailingAnchor, constant: 10),
            toastTitle.trailingAnchor.constraint(lessThanOrEqualTo: toastOpenButton.leadingAnchor, constant: -10),

            toastSubtitle.topAnchor.constraint(equalTo: toastTitle.bottomAnchor, constant: 2),
            toastSubtitle.leadingAnchor.constraint(equalTo: toastTitle.leadingAnchor),
            toastSubtitle.trailingAnchor.constraint(lessThanOrEqualTo: toastOpenButton.leadingAnchor, constant: -10),
            toastSubtitle.bottomAnchor.constraint(equalTo: toastContainer.bottomAnchor, constant: -10),

            toastOpenButton.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            toastOpenButton.trailingAnchor.constraint(equalTo: toastRevealButton.leadingAnchor, constant: -6),

            toastRevealButton.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            toastRevealButton.trailingAnchor.constraint(equalTo: toastCloseButton.leadingAnchor, constant: -6),

            toastCloseButton.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            toastCloseButton.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -10),
            toastCloseButton.widthAnchor.constraint(equalToConstant: 20)
        ])
    }

    private func showToast(iconName: String, tint: NSColor, title: String, subtitle: String, showActions: Bool, autoHideSeconds: Double?) {
        toastHideWorkItem?.cancel()

        toastIcon.image = NSImage(systemSymbolName: iconName, accessibilityDescription: nil)
        toastIcon.contentTintColor = tint
        toastTitle.stringValue = title
        toastSubtitle.stringValue = subtitle
        toastOpenButton.isHidden = !showActions
        toastRevealButton.isHidden = !showActions
        toastContainer.isHidden = false

        if let seconds = autoHideSeconds {
            let item = DispatchWorkItem { [weak self] in
                self?.hideDownloadToast()
            }
            toastHideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
        }
    }

    @objc private func hideDownloadToast() {
        toastHideWorkItem?.cancel()
        toastContainer.isHidden = true
    }

    @objc private func openLastDownloadedFile() {
        guard let url = lastDownloadedURL else { return }
        NSWorkspace.shared.open(url)
        hideDownloadToast()
    }

    @objc private func revealLastDownloadedFile() {
        guard let url = lastDownloadedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        hideDownloadToast()
    }

    // MARK: - Actions

    @objc private func handleBackForward(_ sender: NSSegmentedControl) {
        if sender.selectedSegment == 0 {
            goBack()
        } else {
            goForward()
        }
    }

    @objc private func handleReloadOrStop(_ sender: NSButton) {
        if webManager.webView.isLoading {
            webManager.webView.stopLoading()
        } else {
            reloadPage()
        }
    }

    @objc private func handleQuickNav(_ sender: NSSegmentedControl) {
        switch sender.selectedSegment {
        case 0: webManager.load(url: Preferences.dashboardURL)
        case 1: webManager.load(url: Preferences.myCoursesURL)
        case 2: webManager.load(url: Preferences.calendarURL)
        case 3: webManager.load(url: Preferences.messagesURL)
        case 4: webManager.load(url: Preferences.motionPicturesURL)
        default: break
        }
    }

    @objc private func openSettingsWindow() {
        SettingsWindowController.shared.show()
    }

    @objc func goBack() {
        if webManager.webView.canGoBack {
            webManager.webView.goBack()
        }
    }

    @objc func goForward() {
        if webManager.webView.canGoForward {
            webManager.webView.goForward()
        }
    }

    @objc func reloadPage() {
        webManager.webView.reload()
    }

    @objc func toggleCleanCSS() {
        Preferences.shared.cleanCSSEnabled.toggle()
        let status = Preferences.shared.cleanCSSEnabled ? "Clean CSS aktiviert" : "Original h_da CSS aktiv"
        showToast(
            iconName: "sparkles",
            tint: Preferences.shared.cleanCSSEnabled ? Preferences.shared.currentAccentNSColor : .secondaryLabelColor,
            title: status,
            subtitle: "Umschalten jederzeit mit ⌘⇧C",
            showActions: false,
            autoHideSeconds: 2.2
        )
    }

    @objc func cycleThemeMode() {
        let all = ThemeMode.allCases
        let current = Preferences.shared.themeMode
        let nextIndex = ((all.firstIndex(of: current) ?? 0) + 1) % all.count
        Preferences.shared.themeMode = all[nextIndex]
        showToast(
            iconName: themeSymbolName(for: Preferences.shared.themeMode),
            tint: Preferences.shared.currentAccentNSColor,
            title: "Design: \(Preferences.shared.themeMode.displayName)",
            subtitle: "Hell, Dunkel oder automatisch nach macOS",
            showActions: false,
            autoHideSeconds: 2.0
        )
    }

    @objc func openCurrentURLInBrowser() {
        let url = webManager.webView.url ?? Preferences.baseURL
        NSWorkspace.shared.open(url)
    }

    @objc func printCurrentPage() {
        let info = NSPrintInfo.shared
        let op = webManager.webView.printOperation(with: info)
        if let window = window {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }

    @objc func downloadCurrentPageOrPDF() {
        webManager.downloadCurrentResource()
    }

    private func themeSymbolName(for mode: ThemeMode) -> String {
        switch mode {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon.fill"
        }
    }

    func updateToolbarStates() {
        backForwardControl?.setEnabled(webManager.webView.canGoBack, forSegment: 0)
        backForwardControl?.setEnabled(webManager.webView.canGoForward, forSegment: 1)

        if let reloadButton {
            let symbol = webManager.webView.isLoading ? "xmark" : "arrow.clockwise"
            reloadButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }

        if let cleanCSSButton {
            let enabled = Preferences.shared.cleanCSSEnabled
            cleanCSSButton.contentTintColor = enabled ? Preferences.shared.currentAccentNSColor : .secondaryLabelColor
            cleanCSSButton.toolTip = enabled ? "Clean CSS ist aktiv (⌘⇧C zum Umschalten)" : "Original h_da CSS ist aktiv (⌘⇧C für Clean CSS)"
        }

        if let themeButton {
            let mode = Preferences.shared.themeMode
            themeButton.image = NSImage(systemSymbolName: themeSymbolName(for: mode), accessibilityDescription: mode.displayName)
            themeButton.toolTip = "Design: \(mode.displayName) (Klicken zum Wechseln)"
        }

        // Sync active segment highlight with current Moodle path
        if let quickNavControl {
            let path = webManager.webView.url?.path ?? ""
            let query = webManager.webView.url?.query ?? ""
            if path.hasPrefix("/course/index.php") && query.contains("categoryid=347") {
                quickNavControl.selectedSegment = 4
            } else if path == "/my/" || path == "/my/index.php" {
                quickNavControl.selectedSegment = 0
            } else if path.hasPrefix("/my/courses.php") || path.hasPrefix("/course/") {
                quickNavControl.selectedSegment = 1
            } else if path.hasPrefix("/calendar/") {
                quickNavControl.selectedSegment = 2
            } else if path.hasPrefix("/message/") {
                quickNavControl.selectedSegment = 3
            } else {
                quickNavControl.selectedSegment = -1
            }
        }
    }

    @objc func presentNativeLoginSheet() {
        presentLoginSheet(errorMessage: nil)
    }

    private func presentLoginSheet(errorMessage: String?) {
        guard let window = window, activeLoginSheet == nil else { return }
        let sheet = LoginSheetController(errorMessage: errorMessage)
        activeLoginSheet = sheet
        sheet.present(
            on: window,
            onSubmit: { [weak self] username, password in
                self?.activeLoginSheet = nil
                self?.dismissedAutoLoginForCurrentPage = false
                self?.webManager.submitLogin(username: username, password: password)
            },
            onCancel: { [weak self] in
                self?.activeLoginSheet = nil
                self?.dismissedAutoLoginForCurrentPage = true
            }
        )
    }

    // MARK: - WebViewManagerDelegate

    func webViewManager(_ manager: WebViewManager, didRequestNewTabWith url: URL) {
        onRequestNewTab?(url, window)
    }

    func webViewManagerDidUpdateNavigation(_ manager: WebViewManager) {
        if let path = manager.webView.url?.path, !path.contains("/login/index.php") {
            dismissedAutoLoginForCurrentPage = false
        }
        updateToolbarStates()
    }

    func webViewManager(_ manager: WebViewManager, didDetectLoginPage errorMessage: String?) {
        if errorMessage != nil || !dismissedAutoLoginForCurrentPage {
            presentLoginSheet(errorMessage: errorMessage)
        }
    }

    func webViewManagerDidRequestNativeLogin(_ manager: WebViewManager) {
        dismissedAutoLoginForCurrentPage = false
        presentLoginSheet(errorMessage: nil)
    }

    func webViewManager(_ manager: WebViewManager, didUpdateUnreadCount count: Int) {
        onUnreadCountUpdated?(count)
    }

    func webViewManager(_ manager: WebViewManager, didUpdateProgress progress: Double) {
        guard let width = window?.contentView?.bounds.width else { return }
        if progress >= 1.0 {
            progressWidthConstraint.constant = width
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                progressBar.animator().alphaValue = 0
            }
        } else {
            progressBar.alphaValue = 1
            progressWidthConstraint.constant = max(width * CGFloat(progress), 20)
        }
    }

    func webViewManager(_ manager: WebViewManager, didUpdateTitle title: String) {
        window?.title = title
        window?.tab.title = title
    }

    func webViewManager(_ manager: WebViewManager, didFailNavigation error: Error) {
        showToast(
            iconName: "wifi.exclamationmark",
            tint: .systemOrange,
            title: "Seite konnte nicht geladen werden",
            subtitle: error.localizedDescription,
            showActions: false,
            autoHideSeconds: 6.0
        )
    }

    // MARK: - DownloadManagerDelegate

    func downloadManagerDidStart(filename: String) {
        showToast(
            iconName: "arrow.down.circle",
            tint: Preferences.shared.currentAccentNSColor,
            title: "Wird heruntergeladen…",
            subtitle: filename,
            showActions: false,
            autoHideSeconds: nil
        )
    }

    func downloadManagerDidFinish(fileURL: URL) {
        lastDownloadedURL = fileURL
        showToast(
            iconName: "checkmark.circle.fill",
            tint: .systemGreen,
            title: "Gespeichert in Downloads",
            subtitle: fileURL.lastPathComponent,
            showActions: true,
            autoHideSeconds: 8.0
        )
    }

    func downloadManagerDidFail(filename: String, error: Error) {
        showToast(
            iconName: "exclamationmark.triangle.fill",
            tint: .systemRed,
            title: "Download fehlgeschlagen",
            subtitle: "\(filename): \(error.localizedDescription)",
            showActions: false,
            autoHideSeconds: 6.0
        )
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        onWindowClosed?(self)
    }
}
