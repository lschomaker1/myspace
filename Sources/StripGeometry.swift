import Foundation

enum StripGeometry {
    // AX uses top-left coordinates. Compact buttons can have a negative Y on
    // a notched display. Both layouts anchor their titles to the strip bottom.
    static func label(button: CGRect, strip: CGRect, desktopTop: CGFloat, safeTop: CGFloat) -> CGRect {
        let compact = button.height < 40
        let height: CGFloat = compact ? 26 : 22
        let width = compact ? button.width + 24 : button.width - 4
        let center = desktopTop - strip.maxY + (compact ? 20 : 14)
        let top = min(safeTop, center + height / 2)
        return CGRect(x: button.midX - width / 2, y: top - height, width: width, height: height)
    }
}
