import AppKit
import Coast
import Motion

func asset(_ name: String) -> NSImage {
  NSImage(contentsOf: Bundle.module.url(forResource: name, withExtension: "png")!)!
}
let sampleRows = [
  Recent("Make this button bigger.", "Just now · 0:05", asset("juniper"), CGPoint(x: 90, y: 291)),
  Recent("The sort menu jumps.", "9:28 AM · 0:12", asset("chart"), CGPoint(x: 396, y: 204)),
  Recent("Move this check before save.", "9:04 AM · 0:31", asset("code"), CGPoint(x: 468, y: 240)),
]
func populate(_ flight: Flight) {
  let card = flight.card
  card.layer!.contents = asset("Dawn")
  func label(_ value: String, _ y: Double, _ size: Double, _ weight: Int) {
    let field = NSTextField(labelWithString: value)
    field.font = Coast.font(size, weight)
    field.textColor = Paint.foreground
    field.sizeToFit()
    field.setFrameOrigin(CGPoint(x: round(400 - field.frame.width / 2), y: y))
    field.wantsLayer = true
    field.layer!.shadowColor = Paint.titleShadow.cgColor
    field.layer!.shadowOpacity = 1
    field.layer!.shadowRadius = 6
    card.addSubview(field)
  }
  label("You’re set.", 333, 44, 710)
  label("Hold to record. Let go to copy.", 171, 18, 500)
  for (i, key) in ["fn", "control"].enumerated() {
    let cap = Keycap(frame: CGRect(x: 318 + i * 85, y: 221, width: 78, height: 78))
    cap.name = key
    card.addSubview(cap)
  }
  let done = SquareButton(title: "Done", target: flight, action: #selector(Flight.fly))
  done.frame = CGRect(x: 336, y: 102, width: 128, height: 46)
  done.isBordered = false
  card.addSubview(done)
}
