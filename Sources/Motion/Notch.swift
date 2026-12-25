import AppKit
import Coast

/// What the notch shows. Each one has a word on the left and one mark on the right.
public enum Face: Equatable, Sendable {
    case idle, listening, handsFree, transcribing
    case done(String?), copied(String?), saved(String?), quiet(String?)
    case update(String)
    case problem(String)
    case menu

    /// One sentence under the word, when there is more to say.
    var notice: String? {
        switch self {
        case .done(let text), .copied(let text), .saved(let text), .quiet(let text): text
        case .problem(let text), .update(let text): text
        default: nil
        }
    }
    public var label: String {
        switch self {
        case .idle, .menu: ""
        case .listening, .handsFree: "Listening"
        case .transcribing: "Transcribing"
        case .done: "Done"
        case .copied: "Copied"
        case .saved: "Saved"
        case .quiet: "Didn’t hear anything"
        case .update: "Update available"
        case .problem: "Can’t record"
        }
    }
    @MainActor var color: SIMD3<Double> {
        switch self {
        case .idle, .menu: .init(0, 0, 0)
        case .listening, .handsFree: Notch.hex(0xffac71)
        case .transcribing, .update: Notch.hex(0x8cbdff)
        case .done, .saved: Notch.hex(0x78dfba)
        case .copied: Notch.hex(0xffd17f)
        case .quiet: Notch.hex(0xbbc2cc)
        case .problem: Notch.hex(0xff8680)
        }
    }
    /// Idle and the open panel show neither a word nor a mark.
    var working: Bool { self != .idle && self != .menu }
    var marked: Bool {
        if case .copied = self { return false }
        return working
    }
}

/// The shape, words and marks of the notch, as a function of two faces and how far it is between them.
/// Points, from the top of the screen down. `x` is measured from the middle of the camera.
@MainActor public struct Notch {
    /// The camera housing, or zero on a display without one.
    public var camera = CGSize.zero
    public var from = Face.idle, to = Face.idle
    /// From 0 to 1, already eased.
    public var p = 1.0
    public var levels = [Double](repeating: 0, count: 5)
    /// Milliseconds, for the dots that move while transcribing.
    public var time = 0.0
    public var still = false
    public var hovered = false
    /// The open panel, under the camera.
    public var menuHeight = 0.0
    public init() {}

    public static let menuWidth = 374.0
    /// How far the outline curves out where it meets the top of the screen.
    static let flare = 7.0
    static let travel = 36.0

    public var flat: Bool { camera == .zero }
    var half: Double { Double(camera.width) * 0.5 }
    /// The gap above the shape on a display without a camera.
    public var top: Double { flat ? 7 : 0 }
    /// Where the open panel starts, from the top of the screen.
    public var menuTop: Double { flat ? 7 : camera.height }
    var row: Double { flat ? 34 : camera.height + 2 }
    var middle: Double { row * 0.5 }

    // MARK: Measures

    public static func hex(_ value: Int) -> SIMD3<Double> {
        func part(_ shift: Int) -> Double { Double((value >> shift) & 255) / 255 }
        return SIMD3(part(16), part(8), part(0))
    }
    public static func ink(_ value: Int) -> NSColor { ink(hex(value)) }
    static func ink(_ c: SIMD3<Double>, _ alpha: Double = 1) -> NSColor {
        NSColor(srgbRed: c.x, green: c.y, blue: c.z, alpha: alpha)
    }
    private static var fonts = [SIMD2<Double>: NSFont]()
    /// The system font, at weights between the named ones.
    public static func font(_ size: Double, _ weight: Double) -> NSFont {
        if let font = fonts[.init(size, weight)] { return font }
        let base = NSFont.systemFont(ofSize: size)
        let axes: [NSNumber: NSNumber] = [0x7767_6874: NSNumber(value: weight)]
        let font = NSFont(descriptor: base.fontDescriptor.addingAttributes([.variation: axes]), size: size) ?? base
        fonts[.init(size, weight)] = font
        return font
    }
    static func line(_ text: String, _ size: Double, _ weight: Double, _ color: NSColor) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(
            string: text, attributes: [.font: font(size, weight), .foregroundColor: color]))
    }
    public static func width(_ text: String, _ size: Double, _ weight: Double) -> Double {
        CTLineGetTypographicBounds(line(text, size, weight, .white), nil, nil, nil)
    }
    public enum Edge { case left, middle, right }
    /// `y` is the middle of the line.
    public static func text(
        _ text: String, _ x: Double, _ y: Double, _ size: Double = 13, _ weight: Double = 550,
        _ color: NSColor = ink(0xf6f6f7), _ edge: Edge = .left
    ) {
        guard !text.isEmpty else { return }
        let line = line(text, size, weight, color)
        let width = edge == .left ? 0 : CTLineGetTypographicBounds(line, nil, nil, nil)
        Canvas.group {
            let c = Canvas.context
            c.textMatrix = .identity
            c.translateBy(x: x - (edge == .middle ? width / 2 : width), y: y + size * 0.35)
            c.scaleBy(x: 1, y: -1)
            c.textPosition = .zero
            CTLineDraw(line, c)
        }
    }

    private static let sentence = (size: 12.5, weight: 430.0, leading: 17.0)
    private static func lines(_ text: String, _ width: Double) -> [String] {
        let all = NSAttributedString(string: text, attributes: [.font: font(sentence.size, sentence.weight)])
        let setter = CTTypesetterCreateWithAttributedString(all)
        var start = 0, result = [String]()
        while start < all.length {
            let length = max(1, CTTypesetterSuggestLineBreak(setter, start, width))
            result.append((all.string as NSString).substring(with: .init(location: start, length: length))
                .trimmingCharacters(in: .whitespaces))
            start += length
        }
        return result
    }

    struct Extent { var left, right, height: Double }
    static let keysWidth = 43.0

    /// How far a face reaches to each side of the middle, and how tall it is.
    func extent(_ face: Face) -> Extent {
        switch face {
        case .idle:
            return flat ? .init(left: 28, right: 28, height: 20)
                : .init(left: half + 5.5, right: half + 5.5, height: camera.height + 4)
        case .menu:
            return .init(left: Self.menuWidth / 2, right: Self.menuWidth / 2, height: menuTop - top + menuHeight)
        default: break
        }
        let word = Self.width(face.label, 13, 550) + 31 + (face == .handsFree ? 17 : 0)
        var mark = 51.0
        if face == .handsFree { mark = 129 }
        if case .copied = face { mark = Self.keysWidth + 33 }
        var size = flat
            ? Extent(left: (word + mark - 8) / 2, right: (word + mark - 8) / 2, height: row)
            // A long word borrows room on its own side only.
            : Extent(left: half + word, right: half + max(mark, min(word, 76)), height: row)
        if let notice = face.notice {
            let needed = min(Self.width(notice, Self.sentence.size, Self.sentence.weight) + 36, 344)
            let extra = max(0, needed - size.left - size.right) / 2
            size.left += extra
            size.right += extra
            let count = Self.lines(notice, size.left + size.right - 34).count
            size.height = row + Double(count) * Self.sentence.leading + 9
        }
        return size
    }
    public var menuExtent: Double { menuTop + menuHeight }

    /// How much of the change belongs to one side of it.
    private func weight(_ test: (Face) -> Bool) -> Double {
        (test(from) ? 1 - p : 0) + (test(to) ? p : 0)
    }
    private func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * p }

    /// The shape now. Growing and shrinking are eased apart so words stay clear of the edge.
    var shape: Extent {
        let a = extent(from), b = extent(to)
        func side(_ a: Double, _ b: Double) -> Double {
            let t = to == .menu ? 1 - pow(1 - p, 4)
                : from == .menu || from == .handsFree ? pow(p, 4)
                : a < b ? 1 - pow(1 - p, 2) : p * p
            return a + (b - a) * t
        }
        let t = to == .menu ? p * p : from == .menu ? 1 - pow(1 - p, 2) : p
        return .init(
            left: side(a.left, b.left), right: side(a.right, b.right), height: a.height + (b.height - a.height) * t)
    }

    static func outline(_ s: Extent, flat: Bool, open: Double) -> CGPath {
        if flat {
            let r = min(s.height / 2, 17 + 5 * open, (s.left + s.right) / 2)
            return CGPath(
                roundedRect: .init(x: -s.left, y: 0, width: s.left + s.right, height: s.height),
                cornerWidth: r, cornerHeight: r, transform: nil)
        }
        let path = CGMutablePath()
        let x = -s.left, R = s.right, h = s.height, r = 12 + 8 * open, k = r * 0.67, f = flare
        path.move(to: .init(x: x - f, y: 0))
        path.addCurve(to: .init(x: x, y: f), control1: .init(x: x - 2.5, y: 0), control2: .init(x: x, y: 2.5))
        path.addLine(to: .init(x: x, y: h - r))
        path.addCurve(to: .init(x: x + r, y: h), control1: .init(x: x, y: h - r + k), control2: .init(x: x + r - k, y: h))
        path.addLine(to: .init(x: R - r, y: h))
        path.addCurve(to: .init(x: R, y: h - r), control1: .init(x: R - r + k, y: h), control2: .init(x: R, y: h - r + k))
        path.addLine(to: .init(x: R, y: f))
        path.addCurve(to: .init(x: R + f, y: 0), control1: .init(x: R, y: 2.5), control2: .init(x: R + 2.5, y: 0))
        path.closeSubpath()
        return path
    }

    // MARK: Drawing

    /// Draws with the camera's middle at x 0 and the top of the screen at y 0.
    /// `menu` draws the open panel, with its own top left corner at the panel's.
    public func draw(menu: () -> Void = {}) {
        let c = Canvas.context
        let s = shape
        let open = weight { $0 == .menu }, idle = weight { $0 == .idle }, active = max(0, 1 - open - idle)
        c.setAllowsFontSmoothing(true)
        c.setShouldSmoothFonts(true)
        Canvas.group {
            c.translateBy(x: 0, y: top)
            c.addPath(Self.outline(s, flat: flat, open: open))
            c.setFillColor(Paint.hardware.cgColor)
            c.fillPath()
            c.addPath(Self.outline(s, flat: flat, open: open))
            c.clip()
            if idle > 0.0001 {
                let width = 20 * pow(idle, 5), y = flat ? 10 : camera.height + 2
                Canvas.box(
                    .init(x: -width / 2, y: y - 1, width: width, height: 2), 1, Self.ink(hovered ? 0xaaaaaa : 0x69696d))
            }
            // The panel leaves the top row before a word arrives in it, so the two never share a place.
            let line = open > 0 && active > 0 ? row * min(1, active * 2.5) : active > 0 ? s.height : 0
            if open > 0 {
                Canvas.group {
                    c.clip(to: .init(x: -s.left, y: line, width: s.left + s.right, height: max(0, s.height - line)))
                    // Without a camera the panel shares the top row, so it moves out of the way.
                    c.translateBy(x: -Self.menuWidth / 2, y: -top + 28 * (1 - open) + (flat ? line : 0))
                    menu()
                }
            }
            if active > 0.0001 {
                Canvas.group {
                    glow(s)
                    c.clip(to: .init(x: -s.left, y: 0, width: s.left + s.right, height: line))
                    words(s)
                    marks(s)
                }
                sentences(s, below: max(row, line == s.height ? 0 : line))
            }
        }
    }

    /// Where the top row ends. A word shows from the lower edge up, or from just above a sentence that is leaving.
    private func rowEnd(_ s: Extent) -> Double {
        from.notice == nil ? max(row, s.height) : to.notice == nil ? row + Self.drop * p : row
    }
    private static let drop = 40.0
    private func words(_ s: Extent) {
        let c = Canvas.context
        Canvas.group {
            c.clip(to: .init(
                x: -s.left, y: 0, width: flat ? s.left + s.right - 34 : max(0, s.left - half - 0.5),
                height: rowEnd(s)))
            let x = -s.left + 17
            let lock = weight { $0 == .handsFree }
            if lock > 0 { padlock(-s.left + 22, middle + side(leaving: from == .handsFree, lock)) }
            let a = from.label, b = to.label
            if a == b {
                // Listening stays put and makes room for the lock.
                Self.text(a, x + 17 * lock, middle)
            } else {
                Self.text(a, x + (from == .handsFree ? 17 : 0), middle - Self.travel * p)
                Self.text(b, x + (to == .handsFree ? 17 : 0), middle + Self.travel * (1 - p))
            }
        }
    }
    /// Everything enters from below. It leaves upwards when something else follows it.
    private func side(leaving: Bool, _ amount: Double) -> Double {
        (leaving ? -1 : 1) * Self.travel * (1 - amount)
    }
    private func padlock(_ x: Double, _ y: Double) {
        let c = Canvas.context
        Canvas.box(.init(x: x - 5, y: y - 1, width: 10, height: 8), 2, Self.ink(0xf6f6f7))
        c.setStrokeColor(Self.ink(0xf6f6f7).cgColor)
        c.setLineWidth(1.6)
        c.setLineCap(.butt)
        c.move(to: .init(x: x - 3, y: y))
        c.addLine(to: .init(x: x - 3, y: y - 3))
        c.addArc(center: .init(x: x, y: y - 3), radius: 3, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        c.addLine(to: .init(x: x + 3, y: y))
        c.strokePath()
    }

    private func glow(_ s: Extent) {
        let color = from.color + (to.color - from.color) * p
        let stops: [(Double, Double)] = [(0, 84), (0.45, 50), (0.8, 12), (1, 0)]
        guard let gradient = CGGradient(
            colorsSpace: Paint.space, colors: stops.map { Self.ink(color, $0.1 / 255).cgColor } as CFArray,
            locations: stops.map { CGFloat($0.0) })
        else { return }
        let c = Canvas.context
        Canvas.group {
            c.clip(to: .init(x: max(s.right - 46, flat ? -s.left : half + 0.5), y: 0, width: 46, height: s.height))
            let middle = CGPoint(x: s.right - 4, y: self.middle + 5)
            c.drawRadialGradient(gradient, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: 41, options: [])
        }
    }

    private func marks(_ s: Extent) {
        let c = Canvas.context
        Canvas.group {
            c.clip(to: .init(
                x: flat ? -s.left : half + 0.5, y: 0,
                width: flat ? s.left + s.right : max(0, s.right - half - 0.5), height: rowEnd(s)))
            let lock = weight { $0 == .handsFree }
            if lock > 0 {
                Self.text(
                    "Click to stop", s.right - 43, middle + side(leaving: from == .handsFree, lock), 12.5, 480,
                    Self.ink(hovered ? 0xffffff : 0xceced2), .right)
            }
            let keys = weight { if case .copied = $0 { true } else { false } }
            if keys > 0 { self.keys(s.right - 16, middle + side(leaving: !to.copies && to.working, keys)) }
            strokes(s)
        }
    }
    /// The two keys that paste, ending at `right`.
    private func keys(_ right: Double, _ y: Double) {
        for (i, name) in ["command", "V"].enumerated() {
            let r = CGRect(x: right - Self.keysWidth + Double(i) * 23, y: y - 10, width: 20, height: 20)
            Canvas.cap(name, in: r, color: Self.ink(0xffe2ae), fill: Self.ink(Self.hex(0xffd17f), 0.17))
        }
    }

    /// Both ends of one of the five strokes, around the middle of the mark.
    private func ends(_ face: Face, _ j: Int) -> SIMD4<Double> {
        var x = Double(j - 2) * 4, y = 0.0, reach = 0.0
        switch face {
        case .listening, .handsFree: reach = [2.3, 5, 7, 4, 1.7][j] * levels[j]
        case .transcribing: if !still { y = -2.5 * pow(max(0, sin(time * 0.009 - Double(j) * 0.77)), 4) }
        case .done, .saved:
            let tick: [SIMD2<Double>] = [[-6, 0], [-4, 2], [-2, 4], [0.7, 1.3], [3.4, -1.4], [6, -4]]
            return .init(tick[j].x, tick[j].y, tick[j + 1].x, tick[j + 1].y)
        case .update:
            // Three strokes make the shaft of a down arrow. The outer two are its head.
            if j == 0 { return .init(-4.6, 1.4, 0, 6) }
            if j == 4 { return .init(4.6, 1.4, 0, 6) }
            x = 0
            y = -4 + Double(j - 1) * 4
            reach = 2
        case .problem:
            // Four strokes make the line of an exclamation mark. The last one is its dot.
            x = 0
            if j == 4 { y = 5.4 } else { y = -4.9 + Double(j) * 1.6; reach = 0.8 }
        case .quiet: break
        case .idle, .menu, .copied: y = Self.travel
        }
        return .init(x, y - reach, x, y + reach)
    }
    private func strokes(_ s: Extent) {
        guard from.marked || to.marked else { return }
        let c = Canvas.context
        let color = from.color + (to.color - from.color) * p
        Canvas.group {
            c.translateBy(x: s.right - 25, y: middle)
            c.setStrokeColor(Self.ink(color).cgColor)
            c.setLineCap(.round)
            c.setLineWidth(2.35)
            for j in 0..<5 {
                let a = ends(from, j)
                var b = ends(to, j)
                if to.copies { b.y -= 2 * Self.travel; b.w -= 2 * Self.travel }
                let e = a + (b - a) * p
                c.move(to: .init(x: e.x, y: e.y))
                c.addLine(to: .init(x: e.z, y: e.w + 0.001))
                c.strokePath()
            }
        }
    }

    private func sentences(_ s: Extent, below: Double) {
        guard from.notice != nil || to.notice != nil else { return }
        let c = Canvas.context
        Canvas.group {
            c.clip(to: .init(x: -s.left, y: below, width: s.left + s.right, height: max(0, s.height - below)))
            @MainActor func draw(_ face: Face, _ shift: Double) {
                guard let notice = face.notice else { return }
                let size = extent(face)
                for (i, line) in Self.lines(notice, size.left + size.right - 34).enumerated() {
                    Self.text(
                        line, -s.left + 17, row + 7.5 + Self.sentence.leading * Double(i) + shift,
                        Self.sentence.size, Self.sentence.weight, Self.ink(0xb5b5bc))
                }
            }
            if from == to { draw(to, 0); return }
            // A new sentence comes up with its word. An old one drops out of the closing edge,
            // unless another follows it.
            draw(from, (to.notice == nil ? 1 : -1) * Self.drop * p)
            draw(to, (from.notice == nil ? Self.travel : Self.drop) * (1 - p))
        }
    }

    // MARK: Motion

    /// Critically damped, reaching exactly 1 at the end.
    public static func spring(_ t: Double) -> Double {
        let u = 8 * min(1, max(0, t))
        return (1 - (1 + u) * exp(-u)) / (1 - 9 * exp(-8))
    }
    public static func seconds(_ a: Face, _ b: Face) -> Double {
        a == .menu || b == .menu ? 0.38 : a == .idle || b == .idle ? 0.32 : 0.28
    }
}

private extension Face {
    var copies: Bool { if case .copied = self { true } else { false } }
}
