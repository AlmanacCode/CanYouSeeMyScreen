import AppKit
import Coast
import Recording

@MainActor protocol ClipPlayer: NSView {
    func open(folder: URL, autoplay: Bool) async throws
    func stop()
}
extension RecordingPlayer: ClipPlayer {}

extension Desk {
    private static let wordsTop = 552.0

    /// The video, as large as the room under the header allows.
    private func stage(_ clip: Clip) -> CGRect {
        let room = CGRect(x: 24, y: 62, width: bounds.width - 48, height: 436)
        let width = min(room.width, room.height * clip.ratio)
        let height = width / clip.ratio
        return .init(x: room.midX - width / 2, y: room.midY - height / 2, width: width, height: height)
    }
    /// The video and its controls, which stay put and keep a usable width whatever its shape.
    private func playerFrame(_ clip: Clip) -> CGRect {
        let width = max(480, stage(clip).width)
        return .init(x: bounds.midX - width / 2, y: 62, width: width, height: 478)
    }

    func play(_ clip: Clip) {
        guard owner.available(clip) else { return }
        endPlayer()
        focused = nil
        if let tile = arranged.first(where: { $0.clip.url == clip.url }) { reveal(tile) }
        detail = clip
        shown = clip
        glide.place("player", at: 0)
        needsDisplay = true
        setAccessibilityHelp(clip.note.isEmpty ? nil : clip.note)
        let movie = RecordingPlayer(frame: playerFrame(clip), transport: .window)
        movie.isHidden = true
        addSubview(movie)
        player = movie
        playback = Task {
            let arrived = ContinuousClock.now + .milliseconds(moves ? 360 : 0)
            do {
                if owner.fixture { movie.muteForTest() }
                try await movie.open(folder: clip.url, autoplay: false)
                try await Task.sleep(until: arrived, clock: .continuous)
                movie.isHidden = false
                addWords(movie.media?.spoken ?? [], for: clip, movie)
                movie.play(from: 0)
                needsDisplay = true
            } catch {
                if !Task.isCancelled {
                    movie.removeFromSuperview()
                    player = nil
                    notice = "Couldn’t play this recording. Show it in Finder to check the video."
                }
            }
        }
    }
    private func addWords(_ spoken: [Word], for clip: Clip, _ movie: RecordingPlayer) {
        guard !spoken.isEmpty else { return }
        let lines = clip.note.isEmpty ? 2.0 : 1
        let view = Words(
            spoken, frame: .init(x: 74, y: Self.wordsTop, width: bounds.width - 148, height: lines * Words.leading))
        view.play = { [weak movie] in movie?.play(from: $0) }
        movie.onTime = { [weak view] in view?.time = $0 }
        addSubview(view)
        words = view
    }
    /// Send the picture back to its place in the grid, then do what was asked.
    func close(then next: (() -> Void)? = nil) {
        guard detail != nil else { return }
        focused = nil
        playback?.cancel()
        words?.removeFromSuperview()
        words = nil
        let movie = player as? RecordingPlayer
        movie?.pause()
        movie?.bare = true
        detail = nil
        needsDisplay = true
        closing = Task {
            if moves { try? await Task.sleep(for: .milliseconds(360)) }
            guard !Task.isCancelled else { return }
            endPlayer()
            next?()
        }
    }
    func endPlayer() {
        guard shown != nil else { return }
        closing?.cancel()
        playback?.cancel()
        words?.removeFromSuperview()
        words = nil
        player?.stop()
        player?.removeFromSuperview()
        player = nil
        detail = nil
        shown = nil
        glide.place("player", at: 0)
        setAccessibilityHelp(nil)
        needsDisplay = true
        // Automatic deletion skipped the recording while it was open.
        owner.refresh()
    }

    /// One rectangle opens from the tile to the window while the picture travels to its place.
    func playing(_ clip: Clip, _ t: Double) {
        let end = stage(clip)
        let start = pictureFrame(clip) ?? end.insetBy(dx: end.width * 0.05, dy: end.height * 0.05)
        func between(_ a: CGRect, _ b: CGRect) -> CGRect {
            .init(
                x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
                width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
        }
        let picture = between(start, end)
        if detail == nil { player?.frame = picture }
        Canvas.group {
            let window = between(start, bounds)
            NSBezierPath(roundedRect: window, xRadius: 8 * (1 - t), yRadius: 8 * (1 - t)).addClip()
            Canvas.box(bounds, 0, Paint.player)
            let room = haze(clip, .init(size: bounds.size, video: end))
            let lit = glide.value("room", room == nil ? 0 : 1)
            room?.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: lit, respectFlipped: true, hints: nil)
            photo(clip, picture, corner: 8 + 2 * t)
        }
        guard detail != nil, t == 1 else { return }
        if owner.fixture { preview(clip) }
        let below = CGRect(x: 74, y: Self.wordsTop, width: bounds.width - 148, height: 26)
        if clip.text.isEmpty {
            Canvas.text("No words in this recording", .init(16, 500, -0.16), below.midX, below.midY, Paint.secondary)
        }
        if !clip.note.isEmpty {
            let style = TypeStyle(12.5, 480, -0.1)
            let fits = Canvas.width(clip.note, style) <= below.width
            if fits {
                Canvas.text(clip.note, style, below.midX, below.maxY + 16, Paint.accent)
            } else {
                Canvas.paragraph(
                    clip.note, style, .init(x: below.minX, y: below.maxY + 5, width: below.width, height: 34),
                    leading: 17, Paint.accent)
            }
        }
        if let movie = player as? RecordingPlayer, !movie.isHidden {
            // The shared player supplies its own accessible play button and slider.
            let bar = movie.convert(movie.bar, to: self)
            hit(.init(x: bar.minX, y: bar.minY, width: 30, height: 30), "Play or pause", keyboardOnly: true) {
                [weak movie] in movie?.toggle()
            }
            hit(movie.convert(movie.seekBounds, to: self), "Seek", keyboardOnly: true) { [weak movie] in
                movie?.stepForward()
            }
        }
    }
    /// The gallery has no movie, so it draws the controls and words the way the live views do.
    private func preview(_ clip: Clip) {
        guard player == nil else { return }
        let time = 0.32 * clip.duration
        let tokens = clip.text.split(separator: " ").map(String.init)
        let spoken = tokens.enumerated().map { i, text in
            let start = clip.duration * (0.1 + 0.72 * Double(i) / Double(tokens.count))
            return Word(text: text, start: start, end: start + 0.3)
        }
        let media = RecordingMedia(
            movie: clip.movie, pointer: [], duration: clip.duration,
            peaks: (0..<66).map { i -> CGFloat in
                let wave = abs(sin(Double(i) * 1.73) * sin(Double(i) * 0.4 + 1))
                return (7..<54).contains(i) ? 0.3 + 0.7 * wave : 0.06
            }, spoken: spoken)
        let movie = RecordingPlayer(frame: playerFrame(clip), transport: .window)
        Canvas.group {
            Canvas.context.translateBy(x: movie.frame.minX, y: movie.frame.minY)
            movie.controls(media, time / clip.duration, false)
        }
        guard !spoken.isEmpty else { return }
        let lines = clip.note.isEmpty ? 2.0 : 1
        let words = Words(
            spoken, frame: .init(x: 74, y: Self.wordsTop, width: bounds.width - 148, height: lines * Words.leading))
        words.time = time
        Canvas.group {
            Canvas.context.translateBy(x: words.frame.minX, y: words.frame.minY)
            words.draw(words.bounds)
        }
    }
}
