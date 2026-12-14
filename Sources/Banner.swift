import AppKit

final class LabelPanel: NSPanel {
    private let text = NSTextField(labelWithString: "")
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(small: Bool = false, overlay: StripOverlay? = nil) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        animationBehavior = .none
        collectionBehavior = [.stationary, .ignoresCycle]
        if !small || overlay?.attach(self) != true {
            collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
        }
        level = .screenSaver
        let surface = NSView()
        surface.wantsLayer = true
        surface.layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: small ? 1 : 0.94).cgColor
        surface.layer?.cornerRadius = small ? 8 : 17
        surface.layer?.cornerCurve = .continuous
        surface.layer?.borderWidth = 0.5
        surface.layer?.borderColor = NSColor.white.withAlphaComponent(0.23).cgColor
        contentView = surface
        text.font = .systemFont(ofSize: small ? 13 : 21, weight: .semibold)
        text.textColor = .white
        text.alignment = .center
        text.lineBreakMode = .byTruncatingTail
        text.maximumNumberOfLines = 1
        surface.addSubview(text)
    }

    func showLabel(_ title: String, in rect: CGRect, current: Bool) {
        let frame = NSRect(x: round(rect.minX), y: round(rect.minY), width: rect.width, height: rect.height)
        let background = current ? NSColor(calibratedWhite: 0.31, alpha: 1)
                                 : NSColor(calibratedWhite: 0.12, alpha: 1)
        if isVisible, self.frame == frame, text.stringValue == title,
           contentView?.layer?.backgroundColor == background.cgColor { return }
        contentView?.layer?.backgroundColor = background.cgColor
        text.stringValue = title
        displayText(frame: frame, inset: 3)
    }

    func present(_ title: String, centerX: CGFloat, top: CGFloat, maxWidth: CGFloat) {
        text.stringValue = title
        // AppKit can report a smaller intrinsic width than the cell requires.
        let cellSize = text.cell?.cellSize ?? text.intrinsicContentSize
        let width = min(maxWidth, ceil(cellSize.width) + 44)
        let frame = NSRect(x: round(centerX - width / 2), y: round(top - 50), width: width, height: 50)
        displayText(frame: frame, inset: 12)
    }

    private func displayText(frame: NSRect, inset: CGFloat) {
        setFrame(frame, display: false)
        let h = ceil(text.intrinsicContentSize.height)
        text.frame = NSRect(x: inset, y: floor((frame.height-h)/2), width: max(1, frame.width - 2 * inset), height: h)
        displayIfNeeded()
        alphaValue = 1
        orderFrontRegardless()
    }
}

final class Banner {
    private(set) var panel = LabelPanel()
    private var generation = 0
    private var dismissal: DispatchWorkItem?
    func show(_ title: String, on screen: NSScreen) {
        dismissal?.cancel()
        generation += 1
        let token = generation
        // A fresh panel prevents an in-flight fade from hiding a rapid second switch.
        if panel.isVisible {
            panel.orderOut(nil)
            panel = LabelPanel()
        }
        let inset = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
        panel.present(title, centerX: screen.frame.midX, top: screen.frame.maxY - inset - 14,
                      maxWidth: min(740,screen.frame.width * 0.8))
        let fade = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.0 : 0.14
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token else { return }
            let shown = self.panel
            NSAnimationContext.runAnimationGroup { context in
                context.duration = fade
                shown.animator().alphaValue = 0
            } completionHandler: { shown.orderOut(nil) }
        }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1 - fade, execute: work)
    }
}
