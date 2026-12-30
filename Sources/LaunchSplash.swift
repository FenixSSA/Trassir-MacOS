import AppKit

final class LaunchSplash {
    private final class PanelWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    private let window: NSWindow
    private let logo = NSImageView()
    private let status = NSTextField(wrappingLabelWithString: "")
    private let progress = NSProgressIndicator()

    init() {
        let bounds = NSRect(x: 0, y: 0, width: 404, height: 226)
        window = PanelWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.title = LauncherAppearance.name
        LauncherAppearance.makeTransparent(window)
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false

        let body = NSView(frame: bounds)
        window.contentView = LauncherAppearance.surface(around: body, radius: 28)

        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.setAccessibilityElement(false)
        let title = NSTextField(labelWithString: LauncherAppearance.name)
        title.font = .systemFont(ofSize: 27, weight: .semibold)
        status.font = .systemFont(ofSize: 13, weight: .medium)
        status.textColor = .secondaryLabelColor
        status.alignment = .center
        status.maximumNumberOfLines = 2
        status.preferredMaxLayoutWidth = 340

        progress.style = .bar
        progress.controlSize = .small
        progress.isIndeterminate = true

        let stack = NSStackView(views: [logo, title, status, progress])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 7
        stack.setCustomSpacing(12, after: logo)
        stack.setCustomSpacing(16, after: status)
        stack.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: body.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: body.centerYAnchor),
            status.widthAnchor.constraint(lessThanOrEqualToConstant: 340),
            logo.widthAnchor.constraint(equalToConstant: 72),
            logo.heightAnchor.constraint(equalToConstant: 72),
            progress.widthAnchor.constraint(equalToConstant: 116)
        ])
    }

    func show(icon: NSImage) {
        logo.image = icon
        status.stringValue = LauncherAppearance.text("Opening client…", "Запуск клиента…")
        LauncherAppearance.center(window)
        bringForward()
        NSApp.activate(ignoringOtherApps: true)
        progress.startAnimation(nil)
    }

    func updateStatus(_ text: String) {
        status.stringValue = text
    }

    func bringForward() {
        window.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        progress.stopAnimation(nil)
        window.orderOut(nil)
    }
}
