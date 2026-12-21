import AppKit
import Foundation
import WebKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var windowControllers: [MainWindowController] = []
    private var appearanceObservation: NSKeyValueObservation?
    private var prefsObservation: NSObjectProtocol?
    private var latestUnreadCount: Int = 0
    private var retryObservation: NSObjectProtocol?
    private var isTerminating = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        Preferences.shared.applyWindowAppearance()
        setupMainMenu()

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { _, _ in
            Task { @MainActor in
                if Preferences.shared.themeMode == .system {
                    Preferences.shared.notifyChange()
                }
            }
        }

        prefsObservation = NotificationCenter.default.addObserver(
            forName: Preferences.changedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDockBadge()
            }
        }

        retryObservation = NotificationCenter.default.addObserver(
            forName: VPNManager.retryNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let controller = self.activeController else { return }
                self.connectThenLoad(controller, url: Preferences.shared.startPage.url)
            }
        }

        let primary = openWindow(url: Preferences.shared.startPage.url, isPrimary: true, attachAsTabTo: nil, loadImmediately: false)
        connectThenLoad(primary, url: Preferences.shared.startPage.url)
    }

    /// Prüft, ob Moodle erreichbar ist, verbindet bei Bedarf das h_da-VPN und lädt dann die Seite.
    private func connectThenLoad(_ controller: MainWindowController, url: URL) {
        controller.showConnectionStatus(
            title: "Verbinde mit Moodle…",
            message: "Falls nötig, wird das h_da-VPN automatisch verbunden.",
            isWorking: true
        )
        Task { @MainActor in
            switch await VPNManager.shared.ensureMoodleReachable() {
            case .reachable:
                controller.webManager.load(url: url)
            case .failed(let message):
                controller.showConnectionStatus(title: "Moodle nicht erreichbar", message: message, isWorking: false)
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard VPNManager.shared.ownsConnection, !isTerminating else { return .terminateNow }
        isTerminating = true
        Task { @MainActor in
            await VPNManager.shared.disconnectIfOwned(timeout: 10)
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openWindow(url: Preferences.shared.startPage.url, isPrimary: true, attachAsTabTo: nil)
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Dock Badge

    private func refreshDockBadge() {
        if Preferences.shared.showDockBadge && latestUnreadCount > 0 {
            NSApp.dockTile.badgeLabel = "\(latestUnreadCount)"
        } else {
            NSApp.dockTile.badgeLabel = nil
        }
    }

    // MARK: - Window & Tab Management

    @discardableResult
    private func openWindow(url: URL, isPrimary: Bool = false, attachAsTabTo hostWindow: NSWindow? = nil, loadImmediately: Bool = true) -> MainWindowController {
        let controller = MainWindowController(
            initialURL: url,
            isPrimaryWindow: isPrimary && windowControllers.isEmpty && hostWindow == nil,
            loadImmediately: loadImmediately
        )
        controller.onRequestNewTab = { [weak self] targetURL, parentWin in
            self?.openWindow(url: targetURL, isPrimary: false, attachAsTabTo: parentWin ?? self?.activeController?.window)
        }
        controller.onWindowClosed = { [weak self] closed in
            self?.windowControllers.removeAll { $0 === closed }
        }
        controller.onUnreadCountUpdated = { [weak self] count in
            self?.latestUnreadCount = count
            self?.refreshDockBadge()
        }
        windowControllers.append(controller)

        if let host = hostWindow, let newWin = controller.window {
            host.addTabbedWindow(newWin, ordered: .above)
            newWin.makeKeyAndOrderFront(nil)
        } else {
            controller.showWindow(nil)
            controller.window?.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        return controller
    }

    private var activeController: MainWindowController? {
        if let keyWin = NSApp.keyWindow,
           let match = windowControllers.first(where: { $0.window === keyWin }) {
            return match
        }
        return windowControllers.first
    }

    // MARK: - Menu Bar

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // 1. App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Über Noodle", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Einstellungen…", action: #selector(openSettings), keyEquivalent: ",")
        let customCSSItem = appMenu.addItem(withTitle: "Eigenes CSS (custom.css) bearbeiten…", action: #selector(editCustomCSS), keyEquivalent: "")
        customCSSItem.keyEquivalentModifierMask = []
        appMenu.addItem(withTitle: "CSS neu laden", action: #selector(reloadStyles), keyEquivalent: "R")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Cache & Cookies zurücksetzen…", action: #selector(resetWebsiteData), keyEquivalent: "")
        appMenu.addItem(.separator())
        let hideItem = appMenu.addItem(withTitle: "Noodle ausblenden", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        hideItem.keyEquivalentModifierMask = [.command]
        let hideOthers = appMenu.addItem(withTitle: "Andere ausblenden", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Alle einblenden", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Noodle beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. File Menu (Ablage)
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "Ablage")
        fileMenu.addItem(withTitle: "Neuer Tab", action: #selector(newTab), keyEquivalent: "t")
        fileMenu.addItem(withTitle: "Neues Fenster", action: #selector(newWindow), keyEquivalent: "n")
        fileMenu.addItem(withTitle: "Kurs-Switcher & Schnellsuche…", action: #selector(openQuickSwitcher), keyEquivalent: "k")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Aktuelle Datei herunterladen", action: #selector(downloadCurrent), keyEquivalent: "s")
        let openBrowserItem = fileMenu.addItem(withTitle: "Im Standardbrowser öffnen", action: #selector(openInBrowser), keyEquivalent: "O")
        openBrowserItem.keyEquivalentModifierMask = [.command, .shift]
        let openDownloadsItem = fileMenu.addItem(withTitle: "Downloads-Ordner öffnen", action: #selector(openDownloadsFolder), keyEquivalent: "l")
        openDownloadsItem.keyEquivalentModifierMask = [.command, .option]
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Drucken / Als PDF sichern…", action: #selector(printPage), keyEquivalent: "p")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Tab / Fenster schließen", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // 3. Edit Menu (Bearbeiten — required for ⌘C/⌘V/⌘A/⌘Z & Apple Passwords AutoFill!)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Bearbeiten")
        editMenu.addItem(withTitle: "Widerrufen", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Wiederholen", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Auf Seite suchen…", action: #selector(showFind), keyEquivalent: "f")
        editMenu.addItem(withTitle: "Weitersuchen", action: #selector(findNextMatch), keyEquivalent: "g")
        let findPrevItem = editMenu.addItem(withTitle: "Rückwärts suchen", action: #selector(findPreviousMatch), keyEquivalent: "G")
        findPrevItem.keyEquivalentModifierMask = [.command, .shift]
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 4. View Menu (Darstellung)
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "Darstellung")
        viewMenu.addItem(withTitle: "Seite neu laden", action: #selector(reloadPage), keyEquivalent: "r")
        viewMenu.addItem(withTitle: "Tableiste ein-/ausblenden", action: #selector(NSWindow.toggleTabBar(_:)), keyEquivalent: "")
        let showAllTabs = viewMenu.addItem(withTitle: "Alle Tabs einblenden", action: #selector(NSWindow.toggleTabOverview(_:)), keyEquivalent: "\\")
        showAllTabs.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(.separator())

        let cleanItem = viewMenu.addItem(withTitle: "Aufgeräumtes CSS aktiv", action: #selector(toggleCleanCSS), keyEquivalent: "C")
        cleanItem.keyEquivalentModifierMask = [.command, .shift]

        let focusItem = viewMenu.addItem(withTitle: "Fokus-Modus (Werbebanner ausblenden)", action: #selector(toggleFocusMode), keyEquivalent: "B")
        focusItem.keyEquivalentModifierMask = [.command, .shift]

        let wideItem = viewMenu.addItem(withTitle: "Breites Seitenlayout", action: #selector(toggleWideLayout), keyEquivalent: "")
        wideItem.keyEquivalentModifierMask = []

        viewMenu.addItem(.separator())
        let themeSubmenuItem = NSMenuItem(title: "Design", action: nil, keyEquivalent: "")
        let themeSubmenu = NSMenu(title: "Design")
        for mode in ThemeMode.allCases {
            let item = themeSubmenu.addItem(withTitle: mode.displayName, action: #selector(selectTheme(_:)), keyEquivalent: "")
            item.representedObject = mode.rawValue
        }
        themeSubmenuItem.submenu = themeSubmenu
        viewMenu.addItem(themeSubmenuItem)

        let accentSubmenuItem = NSMenuItem(title: "Akzentfarbe", action: nil, keyEquivalent: "")
        let accentSubmenu = NSMenu(title: "Akzentfarbe")
        for preset in AccentPreset.allCases where preset != .custom {
            let item = accentSubmenu.addItem(withTitle: preset.displayName, action: #selector(selectAccentPreset(_:)), keyEquivalent: "")
            item.representedObject = preset.rawValue
        }
        accentSubmenuItem.submenu = accentSubmenu
        viewMenu.addItem(accentSubmenuItem)

        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Vergrößern", action: #selector(zoomIn), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Verkleinern", action: #selector(zoomOut), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Originalgröße", action: #selector(zoomReset), keyEquivalent: "0")
        viewMenu.addItem(.separator())
        let fullScreenItem = viewMenu.addItem(withTitle: "Vollbild", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreenItem.keyEquivalentModifierMask = [.control, .command]
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // 5. Navigation Menu
        let navMenuItem = NSMenuItem()
        let navMenu = NSMenu(title: "Navigation")
        navMenu.addItem(withTitle: "Kurs-Switcher…", action: #selector(openQuickSwitcher), keyEquivalent: "")
        let loginItem = navMenu.addItem(withTitle: "Anmelden (Apple Passwörter)…", action: #selector(openNativeLogin), keyEquivalent: "L")
        loginItem.keyEquivalentModifierMask = [.command, .shift]
        navMenu.addItem(.separator())
        navMenu.addItem(withTitle: "Zurück", action: #selector(goBack), keyEquivalent: "[")
        navMenu.addItem(withTitle: "Vorwärts", action: #selector(goForward), keyEquivalent: "]")
        navMenu.addItem(.separator())
        navMenu.addItem(withTitle: "Startseite", action: #selector(goHome), keyEquivalent: "1")
        navMenu.addItem(withTitle: "Dashboard", action: #selector(goDashboard), keyEquivalent: "2")
        navMenu.addItem(withTitle: "Meine Kurse", action: #selector(goMyCourses), keyEquivalent: "3")
        navMenu.addItem(withTitle: "Kalender", action: #selector(goCalendar), keyEquivalent: "4")
        navMenu.addItem(withTitle: "Nachrichten", action: #selector(goMessages), keyEquivalent: "5")
        navMenu.addItem(withTitle: "Notenübersicht", action: #selector(goGrades), keyEquivalent: "6")
        navMenu.addItem(withTitle: "Motion-Pictures-Kurse", action: #selector(goMotionPictures), keyEquivalent: "7")
        navMenuItem.submenu = navMenu
        mainMenu.addItem(navMenuItem)

        // 6. Window Menu (Fenster)
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Fenster")
        windowMenu.addItem(withTitle: "Minimieren", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoomen", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        let nextTab = windowMenu.addItem(withTitle: "Nächsten Tab auswählen", action: #selector(NSWindow.selectNextTab(_:)), keyEquivalent: "\t")
        nextTab.keyEquivalentModifierMask = [.control]
        let prevTab = windowMenu.addItem(withTitle: "Vorherigen Tab auswählen", action: #selector(NSWindow.selectPreviousTab(_:)), keyEquivalent: "\t")
        prevTab.keyEquivalentModifierMask = [.control, .shift]
        windowMenu.addItem(withTitle: "Alle Fenster zusammenführen", action: #selector(NSWindow.mergeAllWindows(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Alle nach vorne bringen", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleCleanCSS):
            menuItem.state = Preferences.shared.cleanCSSEnabled ? .on : .off
            return true
        case #selector(toggleFocusMode):
            menuItem.state = Preferences.shared.focusModeEnabled ? .on : .off
            return Preferences.shared.cleanCSSEnabled
        case #selector(toggleWideLayout):
            menuItem.state = Preferences.shared.wideLayoutEnabled ? .on : .off
            return Preferences.shared.cleanCSSEnabled
        case #selector(selectTheme(_:)):
            if let raw = menuItem.representedObject as? String {
                menuItem.state = (Preferences.shared.themeMode.rawValue == raw) ? .on : .off
            }
            return true
        case #selector(selectAccentPreset(_:)):
            if let raw = menuItem.representedObject as? String {
                menuItem.state = (Preferences.shared.accentPreset.rawValue == raw) ? .on : .off
            }
            return Preferences.shared.cleanCSSEnabled
        case #selector(goBack):
            return activeController?.webManager.webView.canGoBack ?? false
        case #selector(goForward):
            return activeController?.webManager.webView.canGoForward ?? false
        default:
            return true
        }
    }

    // MARK: - Menu Actions

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Noodle (Version 2.0)"
        alert.informativeText = """
        Nativer macOS-Wrapper für lernen.h-da.de mit aufgeräumtem Light- & Dark-Mode CSS, nativen Tabs (⌘T), Kurs-Switcher (⌘K), Apple-Passwörter-Login (⌘⇧L), frei wählbarer Akzentfarbe (⌘,) und Live-Dock-Badge.

        Inoffizielles Projekt, nicht mit der Hochschule Darmstadt oder Moodle Pty Ltd verbunden.
        """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func editCustomCSS() {
        Preferences.shared.ensureAndOpenCustomCSS()
    }

    @objc private func reloadStyles() {
        Preferences.shared.notifyChange()
    }

    @objc private func resetWebsiteData() {
        let alert = NSAlert()
        alert.messageText = "Cache & Cookies zurücksetzen?"
        alert.informativeText = "Dadurch wirst du bei Moodle abgemeldet und zwischengespeicherte Webseitendaten sowie die gecachte Kursliste werden gelöscht."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Zurücksetzen")
        alert.addButton(withTitle: "Abbrechen")
        if alert.runModal() == .alertFirstButtonReturn {
            KeychainStore.delete()
            Preferences.shared.clearCachedCourses()
            latestUnreadCount = 0
            refreshDockBadge()
            let types = WKWebsiteDataStore.allWebsiteDataTypes()
            WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) { [weak self] in
                Task { @MainActor in
                    self?.activeController?.webManager.load(url: Preferences.baseURL)
                }
            }
        }
    }

    @objc private func newTab() {
        if let host = activeController?.window {
            openWindow(url: Preferences.shared.startPage.url, isPrimary: false, attachAsTabTo: host)
        } else {
            openWindow(url: Preferences.shared.startPage.url, isPrimary: true, attachAsTabTo: nil)
        }
    }

    @objc private func newWindow() {
        openWindow(url: Preferences.shared.startPage.url, isPrimary: false, attachAsTabTo: nil)
    }

    @objc private func openQuickSwitcher() {
        if let ctrl = activeController {
            ctrl.toggleQuickSwitcher()
        } else {
            let ctrl = openWindow(url: Preferences.shared.startPage.url, isPrimary: true, attachAsTabTo: nil)
            ctrl.showQuickSwitcher()
        }
    }

    @objc private func downloadCurrent() {
        activeController?.downloadCurrentPageOrPDF()
    }

    @objc private func openInBrowser() {
        activeController?.openCurrentURLInBrowser()
    }

    @objc private func openDownloadsFolder() {
        if let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            NSWorkspace.shared.open(dir)
        }
    }

    @objc private func printPage() {
        activeController?.printCurrentPage()
    }

    @objc private func showFind() {
        activeController?.showFindBar()
    }

    @objc private func findNextMatch() {
        activeController?.findNext()
    }

    @objc private func findPreviousMatch() {
        activeController?.findPrevious()
    }

    @objc private func reloadPage() {
        activeController?.reloadPage()
    }

    @objc private func toggleCleanCSS() {
        activeController?.toggleCleanCSS()
    }

    @objc private func toggleFocusMode() {
        Preferences.shared.focusModeEnabled.toggle()
    }

    @objc private func toggleWideLayout() {
        Preferences.shared.wideLayoutEnabled.toggle()
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = ThemeMode(rawValue: raw) else { return }
        Preferences.shared.themeMode = mode
    }

    @objc private func selectAccentPreset(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = AccentPreset(rawValue: raw) else { return }
        Preferences.shared.accentPreset = preset
    }

    @objc private func zoomIn() {
        Preferences.shared.pageZoom += 0.1
    }

    @objc private func zoomOut() {
        Preferences.shared.pageZoom -= 0.1
    }

    @objc private func zoomReset() {
        Preferences.shared.pageZoom = 1.0
    }

    @objc private func openNativeLogin() {
        activeController?.presentNativeLoginSheet()
    }

    @objc private func goBack() {
        activeController?.goBack()
    }

    @objc private func goForward() {
        activeController?.goForward()
    }

    @objc private func goHome() {
        activeController?.webManager.load(url: Preferences.baseURL)
    }

    @objc private func goDashboard() {
        activeController?.webManager.load(url: Preferences.dashboardURL)
    }

    @objc private func goMyCourses() {
        activeController?.webManager.load(url: Preferences.myCoursesURL)
    }

    @objc private func goCalendar() {
        activeController?.webManager.load(url: Preferences.calendarURL)
    }

    @objc private func goMessages() {
        activeController?.webManager.load(url: Preferences.messagesURL)
    }

    @objc private func goMotionPictures() {
        activeController?.webManager.load(url: Preferences.motionPicturesURL)
    }

    @objc private func goGrades() {
        activeController?.webManager.load(url: Preferences.gradesURL)
    }
}

// MARK: - Entry Point
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
