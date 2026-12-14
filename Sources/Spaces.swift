import AppKit

typealias Record = [String: Any]

struct Space: Identifiable, Equatable {
    let id: String
    let display: String
    let original: String
    let isFullScreen: Bool
    let current: Bool
}

struct Layout: Equatable {
    let spaces: [Space]
    var active: [Space] { spaces.filter(\.current) }
    func arrivals(from prior: Layout) -> [Space] {
        active.filter { next in
            prior.active.contains { $0.display == next.display && $0.id != next.id }
        }
    }

    static func parse(_ monitors: [Record], appName: (Int32) -> String?) -> Layout {
        var result: [Space] = []
        var desktop = 0
        func number(_ record: Record) -> UInt64? {
            ((record["ManagedSpaceID"] ?? record["id64"]) as? NSNumber)?.uint64Value
        }
        func fullScreenName(_ record: Record) -> String? {
            let manager = record["TileLayoutManager"] as? Record
            let tiles = manager?["TileSpaces"] as? [Record] ?? []
            func owner(_ tile: Record) -> String? {
                for key in ["appName", "name"] {
                    if let name = tile[key] as? String, !name.isEmpty { return name }
                }
                if let pid = tile["pid"] as? NSNumber { return appName(pid.int32Value) }
                return nil
            }
            let names = tiles.compactMap(owner)
            return names.isEmpty ? owner(record) : names.joined(separator: " + ")
        }
        for monitor in monitors {
            guard let display = monitor["Display Identifier"] as? String,
                  let current = monitor["Current Space"] as? Record,
                  let items = monitor["Spaces"] as? [Record] else { continue }
            var fullscreen = 0
            for item in items {
                guard let rawID = number(item),
                      let type = (item["type"] as? NSNumber)?.intValue,
                      type == 0 || type == 4 else { continue }
                let uuid = item["uuid"] as? String ?? ""
                let key = uuid.isEmpty ? "managed-\(rawID)" : uuid
                let selected = rawID == number(current)
                let original: String
                if type == 0 {
                    desktop += 1
                    original = "Desktop \(desktop)"
                } else {
                    fullscreen += 1
                    original = fullScreenName(item) ?? (selected ? fullScreenName(current) : nil)
                        ?? "Full Screen \(fullscreen)"
                }
                result.append(Space(id: key, display: display, original: original,
                                    isFullScreen: type == 4, current: selected))
            }
        }
        return Layout(spaces: result)
    }
}

// Dynamically load two read-only functions. Never write the Dock's preferences.
final class SpaceReader {
    private typealias Connect = @convention(c) () -> Int32
    private typealias CopyLayout = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private func live() -> [Record]? {
        guard let handle,
              let connect = dlsym(handle, "SLSMainConnectionID") ?? dlsym(handle, "CGSMainConnectionID"),
              let copy = dlsym(handle, "SLSCopyManagedDisplaySpaces") ?? dlsym(handle, "CGSCopyManagedDisplaySpaces")
        else { return nil }
        let connection = unsafeBitCast(connect, to: Connect.self)()
        return unsafeBitCast(copy, to: CopyLayout.self)(connection)?.takeRetainedValue() as? [Record]
    }
    func read() -> Layout {
        var monitors = live() ?? []
        if monitors.isEmpty {
            let prefs = UserDefaults.standard.persistentDomain(forName: "com.apple.spaces")
            let config = prefs?["SpacesDisplayConfiguration"] as? Record
            let data = config?["Management Data"] as? Record
            monitors = data?["Monitors"] as? [Record] ?? []
        }
        return Layout.parse(monitors) { NSRunningApplication(processIdentifier: $0)?.localizedName }
    }
}

extension NSScreen {
    var numericID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    var displayKey: String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(numericID)?.takeRetainedValue() else { return "Main" }
        return CFUUIDCreateString(nil, uuid) as String
    }
    static func matching(_ key: String) -> NSScreen? {
        screens.first { $0.displayKey.caseInsensitiveCompare(key) == .orderedSame }
            ?? screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? main
    }
}

struct Names {
    private let defaults: UserDefaults
    private(set) var custom: [String: String]
    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        custom = defaults.dictionary(forKey: "spaceNames") as? [String:String] ?? [:]
    }
    func title(_ space: Space) -> String { custom[space.id] ?? space.original }
    mutating func set(_ value: String, for id: String) {
        let clean = value.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        custom[id] = clean.isEmpty ? nil : clean
        defaults.set(custom, forKey: "spaceNames")
    }
}
