import AppKit

// Query only the Mission Control desktop strip. Keep synchronous AX calls off the UI thread.
private enum StripReader {
    static func value(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else { return nil }
        return result
    }
    static func children(_ node: AXUIElement, named name: String? = nil) -> [AXUIElement] {
        let nodes = value(node, "AXChildren") as? [AXUIElement] ?? []
        guard let name else { return nodes }
        return nodes.filter { value($0, "AXIdentifier") as? String == name }
    }
    static func frame(_ node: AXUIElement) -> CGRect? {
        guard let p = value(node, "AXPosition"), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(node, "AXSize"), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size), size.width > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }
    struct Strip {
        let screen: UInt32
        let bounds: CGRect
        let buttons: [CGRect]
    }
    static func read(pid: pid_t) -> [Strip] {
        let dock = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(dock, 0.12)
        guard let mc = children(dock, named: "mc").first else { return [] }
        return children(mc, named: "mc.display").compactMap { display in
            guard let id = value(display, "AXDisplayID") as? NSNumber,
                  let bar = children(display, named: "mc.spaces").first,
                  let list = children(bar, named: "mc.spaces.list").first,
                  let bounds = frame(list) else { return nil }
            let buttons = children(list).filter {
                value($0, "AXRole") as? String == "AXButton"
            }.compactMap(frame).sorted { $0.midX < $1.midX }
            return Strip(screen: id.uint32Value, bounds: bounds, buttons: buttons)
        }
    }
}

final class MissionLabels {
    var onAccessLost: (() -> Void)?
    private var overlay: StripOverlay?
    private var labels: [String: LabelPanel] = [:]
    private var timer: DispatchWorkItem?
    private var generation = 0
    private let queue = DispatchQueue(label: "myspace.strip", qos: .userInitiated)
    private var running = false
    private let reader = SpaceReader()
    private var names = Names()
    func configure(enabled: Bool, names: Names) {
        self.names = names
        let needed = enabled && !names.custom.isEmpty
        guard running != needed else { return }
        generation += 1
        running = needed
        timer?.cancel()
        if needed { poll(generation) } else { clear() }
    }
    private func clear() {
        labels.values.forEach { $0.orderOut(nil) }
        labels.removeAll()
        overlay = nil
    }
    private func poll(_ token: Int) {
        guard token == generation else { return }
        let owner = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
            ? "com.apple.WindowManager" : "com.apple.dock"
        let pid = NSRunningApplication.runningApplications(withBundleIdentifier: owner).first?.processIdentifier
        queue.async { [weak self] in
            let allowed = AXIsProcessTrusted()
            let strips = allowed ? pid.map { StripReader.read(pid: $0) } ?? [] : []
            DispatchQueue.main.async {
                guard let self, token == self.generation else { return }
                guard allowed else {
                    self.clear()
                    self.onAccessLost?()
                    return
                }
                if strips.isEmpty { self.clear() } else { self.render(strips) }
                let next = DispatchWorkItem { [weak self] in self?.poll(token) }
                self.timer = next
                let interval = strips.isEmpty ? 0.16 : 0.065
                DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: next)
            }
        }
    }
    private func render(_ strips: [StripReader.Strip]) {
        let layout = reader.read()
        guard let origin = NSScreen.screens.first?.frame.maxY else { clear(); return }
        var visible = Set<String>()
        for strip in strips {
            guard let screen = NSScreen.screens.first(where: { $0.numericID == strip.screen }) else { continue }
            let spaces = layout.spaces.filter { $0.display == "Main" || $0.display.uppercased() == screen.displayKey.uppercased() }
            guard strip.buttons.count == spaces.count else { continue }
            for (index, space) in spaces.enumerated() {
                guard let title = names.custom[space.id] else { continue }
                let rect = strip.buttons[index]
                let frame = StripGeometry.label(button: rect, strip: strip.bounds, desktopTop: origin,
                                                safeTop: screen.frame.maxY - screen.safeAreaInsets.top)
                guard frame.width > 28, screen.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) else { continue }
                let key = "\(strip.screen)-\(space.id)"
                visible.insert(key)
                if labels.isEmpty { overlay = StripOverlay() }
                let panel = labels[key] ?? LabelPanel(small: true, overlay: overlay)
                labels[key] = panel
                panel.showLabel(title, in: frame, current: space.current)
            }
        }
        for key in Array(labels.keys) where !visible.contains(key) {
            labels.removeValue(forKey: key)?.orderOut(nil)
        }
        if labels.isEmpty { overlay = nil }
    }
}
