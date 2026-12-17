import AppKit
import Foundation

/// Verbindet das h_da-VPN (Cisco Secure Client) beim App-Start automatisch und trennt es
/// beim Beenden wieder – aber nur, wenn die App die Verbindung selbst aufgebaut hat.
/// Zugangsdaten kommen aus dem Schlüsselbund (dieselben wie für den Moodle-Login).
@MainActor
final class VPNManager {
    static let shared = VPNManager()

    enum Outcome {
        case reachable
        case failed(String)
    }

    nonisolated static let retryNotification = Notification.Name("HdaMoodleRetryConnection")
    nonisolated static let vpnHost = "vpn.h-da.de"
    nonisolated static let probeURL = URL(string: "https://lernen.h-da.de/login/index.php")!

    private static let cliCandidates = [
        "/opt/cisco/secureclient/bin/vpn",
        "/opt/cisco/anyconnect/bin/vpn"
    ]

    private static let guiBundleIDs = [
        "com.cisco.secureclient.gui",
        "com.cisco.anyconnect.gui"
    ]

    /// true, wenn diese App-Instanz das VPN verbunden hat (dann trennen wir beim Beenden).
    private(set) var ownsConnection = false
    private var connectTask: Task<Outcome, Never>?

    private init() {}

    var cliPath: String? {
        Self.cliCandidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    // MARK: - Öffentliche API

    /// Stellt sicher, dass Moodle erreichbar ist. Verbindet bei Bedarf das VPN.
    /// Mehrere gleichzeitige Aufrufe teilen sich einen Verbindungsversuch.
    func ensureMoodleReachable() async -> Outcome {
        if let running = connectTask {
            return await running.value
        }
        let task = Task<Outcome, Never> { @MainActor in
            await self.performEnsure()
        }
        connectTask = task
        let result = await task.value
        connectTask = nil
        return result
    }

    /// Trennt das VPN, falls diese App es verbunden hat. Wartet höchstens `timeout` Sekunden.
    func disconnectIfOwned(timeout: TimeInterval = 10) async {
        guard ownsConnection, let cli = cliPath else { return }
        ownsConnection = false
        _ = await Self.run(cli, arguments: ["disconnect"], stdin: nil, timeout: timeout)
    }

    // MARK: - Ablauf

    private func performEnsure() async -> Outcome {
        if await Self.isMoodleReachable(timeout: 4) {
            return .reachable
        }

        guard Preferences.shared.autoConnectVPN else {
            return .failed("Moodle ist gerade nur über das h_da-VPN erreichbar. Bitte verbinde das VPN im Cisco Secure Client oder aktiviere „VPN automatisch verbinden“ in den Einstellungen (⌘,).")
        }

        guard let cli = cliPath else {
            return .failed("Moodle ist nur über das h_da-VPN erreichbar, aber der Cisco Secure Client wurde nicht gefunden. Installiere ihn über vpn.h-da.de.")
        }

        guard let creds = KeychainStore.load(), !creds.username.isEmpty, !creds.password.isEmpty else {
            return .failed("Für das automatische VPN fehlen deine h_da-Zugangsdaten im Schlüsselbund. Melde dich einmal über das Anmeldefenster (⌘⇧L) mit „Im Schlüsselbund speichern“ an.")
        }

        // Die Cisco-Oberfläche blockiert die Kommandozeile, solange sie läuft.
        await quitCiscoGUI()

        // Eingabereihenfolge der Cisco-CLI: Gruppe, Benutzername, Passwort, ggf. Banner bestätigen.
        let input = "Default\n\(creds.username)\n\(creds.password)\ny\n"
        let result = await Self.run(cli, arguments: ["-s", "connect", Self.vpnHost], stdin: input, timeout: 45)

        // Kurz warten, bis Routen/DNS stehen.
        for _ in 0..<10 {
            if await Self.isMoodleReachable(timeout: 3) {
                ownsConnection = true
                return .reachable
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }

        let detail = Self.summarize(output: result.output, password: creds.password)
        return .failed("Das h_da-VPN konnte nicht automatisch verbunden werden.\(detail.isEmpty ? "" : "\n\n\(detail)")")
    }

    private func quitCiscoGUI() async {
        let running = NSWorkspace.shared.runningApplications.filter { app in
            if let id = app.bundleIdentifier, Self.guiBundleIDs.contains(id) { return true }
            return app.localizedName == "Cisco Secure Client"
        }
        guard !running.isEmpty else { return }
        running.forEach { $0.terminate() }
        for _ in 0..<20 {
            if running.allSatisfy({ $0.isTerminated }) { break }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
    }

    // MARK: - Hilfsfunktionen

    nonisolated static func isMoodleReachable(timeout: TimeInterval) async -> Bool {
        var request = URLRequest(url: probeURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "HEAD"
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (_, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse {
                return (200..<500).contains(http.statusCode)
            }
            return true
        } catch {
            return false
        }
    }

    nonisolated static func run(_ path: String, arguments: [String], stdin: String?, timeout: TimeInterval) async -> (status: Int32, output: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments

                let outPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = outPipe

                let inPipe = Pipe()
                process.standardInput = inPipe

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: (-1, error.localizedDescription))
                    return
                }

                if let stdin, let data = stdin.data(using: .utf8) {
                    inPipe.fileHandleForWriting.write(data)
                }
                try? inPipe.fileHandleForWriting.close()

                let deadline = Date().addingTimeInterval(timeout)
                while process.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.2)
                }
                if process.isRunning {
                    process.terminate()
                }
                let data = outPipe.fileHandleForReading.readDataToEndOfFile()
                let text = String(data: data, encoding: .utf8) ?? ""
                continuation.resume(returning: (process.terminationStatus, text))
            }
        }
    }

    /// Letzte aussagekräftige Zeilen der CLI-Ausgabe, ohne Passwort.
    private static func summarize(output: String, password: String) -> String {
        let lines = output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.contains(password) }
            .filter { $0.hasPrefix(">>") || $0.lowercased().contains("error") || $0.lowercased().contains("fehl") }
        return lines.suffix(3).joined(separator: "\n")
    }
}
