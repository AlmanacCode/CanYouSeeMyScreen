import AppKit
import Coast

extension [Clip] {
    var size: String {
        ByteCountFormatter.string(fromByteCount: Int64(reduce(0) { $0 + $1.bytes }), countStyle: .file)
    }
}

extension Desk {
    /// The time and size sit below each picture.
    private static let caption = 28.0, rowGap = 18.0, gap = 16.0, margin = 24.0
    private static let detail = TypeStyle(12, 450, -0.12)

    func reload() {
        let clips = largest ? owner.clips.sorted { $0.bytes > $1.bytes } : owner.clips
        chosen.formIntersection(clips.map(\.url))
        let column = (bounds.width - 2 * Self.margin - 2 * Self.gap) / 3
        let small = CGSize(width: column, height: column / 1.6), row = small.height + Self.caption
        var tiles = [Tile]()
        var days = [(title: String, y: Double)]()
        var y = 12.0
        var rest = clips[...]
        while let first = rest.first {
            let title = largest ? "Largest first" : first.day
            let day = largest ? rest : rest.prefix { $0.day == title }
            rest = rest.dropFirst(day.count)
            days.append((title, y))
            y += 34
            for (i, clip) in day.enumerated() {
                let frame = CGRect(
                    x: Self.margin + Double(i % 3) * (column + Self.gap),
                    y: y + Double(i / 3) * (row + Self.rowGap), width: column, height: row)
                tiles.append(Tile(clip: clip, frame: frame, picture: small))
            }
            y += Double((day.count + 2) / 3) * (row + Self.rowGap) + 6
        }
        arranged = tiles
        headings = days
        limit = max(0, y + 8 + Self.headerHeight - bounds.height)
        offset = min(offset, limit)
        needsDisplay = true
    }

    func recordings() {
        let opened = glide.value("player", detail == nil ? 0 : 1)
        let covered = detail != nil && opened == 1
        if owner.clips.isEmpty, !covered { empty() } else if !covered { grid() }
        if detail != nil { targets = [] }
        if let shown { playing(shown, opened) }
        // The header is drawn over the content and comes before it for the keyboard.
        let content = targets
        targets = []
        header()
        targets += content
    }
    private func empty() {
        if let coast = Canvas.picture("coastDawn") { Canvas.cover(coast, bounds) }
        Canvas.group {
            shade(14, 1, 0.55)
            Canvas.text("No recordings yet", .init(29, 680, -1), bounds.midX, 147.6)
            Canvas.text("Hold these keys in any app, and talk.", .init(16, 500, -0.16), bounds.midX, 281.8, Paint.sky)
        }
        let labels = owner.prefs.labels
        var shelf = Shelf(x: bounds.midX - (Double(labels.count) * 73 - 7) / 2, y: 187, height: 66, gap: 7)
        for name in labels { Canvas.key(name, in: shelf.take(66), state: .hot) }
    }
    private func grid() {
        Canvas.group {
            NSBezierPath(
                rect: .init(
                    x: 0, y: Self.headerHeight, width: bounds.width, height: bounds.height - Self.headerHeight)
            ).addClip()
            for (i, heading) in headings.enumerated() {
                let y = glide.value("day." + heading.title, heading.y) + Self.headerHeight - offset
                guard y > 0, y < bounds.height else { continue }
                Canvas.text(heading.title, .init(17.5, 640, -0.35), Self.margin, y + 11.8, Paint.label, left: true)
                if i == 0, !selecting { policy(y + 12.8) }
            }
            for item in arranged { tile(item) }
        }
    }
    private func policy(_ y: Double) {
        let hours = owner.prefs.hours
        let text = hours == 0
            ? "Recordings stay until you delete them." : "Recordings are deleted after \(span(hours))."
        let link = TypeStyle(13, 560, -0.07)
        let width = Canvas.width("Change", link)
        let r = CGRect(x: bounds.width - Self.margin - width, y: y - 9, width: width, height: 18)
        guard r.minY > Self.headerHeight - 9 else { return }
        Canvas.text("Change", link, r.minX, y, Paint.accent, left: true)
        if over(r) { Canvas.box(.init(x: r.minX, y: r.maxY - 2, width: width, height: 1), 0, Paint.accent) }
        hit(r, "Change when recordings are deleted") { [unowned self] in navigate(.storage) }
        let style = TypeStyle(13, 450, -0.07)
        Canvas.text(text, style, r.minX - 8 - Canvas.width(text, style), y, Paint.secondary, left: true)
    }

    /// Where a recording's picture is on screen right now.
    func pictureFrame(_ clip: Clip) -> CGRect? {
        arranged.first { $0.clip.url == clip.url }.map {
            .init(origin: .init(x: $0.frame.minX, y: $0.frame.minY + Self.headerHeight - offset), size: $0.picture)
        }
    }
    private func tile(_ tile: Tile) {
        let clip = tile.clip, id = clip.url.path
        let r = glide.rect("tile." + id, tile.frame).offsetBy(dx: 0, dy: Self.headerHeight - offset)
        let size = glide.rect("picture." + id, .init(origin: .zero, size: tile.picture)).size
        let gone = glide.value("gone." + id, owner.retention.moving.contains(clip.url) ? 1 : 0, 0.18)
        let picked = glide.value("picked." + id, chosen.contains(clip.url) ? 1 : 0, 0.22)
        let visible = CGRect(x: 0, y: Self.headerHeight, width: bounds.width, height: bounds.height - Self.headerHeight)
        // The picture being played is drawn once, by the player.
        guard gone < 1, r.maxY > visible.minY, r.minY < visible.maxY else { return }
        let picture = CGRect(origin: r.origin, size: size)
        let ready = gone == 0 && owner.available(clip)
        if ready {
            let state = selecting ? (chosen.contains(clip.url) ? "Deselect " : "Select ") : "Play "
            let words = clip.text.isEmpty ? "no words" : String(clip.text.prefix(100))
            hit(
                r.intersection(visible),
                state + clip.day + " " + clip.time + ", " + clip.length + ", " + words + clip.spokenNote, clip: clip.url
            ) { [unowned self] in
                let extending = !(NSApp.currentEvent?.modifierFlags.intersection([.command, .shift]).isEmpty ?? true)
                if selecting || extending { pick(clip) } else { play(clip) }
            }
        }
        Canvas.group(1 - gone) {
            let context = Canvas.context
            context.translateBy(x: r.midX, y: r.midY)
            context.scaleBy(x: 1 - 0.1 * gone, y: 1 - 0.1 * gone)
            context.translateBy(x: -r.midX, y: -r.midY)
            caption(clip, picture)
            if picked > 0 {
                Canvas.group(picked) {
                    Canvas.box(
                        picture.insetBy(dx: -3, dy: -3), 11, Paint.selection.withAlphaComponent(0.2), Paint.selection,
                        2.5)
                }
            }
            if clip.url != shown?.url {
                let inset = 0.035 * picked
                photo(clip, picture.insetBy(dx: picture.width * inset, dy: picture.height * inset), corner: 8, large: false)
            }
            let style = TypeStyle(11.5, 620, -0.11)
            let width = ceil(Canvas.width(clip.length, style)) + 12
            let length = CGRect(x: picture.maxX - 7 - width, y: picture.maxY - 26, width: width, height: 19)
            Canvas.box(length, 5, Paint.window.withAlphaComponent(0.85))
            Canvas.text(clip.length, style, length.midX, length.midY)
            if !clip.note.isEmpty { Canvas.issueMark(at: .init(x: length.minX - 24, y: length.minY)) }
            if ready { marks(clip, picture, hovered: over(r.intersection(visible))) }
        }
    }
    func pick(_ clip: Clip) {
        selecting = true
        if chosen.remove(clip.url) == nil { chosen.insert(clip.url) } else { owner.refresh() }
        needsDisplay = true
    }
    private func marks(_ clip: Clip, _ picture: CGRect, hovered: Bool) {
        let on = chosen.contains(clip.url)
        if selecting || hovered {
            let box = CGRect(x: picture.minX + 7, y: picture.minY + 7, width: 24, height: 24)
            Canvas.box(box.insetBy(dx: -1, dy: -1), 7, .clear, Paint.window.withAlphaComponent(0.5))
            Canvas.box(box, 6, on ? Paint.accent : Paint.badge, on ? Paint.accent : .white.withAlphaComponent(0.9), 1.5)
            if on { Canvas.appIcon(.tick, in: box.insetBy(dx: 5, dy: 5), color: Paint.heldText) }
            hit(box, on ? "Deselect" : "Select", clip: clip.url) { [unowned self] in pick(clip) }
        }
        if clip.kept || (hovered && !selecting) {
            let title = clip.kept ? "Kept" : "Keep", style = TypeStyle(12, 600, -0.12)
            let width = ceil(Canvas.width(title, style)) + 33
            let pill = CGRect(x: picture.maxX - 7 - width, y: picture.minY + 7, width: width, height: 24)
            let ink = clip.kept ? Paint.lanternInk : Paint.label
            Canvas.box(pill, 6, clip.kept ? Paint.lantern : over(pill) ? Paint.window : Paint.badge)
            Canvas.appIcon(
                clip.kept ? .kept : .keep, in: .init(x: pill.minX + 8, y: pill.midY - 6, width: 12, height: 12),
                color: ink)
            Canvas.text(title, style, pill.minX + 25, pill.midY, ink, left: true)
            guard !selecting else { return }
            hit(pill, clip.kept ? "Kept, stop keeping" : "Keep", clip: clip.url) { [unowned self] in
                owner.keep([clip], !clip.kept)
            }
        }
    }
    private func caption(_ clip: Clip, _ picture: CGRect) {
        let time = (largest ? clip.day.prefix { $0 != "," } + ", " : "") + clip.time
        let left = clip.left(after: owner.prefs.hours, now: owner.now)
        let info = left.soon ? left.text : clip.size
        let edge = picture.maxX - Canvas.width(info, Self.detail)
        let y = picture.maxY + 15
        Canvas.line(String(time), Self.detail, picture.minX, y, Paint.secondary, width: edge - picture.minX - 8)
        Canvas.text(info, Self.detail, edge, y, left.soon ? Paint.lantern : Paint.secondary, left: true)
    }
}
