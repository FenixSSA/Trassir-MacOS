import AppKit
import UniformTypeIdentifiers

final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var installation: Installation?
    private var busy = false
    private var window: NSWindow!
    private var installerCard: InstallerCard!
    private var splash: LaunchSplash?
    private var clientWindowTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        configureWindow()
        do {
            let installation = try Installation(bundle: .main)
            self.installation = installation
            if installation.isInstalled {
                openClient()
            } else {
                showSetup()
            }
        } catch {
            let close = InstallerCard.button(LauncherAppearance.text("Close", "Закрыть"),
                                             target: NSApp, action: #selector(NSApplication.terminate(_:)),
                                             primary: true)
            display(message: LauncherAppearance.text("TRASSIR could not start.", "Не удалось запустить TRASSIR."),
                    detail: error.localizedDescription, buttons: [close])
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
        let frame = NSRect(x: 0, y: 0, width: 560, height: 310)
        window = NSWindow(contentRect: frame,
                          styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = LauncherAppearance.name
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        LauncherAppearance.makeTransparent(window)
        installerCard = InstallerCard(frame: frame, title: LauncherAppearance.name, topInset: 24)
        window.contentView = installerCard
        LauncherAppearance.center(window)
    }

    private func display(message: String, detail: String? = nil, buttons: [NSButton] = []) {
        installerCard.show(icon: NSApp.applicationIconImage, message: message, detail: detail,
                           buttons: buttons, working: busy)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func showSetup(error: String? = nil) {
        let choose = InstallerCard.button(LauncherAppearance.text("Choose Installer…", "Выбрать установщик…"),
                                          target: self, action: #selector(chooseInstaller), primary: true)
        let download = InstallerCard.button(LauncherAppearance.text("Official Download", "Официальная загрузка"),
                                            target: self, action: #selector(openDownloadPage))
        let versions = installation?.components.installers.map(\.version).joined(separator: ", ") ?? ""
        let message = LauncherAppearance.text("Choose the official TRASSIR-Client x64 installer to set up TRASSIR on this Mac.",
                                               "Выберите официальный установщик TRASSIR-Client x64 для установки на этом Mac.")
        let detail = LauncherAppearance.text("Supported versions: \(versions)", "Поддерживаемые версии: \(versions)")
        display(message: error ?? message, detail: error == nil ? detail : nil, buttons: [choose, download])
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
        panel.title = LauncherAppearance.text("Choose the TRASSIR-Client x64 installer",
                                               "Выберите установщик TRASSIR-Client x64")
        panel.prompt = LauncherAppearance.text("Choose", "Выбрать")
        panel.allowedContentTypes = [UTType(filenameExtension: "exe") ?? .data]
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self, let installer = panel.url else { return }
            self.confirmInstallation(installation, from: installer)
        }
    }

    private func confirmInstallation(_ installation: Installation, from installer: URL) {
        let frame = NSRect(x: 0, y: 0, width: 544, height: 250)
        let sheet = NSWindow(contentRect: frame, styleMask: [.titled, .fullSizeContentView],
                             backing: .buffered, defer: false)
        sheet.title = LauncherAppearance.text("Install TRASSIR", "Установка TRASSIR")
        LauncherAppearance.makeTransparent(sheet)
        let card = InstallerCard(frame: frame, title: sheet.title)
        sheet.contentView = card

        let wizard = InstallerCard.button(LauncherAppearance.text("Open Setup", "Открыть мастер"),
                                          target: self, action: #selector(finishConfirmation), primary: true)
        wizard.tag = NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        let cancel = InstallerCard.button(LauncherAppearance.text("Cancel", "Отмена"),
                                          target: self, action: #selector(finishConfirmation))
        cancel.tag = NSApplication.ModalResponse.alertSecondButtonReturn.rawValue
        cancel.keyEquivalent = "\u{1b}"
        let accept = InstallerCard.button(LauncherAppearance.text("Accept & Install", "Принять и установить"),
                                          target: self, action: #selector(finishConfirmation))
        accept.tag = NSApplication.ModalResponse.alertThirdButtonReturn.rawValue
        card.show(icon: NSApp.applicationIconImage,
                  message: LauncherAppearance.text(
                      "Open DSSL Setup to review the license. If you already accept the terms, you can install with standard options.",
                      "Откройте мастер DSSL, чтобы прочитать условия лицензии. Если вы уже приняли условия, можно начать стандартную установку."),
                  detail: nil, buttons: [accept, cancel, wizard], working: false)

        window.beginSheet(sheet) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn || response == .alertThirdButtonReturn else { return }
            let standardOptions = response == .alertThirdButtonReturn
            self.run(present: {
                self.display(message: LauncherAppearance.text("Preparing installation…", "Подготовка установки…"))
            }, task: { progress in
                try installation.install(from: installer, standardOptions: standardOptions, status: progress)
            }, onProgress: { message in
                self.installerCard.updateMessage(message)
            }, completion: { error in
                if let error {
                    self.showSetup(error: error)
                } else {
                    self.applyApplicationIcon()
                    let open = InstallerCard.button(LauncherAppearance.text("Open TRASSIR", "Открыть TRASSIR"),
                                                    target: self, action: #selector(self.openClient), primary: true)
                    self.display(message: LauncherAppearance.text("Installation complete.", "Установка завершена."),
                                 buttons: [open])
                }
            })
        }
    }

    @objc private func finishConfirmation(_ sender: NSButton) {
        guard let sheet = sender.window, let parent = sheet.sheetParent else { return }
        parent.endSheet(sheet, returnCode: NSApplication.ModalResponse(rawValue: sender.tag))
    }

    @objc private func openClient() {
        guard let installation, !busy else { return }
        installation.prepareOfficialIcon()
        run(present: {
            self.window.orderOut(nil)
            self.applyApplicationIcon()
            let splash = LaunchSplash()
            self.splash = splash
            splash.show(icon: NSApp.applicationIconImage)
        }, task: { progress in
            try installation.launchClient(status: progress)
        }, onProgress: { text in
            if text == Installation.openingMessage {
                self.applyApplicationIcon()
                self.waitForClientWindow(bundleIdentifier: installation.clientBundleIdentifier)
            } else {
                self.splash?.updateStatus(text)
            }
        }, completion: { error in
            self.dismissSplash()
            if let error {
                NSApp.setActivationPolicy(.regular)
                let retry = InstallerCard.button(LauncherAppearance.text("Try Again", "Повторить"),
                                                 target: self, action: #selector(self.openClient), primary: true)
                let data = InstallerCard.button(LauncherAppearance.text("Show Data Folder", "Открыть папку данных"),
                                                target: self, action: #selector(self.showDataFolder))
                self.display(message: LauncherAppearance.text("TRASSIR could not start.", "Не удалось запустить TRASSIR."),
                             detail: error, buttons: [retry, data])
            } else {
                NSApp.terminate(nil)
            }
        })
    }

    private func waitForClientWindow(bundleIdentifier: String) {
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        clientWindowTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            let clientReady = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
                .contains { $0.isFinishedLaunching && $0.activationPolicy == .regular }
            guard clientReady || ProcessInfo.processInfo.systemUptime >= deadline else { return }
            self.dismissSplash()
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func dismissSplash() {
        clientWindowTimer?.invalidate()
        clientWindowTimer = nil
        splash?.dismiss()
        splash = nil
    }

    private func run(present: () -> Void, task: @escaping ((String) -> Void) throws -> Void,
                     onProgress: @escaping (String) -> Void, completion: @escaping (String?) -> Void) {
        busy = true
        present()
        DispatchQueue.global(qos: .userInitiated).async {
            let errorMessage: String?
            do {
                try task { text in
                    DispatchQueue.main.async { onProgress(text) }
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
        if let splash {
            splash.bringForward()
        } else if !hasVisibleWindows && sender.activationPolicy() == .regular {
            window?.makeKeyAndOrderFront(nil)
        }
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
