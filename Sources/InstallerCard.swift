import AppKit

final class InstallerCard: NSView {
    private let logo = NSImageView()
    private let message = NSTextField(wrappingLabelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let actions = NSStackView()
    private let progress = NSProgressIndicator()

    init(frame: NSRect, title: String, topInset: CGFloat = 0) {
        super.init(frame: frame)
        let body = NSView(frame: bounds)
        let surface = LauncherAppearance.surface(around: body, radius: 24, interactive: true)
        surface.autoresizingMask = [.width, .height]
        addSubview(surface)

        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.setAccessibilityElement(false)
        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 26, weight: .semibold)
        let header = NSStackView(views: [logo, heading])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 14

        message.font = .systemFont(ofSize: 15)
        message.preferredMaxLayoutWidth = frame.width - 76
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabelColor
        detail.preferredMaxLayoutWidth = frame.width - 76

        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.spacing = 8

        progress.style = .bar
        progress.controlSize = .small
        progress.isIndeterminate = true

        let stack = NSStackView(views: [header, message, detail, actions, progress])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.setCustomSpacing(16, after: header)
        stack.setCustomSpacing(18, after: detail)
        stack.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: 38),
            stack.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -38),
            stack.centerYAnchor.constraint(equalTo: body.centerYAnchor, constant: -topInset / 2),
            logo.widthAnchor.constraint(equalToConstant: 54),
            logo.heightAnchor.constraint(equalToConstant: 54),
            progress.widthAnchor.constraint(equalToConstant: 132)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(icon: NSImage, message: String, detail: String?, buttons: [NSButton], working: Bool) {
        logo.image = icon
        updateMessage(message)
        self.detail.stringValue = detail ?? ""
        self.detail.isHidden = detail == nil
        for view in actions.arrangedSubviews {
            actions.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        buttons.forEach { actions.addArrangedSubview($0) }
        actions.isHidden = buttons.isEmpty
        progress.isHidden = !working
        if working {
            progress.startAnimation(nil)
        } else {
            progress.stopAnimation(nil)
        }
    }

    func updateMessage(_ text: String) {
        message.stringValue = text
    }

    static func button(_ title: String, target: AnyObject, action: Selector, primary: Bool = false) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.controlSize = .large
#if TRASSIR_LIQUID_GLASS
        if #available(macOS 26.0, *) { button.bezelStyle = .glass }
#endif
        if primary { button.keyEquivalent = "\r" }
        return button
    }
}
