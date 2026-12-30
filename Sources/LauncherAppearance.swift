import AppKit

enum LauncherAppearance {
    static let name = "TRASSIR for Mac"

    static func text(_ english: String, _ russian: String) -> String {
        Locale.preferredLanguages.first?.hasPrefix("ru") == true ? russian : english
    }

    static func center(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            window.center()
            return
        }
        window.setFrameOrigin(NSPoint(x: screen.frame.midX - window.frame.width / 2,
                                      y: screen.frame.midY - window.frame.height / 2))
    }

    static func makeTransparent(_ window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
    }

    static func surface(around content: NSView, radius: CGFloat, interactive: Bool = false) -> NSView {
        let frame = content.frame
        content.autoresizingMask = [.width, .height]
#if TRASSIR_LIQUID_GLASS
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.style = interactive ? .regular : .clear
            glass.appearance = NSAppearance(named: .aqua)
            glass.cornerRadius = radius
            glass.contentView = content
            if #available(macOS 27.0, *) { glass.effectIsInteractive = interactive }
            return glass
        }
#endif
        let blur = NSVisualEffectView(frame: frame)
        blur.material = .popover
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = radius
        blur.layer?.cornerCurve = .continuous
        blur.layer?.masksToBounds = true
        blur.addSubview(content)
        return blur
    }
}
