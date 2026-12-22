import QuartzCore

/// One outstanding request per layer. WindowServer may withhold a drawable
/// during a Space transition. Never block input or queue old frames behind it.
@MainActor final class Drawable {
    let layer = CAMetalLayer()
    private var waiting = false

    func request(_ render: @escaping @MainActor (CAMetalDrawable) -> Void) {
        guard !waiting else { return }
        waiting = true
        let source = Source(layer: layer)
        DispatchQueue.global(qos: .userInteractive).async {
            let frame = Frame(drawable: source.layer.nextDrawable())
            DispatchQueue.main.async { [self] in
                waiting = false
                if let drawable = frame.drawable { render(drawable) }
            }
        }
    }

    // The worker only calls the thread-safe acquisition API. The drawable
    // crosses to the main thread once, before any encoding or presentation.
    private struct Source: @unchecked Sendable { let layer: CAMetalLayer }
    private struct Frame: @unchecked Sendable { let drawable: CAMetalDrawable? }
}
