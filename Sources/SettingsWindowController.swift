import AppKit
import Foundation

@MainActor
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private let themeSegment = NSSegmentedControl()
    private var swatchButtons: [AccentPreset: NSButton] = [:]
    private let customColorWell = NSColorWell()
    private let cleanCSSCheckbox = NSButton(checkboxWithTitle: "Aufgeräumtes macOS-CSS aktivieren (⌘⇧C)", target: nil, action: nil)
    private let focusModeCheckbox = NSButton(checkboxWithTitle: "Fokus-Modus: Startseiten-Werbebanner & Footer-Ballast ausblenden (⌘⇧B)", target: nil, action: nil)
    private let wideLayoutCheckbox = NSButton(checkboxWithTitle: "Breites Seitenlayout auf großen Monitoren nutzen", target: nil, action: nil)
    private let dockBadgeCheckbox = NSButton(checkboxWithTitle: "Ungelesene Mitteilungen & Nachrichten am Dock-Icon anzeigen", target: nil, action: nil)
    private let vpnCheckbox = NSButton(checkboxWithTitle: "h_da-VPN beim Start automatisch verbinden und beim Beenden trennen", target: nil, action: nil)
    private let startPagePopup = NSPopUpButton()
    private let zoomLabel = NSTextField(labelWithString: "100 %")

    private var prefsObserver: NSObjectProtocol?

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 510, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "h_da Moodle — Einstellungen"
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        buildUI()
        refreshFromPreferences()

        prefsObserver = NotificationCenter.default.addObserver(
            forName: Preferences.changedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFromPreferences()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        refreshFromPreferences()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeSectionHeader(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func makeDivider() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }

        // 1. Design Row
        let designTitle = NSTextField(labelWithString: "Erscheinungsbild:")
        designTitle.font = NSFont.systemFont(ofSize: 13, weight: .medium)

        themeSegment.segmentCount = ThemeMode.allCases.count
        for (i, mode) in ThemeMode.allCases.enumerated() {
            themeSegment.setLabel(mode.displayName, forSegment: i)
            themeSegment.setWidth(82, forSegment: i)
        }
        themeSegment.segmentStyle = .rounded
        themeSegment.target = self
        themeSegment.action = #selector(themeChanged(_:))

        let designSpacer = NSView()
        let designRow = NSStackView(views: [designTitle, designSpacer, themeSegment])
        designRow.orientation = .horizontal
        designRow.alignment = .centerY

        // 2. Accent Color Row
        let accentTitle = NSTextField(labelWithString: "Akzentfarbe:")
        accentTitle.font = NSFont.systemFont(ofSize: 13, weight: .medium)

        let swatchRow = NSStackView()
        swatchRow.orientation = .horizontal
        swatchRow.alignment = .centerY
        swatchRow.spacing = 8

        let presets: [AccentPreset] = [.blue, .hdaOrange, .indigo, .emerald, .berry, .slate]
        for preset in presets {
            let btn = NSButton(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
            btn.title = ""
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 12
            btn.toolTip = preset.displayName
            btn.target = self
            btn.action = #selector(swatchClicked(_:))
            btn.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: 24),
                btn.heightAnchor.constraint(equalToConstant: 24)
            ])
            swatchButtons[preset] = btn
            swatchRow.addArrangedSubview(btn)
        }

        let customLabel = NSTextField(labelWithString: "Eigene:")
        customLabel.font = NSFont.systemFont(ofSize: 12)
        customLabel.textColor = .secondaryLabelColor

        if #available(macOS 13.0, *) {
            customColorWell.colorWellStyle = .minimal
        }
        customColorWell.target = self
        customColorWell.action = #selector(customColorChanged(_:))
        customColorWell.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            customColorWell.widthAnchor.constraint(equalToConstant: 32),
            customColorWell.heightAnchor.constraint(equalToConstant: 24)
        ])

        swatchRow.addArrangedSubview(customLabel)
        swatchRow.addArrangedSubview(customColorWell)

        let accentSpacer = NSView()
        let accentRow = NSStackView(views: [accentTitle, accentSpacer, swatchRow])
        accentRow.orientation = .horizontal
        accentRow.alignment = .centerY

        // 3. Checkboxes (Layout & Focus)
        cleanCSSCheckbox.target = self
        cleanCSSCheckbox.action = #selector(cleanCSSToggled(_:))
        focusModeCheckbox.target = self
        focusModeCheckbox.action = #selector(focusModeToggled(_:))
        wideLayoutCheckbox.target = self
        wideLayoutCheckbox.action = #selector(wideLayoutToggled(_:))
        dockBadgeCheckbox.target = self
        dockBadgeCheckbox.action = #selector(dockBadgeToggled(_:))
        vpnCheckbox.target = self
        vpnCheckbox.action = #selector(vpnToggled(_:))

        // 4. Zoom & Start Page
        let zoomTitle = NSTextField(labelWithString: "Standard-Zoom:")
        zoomTitle.font = NSFont.systemFont(ofSize: 13, weight: .medium)

        let zoomMinus = NSButton(title: "−", target: self, action: #selector(zoomOut))
        zoomMinus.bezelStyle = .rounded
        let zoomPlus = NSButton(title: "+", target: self, action: #selector(zoomIn))
        zoomPlus.bezelStyle = .rounded
        let zoomResetBtn = NSButton(title: "100 %", target: self, action: #selector(zoomReset))
        zoomResetBtn.bezelStyle = .rounded
        zoomResetBtn.controlSize = .small

        zoomLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        zoomLabel.alignment = .center
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        zoomLabel.widthAnchor.constraint(equalToConstant: 52).isActive = true

        let zoomControls = NSStackView(views: [zoomMinus, zoomLabel, zoomPlus, zoomResetBtn])
        zoomControls.orientation = .horizontal
        zoomControls.alignment = .centerY
        zoomControls.spacing = 6

        let zoomSpacer = NSView()
        let zoomRow = NSStackView(views: [zoomTitle, zoomSpacer, zoomControls])
        zoomRow.orientation = .horizontal
        zoomRow.alignment = .centerY

        let startTitle = NSTextField(labelWithString: "Neue Tabs öffnen mit:")
        startTitle.font = NSFont.systemFont(ofSize: 13, weight: .medium)

        for opt in StartPageOption.allCases {
            startPagePopup.addItem(withTitle: opt.displayName)
        }
        startPagePopup.target = self
        startPagePopup.action = #selector(startPageChanged(_:))

        let startSpacer = NSView()
        let startRow = NSStackView(views: [startTitle, startSpacer, startPagePopup])
        startRow.orientation = .horizontal
        startRow.alignment = .centerY

        // 5. Custom CSS Footer Buttons
        let openCSSBtn = NSButton(title: "Eigenes CSS (custom.css) bearbeiten…", target: self, action: #selector(openCustomCSS))
        openCSSBtn.bezelStyle = .rounded

        let reloadCSSBtn = NSButton(title: "CSS neu laden", target: self, action: #selector(reloadCSS))
        reloadCSSBtn.bezelStyle = .rounded

        let cssSpacer = NSView()
        let cssRow = NSStackView(views: [openCSSBtn, reloadCSSBtn, cssSpacer])
        cssRow.orientation = .horizontal
        cssRow.alignment = .centerY
        cssRow.spacing = 10

        let d1 = makeDivider()
        let d2 = makeDivider()
        let d3 = makeDivider()

        let stack = NSStackView(views: [
            makeSectionHeader("ERSCHEINUNGSBILD & FARBEN"),
            designRow,
            accentRow,
            d1,
            makeSectionHeader("DARSTELLUNG & LAYOUT"),
            cleanCSSCheckbox,
            focusModeCheckbox,
            wideLayoutCheckbox,
            zoomRow,
            d2,
            makeSectionHeader("APP-INTEGRATION"),
            dockBadgeCheckbox,
            vpnCheckbox,
            startRow,
            d3,
            makeSectionHeader("ERWEITERT"),
            cssRow
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20),

            designRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            accentRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            zoomRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            startRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            cssRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            d1.widthAnchor.constraint(equalTo: stack.widthAnchor),
            d2.widthAnchor.constraint(equalTo: stack.widthAnchor),
            d3.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    private func refreshFromPreferences() {
        let prefs = Preferences.shared

        if let idx = ThemeMode.allCases.firstIndex(of: prefs.themeMode) {
            themeSegment.selectedSegment = idx
        }

        let isDark = prefs.effectiveCSSTheme == "dark"
        for (preset, btn) in swatchButtons {
            let hex = isDark ? preset.darkHex : preset.lightHex
            let color = Preferences.color(fromHex: hex) ?? .controlAccentColor
            btn.layer?.backgroundColor = color.cgColor
            if prefs.accentPreset == preset {
                btn.layer?.borderWidth = 2.5
                btn.layer?.borderColor = (isDark ? NSColor.white : NSColor.black).cgColor
            } else {
                btn.layer?.borderWidth = 1.0
                btn.layer?.borderColor = NSColor.separatorColor.cgColor
            }
        }

        if let c = Preferences.color(fromHex: prefs.customAccentHex) {
            customColorWell.color = c
        }

        cleanCSSCheckbox.state = prefs.cleanCSSEnabled ? .on : .off
        focusModeCheckbox.state = prefs.focusModeEnabled ? .on : .off
        focusModeCheckbox.isEnabled = prefs.cleanCSSEnabled
        wideLayoutCheckbox.state = prefs.wideLayoutEnabled ? .on : .off
        wideLayoutCheckbox.isEnabled = prefs.cleanCSSEnabled
        dockBadgeCheckbox.state = prefs.showDockBadge ? .on : .off
        vpnCheckbox.state = prefs.autoConnectVPN ? .on : .off

        let pct = Int(round(prefs.pageZoom * 100))
        zoomLabel.stringValue = "\(pct) %"

        if let idx = StartPageOption.allCases.firstIndex(of: prefs.startPage) {
            startPagePopup.selectItem(at: idx)
        }
    }

    // MARK: - Actions

    @objc private func themeChanged(_ sender: NSSegmentedControl) {
        let all = ThemeMode.allCases
        guard sender.selectedSegment >= 0 && sender.selectedSegment < all.count else { return }
        Preferences.shared.themeMode = all[sender.selectedSegment]
    }

    @objc private func swatchClicked(_ sender: NSButton) {
        for (preset, btn) in swatchButtons where btn === sender {
            Preferences.shared.accentPreset = preset
            break
        }
    }

    @objc private func customColorChanged(_ sender: NSColorWell) {
        Preferences.shared.customAccentHex = Preferences.hexString(from: sender.color)
        Preferences.shared.accentPreset = .custom
    }

    @objc private func cleanCSSToggled(_ sender: NSButton) {
        Preferences.shared.cleanCSSEnabled = (sender.state == .on)
    }

    @objc private func focusModeToggled(_ sender: NSButton) {
        Preferences.shared.focusModeEnabled = (sender.state == .on)
    }

    @objc private func wideLayoutToggled(_ sender: NSButton) {
        Preferences.shared.wideLayoutEnabled = (sender.state == .on)
    }

    @objc private func vpnToggled(_ sender: NSButton) {
        Preferences.shared.autoConnectVPN = (sender.state == .on)
    }

    @objc private func dockBadgeToggled(_ sender: NSButton) {
        Preferences.shared.showDockBadge = (sender.state == .on)
    }

    @objc private func zoomOut() {
        Preferences.shared.pageZoom -= 0.1
    }

    @objc private func zoomIn() {
        Preferences.shared.pageZoom += 0.1
    }

    @objc private func zoomReset() {
        Preferences.shared.pageZoom = 1.0
    }

    @objc private func startPageChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        let all = StartPageOption.allCases
        guard idx >= 0 && idx < all.count else { return }
        Preferences.shared.startPage = all[idx]
    }

    @objc private func openCustomCSS() {
        Preferences.shared.ensureAndOpenCustomCSS()
    }

    @objc private func reloadCSS() {
        Preferences.shared.notifyChange()
    }
}
