import AppKit
import Foundation

struct QuickSwitcherItem {
    enum Action {
        case openURL(URL)
        case openSettings
        case toggleCleanCSS
        case cycleTheme
    }

    let icon: String
    let title: String
    let subtitle: String
    let action: Action
}

@MainActor
final class QuickSwitcherView: NSVisualEffectView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    var onSelect: ((QuickSwitcherItem, Bool) -> Void)?
    var onDismiss: (() -> Void)?

    private let searchField = NSTextField()
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let hintLabel = NSTextField(labelWithString: "↑↓ Auswählen   ·   ⏎ Öffnen   ·   ⌘⏎ Neuer Tab   ·   Esc Schließen")

    private var allItems: [QuickSwitcherItem] = []
    private var filteredItems: [QuickSwitcherItem] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        shadow = NSShadow()
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.28
        layer?.shadowRadius = 22
        layer?.shadowOffset = CGSize(width: 0, height: -8)

        let searchIcon = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!)
        searchIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        searchIcon.contentTintColor = .secondaryLabelColor
        searchIcon.translatesAutoresizingMaskIntoConstraints = false

        searchField.placeholderString = "Kurs oder Befehl suchen… (z. B. Media Project, Kalender, Noten)"
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.font = NSFont.systemFont(ofSize: 15, weight: .regular)
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false

        let topSeparator = NSBox()
        topSeparator.boxType = .separator
        topSeparator.translatesAutoresizingMaskIntoConstraints = false

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("MainCol"))
        col.resizingMask = .autoresizingMask
        tableView.addTableColumn(col)
        tableView.headerView = nil
        tableView.rowHeight = 44
        tableView.style = .plain
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(rowDoubleClicked)

        scrollView.documentView = tableView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let bottomSeparator = NSBox()
        bottomSeparator.boxType = .separator
        bottomSeparator.translatesAutoresizingMaskIntoConstraints = false

        hintLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        hintLabel.textColor = .tertiaryLabelColor
        hintLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(searchIcon)
        addSubview(searchField)
        addSubview(topSeparator)
        addSubview(scrollView)
        addSubview(bottomSeparator)
        addSubview(hintLabel)

        NSLayoutConstraint.activate([
            searchIcon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            searchIcon.topAnchor.constraint(equalTo: topAnchor, constant: 15),
            searchIcon.widthAnchor.constraint(equalToConstant: 20),
            searchIcon.heightAnchor.constraint(equalToConstant: 20),

            searchField.leadingAnchor.constraint(equalTo: searchIcon.trailingAnchor, constant: 10),
            searchField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            searchField.centerYAnchor.constraint(equalTo: searchIcon.centerYAnchor),

            topSeparator.topAnchor.constraint(equalTo: searchIcon.bottomAnchor, constant: 13),
            topSeparator.leadingAnchor.constraint(equalTo: leadingAnchor),
            topSeparator.trailingAnchor.constraint(equalTo: trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: topSeparator.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            scrollView.bottomAnchor.constraint(equalTo: bottomSeparator.topAnchor, constant: -4),

            bottomSeparator.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomSeparator.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomSeparator.bottomAnchor.constraint(equalTo: hintLabel.topAnchor, constant: -7),

            hintLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            hintLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            hintLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
    }

    func reloadCatalog() {
        var items: [QuickSwitcherItem] = []

        // 1. Enrolled / cached courses first
        for course in Preferences.shared.cachedCourses {
            if let url = URL(string: course.url) {
                items.append(QuickSwitcherItem(
                    icon: "book.closed.fill",
                    title: course.title,
                    subtitle: "Kurs öffnen",
                    action: .openURL(url)
                ))
            }
        }

        // 2. Built-in quick navigation & commands
        items.append(contentsOf: [
            QuickSwitcherItem(icon: "rectangle.grid.2x2.fill", title: "Dashboard", subtitle: "lernen.h-da.de/my/", action: .openURL(Preferences.dashboardURL)),
            QuickSwitcherItem(icon: "books.vertical.fill", title: "Meine Kurse", subtitle: "Alle eingeschriebenen Kurse", action: .openURL(Preferences.myCoursesURL)),
            QuickSwitcherItem(icon: "magnifyingglass", title: "Kurssuche auf Moodle", subtitle: "Neue Kurse suchen & einschreiben", action: .openURL(Preferences.courseSearchURL)),
            QuickSwitcherItem(icon: "calendar", title: "Kalender & Abgabetermine", subtitle: "lernen.h-da.de/calendar/view.php", action: .openURL(Preferences.calendarURL)),
            QuickSwitcherItem(icon: "bubble.left.and.bubble.right.fill", title: "Nachrichten", subtitle: "Moodle-Mitteilungen öffnen", action: .openURL(Preferences.messagesURL)),
            QuickSwitcherItem(icon: "chart.bar.doc.horizontal.fill", title: "Notenübersicht (Bewertungen)", subtitle: "Alle Kursbewertungen anzeigen", action: .openURL(Preferences.gradesURL)),
            QuickSwitcherItem(icon: "film.stack", title: "Motion-Pictures-Kurse", subtitle: "Kursbereich Bachelor Motion Pictures (⌘7)", action: .openURL(Preferences.motionPicturesURL)),
            QuickSwitcherItem(icon: "house.fill", title: "Moodle-Startseite", subtitle: "lernen.h-da.de", action: .openURL(Preferences.baseURL)),
            QuickSwitcherItem(icon: "gearshape.fill", title: "Einstellungen öffnen…", subtitle: "Akzentfarbe, Layout, Fokus-Modus (⌘,)", action: .openSettings),
            QuickSwitcherItem(icon: "sparkles", title: "Aufgeräumtes CSS ein-/ausschalten", subtitle: "Mit Original-Design vergleichen (⌘⇧C)", action: .toggleCleanCSS),
            QuickSwitcherItem(icon: "circle.lefthalf.filled", title: "Design wechseln (System / Hell / Dunkel)", subtitle: "Aktuell: \(Preferences.shared.themeMode.displayName)", action: .cycleTheme)
        ])

        allItems = items
        applyFilter("")
        searchField.stringValue = ""
    }

    func focusSearchField(in window: NSWindow?) {
        window?.makeFirstResponder(searchField)
    }

    private func applyFilter(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty {
            filteredItems = allItems
        } else {
            let terms = trimmed.split(separator: " ").map(String.init)
            filteredItems = allItems.filter { item in
                let hay = "\(item.title) \(item.subtitle)".lowercased()
                return terms.allSatisfy { hay.contains($0) }
            }
        }
        tableView.reloadData()
        if !filteredItems.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView.scrollRowToVisible(0)
        }
    }

    private func triggerSelection(openInNewTab: Bool) {
        let row = tableView.selectedRow
        guard row >= 0 && row < filteredItems.count else { return }
        onSelect?(filteredItems[row], openInNewTab)
    }

    @objc private func rowDoubleClicked() {
        let flags = NSApp.currentEvent?.modifierFlags ?? []
        triggerSelection(openInNewTab: flags.contains(.command))
    }

    // MARK: - NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        applyFilter(searchField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            onDismiss?()
            return true
        }
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            let next = min(filteredItems.count - 1, tableView.selectedRow + 1)
            if next >= 0 {
                tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
                tableView.scrollRowToVisible(next)
            }
            return true
        }
        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            let prev = max(0, tableView.selectedRow - 1)
            if !filteredItems.isEmpty {
                tableView.selectRowIndexes(IndexSet(integer: prev), byExtendingSelection: false)
                tableView.scrollRowToVisible(prev)
            }
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            triggerSelection(openInNewTab: flags.contains(.command))
            return true
        }
        return false
    }

    // MARK: - NSTableViewDataSource & Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredItems.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row >= 0 && row < filteredItems.count else { return nil }
        let item = filteredItems[row]

        let cellID = NSUserInterfaceItemIdentifier("QuickSwitcherCell")
        let cell = NSTableCellView()
        cell.identifier = cellID

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: item.icon, accessibilityDescription: nil)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        iconView.contentTintColor = .controlAccentColor
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let titleField = NSTextField(labelWithString: item.title)
        titleField.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        titleField.lineBreakMode = .byTruncatingTail
        titleField.translatesAutoresizingMaskIntoConstraints = false

        let subField = NSTextField(labelWithString: item.subtitle)
        subField.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        subField.textColor = .secondaryLabelColor
        subField.lineBreakMode = .byTruncatingTail
        subField.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(iconView)
        cell.addSubview(titleField)
        cell.addSubview(subField)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 10),
            iconView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),

            titleField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -10),
            titleField.topAnchor.constraint(equalTo: cell.topAnchor, constant: 5),

            subField.leadingAnchor.constraint(equalTo: titleField.leadingAnchor),
            subField.trailingAnchor.constraint(equalTo: titleField.trailingAnchor),
            subField.topAnchor.constraint(equalTo: titleField.bottomAnchor, constant: 1)
        ])

        return cell
    }
}
