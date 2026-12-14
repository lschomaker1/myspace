import AppKit

/// A temporary WindowServer overlay for myspace's own strip labels. A normal
/// all-Spaces panel can inherit the transform of the shrinking fullscreen tile.
final class StripOverlay {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    private typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias Visibility = @convention(c) (Int32, CFArray) -> Int32
    private typealias Place = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
    private typealias Destroy = @convention(c) (Int32, UInt64) -> Int32
    private static let framework = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private let connection: Int32
    private let identifier: UInt64
    private let hide: Visibility
    private let destroy: Destroy
    private let place: Place

    init?() {
        guard let handle = Self.framework,
              let connect = dlsym(handle, "SLSMainConnectionID"),
              let create = dlsym(handle, "SLSSpaceCreate"),
              let setLevel = dlsym(handle, "SLSSpaceSetAbsoluteLevel"),
              let show = dlsym(handle, "SLSShowSpaces"),
              let hide = dlsym(handle, "SLSHideSpaces"),
              let destroy = dlsym(handle, "SLSSpaceDestroy"),
              let place = dlsym(handle, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        let cid = unsafeBitCast(connect, to: Connection.self)()
        // Type 1 is a system overlay, separate from user-managed desktops.
        let id = unsafeBitCast(create, to: Create.self)(cid, 1, nil)
        guard id != 0 else { return nil }
        let dispose = unsafeBitCast(destroy, to: Destroy.self)
        guard unsafeBitCast(setLevel, to: SetLevel.self)(cid, id, 50) == 0,
              unsafeBitCast(show, to: Visibility.self)(cid, [NSNumber(value: id)] as CFArray) == 0 else {
            _ = dispose(cid, id)
            return nil
        }
        self.connection = cid
        self.identifier = id
        self.hide = unsafeBitCast(hide, to: Visibility.self)
        self.destroy = dispose
        self.place = unsafeBitCast(place, to: Place.self)
    }

    func attach(_ panel: LabelPanel) -> Bool {
        guard panel.windowNumber > 0 else { return false }
        let windows = [NSNumber(value: panel.windowNumber)] as CFArray
        // Remove membership in managed Spaces so the compositor draws it once.
        return place(connection, identifier, windows, 7) == 0
    }

    deinit {
        _ = hide(connection, [NSNumber(value: identifier)] as CFArray)
        _ = destroy(connection, identifier)
    }
}
