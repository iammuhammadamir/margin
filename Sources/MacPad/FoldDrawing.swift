import AppKit

// Folded paragraphs retain their character ranges but consume no vertical space.
final class FoldLayout: NSObject, NSLayoutManagerDelegate {
    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
                       lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset baseline: UnsafeMutablePointer<CGFloat>,
                       in container: NSTextContainer, forGlyphRange glyphs: NSRange) -> Bool {
        guard let storage = manager.textStorage, glyphs.length > 0 else { return false }
        let i = manager.characterIndexForGlyph(at: glyphs.location)
        guard i < storage.length, FoldRole.read(storage, at: i) == .hidden else { return false }
        rect.pointee.size.height = 0
        used.pointee.size.height = 0
        baseline.pointee = 0
        return true
    }
}

extension PageEditor {
    func sectionBox(_ row: ParagraphIndex.Row) -> NSRect? {
        guard row.fold.isTitle, let layout = layoutManager, let length = textStorage?.length,
              row.visible <= length else { return nil }
        let top = row.visible == length ? layout.extraLineFragmentUsedRect.minY :
            layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: row.visible), effectiveRange: nil).minY
        return NSRect(x: textContainerOrigin.x - 4, y: textContainerOrigin.y + top - 2, width: 24, height: 24)
    }

    func titleAtPoint(_ point: NSPoint) -> Int? {
        guard let sections = page.sections, point.x < textContainerOrigin.x + 21 else { return nil }
        for section in sections {
            let row = paragraphs.rows[section.title]
            if sectionBox(row)?.contains(point) == true { return row.visible }
        }
        return nil
    }

    func drawSection(_ row: ParagraphIndex.Row, top: CGFloat, glyph: Int?) {
        guard let layout = layoutManager, let container = textContainer else { return }
        let x = textContainerOrigin.x + 8
        let y = round(top) + 10
        if row.fold == .body {
            var bottom = top + 22
            if let glyph, let storage = textStorage {
                let line = (storage.string as NSString).paragraphRange(for: NSRange(location: row.visible, length: 0))
                let last = layout.glyphIndexForCharacter(at: NSMaxRange(line) - 1)
                bottom = textContainerOrigin.y + layout.lineFragmentRect(forGlyphAt: max(last, glyph), effectiveRange: nil).maxY
            }
            NSColor.labelColor.withAlphaComponent(0.14).setFill()
            NSRect(x: x, y: top - 3, width: 1, height: bottom - top).fill()
            return
        }
        guard row.fold.isTitle else { return }
        let closed = row.fold == .folded
        let mark = NSBezierPath()
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        mark.lineWidth = 1.7
        mark.move(to: NSPoint(x: x - (closed ? 2 : 4), y: y - (closed ? 4 : 2)))
        mark.line(to: NSPoint(x: x + (closed ? 2 : 0), y: y + (closed ? 0 : 2)))
        mark.line(to: NSPoint(x: x + (closed ? -2 : 4), y: y + (closed ? 4 : -2)))
        NSColor.secondaryLabelColor.setStroke()
        mark.stroke()
        if row.blank {
            NSAttributedString(string: "Section title", attributes: [.font: NSFont.systemFont(ofSize: 17, weight: .semibold),
                .foregroundColor: NSColor.placeholderTextColor]).draw(at: NSPoint(x: x + 17, y: top))
        }
        guard closed, let section = paragraphs.section(at: row.visible) else { return }
        let count = paragraphs.rows[section].filter(\.isOpenTask).count
        guard count > 0 else { return }
        let label = NSAttributedString(string: String(count), attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.systemRed])
        let width = max(19, ceil(label.size().width) + 10)
        let box = NSRect(x: textContainerOrigin.x + container.containerSize.width - width, y: y - 9, width: width, height: 19)
        NSColor.systemRed.withAlphaComponent(0.1).setFill()
        NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
        label.draw(at: NSPoint(x: box.midX - label.size().width / 2, y: box.midY - label.size().height / 2))
    }
}
