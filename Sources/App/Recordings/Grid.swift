import AVFoundation
import AppKit
import Coast
import Recording

extension Desk {
    var usage: String {
        ByteCountFormatter.string(fromByteCount: Int64(owner.clips.reduce(0) { $0 + $1.bytes }), countStyle: .file)
    }
    func reload() {
        arranged = []
        var y = selecting ? 104.0 : 69.0
        var column = 0
        var last = ""
        let clips = largest ? owner.clips.sorted { $0.bytes > $1.bytes } : owner.clips
        for clip in clips {
            var title: String?
            let day = largest ? "" : clip.day
            if day != last {
                if column != 0 { y += 199 }
                if !last.isEmpty { y += 6 }
                column = 0
                title = day
                last = day
                y += 35
            }
            arranged.append((clip, .init(x: 26 + Double(column) * 280, y: y, width: 264, height: 159), title))
            column += 1
            if column == 3 {
                y += 199
                column = 0
            }
        }
        limit = max(0, (arranged.last?.1.maxY ?? 0) + 43 - bounds.height)
        offset = min(offset, limit)
        needsDisplay = true
    }
    func photo(_ clip: Clip, _ rect: CGRect) {
        Canvas.group {
            NSBezierPath(roundedRect: rect, xRadius: Coast.corner, yRadius: Coast.corner).addClip()
            if let image = thumbnails.object(forKey: clip.url as NSURL) {
                image.draw(in: rect, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
            } else {
                Canvas.box(rect, 0, Paint.control)
                if failed.contains(clip.url) {
                    Canvas.icon(
                        "exclamationmark.triangle",
                        CGRect(x: rect.midX - 8, y: rect.midY - 8, width: 16, height: 16))
                    return
                }
                guard !owner.fixture, pending.count < 4, pending.insert(clip.url).inserted else { return }
                Task {
                    defer { pending.remove(clip.url) }
                    do {
                        let frame = try await Task.detached {
                            let source = AVAssetImageGenerator(asset: AVURLAsset(url: clip.movie))
                            source.maximumSize = CGSize(width: 744, height: 446)
                            source.appliesPreferredTrackTransform = true
                            return try await source.image(at: .zero).image
                        }.value
                        thumbnails.countLimit = 30
                        thumbnails.setObject(NSImage(cgImage: frame, size: .zero), forKey: clip.url as NSURL)
                    } catch {
                        failed.insert(clip.url)
                        NSLog("Could not load a recording thumbnail.")
                    }
                    needsDisplay = true
                    owner.tray.content.needsDisplay = true
                }
            }
        }
    }
    func library() {
        Canvas.label("Recordings", 86, 24, 16, 660)
        let gear = CGRect(x: 832, y: 11, width: 28, height: 27)
        Canvas.cap("", gear)
        hit(gear, "Settings") { [unowned self] in owner.open(.general) }
        Canvas.icon("gearshape", .init(x: 838, y: 16, width: 16, height: 16), Paint.label)
        Canvas.box(.init(x: 0, y: 48, width: 876, height: 1), 0, Paint.divider)
        if owner.clips.isEmpty {
            Canvas.label("No recordings yet", 438, 251, 20.8, 660, center: true)
            let keys = owner.fixture ? ["fn", "control"] : owner.prefs.labels
            let x = 372 - Double(keys.count) * 23
            Canvas.label("Hold", x - 43, 297, 15.2, 430, Paint.secondary)
            for (i, k) in keys.enumerated() {
                Canvas.key(k, in: .init(x: x + Double(i) * 46, y: 276, width: 42, height: 42), state: .settings)
            }
            Canvas.label(
                "in any app to make one.", x + Double(keys.count) * 46 + 5, 297, 15.2, 430, Paint.secondary)
            return
        }
        segment(["Newest", "Largest"], largest ? 1 : 0, 520, 9, 132) { [unowned self] index in
            largest = index == 1
            offset = 0
            reload()
        }
        button("    " + usage, .init(x: 662, y: 11, width: 92, height: 27), spoken: "Storage, " + usage) {
            [unowned self] in navigate(.storage)
        }
        Canvas.appIcon(.drive, in: .init(x: 673, y: 17, width: 14, height: 14))
        button(selecting ? "Done" : "Select", .init(x: 763, y: 11, width: 59, height: 27)) { [unowned self] in
            choosing(!selecting)
        }
        if selecting {
            Canvas.label(chosen.isEmpty ? "Nothing selected" : "\(chosen.count) selected", 26, 59, 13.2)
            button("Delete", .init(x: 798, y: 47, width: 56, height: 24), Paint.destructive) { [unowned self] in
                ask(owner.clips.filter { chosen.contains($0.url) })
            }
        }
        let top = selecting ? 85.0 : 49
        Canvas.group {
            NSBezierPath(rect: CGRect(x: 0, y: top, width: 876, height: 518 - top)).addClip()
            for (clip, base, title) in arranged {
                let r = base.offsetBy(dx: 0, dy: -offset)
                guard r.maxY + 25 > top, r.minY - 35 < 518 else { continue }
                if let title { Canvas.label(title, r.minX, r.minY - 23, 17.6, 630) }
                photo(clip, r)
                if !clip.note.isEmpty {
                    Canvas.issueMark(at: .init(x: r.maxX - 25, y: r.minY + 6))
                }
                Canvas.box(
                    CGRect(x: r.maxX - 43, y: r.maxY - 23, width: 38, height: 18), 4,
                    Paint.hardware.withAlphaComponent(0.8))
                Canvas.label(clip.length, r.maxX - 24, r.maxY - 14, 11.52, 620, .white, center: true)
                Canvas.label(
                    largest ? String(clip.day.prefix { $0 != "," }) + ", " + clip.time : clip.time, r.minX + 2,
                    r.maxY + 14, 12.8, 430,
                    Paint.secondary)
                Canvas.label(clip.size, r.maxX - 24, r.maxY + 14, 12.8, 430, Paint.metadata, center: true)
                if owner.retention.moving.contains(clip.url) {
                    Canvas.box(r, Coast.corner, Paint.dimmer)
                    Canvas.label("Moving to Trash…", r.midX, r.midY, Layout.status.size, 540, center: true)
                    continue
                }
                if selecting {
                    if chosen.contains(clip.url) {
                        Canvas.box(r.insetBy(dx: -2, dy: -2), 11, .clear, Paint.selection, 2.5)
                    }
                    Canvas.cap(
                        chosen.contains(clip.url) ? "✓" : "",
                        .init(x: r.minX + 7, y: r.minY + 7, width: 22, height: 22), .white,
                        fill: chosen.contains(clip.url) ? Paint.selection : Paint.panelShadow)
                }
                hit(
                    r.intersection(CGRect(x: 0, y: top, width: 876, height: 518 - top)),
                    (selecting ? (chosen.contains(clip.url) ? "Deselect " : "Select ") : "Play ") + clip.day + " "
                        + clip.time + ", " + clip.length + ", " + String(clip.text.prefix(100)) + clip.spokenNote, clip: clip.url
                ) { [unowned self] in
                    guard owner.available(clip) else { return }
                    if selecting {
                        if !chosen.insert(clip.url).inserted { chosen.remove(clip.url) }
                    } else {
                        play(clip)
                    }
                }
            }
        }
    }
}
