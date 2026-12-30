import AppKit
import UniformTypeIdentifiers

final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var installation: Installation?
    private var busy = false
    private var window: NSWindow!
    private let status = NSTextField(wrappingLabelWithString: "")
    private let spinner = NSProgressIndicator()
    private let actions = NSStackView()

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        do {
            let installation = try Installation(bundle: .main)
            self.installation = installation
            configureWindow()
            if installation.isInstalled {
                openClient()
            } else {
                showSetup()
            }
        } catch {
            let alert = NSAlert(error: error)
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    private func configureMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        let dataItem = appMenu.addItem(withTitle: "Show Data Folder", action: #selector(showDataFolder),
                                      keyEquivalent: "")
        dataItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
    }

    private func configureWindow() {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "TRASSIR on Mac"
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 550, height: 224),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = name
        window.delegate = self
        window.isReleasedWhenClosed = false

        let title = NSTextField(labelWithString: "TRASSIR Client for Windows")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        status.font = .systemFont(ofSize: 14)
        status.textColor = .secondaryLabelColor
        status.maximumNumberOfLines = 0
        status.preferredMaxLayoutWidth = 486

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.spacing = 11
        let stack = NSStackView(views: [title, status, actions, spinner])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 15
        stack.translatesAutoresizingMaskIntoConstraints = false
        guard let content = window.contentView else { return }
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -30),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 26)
        ])
        window.center()
    }

    private func display(message: String, buttons: [NSButton] = [], activate: Bool = true) {
        status.stringValue = message
        for view in actions.arrangedSubviews {
            actions.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for button in buttons { actions.addArrangedSubview(button) }
        if busy { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        window.makeKeyAndOrderFront(nil)
        if activate { NSApp.activate(ignoringOtherApps: true) }
    }

    private func showSetup(error: String? = nil) {
        let choose = NSButton(title: "Choose Client Installer…", target: self, action: #selector(chooseInstaller))
        choose.keyEquivalent = "\r"
        let download = NSButton(title: "Get Official Installer", target: self, action: #selector(openDownloadPage))
        let versions = installation?.components.installers.map(\.version).joined(separator: ", ") ?? ""
        let message = "Download TRASSIR-Client x64 and choose the Windows setup file here. Supported installers\n\(versions)"
        display(message: error ?? message, buttons: [choose, download])
    }

    @objc private func showDataFolder() {
        if let root = installation?.root { NSWorkspace.shared.open(root) }
    }

    @objc private func openDownloadPage() {
        guard let url = URL(string: "https://www.dssl.ru/support/tech/soft/") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func chooseInstaller() {
        guard let installation, !busy else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose the official TRASSIR-Client x64 installer"
        panel.prompt = "Use Installer"
        panel.allowedContentTypes = [UTType(filenameExtension: "exe") ?? .data]
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self, let installer = panel.url else { return }
            self.confirmInstallation(installation, from: installer)
        }
    }

    private func confirmInstallation(_ installation: Installation, from installer: URL) {
        let alert = NSAlert()
        alert.messageText = "Install TRASSIR Client"
        alert.informativeText = "Use DSSL Setup to review and accept the license. If you have already accepted the license for this installer, you can install with standard options."
        alert.addButton(withTitle: "Open DSSL Setup")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "I Accept, Install")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn || response == .alertThirdButtonReturn else { return }
            let standardOptions = response == .alertThirdButtonReturn
            self.run(message: "Preparing installation…", task: { progress in
                try installation.install(from: installer, standardOptions: standardOptions, status: progress)
            }, completion: { error in
                if let error {
                    self.showSetup(error: error)
                } else {
                    self.applyApplicationIcon()
                    let open = NSButton(title: "Open Client", target: self, action: #selector(self.openClient))
                    open.keyEquivalent = "\r"
                    self.display(message: "Installation complete.", buttons: [open])
                }
            })
        }
    }

    @objc private func openClient() {
        guard let installation, !busy else { return }
        run(message: "Preparing TRASSIR Client…", task: { progress in
            try installation.launchClient(status: progress)
        }, onProgress: { text in
            if text == Installation.openingMessage {
                self.applyApplicationIcon()
                self.window.orderOut(nil)
                NSApp.setActivationPolicy(.accessory)
            }
        }, completion: { error in
            if let error {
                NSApp.setActivationPolicy(.regular)
                let retry = NSButton(title: "Try Again", target: self, action: #selector(self.openClient))
                let data = NSButton(title: "Show Data Folder", target: self, action: #selector(self.showDataFolder))
                self.display(message: error, buttons: [retry, data])
            } else {
                NSApp.terminate(nil)
            }
        })
    }

    private func run(message: String, task: @escaping ((String) -> Void) throws -> Void,
                     onProgress: ((String) -> Void)? = nil, completion: @escaping (String?) -> Void) {
        busy = true
        display(message: message)
        DispatchQueue.global(qos: .userInitiated).async {
            let errorMessage: String?
            do {
                try task { text in
                    DispatchQueue.main.async {
                        self.status.stringValue = text
                        onProgress?(text)
                    }
                }
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
            DispatchQueue.main.async {
                self.busy = false
                completion(errorMessage)
            }
        }
    }

    private func applyApplicationIcon() {
        guard let resource = installation?.finderIcon, let image = NSImage(contentsOf: resource) else { return }
        NSApp.applicationIconImage = image
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if busy {
            sender.orderOut(nil)
        } else {
            NSApp.terminate(nil)
        }
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { window?.makeKeyAndOrderFront(nil) }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        busy ? .terminateCancel : .terminateNow
    }
}

let application = NSApplication.shared
let launcher = Launcher()
application.setActivationPolicy(.regular)
application.delegate = launcher
application.run()
