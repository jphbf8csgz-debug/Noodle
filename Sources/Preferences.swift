import AppKit
import Foundation

enum ThemeMode: String, CaseIterable {
    case system
    case light
    case dark

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Hell"
        case .dark: return "Dunkel"
        }
    }
}

enum StartPageOption: String, CaseIterable {
    case home
    case myCourses

    var displayName: String {
        switch self {
        case .home: return "Startseite"
        case .myCourses: return "Meine Kurse"
        }
    }

    var url: URL {
        switch self {
        case .home: return Preferences.siteHomeURL
        case .myCourses: return Preferences.myCoursesURL
        }
    }
}

enum AccentPreset: String, CaseIterable {
    case blue
    case hdaOrange
    case indigo
    case emerald
    case berry
    case slate
    case custom

    var displayName: String {
        switch self {
        case .blue: return "macOS Blau"
        case .hdaOrange: return "h_da Orange"
        case .indigo: return "Indigo"
        case .emerald: return "Smaragd"
        case .berry: return "Beere"
        case .slate: return "Schiefer"
        case .custom: return "Eigene"
        }
    }

    var lightHex: String {
        switch self {
        case .blue: return "#0066CC"
        case .hdaOrange: return "#D95D00"
        case .indigo: return "#4F46E5"
        case .emerald: return "#059669"
        case .berry: return "#DB2777"
        case .slate: return "#334155"
        case .custom: return "#0066CC"
        }
    }

    var darkHex: String {
        switch self {
        case .blue: return "#0A84FF"
        case .hdaOrange: return "#FF8A2B"
        case .indigo: return "#818CF8"
        case .emerald: return "#34D399"
        case .berry: return "#F472B6"
        case .slate: return "#94A3B8"
        case .custom: return "#0A84FF"
        }
    }
}

struct CachedCourse: Codable, Equatable {
    let title: String
    let url: String
}

@MainActor
final class Preferences {
    static let shared = Preferences()

    nonisolated static let changedNotification = Notification.Name("HdaMoodlePreferencesChanged")

    nonisolated static let baseURL = URL(string: "https://lernen.h-da.de/")!
    nonisolated static let loginURL = URL(string: "https://lernen.h-da.de/login/index.php")!
    /// Moodle-Startseite ohne automatische Weiterleitung auf die persönliche Startseite.
    nonisolated static let siteHomeURL = URL(string: "https://lernen.h-da.de/?redirect=0")!
    nonisolated static let myCoursesURL = URL(string: "https://lernen.h-da.de/my/courses.php")!
    nonisolated static let calendarURL = URL(string: "https://lernen.h-da.de/calendar/view.php")!
    nonisolated static let messagesURL = URL(string: "https://lernen.h-da.de/message/index.php")!
    nonisolated static let gradesURL = URL(string: "https://lernen.h-da.de/grade/report/overview/index.php")!
    nonisolated static let motionPicturesURL = URL(string: "https://lernen.h-da.de/course/index.php?categoryid=347")!
    nonisolated static let courseSearchURL = URL(string: "https://lernen.h-da.de/course/search.php")!

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let themeMode = "hda.themeMode"
        static let cleanCSSEnabled = "hda.cleanCSSEnabled"
        static let focusModeEnabled = "hda.focusModeEnabled"
        static let wideLayoutEnabled = "hda.wideLayoutEnabled"
        static let showDockBadge = "hda.showDockBadge"
        static let pageZoom = "hda.pageZoom"
        static let accentPreset = "hda.accentPreset"
        static let customAccentHex = "hda.customAccentHex"
        static let startPage = "hda.startPage"
        static let cachedCourses = "hda.cachedCourses"
        static let autoConnectVPN = "hda.autoConnectVPN"
    }

    private init() {
        defaults.register(defaults: [
            Keys.themeMode: ThemeMode.system.rawValue,
            Keys.cleanCSSEnabled: true,
            Keys.focusModeEnabled: true,
            Keys.wideLayoutEnabled: false,
            Keys.showDockBadge: true,
            Keys.pageZoom: 1.0,
            Keys.accentPreset: AccentPreset.blue.rawValue,
            Keys.customAccentHex: "#0066CC",
            Keys.startPage: StartPageOption.myCourses.rawValue,
            Keys.autoConnectVPN: true
        ])
    }

    var themeMode: ThemeMode {
        get { ThemeMode(rawValue: defaults.string(forKey: Keys.themeMode) ?? "system") ?? .system }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.themeMode)
            applyWindowAppearance()
            notifyChange()
        }
    }

    var cleanCSSEnabled: Bool {
        get { defaults.bool(forKey: Keys.cleanCSSEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.cleanCSSEnabled)
            notifyChange()
        }
    }

    var focusModeEnabled: Bool {
        get { defaults.bool(forKey: Keys.focusModeEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.focusModeEnabled)
            notifyChange()
        }
    }

    var wideLayoutEnabled: Bool {
        get { defaults.bool(forKey: Keys.wideLayoutEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.wideLayoutEnabled)
            notifyChange()
        }
    }

    var autoConnectVPN: Bool {
        get { defaults.bool(forKey: Keys.autoConnectVPN) }
        set {
            defaults.set(newValue, forKey: Keys.autoConnectVPN)
            notifyChange()
        }
    }

    var showDockBadge: Bool {
        get { defaults.bool(forKey: Keys.showDockBadge) }
        set {
            defaults.set(newValue, forKey: Keys.showDockBadge)
            if !newValue {
                NSApp.dockTile.badgeLabel = nil
            }
            notifyChange()
        }
    }

    var pageZoom: CGFloat {
        get {
            let val = defaults.double(forKey: Keys.pageZoom)
            return val > 0.3 ? CGFloat(val) : 1.0
        }
        set {
            let clamped = min(max(newValue, 0.6), 2.0)
            defaults.set(Double(clamped), forKey: Keys.pageZoom)
            notifyChange()
        }
    }

    var accentPreset: AccentPreset {
        get { AccentPreset(rawValue: defaults.string(forKey: Keys.accentPreset) ?? "blue") ?? .blue }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.accentPreset)
            notifyChange()
        }
    }

    var customAccentHex: String {
        get { defaults.string(forKey: Keys.customAccentHex) ?? "#0066CC" }
        set {
            defaults.set(newValue, forKey: Keys.customAccentHex)
            notifyChange()
        }
    }

    var startPage: StartPageOption {
        // Ältere Einstellung "dashboard" (bei der h_da abgeschaltet) fällt auf Meine Kurse zurück.
        get { StartPageOption(rawValue: defaults.string(forKey: Keys.startPage) ?? "") ?? .myCourses }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.startPage)
            notifyChange()
        }
    }

    var cachedCourses: [CachedCourse] {
        get {
            guard let data = defaults.data(forKey: Keys.cachedCourses),
                  let decoded = try? JSONDecoder().decode([CachedCourse].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            // Merge & deduplicate by URL, keeping up to 60 courses sorted alphabetically
            var byURL: [String: CachedCourse] = [:]
            for c in cachedCourses { byURL[c.url] = c }
            for c in newValue where !c.title.isEmpty && !c.url.isEmpty {
                byURL[c.url] = c
            }
            let merged = Array(byURL.values)
                .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
                .prefix(60)
            if let data = try? JSONEncoder().encode(Array(merged)) {
                defaults.set(data, forKey: Keys.cachedCourses)
            }
        }
    }

    func clearCachedCourses() {
        defaults.removeObject(forKey: Keys.cachedCourses)
    }

    var effectiveCSSTheme: String {
        switch themeMode {
        case .light:
            return "light"
        case .dark:
            return "dark"
        case .system:
            let best = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            return best == .darkAqua ? "dark" : "light"
        }
    }

    var currentAccentNSColor: NSColor {
        let hex = accentPreset == .custom ? customAccentHex : (effectiveCSSTheme == "dark" ? accentPreset.darkHex : accentPreset.lightHex)
        return Self.color(fromHex: hex) ?? .controlAccentColor
    }

    /// Generates dynamic CSS variable overrides for the active accent color
    var generatedAccentOverrideCSS: String {
        let isDark = effectiveCSSTheme == "dark"
        let baseHex: String
        if accentPreset == .custom {
            baseHex = customAccentHex
        } else {
            baseHex = isDark ? accentPreset.darkHex : accentPreset.lightHex
        }

        guard let baseColor = Self.color(fromHex: baseHex)?.usingColorSpace(.sRGB) else {
            return ""
        }

        // Compute harmonious hover, readable dark-mode link, and alpha variants
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        baseColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a)

        let effectiveMain: NSColor
        if isDark && accentPreset == .custom && b < 0.55 {
            effectiveMain = NSColor(calibratedHue: h, saturation: max(0.35, s * 0.85), brightness: 0.85, alpha: 1.0)
                .usingColorSpace(.sRGB) ?? baseColor
        } else {
            effectiveMain = baseColor
        }

        var eh: CGFloat = 0, es: CGFloat = 0, eb: CGFloat = 0, ea: CGFloat = 0
        effectiveMain.getHue(&eh, saturation: &es, brightness: &eb, alpha: &ea)

        let hoverBrightness = isDark ? min(1.0, eb + 0.10) : max(0.18, eb - 0.11)
        let hoverColor = NSColor(calibratedHue: eh, saturation: es, brightness: hoverBrightness, alpha: 1.0)
            .usingColorSpace(.sRGB) ?? effectiveMain

        let linkBrightness = isDark ? max(0.76, eb) : eb
        let linkColor = NSColor(calibratedHue: eh, saturation: isDark ? max(0.3, es * 0.82) : es, brightness: linkBrightness, alpha: 1.0)
            .usingColorSpace(.sRGB) ?? effectiveMain

        let r = Int(round(effectiveMain.redComponent * 255))
        let g = Int(round(effectiveMain.greenComponent * 255))
        let bl = Int(round(effectiveMain.blueComponent * 255))

        // Perceived luminance for readable button foreground text
        let lum = 0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(bl)
        let onAccent = lum > 175 ? "#111318" : "#ffffff"

        let mainHex = Self.hexString(from: effectiveMain)
        let hoverHex = Self.hexString(from: hoverColor)
        let linkHex = Self.hexString(from: linkColor)
        let subtleAlpha = isDark ? "0.17" : "0.11"
        let activeAlpha = isDark ? "0.20" : "0.12"
        let ringAlpha = isDark ? "0.38" : "0.28"

        return """
        html[data-hda-clean="true"] {
            --hda-accent: \(mainHex) !important;
            --hda-accent-hover: \(hoverHex) !important;
            --hda-accent-link: \(linkHex) !important;
            --hda-text-on-accent: \(onAccent) !important;
            --hda-accent-subtle: rgba(\(r), \(g), \(bl), \(subtleAlpha)) !important;
            --hda-bg-active: rgba(\(r), \(g), \(bl), \(activeAlpha)) !important;
            --hda-focus-ring: rgba(\(r), \(g), \(bl), \(ringAlpha)) !important;
            --bs-primary: \(mainHex) !important;
            --bs-primary-rgb: \(r), \(g), \(bl) !important;
            --bs-info: \(mainHex) !important;
            --bs-link-color: \(isDark ? linkHex : mainHex) !important;
            --bs-link-hover-color: \(hoverHex) !important;
        }
        """
    }

    static func color(fromHex hex: String) -> NSColor? {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return nil }
        let r = CGFloat((val >> 16) & 0xFF) / 255.0
        let g = CGFloat((val >> 8) & 0xFF) / 255.0
        let b = CGFloat(val & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    static func hexString(from color: NSColor) -> String {
        let c = color.usingColorSpace(.sRGB) ?? color
        let r = Int(round(min(max(c.redComponent, 0), 1) * 255))
        let g = Int(round(min(max(c.greenComponent, 0), 1) * 255))
        let b = Int(round(min(max(c.blueComponent, 0), 1) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    func applyWindowAppearance() {
        switch themeMode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: - Bundled & User Custom CSS

    var bundledCleanCSS: String {
        guard let url = Bundle.main.url(forResource: "moodle-clean", withExtension: "css"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return ""
        }
        return content
    }

    var bundledInjectJS: String {
        guard let url = Bundle.main.url(forResource: "moodle-inject", withExtension: "js"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return ""
        }
        return content
    }

    var customCSSFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("hda-Moodle", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("custom.css")
    }

    var userCustomCSS: String {
        guard FileManager.default.fileExists(atPath: customCSSFileURL.path),
              let content = try? String(contentsOf: customCSSFileURL, encoding: .utf8) else {
            return ""
        }
        return content
    }

    func ensureAndOpenCustomCSS() {
        let url = customCSSFileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            let template = """
            /* =========================================================================
               Eigenes Zusatz-CSS für h_da Moodle
               Speichern und in der App ⌘⇧R drücken, um Änderungen sofort zu sehen!
               ========================================================================= */

            /* Beispiel: Schriftgröße leicht anpassen
            html[data-hda-clean="true"] body {
                font-size: 15.5px !important;
            }
            */
            """
            try? template.write(to: url, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(url)
    }

    func notifyChange() {
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }
}
