import AppKit
import Coast
import CoreImage

@MainActor protocol ClipPlayer: NSView {
    func open(folder: URL, autoplay: Bool) async throws
    func stop()
}
extension RecordingPlayer: ClipPlayer {}

extension Desk {
    func play(_ clip: Clip) {
        focused = nil
        detail = clip
        if !clip.note.isEmpty {
            setAccessibilityHelp(clip.note)
            addToolTip(.init(x: 497, y: 245, width: 275, height: 105), owner: self, userData: nil)
        }
        animate(0.30)
        let movie = RecordingPlayer(frame: .init(x: 104, y: 135, width: 372, height: 248), transport: .plain)
        player = movie
        playback = Task {
            do {
                if motion != nil { try await Task.sleep(for: .milliseconds(300)) }
                try Task.checkCancellation()
                if owner.fixture { movie.muteForTest() }
                addSubview(movie)
                needsDisplay = true
                try await movie.open(folder: clip.url, autoplay: true)
            } catch {
                if !Task.isCancelled {
                    movie.removeFromSuperview()
                    notice = "Couldn’t play this recording. Show it in Finder to check the video."
                }
            }
        }
    }
    func sheet(_ clip: Clip) {
        targets = []
        hit(bounds, "") { [unowned self] in dismiss() }
        if blurTask == nil {
            let image = Canvas.snapshot(bounds, scale: 1) {
                Canvas.box(bounds, 15, Paint.window)
                let buttons = targets
                library()
                targets = buttons
            }
            blurTask = Task { [weak self] in
                guard !Task.isCancelled, let result = await Backdrop.shared.blur(image),
                    !Task.isCancelled, let self else { return }
                blur = NSImage(cgImage: result, size: bounds.size)
                needsDisplay = true
            }
        }
        blur?.draw(in: bounds, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        Canvas.box(bounds, 15, Paint.dimmer)
        let r = CGRect(x: 88, y: 119, width: 701, height: 280)
        hit(r, "") {}
        Canvas.group {
            let scale = Layout.sheetScale(confirmation.isEmpty ? progress : 1)
            Canvas.context.translateBy(x: 438 * (1 - scale), y: 259 * (1 - scale))
            Canvas.context.scaleBy(x: scale, y: scale)
            Canvas.group {
                // Quartz specifies shadows in device pixels even on a scaled context.
                let scaleFactor = abs(Canvas.context.ctm.d) / scale
                Canvas.context.setShadow(
                    offset: .init(width: 0, height: -32 * scaleFactor), blur: 80 * scaleFactor,
                    color: Paint.hardware.withAlphaComponent(0.55).cgColor)
                Canvas.box(r, 17.6, Paint.grid, Paint.divider, 1)
            }
            if owner.fixture,
                let image = thumbnails.object(forKey: clip.url as NSURL)?.cgImage(
                    forProposedRect: nil, context: nil, hints: nil)
            {
                let rect = CGRect(x: 104, y: 135, width: 372, height: 248)
                let media = RecordingMedia(
                    movie: clip.movie, pointer: [], duration: 12, peaks: Array(repeating: 0.25, count: 66))
                RecordingPlayer(frame: rect, transport: .plain).render(
                    media, image: image, at: 5.0 / 12, in: rect, paused: true)
            } else {
                photo(clip, .init(x: 104, y: 135, width: 372, height: 223))
            }
            if let movie = player as? RecordingPlayer, movie.superview != nil, !movie.isHidden {
                // The shared player supplies its own accessible play button and slider.
                hit(.init(x: 104, y: 358, width: 20, height: 25), "Play or pause", keyboardOnly: true) {
                    [weak movie] in movie?.toggle()
                }
                hit(.init(x: 159, y: 358, width: 282, height: 25), "Seek", keyboardOnly: true) { [weak movie] in
                    movie?.stepForward()
                }
            }
            Canvas.label(clip.day, 497, 149, 16.8, 660)
            Canvas.label("\(clip.time), \(clip.length), \(clip.size)", 497, 172, 13.4, 450, Paint.secondary)
            let text = clip.text.isEmpty ? "No transcript" : "“" + clip.text + "”"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: Coast.font(16.8, 440), .foregroundColor: Paint.label,
            ]
            let height = min(
                clip.note.isEmpty ? 69 : 39,
                ceil(
                    (text as NSString).boundingRect(
                        with: .init(width: 275, height: 70), options: .usesLineFragmentOrigin, attributes: attrs
                    ).height))
            (text as NSString).draw(
                with: .init(x: 497, y: 198, width: 275, height: height),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
            let y = max(239, 217 + height)
            Canvas.label(
                "~/Movies/CanYouSeeMyScreen/" + clip.url.lastPathComponent + "/", 497, y, 11.2, 450,
                Paint.folderPath)
            if clip.note.isEmpty {
                Canvas.label(
                    "A folder with the video, audio and transcript.", 497, y + 32, 11.84, 430, Paint.folderNote)
                Canvas.label("Delete removes all of it.", 497, y + 48, 11.84, 430, Paint.folderNote)
            } else {
                (clip.note as NSString).draw(
                    with: .init(x: 497, y: y + 14, width: 275, height: 332 - y),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: [.font: Coast.font(Coast.detailSize, 450), .foregroundColor: Paint.accent])
            }
            Canvas.appIcon(.close, in: .init(x: 761, y: 132, width: 14, height: 14), color: Paint.label)
            hit(.init(x: 754, y: 126, width: 28, height: 27), "Close player") { [unowned self] in dismiss() }
            let copyRect = CGRect(x: 497, y: 356, width: 54, height: 27)
            Canvas.cap("Copy", copyRect, Paint.window, fill: .white)
            hit(copyRect, "Copy recording") { [unowned self] in owner.copy(clip) }
            button("Show in Finder", .init(x: 559, y: 356, width: 111, height: 27)) {
                NSWorkspace.shared.activateFileViewerSelecting([clip.url])
            }
            button("Delete", .init(x: 678, y: 356, width: 60, height: 27), Paint.destructive) { [unowned self] in
                ask([clip])
            }
        }
    }
    func ask(_ items: [Clip]) {
        guard !items.isEmpty else {
            notice = page == .storage ? "There are no recordings to delete." : "Select a recording to delete."
            return
        }
        focused = nil
        confirmation = items
        (player as? RecordingPlayer)?.pause()
        player?.isHidden = true
        if page == .storage {
            stopMotion()
            needsDisplay = true
        } else {
            animate(0.16)
        }
    }
    func confirm() {
        if page == .storage {
            let y = 441.0
            Canvas.label("Delete all \(confirmation.count) recordings?", 255, y, 13.5, 440, Paint.secondary)
            button("Delete", .init(x: 475, y: y - 14, width: 54, height: 28), Paint.destructive) {
                [unowned self] in deleteConfirmed()
            }
            button("Cancel", .init(x: 537, y: y - 14, width: 57, height: 28)) { [unowned self] in confirmation = []
            }
            return
        }
        targets = []
        Canvas.box(bounds, 15, Paint.panelShadow)
        let y = 190 + 12 * (1 - Coast.ease(confirmation.isEmpty ? progress : 1))
        Canvas.groupCard(.init(x: 238, y: y, width: 400, height: 138))
        Canvas.label(
            confirmation.count == 1 ? "Delete this recording?" : "Delete \(confirmation.count) recordings?", 260,
            y + 28, 18, 650)
        Canvas.label("The video, audio and transcript move to Trash.", 260, y + 58, 14, 430, Paint.secondary)
        button("Cancel", .init(x: 451, y: y + 85, width: 75, height: 32)) { [unowned self] in
            confirmation = []
            player?.isHidden = false
        }
        button("Delete", .init(x: 538, y: y + 85, width: 78, height: 32), Paint.destructive) { [unowned self] in
            deleteConfirmed()
        }
    }
    func deleteConfirmed() {
        let items = confirmation
        dismiss()
        choosing(false)
        Task {
            do { try await owner.remove(items) } catch {
                owner.refresh()
                notice = "Couldn’t delete every recording. Check the remaining folders in Finder."
            }
        }
    }
}

private actor Backdrop {
    static let shared = Backdrop()
    private lazy var renderer = CIContext(options: [.workingColorSpace: NSNull()])

    func blur(_ image: CGImage) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: 10)
        return renderer.createCGImage(output, from: input.extent)
    }
}
