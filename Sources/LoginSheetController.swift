import AppKit
import Foundation

@MainActor
final class LoginSheetController: NSObject, NSTextFieldDelegate {
    private let sheetWindow: NSWindow
    private let usernameField = NSTextField()
    private let passwordField = NSSecureTextField()
    private let rememberCheckbox = NSButton(checkboxWithTitle: "Für diese App im macOS-Schlüsselbund merken", target: nil, action: nil)
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private let submitButton = NSButton()
    private weak var hostWindow: NSWindow?

    private var onSubmit: ((String, String) -> Void)?
    private var onCancel: (() -> Void)?

    init(errorMessage: String? = nil) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 450, height: 330),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = "Bei h_da Moodle anmelden"
        window.isReleasedWhenClosed = false
        self.sheetWindow = window

        super.init()
        buildUI(errorMessage: errorMessage)
        prefillFromKeychainIfSaved()
    }

    private func buildUI(errorMessage: String?) {
        guard let content = sheetWindow.contentView else { return }

        // Header (Icon + Title/Subtitle)
        let iconView = NSImageView()
        iconView.image = NSApp.applicationIconImage
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44)
        ])

        let titleLabel = NSTextField(labelWithString: "Bei h_da Moodle anmelden")
        titleLabel.font = NSFont.systemFont(ofSize: 16, weight: .semibold)

        let subtitleLabel = NSTextField(wrappingLabelWithString: "Klicke in Benutzername oder Kennwort, um Apple Passwörter (Touch ID / Automatisch ausfüllen) zu nutzen.")
        subtitleLabel.font = NSFont.systemFont(ofSize: 12)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.preferredMaxLayoutWidth = 340

        let titleStack = NSStackView(views: [titleLabel, subtitleLabel])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 3

        let headerRow = NSStackView(views: [iconView, titleStack])
        headerRow.orientation = .horizontal
        headerRow.alignment = .top
        headerRow.spacing = 14

        // Error banner (hidden by default unless errorMessage provided)
        errorLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        errorLabel.textColor = .systemRed
        errorLabel.stringValue = errorMessage ?? ""
        errorLabel.preferredMaxLayoutWidth = 406
        errorLabel.isHidden = (errorMessage ?? "").isEmpty

        // Username field — native AppKit AutoFill contentType = .username
        let userLabel = NSTextField(labelWithString: "h_da Benutzername")
        userLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        userLabel.textColor = .secondaryLabelColor

        usernameField.placeholderString = "z. B. stmuster"
        usernameField.bezelStyle = .roundedBezel
        usernameField.controlSize = .large
        usernameField.contentType = .username
        usernameField.allowsEditingTextAttributes = false
        usernameField.delegate = self

        let userGroup = NSStackView(views: [userLabel, usernameField])
        userGroup.orientation = .vertical
        userGroup.alignment = .leading
        userGroup.spacing = 5
        userGroup.distribution = .fill

        // Password field — native AppKit AutoFill contentType = .password
        let passLabel = NSTextField(labelWithString: "Kennwort")
        passLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        passLabel.textColor = .secondaryLabelColor

        passwordField.placeholderString = "Kennwort oder Apple Passwörter"
        passwordField.bezelStyle = .roundedBezel
        passwordField.controlSize = .large
        passwordField.contentType = .password
        passwordField.allowsEditingTextAttributes = false
        passwordField.delegate = self
        passwordField.target = self
        passwordField.action = #selector(handleSubmit)

        let passGroup = NSStackView(views: [passLabel, passwordField])
        passGroup.orientation = .vertical
        passGroup.alignment = .leading
        passGroup.spacing = 5
        passGroup.distribution = .fill

        // Pair username + password fields so Apple Passwords fills BOTH together
        usernameField.nextKeyView = passwordField

        rememberCheckbox.font = NSFont.systemFont(ofSize: 12)

        // Footer buttons
        let passwordsAppBtn = NSButton(
            title: "Passwörter…",
            target: self,
            action: #selector(openPasswordsApp)
        )
        passwordsAppBtn.image = NSImage(systemSymbolName: "key.fill", accessibilityDescription: nil)
        passwordsAppBtn.imagePosition = .imageLeading
        passwordsAppBtn.bezelStyle = .rounded
        passwordsAppBtn.toolTip = "Apple Passwörter-App öffnen"

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let webLoginBtn = NSButton(
            title: "Web-Login",
            target: self,
            action: #selector(handleCancel)
        )
        webLoginBtn.bezelStyle = .rounded
        webLoginBtn.keyEquivalent = "\u{1b}" // Escape

        submitButton.title = "Anmelden"
        submitButton.bezelStyle = .rounded
        submitButton.keyEquivalent = "\r" // Return
        submitButton.target = self
        submitButton.action = #selector(handleSubmit)
        submitButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true

        passwordField.nextKeyView = submitButton

        let buttonRow = NSStackView(views: [passwordsAppBtn, spacer, webLoginBtn, submitButton])
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10

        let mainStack = NSStackView(views: [
            headerRow,
            errorLabel,
            userGroup,
            passGroup,
            rememberCheckbox,
            buttonRow
        ])
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 14
        mainStack.setCustomSpacing(18, after: headerRow)
        mainStack.setCustomSpacing(18, after: rememberCheckbox)
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            mainStack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            mainStack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            mainStack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),

            headerRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            userGroup.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            usernameField.widthAnchor.constraint(equalTo: userGroup.widthAnchor),
            passGroup.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            passwordField.widthAnchor.constraint(equalTo: passGroup.widthAnchor),
            buttonRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor)
        ])

        sheetWindow.layoutIfNeeded()
    }

    private func prefillFromKeychainIfSaved() {
        if let saved = KeychainStore.load() {
            usernameField.stringValue = saved.username
            passwordField.stringValue = saved.password
            rememberCheckbox.state = .on
        }
    }

    func present(on parentWindow: NSWindow, onSubmit: @escaping (String, String) -> Void, onCancel: @escaping () -> Void) {
        self.hostWindow = parentWindow
        self.onSubmit = onSubmit
        self.onCancel = onCancel

        parentWindow.beginSheet(sheetWindow) { _ in }

        // Defer firstResponder so macOS immediately activates Apple Passwords AutoFill on the field editor
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.usernameField.stringValue.isEmpty {
                self.sheetWindow.makeFirstResponder(self.usernameField)
            } else {
                self.sheetWindow.makeFirstResponder(self.passwordField)
            }
        }
    }

    func dismiss() {
        if let parent = hostWindow {
            parent.endSheet(sheetWindow)
        } else {
            sheetWindow.close()
        }
    }

    @objc private func openPasswordsApp() {
        let passwordsURL = URL(fileURLWithPath: "/System/Applications/Passwords.app")
        if FileManager.default.fileExists(atPath: passwordsURL.path) {
            NSWorkspace.shared.open(passwordsURL)
        } else if let prefsURL = URL(string: "x-apple.systempreferences:com.apple.Passwords-Settings.extension") {
            NSWorkspace.shared.open(prefsURL)
        }
    }

    @objc private func handleSubmit() {
        let user = usernameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = passwordField.stringValue

        guard !user.isEmpty, !pass.isEmpty else {
            errorLabel.stringValue = "Bitte Benutzername und Kennwort eingeben (oder über Apple Passwörter ausfüllen)."
            errorLabel.isHidden = false
            if user.isEmpty {
                sheetWindow.makeFirstResponder(usernameField)
            } else {
                sheetWindow.makeFirstResponder(passwordField)
            }
            return
        }

        if rememberCheckbox.state == .on {
            KeychainStore.save(username: user, password: pass)
        } else {
            KeychainStore.delete()
        }

        let callback = onSubmit
        dismiss()
        callback?(user, pass)
    }

    @objc private func handleCancel() {
        let callback = onCancel
        dismiss()
        callback?()
    }
}
