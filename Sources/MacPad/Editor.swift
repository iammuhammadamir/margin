import AppKit
import SwiftUI
import Notebook

private let highlighter = NSColor(name: nil) { appearance in
    let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    return NSColor(srgbRed: 1, green: 0.8, blue: 0.14, alpha: dark ? 0.31 : 0.42)
}

@MainActor final class PageEditor: NSTextView {
    let history = UndoManager()
    override var undoManager: UndoManager? { history }
    var changed: (Page) -> Void = { _ in }
    var selectionChanged: (String) -> Void = { _ in }
    var today: () -> String = { Page.day() }
    var paragraphs = ParagraphIndex()
    let motion = WritingMotion()
    private var prepared = false
    var tail = ParagraphFormat()
    private var tailDay: String?
    var pendingBold: Bool?
    var showsDates = true
    private var placeholderBreak = false
    var updating = false
    var checkingTask = false
    var editingSection = false
    let foldLayout = FoldLayout()
    var smartTyping = SmartSymbols()
    var symbolsEnabled: () -> Bool = { true }
    private(set) var page = Page()
    private let bodyFont = NSFont.systemFont(ofSize: 17)
    private let ink = NSColor(name: nil) { a in
        a.bestMatch(from: [.aqua,.darkAqua]) == .darkAqua
            ? NSColor(white: 0.92, alpha: 1) : NSColor(white: 0.16, alpha: 1)
    }

    static func make() -> PageEditor {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        let v = PageEditor(frame: NSRect(x: 0, y: 0, width: 500, height: 280), textContainer: container)
        v.minSize = .zero
        v.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        v.isVerticallyResizable = true
        v.isHorizontallyResizable = false
        v.autoresizingMask = [.width]
        v.textContainerInset = NSSize(width: 26, height: 46)
        v.drawsBackground = false
        v.isRichText = true
        v.wantsLayer = true
        v.importsGraphics = false
        v.allowsUndo = true
        v.usesFindBar = true
        v.usesFontPanel = false
        v.isAutomaticQuoteSubstitutionEnabled = false
        v.isAutomaticDashSubstitutionEnabled = false
        v.isAutomaticSpellingCorrectionEnabled = false
        v.isAutomaticTextReplacementEnabled = false
        v.isAutomaticLinkDetectionEnabled = false
        v.insertionPointColor = NSColor(srgbRed: 0.22, green: 0.57, blue: 0.47, alpha: 1)
        v.setAccessibilityLabel("Writing pad")
        v.registerForDraggedTypes([])
        layout.delegate = v.foldLayout
        storage.delegate = v
        v.delegate = v
        return v
    }

    private func style(_ divider: Bool) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.tabStops = []
        p.defaultTabInterval = ParagraphFormat.tabWidth
        p.lineSpacing = 4
        p.paragraphSpacing = 6
        p.paragraphSpacingBefore = divider ? 40 : 0
        return p
    }

    func load(_ saved: Page, preservingHistory: Bool = false) {
        updating = true
        defer { updating = false }
        if !preservingHistory { history.removeAllActions() }
        smartTyping.reset()
        paragraphs = ParagraphIndex()
        prepared = false
        placeholderBreak = false
        let (content, last) = RichMarkdown.decode(saved, today: today())
        pendingBold = nil
        tail = last
        tailDay = last.prefix.isEmpty && last.fold == .plain ? nil : saved.dates.last
        textStorage?.setAttributedString(content)
        refresh()
    }

    // A new day starts with a visual line break. Do not persist it just for opening the pad.
    func prepare(resume: Bool = false, restoring selection: NSRange? = nil) {
        smartTyping.reset()
        breakUndoCoalescing()
        pendingBold = nil
        let old = selectedRange()
        let finishedDay = string.hasSuffix("\n") && tail.fold != .plain && page.dates.last != today() && !tail.list
        if finishedDay {
            tail = ParagraphFormat()
            tailDay = nil
            refresh()
        }
        let newDay = !placeholderBreak && page.needsNewLine(today: today())
        if newDay {
            updating = true
            textStorage?.append(NSAttributedString(string: "\n", attributes: attributes(at: string.utf16.count)))
            tail = ParagraphFormat()
            placeholderBreak = true
            refresh()
            updating = false
        }
        if let selection {
            prepared = true
            let length = string.utf16.count
            let start = min(selection.location, length)
            let size = min(selection.length, length - start)
            setSelectedRange(NSRange(location: start, length: size))
            _ = fixHiddenSelection()
            typingAttributes = attributes(at: selectedRange().location)
            needsDisplay = true
            return
        }
        let keep = resume && prepared && !finishedDay && !newDay && old.length == 0
        let end = NSRange(location: keep ? min(old.location, string.utf16.count) : string.utf16.count, length: 0)
        prepared = true
        let destination = visibleCaret(end.location)
        setSelectedRange(NSRange(location: destination, length: 0))
        typingAttributes = attributes(at: destination)
        revealPosition()
        needsDisplay = true
    }

    override func didChangeText() {
        smartTyping.reset()
        super.didChangeText()
        guard !updating, !hasMarkedText() else { return }
        updating = true
        if placeholderBreak {
            paragraphs = ParagraphIndex()
            if !string.hasSuffix("\n") || !tail.prefix.isEmpty || tail.fold != .plain { placeholderBreak = false }
        }
        refresh()
        updating = false
        if history.isUndoing || history.isRedoing { _ = fixHiddenSelection() }
        if !checkingTask { followWriting() }
        changed(page)
        reportSelection()
    }

    func attributes(at index: Int) -> [NSAttributedString.Key: Any] {
        let format = paragraph(at: index)
        let strong = pendingBold ?? bold(at: index)
        let font = NSFont.systemFont(ofSize: format.size, weight: strong ? .bold : (format.semibold ? .semibold : .regular))
        // Reserve the next day's space while the last line is still empty.
        // The date itself only appears once there is text to label.
        let lastLine = index == textStorage?.length && string.hasSuffix("\n")
        let divider = lastLine && showsDates && paragraphs.rows.dropLast().last?
            .needsDivider(before: format, day: paragraphs.rows.last?.day ?? today()) == true
        let p = style(divider).mutableCopy() as! NSMutableParagraphStyle
        p.firstLineHeadIndent = format.headIndent
        p.headIndent = format.headIndent
        var result: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: ink, .paragraphStyle: p,
            .padDay: today(), .padBlock: format.prefix
        ]
        if format.fold != .plain { result[.padFold] = format.fold.rawValue }
        if format.fold != .plain && index == textStorage?.length,
           let date = paragraphs.rows.last?.day { result[.padDay] = date }
        if index == string.utf16.count, let tailDay { result[.padDay] = tailDay }
        if format.taskDone == true {
            result[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            result[.foregroundColor] = NSColor.secondaryLabelColor
        }
        if strong { result[.padBold] = true }
        if format.highlighted { result[.padMark] = true; result[.backgroundColor] = highlighter }
        if let storage = textStorage, index < storage.length,
           let date = storage.attribute(.padDay, at: index, effectiveRange: nil) {
            result[.padDay] = date
        }
        return result
    }

    override func insertText(_ value: Any, replacementRange: NSRange) {
        guard isEditable else { return }
        let raw = (value as? NSAttributedString)?.string ?? (value as? String) ?? ""
        let text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let r = replacementRange.location == NSNotFound ? selectedRange() : replacementRange
        guard r.location <= string.utf16.count else { return }
        let attrs = attributes(at: r.location)
        let typed = !smartTyping.isPasting && !hasMarkedText() && r == selectedRange() && r.length == 0
        if typed, text == " ", let match = typedSymbol(at: r) {
            let output = NSMutableAttributedString(attributedString: symbolText(match))
            output.append(NSAttributedString(string: " ", attributes: attrs))
            replaceShortcut(output, range: match.range, caret: match.range.location + output.length)
            return
        }
        defer {
            if typed, let last = text.last, ">-)]".contains(last), selectedRange().location == r.location + text.utf16.count {
                smartTyping.typedEnd = selectedRange().location
            }
        }
        let line = (string as NSString).paragraphRange(for: r)
        if text == " ", r.length == 0, r.location > line.location, r.location - line.location <= 9 {
            let start = NSRange(location: line.location, length: r.location - line.location)
            var prefix = (string as NSString).substring(with: start) + " "
            let current = paragraph(at: r.location)
            if typed && prefix == "/toggle " && current.fold == .plain && !current.list {
                createSection(commandLength: start.length)
                return
            }
            let checkbox = typed && prefix == "[] " && smartTyping.typedEnd == r.location
            if checkbox {
                prefix = current.taskPrefix(done: false)
            } else if ["- ", "* "].contains(current.marker), ["[ ] ", "[x] ", "[X] "].contains(prefix) {
                prefix = current.prefix + prefix
            }
            if RichMarkdown.block.firstMatch(in: prefix, range: NSRange(location: 0, length: prefix.utf16.count))?.range.length == prefix.utf16.count {
                if current.fold.isTitle { replaceRich(NSAttributedString(string: text, attributes: attrs), range: r); return }
                var new = ParagraphFormat(prefix: prefix, highlighted: checkbox && current.highlighted)
                new.fold = current.fold
                let rest = NSRange(location: r.location, length: NSMaxRange(line) - r.location)
                let remaining = NSMutableAttributedString(attributedString: attributedSubstring(for: rest))
                new.apply(to: remaining, range: NSRange(location: 0, length: remaining.length))
                breakUndoCoalescing()
                defer { breakUndoCoalescing() }
                if remaining.length == 0 { changeTail(new) }
                if checkbox {
                    replaceShortcut(remaining, range: line, caret: line.location)
                } else {
                    replaceRich(remaining, range: line, selection: NSRange(location: line.location, length: 0))
                }
                return
            }
        }
        if text == "*", r.length == 0, let storage = textStorage, r.location >= line.location + 4 {
            let before = (string as NSString).substring(with: NSRange(location: line.location, length: r.location - line.location)) + "*"
            let length = before.utf16.count
            if let match = RichMarkdown.strong.matches(in: before, range: NSRange(location: 0, length: length)).last,
               NSMaxRange(match.range) == length {
                let body = NSRange(location: line.location + match.range.location + 2, length: match.range(at: 1).length)
                let marked = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: body))
                marked.addAttribute(.padBold, value: true, range: NSRange(location: 0, length: marked.length))
                breakUndoCoalescing()
                defer { breakUndoCoalescing() }
                replaceRich(marked, range: NSRange(location: body.location - 2, length: body.length + 3))
                pendingBold = false
                return
            }
        }
        if text.utf16.count > 1 && (text.contains("\n") || text.contains("**") || text.contains("<mark>") ||
           RichMarkdown.block.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil) {
            let current = paragraph(at: r.location)
            let day = current.fold == .plain ? today() : (attrs[.padDay] as? String ?? today())
            let (content, decodedTail) = RichMarkdown.decode(Page(text), today: day)
            var last = decodedTail
            if current.fold != .plain {
                if current.fold == .folded && text.contains("\n") { revealSection(at: r.location); return }
                last.fold = .body
                FoldRole.body.apply(to: content, range: NSRange(location: 0, length: content.length))
                if current.fold.isTitle && content.length > 0 {
                    current.apply(to: content, range: (content.string as NSString).paragraphRange(for: NSRange(location: 0, length: 0)))
                }
            }
            if NSMaxRange(r) == string.utf16.count { changeTail(last) }
            if r.location != line.location && content.length > 0 {
                let first = (content.string as NSString).paragraphRange(for: NSRange(location: 0, length: 0))
                paragraph(at: r.location).apply(to: content, range: first)
            }
            replaceRich(content, range: r)
        } else {
            replaceRich(NSAttributedString(string: text, attributes: attrs), range: r)
        }
    }

    private func attributedSubstring(for range: NSRange) -> NSAttributedString {
        textStorage?.attributedSubstring(from: range) ?? NSAttributedString(string: "")
    }

    private static let relayMarkdown = NSPasteboard.PasteboardType("local.focusnotepad.Relay.markdown")

    override func paste(_ sender: Any?) { pasteText(from: .general) }

    func pasteText(from board: NSPasteboard) {
        smartTyping.isPasting = true
        defer { smartTyping.isPasting = false }
        if let text = board.string(forType: Self.relayMarkdown) ?? board.string(forType: .string) {
            insertText(text, replacementRange: selectedRange())
        }
    }

    override func copy(_ sender: Any?) { copySelection(to: .general) }

    func copySelection(to board: NSPasteboard) {
        let range = selectedRange()
        guard range.length > 0 else { return }
        let selection = attributedSubstring(for: range)
        let item = NSPasteboardItem()
        item.setString(selection.string, forType: .string)
        item.setString(RichMarkdown.encode(selection), forType: Self.relayMarkdown)
        board.clearContents()
        board.writeObjects([item])
    }

    func refresh() {
        guard let storage = textStorage else { return }
        if !history.isUndoing && !history.isRedoing && !string.hasSuffix("\n") && !string.isEmpty { tail = ParagraphFormat() }
        if tail.prefix.isEmpty { tailDay = nil }
        let ordinary = style(false), separated = style(true)
        let ink = self.ink
        paragraphs.update(storage, page: &page, tail: tail, tailDay: tailDay, today: today(),
                          transient: placeholderBreak, showsDates: showsDates) { range, format, day, divider in
            var p = divider ? separated : ordinary
            if format.headIndent > 0 {
                let indented = p.mutableCopy() as! NSMutableParagraphStyle
                indented.firstLineHeadIndent = format.headIndent
                indented.headIndent = format.headIndent
                if format.fold == .folded { indented.tailIndent = -40 }
                p = indented
            }
            format.apply(to: storage, range: range)
            if format.fold == .hidden {
                storage.removeAttribute(.backgroundColor, range: range)
                storage.removeAttribute(.strikethroughStyle, range: range)
                storage.addAttributes([.font: NSFont.systemFont(ofSize: 0.01), .foregroundColor: NSColor.clear,
                                       .paragraphStyle: ordinary, .padDay: day], range: range)
                return
            }
            storage.addAttributes([.font: NSFont.systemFont(ofSize: format.size,
                                    weight: format.semibold ? .semibold : .regular),
                                   .foregroundColor: ink, .padDay: day, .paragraphStyle: p], range: range)
            storage.removeAttribute(.backgroundColor, range: range)
            storage.removeAttribute(.strikethroughStyle, range: range)
            let newline = (storage.string as NSString).character(at: NSMaxRange(range) - 1) == 10
            let body = NSRange(location: range.location, length: range.length - (newline ? 1 : 0))
            if format.taskDone == true {
                storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                       .foregroundColor: NSColor.secondaryLabelColor], range: body)
            }
            if format.highlighted { storage.addAttribute(.backgroundColor, value: highlighter, range: body) }
            storage.enumerateAttribute(.padBold, in: body) { value, run, _ in
                if value != nil { storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: format.size), range: run) }
            }
        }
        if let last = paragraphs.rows.last, last.visible == storage.length { tail.fold = last.fold }
        typingAttributes = attributes(at: min(selectedRange().location, storage.length))
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    override func draw(_ rect: NSRect) {
        drawWritingLine()
        NSGraphicsContext.saveGraphicsState()
        super.draw(rect)
        NSGraphicsContext.restoreGraphicsState()
        guard let layout = layoutManager, let container = textContainer else { return }
        let origin = textContainerOrigin
        let today = today()
        let yesterday = Page.day(Calendar.current.date(byAdding: .day, value: -1, to: Date())!)
        let area = rect.insetBy(dx: 0, dy: -60).offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphRange = layout.glyphRange(forBoundingRect: area, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let first = paragraphs.index(at: visible.location)
        for row in paragraphs.rows.dropFirst(first) {
            let index = row.visible
            if index > NSMaxRange(visible) || index >= (textStorage?.length ?? 0) { break }
            if row.fold == .hidden || (!row.showsDate && row.label == nil && row.fold == .plain) { continue }
            let glyph = layout.glyphIndexForCharacter(at: index)
            let top = origin.y + layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).minY
            if row.fold != .plain { drawSection(row, top: top, glyph: glyph) }
            if let done = row.taskDone {
                drawCheckbox(done: done, top: top, offset: row.markerOffset)
            } else if let label = row.label {
                drawLabel(label, at: top, origin: origin, markerOffset: row.markerOffset)
            }
            guard row.showsDate, let date = row.day else { continue }
            let y = floor(top - 28)
            if y > rect.maxY { break }
            if y + 16 < rect.minY { continue }
            let day = Self.formatter.date(from: date)
            let label: String
            if date == today { label = "Today" }
            else if date == yesterday { label = "Yesterday" }
            else { label = day?.formatted(.dateTime.month(.abbreviated).day().year()) ?? date }
            let caption = NSAttributedString(string: label, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.secondaryLabelColor
            ])
            let x = origin.x + container.containerSize.width - ceil(caption.size().width)
            caption.draw(at: NSPoint(x: x, y: y))
            guard row.divider else { continue }
            NSColor.separatorColor.withAlphaComponent(0.15).setFill()
            NSRect(x: origin.x, y: y + 7, width: max(0, x - origin.x - 11), height: 0.5).fill()
        }
        if tail.fold != .plain, let row = paragraphs.rows.last, row.visible == string.utf16.count {
            drawSection(row, top: origin.y + layout.extraLineFragmentUsedRect.minY, glyph: nil)
        }
        if tail.fold != .hidden && tail.list && (string.isEmpty || string.hasSuffix("\n")) {
            let top = origin.y + layout.extraLineFragmentUsedRect.minY
            if let done = tail.taskDone {
                drawCheckbox(done: done, top: top, offset: tail.markerOffset)
            } else {
                drawLabel(tail.label, at: top, origin: origin, markerOffset: tail.markerOffset)
            }
        }
        if string.isEmpty && !tail.list && tail.fold == .plain && isEditable {
            let hint = NSAttributedString(string: "Write a thought…", attributes: [
                .font: bodyFont, .foregroundColor: NSColor.placeholderTextColor
            ])
            hint.draw(at: NSPoint(x: origin.x + 2, y: origin.y))
        }
    }

    private func drawLabel(_ label: String, at y: CGFloat, origin: NSPoint, markerOffset: CGFloat) {
        let caption = NSAttributedString(string: label, attributes: [
            .font: bodyFont, .foregroundColor: NSColor.secondaryLabelColor
        ])
        caption.draw(at: NSPoint(x: origin.x + markerOffset, y: floor(y)))
    }

    func reportSelection() {
        let r = selectedRange()
        selectionChanged(r.length > 0 && NSMaxRange(r) <= (string as NSString).length
            ? RichMarkdown.encode(attributedSubstring(for: r)) : "")
    }
}

extension PageEditor: NSTextViewDelegate {
    func textViewDidChangeSelection(_ notification: Notification) {
        if !updating {
            smartTyping.reset()
            if fixHiddenSelection() { return }
            motion.stopScroll()
            pendingBold = nil
            reportSelection()
            needsDisplay = true
        }
    }
}

func copyText(_ string: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(string, forType: .string)
}

struct WritingArea: NSViewRepresentable {
    let editor: PageEditor
    func makeNSView(context: Context) -> NSScrollView {
        let s = PaperScrollView()
        s.drawsBackground = false
        s.hasVerticalScroller = true
        s.autohidesScrollers = true
        s.scrollerStyle = .overlay
        return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) {
        guard s.documentView !== editor else { return }
        s.documentView = editor
        editor.setFrameSize(NSSize(width: s.contentSize.width, height: max(1, s.contentSize.height)))
        editor.fitPaper()
        editor.sizeToFit()
        editor.revealPosition()
    }
}

struct SavedPage: NSViewRepresentable {
    let page: Page

    func makeReader() -> PageEditor {
        let editor = PageEditor.make()
        editor.showsDates = false
        editor.isEditable = false
        editor.setAccessibilityLabel("Saved note")
        editor.textContainerInset = NSSize(width: 25, height: 23)
        // A library search can match a folded line. Show all results on open,
        // without changing the snapshot's saved fold state.
        var visible = page
        visible.sections = page.sections?.map { PadSection(title: $0.title, bodyCount: $0.bodyCount) }
        editor.load(visible)
        return editor
    }

    func makeNSView(context: Context) -> NSScrollView {
        let editor = makeReader()
        let scroll = PaperScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = editor
        editor.fitPaper()
        editor.sizeToFit()
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {}
}
