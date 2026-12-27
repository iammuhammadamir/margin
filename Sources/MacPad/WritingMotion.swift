import AppKit
import QuartzCore

@MainActor final class WritingMotion {
    var scroll: Timer?
    var target: CGFloat?
    var stationaryTop: CGFloat?
    var cue: Timer?
    var strength: CGFloat = 0
    var lastCaret: NSRect?
    let trail = CALayer()

    func stopScroll() {
        scroll?.invalidate()
        scroll = nil
        target = nil
    }
}

@MainActor final class PaperScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        (documentView as? PageEditor)?.motion.stopScroll()
        super.scrollWheel(with: event)
    }

    override func layout() {
        super.layout()
        (documentView as? PageEditor)?.fitPaper()
    }
}

extension PageEditor {
    // NSTextView reserves a symmetric inset. Keep the top fixed, using the
    // rest as scrollable paper underneath the last line.
    override var textContainerOrigin: NSPoint {
        var point = super.textContainerOrigin
        if isEditable { point.y = 46 }
        return point
    }

    func fitPaper() {
        guard let scroll = enclosingScrollView else { return }
        let size = scroll.contentSize
        guard size.width > 80, size.height > 0 else { return }
        let side = max(26, floor((size.width - 612) / 2))
        let vertical = isEditable ? max(46, ceil((size.height * 0.35 + 64) / 2)) : 23
        let inset = NSSize(width: side, height: vertical)
        if textContainerInset != inset {
            motion.stopScroll()
            motion.lastCaret = nil
            textContainerInset = inset
            invalidateTextContainerOrigin()
            needsDisplay = true
        }
    }

    // AppKit's line fragment includes paragraph spacing, and its insertion
    // rect includes leading. Neither belongs in the highlighted text band.
    private var writingMetrics: (top: CGFloat, height: CGFloat)? {
        let r = selectedRange()
        guard isEditable, r.length == 0, let storage = textStorage, r.location <= storage.length,
              let layout = layoutManager, let container = textContainer else { return nil }
        let font: NSFont
        let top: CGFloat
        if r.location == storage.length && (storage.length == 0 || string.hasSuffix("\n")) {
            layout.ensureLayout(for: container)
            top = layout.extraLineFragmentUsedRect.minY
            font = typingAttributes[.font] as? NSFont ?? .systemFont(ofSize: tail.size)
        } else {
            let index = min(r.location, storage.length - 1)
            let glyph = layout.glyphIndexForCharacter(at: index)
            font = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont ?? .systemFont(ofSize: 17)
            // A lone newline has a different glyph baseline from actual letters.
            // The used fragment starts at the caret in both cases, even after a date.
            top = layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).minY
        }
        return (round(textContainerOrigin.y + top), layout.defaultLineHeight(for: font))
    }

    var writingLine: NSRect? {
        guard let metrics = writingMetrics, let container = textContainer else { return nil }
        return NSRect(x: textContainerOrigin.x, y: metrics.top - 2,
                      width: container.containerSize.width, height: metrics.height + 4)
    }

    func caretRect(_ rect: NSRect) -> NSRect {
        var cursor = rect
        cursor.size.width = max(2.5, rect.width)
        if let metrics = writingMetrics, abs(metrics.top - rect.minY) < 2 {
            cursor.origin.y = metrics.top
            cursor.size.height = metrics.height
        }
        return cursor
    }

    func drawWritingLine() {
        guard !string.isEmpty, let rect = writingLine else { return }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let alpha = (dark ? 0.085 : 0.046) + motion.strength * 0.085
        insertionPointColor.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
    }

    func cuePosition() {
        motion.cue?.invalidate()
        motion.strength = 0
        motion.lastCaret = nil
        guard window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let start = CACurrentMediaTime()
        motion.cue = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.window != nil else { timer.invalidate(); return }
                let elapsed = CACurrentMediaTime() - start
                self.motion.strength = max(0, min(1, (0.48 - elapsed) / 0.36))
                if let rect = self.writingLine { self.setNeedsDisplay(rect) }
                if elapsed >= 0.48 { timer.invalidate() }
            }
        }
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        super.drawInsertionPoint(in: caretRect(rect), color: color, turnedOn: flag)
    }

    // The actual insertion point moves immediately. A short stroke settles
    // behind it, so even fast typing never outruns the cursor.
    private func moveCaret() {
        guard let window, window.isKeyWindow, window.firstResponder === self, selectedRange().length == 0,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let layer else { return }
        let screen = firstRect(forCharacterRange: selectedRange(), actualRange: nil)
        let caret = caretRect(convert(window.convertFromScreen(screen), from: nil))
        defer { motion.lastCaret = caret }
        guard let previous = motion.lastCaret, abs(previous.minY - caret.minY) < 1,
              abs(previous.minX - caret.minX) < 24, previous.minX != caret.minX else { return }
        let stroke = motion.trail
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if stroke.superlayer == nil { layer.addSublayer(stroke) }
        stroke.frame = caret
        stroke.cornerRadius = 1.25
        stroke.backgroundColor = insertionPointColor.cgColor
        stroke.opacity = 0
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = previous.midX
        slide.toValue = caret.midX
        slide.duration = 0.055
        slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.50
        fade.toValue = 0
        fade.duration = 0.09
        stroke.add(slide, forKey: "travel")
        stroke.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    func revealPosition() {
        motion.stopScroll()
        guard enclosingScrollView != nil else { return }
        fitPaper()
        scrollRangeToVisible(selectedRange())
        positionPaper(animated: false)
    }

    func followWriting() {
        defer { motion.stationaryTop = nil }
        guard enclosingScrollView != nil, isEditable else { return }
        moveCaret()
        // Leave a manually positioned viewport alone during edits on the
        // same visible line. Return and wrapping still advance the paper.
        if let top = motion.stationaryTop, let line = writingLine,
           top == line.minY, visibleRect.contains(line) { return }
        positionPaper(animated: true)
    }

    private func positionPaper(animated: Bool) {
        let selection = selectedRange()
        guard selection.length == 0, selection.location == textStorage?.length,
              let scroll = enclosingScrollView, let line = writingLine else { return }
        let clip = scroll.contentView
        let height = clip.bounds.height
        guard height > 0 else { return }
        let target = min(max(0, frame.height - height), max(0, round(line.midY - height * 0.65)))
        let start = clip.bounds.minY
        let shift = target - start
        guard abs(shift) >= 1 else { return }
        if motion.target == target { return }
        motion.stopScroll()
        guard animated, abs(shift) <= 64, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            clip.scroll(to: NSPoint(x: 0, y: target))
            scroll.reflectScrolledClipView(clip)
            return
        }
        motion.target = target
        let time = CACurrentMediaTime()
        motion.scroll = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self, weak scroll] timer in
            MainActor.assumeIsolated {
                guard let self, let scroll, scroll.documentView === self else { timer.invalidate(); return }
                let t = min(1, (CACurrentMediaTime() - time) / 0.095)
                let y = start + shift * (1 - pow(1 - t, 3))
                scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
                scroll.reflectScrolledClipView(scroll.contentView)
                if t >= 1 { self.motion.stopScroll() }
            }
        }
    }

    override func moveLeft(_ sender: Any?) {
        if skipClosedSection(forward: false) { return }
        super.moveLeft(sender)
        moveCaret()
    }

    override func moveRight(_ sender: Any?) {
        if skipClosedSection(forward: true) { return }
        super.moveRight(sender)
        moveCaret()
    }

    override func mouseDown(with event: NSEvent) {
        smartTyping.reset()
        motion.stopScroll()
        motion.lastCaret = nil
        if !hasMarkedText(), let index = titleAtPoint(convert(event.locationInWindow, from: nil)) {
            if event.clickCount == 1 { toggleSection(at: index) }
            return
        }
        if isEditable, !hasMarkedText(), let index = checkbox(at: convert(event.locationInWindow, from: nil)) {
            if event.clickCount == 1 { toggleCheckbox(at: index) }
            return
        }
        super.mouseDown(with: event)
    }
}
