import AppKit

extension Bundle {
    // bundle.sh copies Coast assets directly into Contents/Resources. SwiftPM's
    // module accessor traps if its separate build-time bundle isn't present.
    static let coast: Bundle = Bundle.main.bundleURL.pathExtension.lowercased() == "app" ? .main : .module
}

@MainActor public enum Coast {
    public static let unit: CGFloat = 16
    public static let gap = unit * 0.3
    public static let corner = unit * 0.37
    public static let expand = 0.28, flight = 0.32
    private static let descriptor: NSFontDescriptor = {
        let url = Bundle.coast.url(forResource: "Host", withExtension: "ttf")! as CFURL
        CTFontManagerRegisterFontsForURL(url, .process, nil)
        return (CTFontManagerCreateFontDescriptorsFromURL(url) as! [NSFontDescriptor])[0]
    }()
    public static func symbol(_ name: String, color: NSColor = Paint.foreground) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
        return image.withSymbolConfiguration(.init(paletteColors: [color]))!
    }
    private static var fonts = [CGFloat: [Int: NSFont]]()
    public static func font(_ size: CGFloat, _ weight: Int = 560) -> NSFont {
        if let cached = fonts[size]?[weight] { return cached }
        let d = descriptor.addingAttributes([.variation: [0x7767_6874: weight]])
        let result = NSFont(descriptor: d, size: size)!
        fonts[size, default: [:]][weight] = result
        return result
    }
    public static func ease(_ t: Double) -> Double {
        Layout.timing(t, 0.24, 0.82, 0.27, 1)
    }
}

public struct NotchGeometry {
    public let cutout: CGRect?
    public let anchor: CGPoint
    @MainActor public init(_ screen: NSScreen, flat: Bool = false) {
        let top = screen.frame.maxY
        let height = screen.safeAreaInsets.top
        if !flat, height > 0, let l = screen.auxiliaryTopLeftArea,
            let r = screen.auxiliaryTopRightArea, r.minX > l.maxX
        {
            cutout = CGRect(x: l.maxX, y: top - height, width: r.minX - l.maxX, height: height)
        } else {
            cutout = nil
        }
        anchor = CGPoint(x: cutout?.midX ?? screen.frame.midX, y: top)
    }
}

public final class Keycap: NSView {
    public override var isFlipped: Bool { true }
    public var paint = Paint() { didSet { needsDisplay = true } }
    public var keyState = Paint.Key.resting { didSet { needsDisplay = true } }
    public var name = "function" { didSet { needsDisplay = true } }
    public override func draw(_ dirtyRect: NSRect) {
        Canvas.key(name, in: bounds, state: keyState, paint: paint)
    }
}

public final class SquareButton: NSButton {
    public override func draw(_ dirtyRect: NSRect) {
        Canvas.button(
            title, in: bounds, style: .dark, pressed: isHighlighted,
            focused: window?.firstResponder === self, enabled: isEnabled)
    }
}

extension Coast {
    public static func menuIcon() -> NSImage {
        let url = Bundle.coast.url(forResource: "menubar", withExtension: "svg")!
        let image = NSImage(contentsOf: url)!
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }
    public static let panelSize = CGSize(width: 400, height: 260)
    public static let ringDiameter: CGFloat = 43.2
    public static let elapsedSize: CGFloat = 13, detailSize: CGFloat = 12, copiedSize: CGFloat = 15
    public static func strokeWidth(_ width: CGFloat) -> CGFloat { max(3, width * 0.007) }
}
