import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = Model()
    private var status: NSStatusItem!
    private var editor: NSPanel?
    private var refreshes: [DispatchWorkItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let button = status.button
        button?.image = NSImage(systemSymbolName: "rectangle.3.group", accessibilityDescription: "myspace")
            ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: "myspace")
        button?.imagePosition = .imageLeading
        button?.target = self
        button?.action = #selector(edit)
        button?.font = .menuBarFont(ofSize: 13)
        model.updateStatus = { [weak self] in self?.updateStatus() }
        model.updatePermissions()
        model.refresh(announce: false)

        let events = NSWorkspace.shared.notificationCenter
        events.addObserver(self, selector: #selector(changed), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        events.addObserver(self, selector: #selector(changed), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if !UserDefaults.standard.bool(forKey: "opened") {
            UserDefaults.standard.set(true, forKey: "opened")
            edit()
        }
    }

    private func updateStatus() {
        let title = model.selected.map(model.names.title) ?? "Spaces"
        status.button?.title = " " + (title.count > 18 ? String(title.prefix(17)) + "…" : title)
        status.button?.toolTip = "\(title) — Edit myspace"
    }

    @objc private func changed() {
        refreshes.forEach { $0.cancel() }
        // Some transitions publish the workspace notification before the new layout.
        refreshes = [0.07, 0.27, 0.62].map { delay in
            let job = DispatchWorkItem { [weak self] in self?.model.refresh(announce: true) }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: job)
            return job
        }
    }

    @objc private func edit() {
        model.refresh(announce: false)
        model.updatePermissions()
        if editor == nil {
            let height = CGFloat(min(605, max(360, 192 + 56 * model.layout.spaces.count)))
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 510, height: height),
                                 styleMask: [.titled, .closable, .resizable, .utilityWindow],
                                 backing: .buffered, defer: false)
            window.title = "myspace"
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.level = .floating
            window.contentView = NSHostingView(rootView: Editor(model: model, close: { [weak window] in window?.close() }))
            window.contentMinSize = NSSize(width: 490, height: 350)
            window.setContentSize(NSSize(width: 510, height: height))
            window.center()
            editor = window
        }
        NSApp.activate(ignoringOtherApps: true)
        editor?.makeKeyAndOrderFront(nil)
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        model.updatePermissions()
        if editor?.isVisible == true { model.refresh(announce: false) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        edit()
        return true
    }
    private func configureMenus() {
        let main = NSMenu()
        func addMenu(_ title: String, _ commands: [(String, String, String)]) {
            let root = NSMenuItem()
            main.addItem(root)
            let menu = NSMenu(title: title)
            root.submenu = menu
            for (label, selector, key) in commands {
                menu.addItem(withTitle: label, action: NSSelectorFromString(selector), keyEquivalent: key)
            }
        }
        addMenu("myspace", [("Close", "performClose:", "w"), ("Quit myspace", "terminate:", "q")])
        addMenu("Edit", [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"),
                         ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")])
        NSApp.mainMenu = main
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
