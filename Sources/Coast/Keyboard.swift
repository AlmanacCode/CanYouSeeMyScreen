import AppKit

extension Canvas {
  public static func key(
    _ name: String, in r: CGRect, state: Paint.Key = .resting, paint: Paint = Paint(),
    light: CGFloat = 1
  ) {
    let u = r.height / 3.2
    let style = paint.keyStyle(state)
    let fill = state == .held ? Paint.hot.blended(withFraction: light, of: style.fill)! : style.fill
    box(r, u * 0.34, fill, style.border, u * 0.075)
    let icons = ["fn": "globe", "control": "chevron.up", "command": "command"]
    guard let symbol = icons[name] else {
      text(name, .init(u * (name == "space" ? 0.74 : 0.92), 550), r.midX, r.midY, style.text)
      return
    }
    let fn = name == "fn"
    let size = u * (fn ? 0.95 : 0.79)
    Coast.symbol(symbol, color: style.text).draw(
      in: .init(
        x: fn ? r.minX + 0.43 * u : r.maxX - 1.14 * u,
        y: fn ? r.maxY - 1.33 * u : r.minY + 0.31 * u, width: size, height: size))
    text(
      name, .init(u * (fn ? 0.79 : 0.65), 550), fn ? r.maxX - 0.69 * u : r.midX,
      fn ? r.minY + 0.72 * u : r.maxY - 0.71 * u, style.text)
  }
  public static func chord(
    _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, state: Paint.Key = .resting,
    paint: Paint = Paint(), light: CGFloat = 1
  ) {
    for (i, name) in ["fn", "control"].enumerated() {
      key(
        name, in: .init(x: x + Double(i) * size * 1.094, y: y, width: size, height: size),
        state: state, paint: paint, light: light)
    }
  }
  public static func keyboard(y: CGFloat, held: Bool, paint: Paint, light: CGFloat) {
    image("tryHold0", .init(x: 182, y: y, width: 436, height: 157))
    chord(194.5, y + 78.1, 67, state: held ? .held : .hot, paint: paint, light: light)
  }
}
