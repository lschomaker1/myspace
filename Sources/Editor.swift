import SwiftUI
import ServiceManagement

final class Model: ObservableObject {
    let reader = SpaceReader()
    private let mission = MissionLabels()
    private var banners: [String: Banner] = [:]
    @Published private(set) var layout = Layout(spaces: [])
    @Published private(set) var names = Names()
    @Published private(set) var access: LabelAccess = UserDefaults.standard.bool(forKey: "missionLabels") ? .enabled : .off
    private var permissionTimer: Timer?
    private var requestStarted: TimeInterval = 0
    private var leftEditor = false
    private var showLabels: Bool { access == .enabled }

    init() {
        mission.onAccessLost = { [weak self] in self?.updatePermissions() }
    }

    private func applyAccess(_ next: LabelAccess) {
        guard access != next else { return }
        access = next
        if next != .requesting {
            permissionTimer?.invalidate()
            permissionTimer = nil
        }
        UserDefaults.standard.set(showLabels, forKey: "missionLabels")
        mission.configure(enabled: showLabels, names: names)
    }

    func setLabels(_ value: Bool) {
        var next = access
        next.choose(value) {
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            return AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        }
        applyAccess(next)
        if next == .requesting {
            requestStarted = ProcessInfo.processInfo.systemUptime
            leftEditor = false
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                self?.checkAccess()
            }
        }
    }

    private func checkAccess() {
        guard access.checked else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - requestStarted
        if !NSApp.isActive { leftEditor = true }
        let returned = NSApp.isActive && (leftEditor || elapsed >= 2)
        var next = access
        next.check(trusted: AXIsProcessTrusted(), finished: returned || elapsed >= 120)
        applyAccess(next)
    }

    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var loginMessage = ""
    var updateStatus: (() -> Void)?
    private var lastSeen = Layout(spaces: [])
    var selected: Space? {
        let display = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.displayKey
        return layout.active.first { $0.display == display } ?? layout.active.first
    }
    func refresh(announce: Bool) {
        let new = reader.read()
        if new != layout { layout = new }
        guard !new.active.isEmpty else { updateStatus?(); return }
        let changes = new.arrivals(from: lastSeen)
        if announce || lastSeen.active.isEmpty { lastSeen = new }
        if announce { changes.forEach(preview) }
        mission.configure(enabled: showLabels, names: names)
        updateStatus?()
    }
    func rename(_ value: String, space: Space) {
        names.set(value, for: space.id)
        mission.configure(enabled: showLabels, names: names)
        updateStatus?()
    }
    func preview(_ space: Space) {
        guard let screen = NSScreen.matching(space.display) else { return }
        let banner = banners[screen.displayKey] ?? Banner()
        banners[screen.displayKey] = banner
        banner.show(names.title(space), on: screen)
    }
    func updatePermissions() {
        checkAccess()
        login = SMAppService.mainApp.status == .enabled
        if login { loginMessage = "" }
    }
    func setLogin(_ value: Bool) {
        loginMessage = ""
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval {
                loginMessage = "Allow myspace in System Settings → Login Items."
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { loginMessage = error.localizedDescription }
        updatePermissions()
    }
}

private struct NameRow: View {
    @ObservedObject var model: Model
    let space: Space
    @State private var draft: String
    init(model: Model, space: Space) {
        self.model = model
        self.space = space
        _draft = State(initialValue: model.names.custom[space.id] ?? "")
    }
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: space.isFullScreen ? "arrow.up.left.and.arrow.down.right" : "macwindow")
                .frame(width: 20).foregroundStyle(space.current ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(space.original).lineLimit(1).truncationMode(.middle)
                    .fontWeight(space.current ? .semibold : .regular).help(space.original)
                if space.current { Text("Current").font(.caption).foregroundStyle(Color.accentColor) }
            }.frame(width: 119, alignment: .leading)
            TextField("Default", text: $draft)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Name for " + space.original)
                .onChange(of: draft) { _, new in model.rename(new, space: space) }
                .onSubmit { model.preview(space) }
            Button { draft = "" } label: { Image(systemName: "arrow.counterclockwise") }
                .disabled(draft.isEmpty).help("Restore default name").accessibilityLabel("Restore default name")
            Button { model.preview(space) } label: { Image(systemName: "play.circle").font(.system(size: 17)) }
                .help("Preview banner").accessibilityLabel("Preview " + model.names.title(space))
        }.buttonStyle(.borderless).padding(.horizontal, 12).frame(height: 55)
    }
}

struct Editor: View {
    @ObservedObject var model: Model
    var close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Desktop names").font(.title2.bold())
            ScrollView {
                VStack(spacing: 0) {
                    if model.layout.spaces.isEmpty {
                        ContentUnavailableView("No Spaces found", systemImage: "macwindow",
                                               description: Text("Try refreshing after Mission Control closes."))
                    }
                    ForEach(model.layout.spaces) { space in
                        if model.layout.active.count > 1,
                           space.id == model.layout.spaces.first(where: { $0.display == space.display })?.id {
                            Text(NSScreen.matching(space.display)?.localizedName ?? "Display")
                                .font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        }
                        NameRow(model: model, space: space)
                        if space.id != model.layout.spaces.last?.id { Divider().padding(.leading, 40) }
                    }
                }
            }.background(.background, in: RoundedRectangle(cornerRadius: 10))
            HStack {
                Toggle("Show custom labels in Mission Control",
                       isOn: Binding(get: { model.access.checked }, set: model.setLabels))
                    .help("Draws labels over the desktop strip using Accessibility.")
                if model.access == .requesting {
                    ProgressView().controlSize(.small).accessibilityLabel("Waiting for Accessibility permission")
                }
            }
            if model.access == .denied {
                Label("Accessibility access is required. Enable myspace in System Settings under Privacy & Security → Accessibility, then check this box again.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Toggle("Open at login", isOn: Binding(get: { model.login }, set: model.setLogin))
            if !model.loginMessage.isEmpty { Text(model.loginMessage).font(.caption).foregroundStyle(.secondary) }
            Divider()
            HStack {
                Button("Quit myspace") { NSApp.terminate(nil) }.keyboardShortcut("q")
                Spacer()
                Button("Refresh") { model.refresh(announce: false); model.updatePermissions() }.keyboardShortcut("r")
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }
        }.padding(20).frame(minWidth: 490, minHeight: 350)
    }
}
