import AppKit

func check(_ result: @autoclosure () -> Bool, _ name: String) {
    guard result() else { print("FAILED: " + name); exit(1) }
    print("PASS: " + name)
}
let a: Record = ["ManagedSpaceID": 44, "type": 0, "uuid": "a"]
let b: Record = ["id64": 17, "type": 0, "uuid": "b"]
let app: Record = ["ManagedSpaceID": 39, "type": 4, "uuid": "f",
                   "TileLayoutManager": ["TileSpaces": [["appName":"Mail"], ["pid":4]]]]
func monitor(_ items: [Record], _ active: Record, _ key: String = "Main") -> Record {
    ["Display Identifier":key, "Spaces":items, "Current Space":active]
}
func parse(_ raw: [Record]) -> Layout { Layout.parse(raw) { $0 == 4 ? "Notes" : nil } }
let first = parse([monitor([a,app,b], a)])
check(first.spaces.map(\.original) == ["Desktop 1","Mail + Notes","Desktop 2"], "Split View preserves desktop numbering")
let reordered = parse([monitor([b,a,app], a)])
check(reordered.arrivals(from: first).isEmpty, "no banner on reordering")
let switched = parse([monitor([b,a,app], app)])
check(switched.arrivals(from: reordered).map(\.id) == ["f"], "fullscreen switch")
check(switched.arrivals(from: switched).isEmpty, "ignore duplicate notifications")
let one = parse([monitor([a], a),monitor([b,app], b,"External")])
let two = parse([monitor([a], a),monitor([b,app], app,"External")])
check(two.arrivals(from:one).map(\.display) == ["External"], "only the changed display")
check(parse([[:]]).spaces.isEmpty, "missing data")
let suite = "myspace.tests." + UUID().uuidString
let defaults = UserDefaults(suiteName:suite)!
var names = Names(defaults)
names.set("  Work 🖥️  ", for:"a")
names.set("Reading",for:"f")
check(Names(defaults).title(reordered.spaces[1]) == "Work 🖥️", "saved name survives reloading and reordering")
check(Names(defaults).title(switched.active[0]) == "Reading", "fullscreen override")
names.set(" \n ",for:"a")
check(Names(defaults).title(reordered.spaces[1]) == "Desktop 2", "reset restores current desktop number")
defaults.removePersistentDomain(forName:suite)

var access = LabelAccess.off
var prompts = 0
access.choose(true) { prompts += 1; return false }
access.check(trusted: false, finished: false)
check(access == .requesting && prompts == 1, "wait for the asynchronous Accessibility prompt")
access.check(trusted: false, finished: true)
check(access == .denied && !access.checked, "clear the checkbox and report a denial")
access.choose(true) { false }
access.check(trusted: true, finished: false)
check(access == .enabled, "enable after a grant in System Settings")
access.check(trusted: false, finished: false)
check(access == .denied, "disable on permission revocation")
access.choose(true) { true }
check(access == .enabled, "honor existing permission")
access.choose(false) { fatalError("Unexpected permission request") }
access.check(trusted: true, finished: true)
check(access == .off, "turn off without prompting or auto-enabling")

let compact = StripGeometry.label(button: CGRect(x: 467.5, y: -32, width: 65, height: 24),
                                  strip: CGRect(x: 0, y: 0, width: 1470, height: 72),
                                  desktopTop: 956, safeTop: 924)
check(compact.midX == 500 && compact.midY == 904 && compact.maxY <= 924, "compact strip below notch")
let expanded = StripGeometry.label(button: CGRect(x: 416, y: 46, width: 138, height: 90),
                                   strip: CGRect(x: 0, y: 0, width: 1470, height: 164),
                                   desktopTop: 956, safeTop: 924)
check(expanded.midX == 485 && expanded.midY == 806, "expanded label below thumbnail")

if CommandLine.arguments.contains("--live") {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier
    let layout = SpaceReader().read()
    guard let space = layout.active.first, let screen = NSScreen.matching(space.display) else { exit(2) }
    print("Spaces: \(layout.spaces.count), current: \(space.original)")
    guard let overlay = StripOverlay() else {
        print("FAILED: no independent label overlay")
        exit(1)
    }
    let label = LabelPanel(small: true, overlay: overlay)
    let box = CGRect(x: screen.frame.midX - 55, y: screen.frame.maxY - screen.safeAreaInsets.top - 36,
                     width: 110, height: 26)
    label.showLabel("Desktop", in: box, current: true)
    check(!label.collectionBehavior.contains(.canJoinAllSpaces) &&
          !label.collectionBehavior.contains(.fullScreenAuxiliary), "label stays out of fullscreen tiles")
    check(label.ignoresMouseEvents && !label.canBecomeKey, "overlay remains click-through")
    let banner = Banner()
    func checkFit(_ title: String) {
        guard let field = banner.panel.contentView?.subviews.compactMap({ $0 as? NSTextField }).first,
              let cell = field.cell else { print("FAILED: missing HUD label"); exit(1) }
        check(field.stringValue == title && field.bounds.width >= ceil(cell.cellSize.width),
              "full text fits in HUD for " + title)
    }
    func later(_ delay: Double, _ block: @escaping ()->Void) {
        DispatchQueue.main.asyncAfter(deadline:.now()+delay, execute:block)
    }
    later(0.2) {
        withExtendedLifetime(overlay) {
            check(label.isVisible && label.occlusionState.contains(.visible), "label visible above the active Space")
            check(abs(label.frame.midY - box.midY) <= 1, "label retains display coordinates")
            label.orderOut(nil)
        }
        banner.show("terminal", on: screen)
    }
    later(0.45) {
        check(banner.panel.isVisible && !banner.panel.isKeyWindow && banner.panel.ignoresMouseEvents, "visible click-through banner")
        check(abs(banner.panel.frame.midX-screen.frame.midX)<1 && banner.panel.frame.maxY <= screen.frame.maxY-screen.safeAreaInsets.top, "centered below notch")
        checkFit("terminal")
        banner.show("claude", on: screen)
    }
    later(1.28) {
        checkFit("claude")
        check(banner.panel.isVisible && banner.panel.alphaValue > 0.9, "replacement survives old timer")
        check(NSWorkspace.shared.frontmostApplication?.processIdentifier == foreground, "focus preserved")
    }
    later(1.68) {
        check(!banner.panel.isVisible, "dismissal after one second")
        application.terminate(nil)
    }
    application.run()
}
