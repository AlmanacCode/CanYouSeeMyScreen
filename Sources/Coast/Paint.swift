import AppKit

/// sRGB. Source line numbers refer to frozen round 8, design/prototype/index.html.
public struct Paint {
  public static let space = CGColorSpace(name: CGColorSpace.sRGB)!
  static func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
      srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: alpha)
  }
  // 127, 147–189. Source opacity, before compositing over the pill.
  public static let clear = NSColor.clear
  public static let hardware = rgb(0)
  public static let foreground = rgb(0xffffff)
  public static let panelShadow = hardware.withAlphaComponent(0.35)
  public static let copiedDot = foreground
  public static let success = rgb(0x99f0c4)
  public static let stop = foreground.withAlphaComponent(0.72)
  public static let detail = foreground.withAlphaComponent(0.62)
  public static let metadata = foreground.withAlphaComponent(0.6)
  public static let rowHover = foreground.withAlphaComponent(0.1)
  public static let action = foreground.withAlphaComponent(0.12)
  public static let actionHover = foreground.withAlphaComponent(0.2)
  public static let dotMinimum: Float = 0.45
  // Invisible clickable region only, never drawn into the pill or movie.
  public static let hit = hardware.withAlphaComponent(0.001)
  // 441–444, 500–506, 591–593, 603, 619–621, 658
  public static let menuHover = rgb(0x0e2233, 0.12)
  public static let key = rgb(0x29292c)
  public static let keyBorder = foreground.withAlphaComponent(0.2)
  public static let deck = foreground.withAlphaComponent(20 / 255)
  public static let deckText = rgb(0xe0ebf4, 217 / 255)
  public static let deckBorder = foreground.withAlphaComponent(87 / 255)
  public static let hot = foreground
  public static let hotText = rgb(0x18181a)
  public static let heldText = rgb(0x081827)
  public static let guide = rgb(0x1a1a1c)
  public static let settings = rgb(0x3b3b3f)
  public static let button = rgb(0x19191b)
  public static let titleShadow = hardware.withAlphaComponent(0.4)
  // 1728. Presentation names are part of the Settings copy.
  public static let choices: [(String, NSColor)] = [
    ("Twilight blue", rgb(0x7099d5)), ("Teal", rgb(0x59b4ae)),
    ("Sage", rgb(0x8bba86)), ("Honey", rgb(0xe3b45f)),
    ("Terracotta", rgb(0xdb926a)), ("Red", rgb(0xdb6966)),
    ("Rose", rgb(0xd17fa3)), ("Lilac", rgb(0xaa94dc)),
  ]
  public let drawing: NSColor
  public static var selectedIndex: Int {
    get {
      let index = UserDefaults.standard.integer(forKey: "drawingColor")
      return choices.indices.contains(index) ? index : 0
    }
    set {
      if choices.indices.contains(newValue) {
        UserDefaults.standard.set(newValue, forKey: "drawingColor")
      }
    }
  }
  public init(choice: Int = Self.selectedIndex) {
    drawing = Self.choices[Self.choices.indices.contains(choice) ? choice : 0].1
  }
  public var recordingGlow: NSColor { drawing.withAlphaComponent(0.28) }
  public var edge: NSColor {
    drawing == Self.choices[0].1 ? Self.rgb(0x478fff) : drawing
  }
  public var edgeLight: NSColor {
    drawing == Self.choices[0].1 ? Self.rgb(0x83dcff) : drawing.blended(withFraction: 0.22, of: .white) ?? drawing
  }
  public var ring: NSColor { drawing }  // 199
  public var ringFill: NSColor { drawing.withAlphaComponent(0.17) }  // 199
  public var thumbnailFill: NSColor { drawing.withAlphaComponent(0.18) }  // 1261
  public var stroke: NSColor { drawing }  // 685,1405
  public enum Key { case resting, deck, hot, held, lock, guide, settings }
  public func keyStyle(_ state: Key) -> (fill: NSColor, text: NSColor, border: NSColor) {
    switch state {
    case .resting: return (Self.key, Self.foreground, Self.keyBorder)
    case .deck: return (Self.deck, Self.deckText, Self.deckBorder)
    case .hot: return (Self.hot, Self.hotText, Self.clear)
    case .held: return (drawing, Self.heldText, Self.clear)
    case .lock: return (drawing, Self.foreground, Self.clear)
    case .guide: return (Self.guide, Self.foreground, Self.keyBorder)
    case .settings: return (Self.settings, Self.foreground, Self.keyBorder)
    }
  }
}
