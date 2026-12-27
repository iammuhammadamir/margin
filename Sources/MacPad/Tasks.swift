import AppKit

extension PageEditor {
    // The box lives in the list gutter. Its hit area uses the first visual line
    // of the same paragraph, even when the text wraps or follows a date divider.
    private func box(top: CGFloat, offset: CGFloat) -> NSRect {
        let height = layoutManager?.defaultLineHeight(for: .systemFont(ofSize: 17)) ?? 20
        return NSRect(x: textContainerOrigin.x + offset, y: round(top + (height - 16) / 2), width: 16, height: 16)
    }

    func drawCheckbox(done: Bool, top: CGFloat, offset: CGFloat) {
        let rect = box(top: top, offset: offset)
        let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 4, yRadius: 4)
        outline.lineWidth = 1.5
        if !done {
            NSColor.secondaryLabelColor.withAlphaComponent(0.48).setStroke()
            outline.stroke()
            return
        }
        insertionPointColor.setFill()
        outline.fill()
        let tick = NSBezierPath()
        tick.lineWidth = 1.7
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        tick.move(to: NSPoint(x: rect.minX + 4.3, y: rect.minY + 8.1))
        tick.line(to: NSPoint(x: rect.minX + 7, y: rect.minY + 10.8))
        tick.line(to: NSPoint(x: rect.minX + 11.8, y: rect.minY + 5.5))
        NSColor.white.setStroke()
        tick.stroke()
    }

    func checkboxRect(_ row: ParagraphIndex.Row) -> NSRect? {
        guard row.fold != .hidden, row.taskDone != nil, let layout = layoutManager, let length = textStorage?.length,
              row.visible <= length else { return nil }
        let top: CGFloat
        if row.visible == length {
            top = layout.extraLineFragmentUsedRect.minY
        } else {
            let glyph = layout.glyphIndexForCharacter(at: row.visible)
            top = layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).minY
        }
        return box(top: textContainerOrigin.y + top, offset: row.markerOffset).insetBy(dx: -4, dy: -4)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard let layout = layoutManager, let container = textContainer else { return }
        let area = visibleRect.insetBy(dx: 0, dy: -24)
            .offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y)
        let glyphs = layout.glyphRange(forBoundingRect: area, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        for row in paragraphs.rows.dropFirst(paragraphs.index(at: visible.location)) {
            if row.visible > NSMaxRange(visible) { break }
            if let rect = sectionBox(row) ?? (isEditable ? checkboxRect(row) : nil), rect.intersects(visibleRect) {
                addCursorRect(rect.intersection(visibleRect), cursor: .pointingHand)
            }
        }
    }

    func checkbox(at point: NSPoint) -> Int? {
        guard point.x <= textContainerOrigin.x + 24 + 6 * ParagraphFormat.tabWidth + 20,
              let layout = layoutManager, let container = textContainer else { return nil }
        let position = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let character = layout.characterIndex(for: position, in: container, fractionOfDistanceBetweenInsertionPoints: nil)
        let index = paragraphs.index(at: character)
        // Nearest glyph can be a newline on either side of an empty item.
        for i in max(0, index - 1)..<min(paragraphs.rows.count, index + 2) {
            let row = paragraphs.rows[i]
            if checkboxRect(row)?.contains(point) == true { return row.visible }
        }
        return nil
    }

    func toggleCheckbox(at index: Int) {
        let clip = enclosingScrollView?.contentView
        let origin = clip?.bounds.origin
        checkingTask = true
        defer { checkingTask = false }
        format(.completion, at: index)
        if let clip, let origin, clip.bounds.origin != origin {
            clip.scroll(to: origin)
            enclosingScrollView?.reflectScrolledClipView(clip)
        }
    }

    func nextOpenTask() {
        guard isEditable, !hasMarkedText(), paragraphs.openTasks > 0 else { return }
        let current = paragraphs.index(at: selectedRange().location)
        let rows = paragraphs.rows
        guard let next = rows.dropFirst(current + 1).first(where: \.isOpenTask) ?? rows.first(where: \.isOpenTask)
        else { return }
        window?.makeFirstResponder(self)
        if next.fold == .hidden { revealSection(at: next.visible) }
        setSelectedRange(NSRange(location: next.visible, length: 0))
        revealPosition()
        cuePosition()
    }
}
