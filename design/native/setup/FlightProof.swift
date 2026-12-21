// Run from the repository root with flight-proof.sh after building the gallery.
import AppKit
import Coast
import Motion

@main struct FlightProof {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = Coast.menuIcon()
        Task {
            do {
                try await Task.sleep(for: .milliseconds(300))
                try await render(status)
            } catch {
                print(error)
                exit(1)
            }
            app.terminate(nil)
        }
        app.run()
    }

    @MainActor static func render(_ status: NSStatusItem) async throws {
        let folder = URL(fileURLWithPath: "design/native/setup")
        let original = folder.appendingPathComponent("ready-native.png")
        let source = CGImageSourceCreateWithURL(original as CFURL, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: 0,
            space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let snapshot = context.makeImage()!
        for name in ["corner", "external"] {
            guard
                let screen = NSScreen.screens.first(where: {
                    (NotchGeometry($0).cutout == nil) == (name == "external")
                })
            else { throw CocoaError(.featureUnsupported) }
            let flight = Flight(screen: NSScreen.screens[0])
            let display = screen.frame
            flight.window.setFrameOrigin(
                CGPoint(x: display.minX + 36, y: display.minY + 54))
            guard flight.window.screen == screen else { throw CocoaError(.featureUnsupported) }
            let start = flight.window.frame
            let target = Flight.destination(on: screen, menu: status.button?.window)
            let frames = try Flight.frames(
                snapshot, count: 9, display: display, source: start, target: target)
            print(name, "display", display, "source", start, "target", target)
            let width = 540
            let height = Int((CGFloat(width) * display.height / display.width).rounded())
            let sheet = NSImage(size: CGSize(width: width * 3, height: height * 3))
            sheet.lockFocus()
            for (index, frame) in frames.enumerated() {
                let tile = CGRect(
                    x: index % 3 * width, y: (2 - index / 3) * height, width: width, height: height)
                let k = tile.width / display.width
                func local(_ rect: CGRect) -> CGRect {
                    CGRect(
                        x: tile.minX + (rect.minX - display.minX) * k,
                        y: tile.minY + (rect.minY - display.minY) * k,
                        width: rect.width * k, height: rect.height * k)
                }
                NSColor(calibratedWhite: 0.21, alpha: 1).setFill()
                tile.insetBy(dx: 1, dy: 1).fill()
                NSColor(calibratedWhite: 0.43, alpha: 1).setFill()
                CGRect(x: tile.minX + 1, y: tile.maxY - 10, width: tile.width - 2, height: 9).fill()
                NSGraphicsContext.current!.cgContext.draw(frame, in: tile)
                if let notch = NotchGeometry(screen).cutout {
                    NSColor.black.setFill()
                    NSBezierPath(roundedRect: local(notch), xRadius: 3, yRadius: 3).fill()
                } else {
                    let box = CGRect(x: target.x - 12, y: target.y - 12, width: 24, height: 24)
                    status.button?.image?.draw(in: local(box))
                }
                ("\(index * 40) ms" as NSString).draw(
                    at: CGPoint(x: tile.maxX - 55, y: tile.minY + 10),
                    withAttributes: [.font: Coast.font(12), .foregroundColor: NSColor.white])
            }
            sheet.unlockFocus()
            let bitmap = NSBitmapImageRep(data: sheet.tiffRepresentation!)!
            try bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.95])!
                .write(to: folder.appendingPathComponent("motion-\(name).jpg"))
            flight.card.layer?.contents = snapshot
            flight.window.orderFront(nil)
            try await Task.sleep(for: .milliseconds(180))
            await withCheckedContinuation { continuation in
                flight.fly(snapshot, menu: status.button?.window) { continuation.resume() }
            }
        }
    }
}
