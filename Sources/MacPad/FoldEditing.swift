import AppKit
import QuartzCore

extension PageEditor {
    var currentSection: Range<Int>? { paragraphs.section(at: selectedRange().location) }

    // A short typed command only affects this one paragraph. Existing text
    // after the command becomes the title and unrelated lines stay outside.
    func createSection(commandLength: Int = 0) {
        guard isEditable, !hasMarkedText(), let storage = textStorage else { return }
        let selection = selectedRange()
        let range = (string as NSString).paragraphRange(for: selection)
        let first = paragraphs.index(at: range.location)
        let last = paragraphs.index(at: max(range.location, NSMaxRange(range) - 1))
        let rows = paragraphs.rows[first...last]
        guard rows.allSatisfy({ $0.fold == .plain }),
              Set(rows.filter { !$0.blank }.compactMap(\.day)).count <= 1 else { NSSound.beep(); return }
        window?.makeFirstResponder(self)
        breakUndoCoalescing()
        defer { breakUndoCoalescing() }
        let content = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        let day = rows.first(where: { !$0.blank })?.day ?? rows.first?.day ?? today()
        if selection.length > 0 || paragraph(at: selection.location).list {
            FoldRole.body.apply(to: content, range: NSRange(location: 0, length: content.length))
            let title = NSAttributedString(string: "\n", attributes: [.padFold: FoldRole.title.rawValue, .padDay: day])
            content.insert(title, at: 0)
        } else {
            if commandLength > 0 { content.deleteCharacters(in: NSRange(location: 0, length: commandLength)) }
            var format = ParagraphFormat()
            format.fold = .title
            format.highlighted = paragraph(at: range.location).highlighted
            if content.length == 0 { changeTail(format) }
            format.apply(to: content, range: NSRange(location: 0, length: content.length))
        }
        replaceRich(content, range: range, selection: NSRange(location: range.location, length: 0))
    }

    func unwrapSection() {
        guard isEditable, !hasMarkedText(), let section = currentSection, let storage = textStorage else { return }
        let start = paragraphs.rows[section.lowerBound].visible
        let end = section.upperBound < paragraphs.rows.count ? paragraphs.rows[section.upperBound].visible : storage.length
        let range = NSRange(location: start, length: end - start)
        let content = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        FoldRole.plain.apply(to: content, range: NSRange(location: 0, length: content.length))
        breakUndoCoalescing()
        defer { breakUndoCoalescing() }
        if section.upperBound == paragraphs.rows.count && tail.fold != .plain {
            var next = tail
            next.fold = .plain
            changeTail(next)
        }
        if range.length == 0 { didChangeText(); return }
        editingSection = true
        defer { editingSection = false }
        replaceRich(content, range: range, selection: selectedRange())
    }

    func toggleSection(at offset: Int? = nil) {
        guard !hasMarkedText(),
              let section = paragraphs.section(at: offset ?? selectedRange().location) else { return }
        let title = section.lowerBound
        if section.count == 1 {
            guard isEditable else { return }
            setSelectedRange(NSRange(location: paragraphs.end(of: title, length: string.utf16.count), length: 0))
            insertNewline(nil)
            return
        }
        if window?.isVisible == true && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.12
            layer?.add(transition, forKey: "section")
        }
        setFolded(paragraphs.rows[title].fold != .folded, section: section)
    }

    // Presentation only. Keep every character in the text system so Undo,
    // search, copying and the persisted Markdown use the same offsets.
    func setFolded(_ closed: Bool, section: Range<Int>) {
        guard !updating, !editingSection, let storage = textStorage, section.count > 1 else { return }
        let title = section.lowerBound
        let row = paragraphs.rows[title]
        guard row.fold.isTitle, (row.fold == .folded) != closed else { return }
        let end = paragraphs.end(of: title, length: storage.length)
        let last = paragraphs.end(of: section.upperBound - 1, length: storage.length)
        let selection = selectedRange()
        breakUndoCoalescing()
        smartTyping.reset()
        motion.stopScroll()
        motion.lastCaret = nil
        updating = true
        if closed && selection.location <= last && NSMaxRange(selection) > end {
            setSelectedRange(NSRange(location: end, length: 0))
        }
        let role: FoldRole = closed ? .folded : .title
        role.apply(to: storage, range: NSRange(location: row.visible, length: end - row.visible + 1))
        refresh()
        updating = false
        if let textContainer { layoutManager?.ensureLayout(for: textContainer) }
        sizeToFit()
        changed(page)
        reportSelection()
        if window != nil && isEditable && !history.isUndoing && !history.isRedoing {
            window?.makeFirstResponder(self)
        }
        if closed && selection != selectedRange() { scrollRangeToVisible(selectedRange()) }
    }

    func revealSection(at offset: Int) {
        guard let section = paragraphs.section(at: offset),
              paragraphs.rows[section.lowerBound].fold == .folded else { return }
        setFolded(false, section: section)
    }

    // Return below a closed title adds a normal paragraph outside the section.
    // Return on an empty final child moves that paragraph back to the margin.
    func sectionReturn(_ current: ParagraphFormat, line: NSRange, empty: Bool) -> Bool {
        guard let section = currentSection, let storage = textStorage else { return false }
        let rows = paragraphs.rows
        let final = section.upperBound - 1
        if current.fold == .title, section.count > 1,
           selectedRange().location == paragraphs.end(of: section.lowerBound, length: storage.length) {
            setSelectedRange(NSRange(location: rows[section.lowerBound + 1].visible, length: 0))
            scrollRangeToVisible(selectedRange())
            return true
        }
        if current.fold == .folded {
            if selectedRange().location < paragraphs.end(of: section.lowerBound, length: storage.length) {
                revealSection(at: line.location)
                insertNewline(nil)
                return true
            }
            let end = paragraphs.end(of: final, length: storage.length)
            let date = rows[section.lowerBound].day ?? today()
            let insert = NSAttributedString(string: "\n", attributes: [.padDay: date, .padFold: FoldRole.hidden.rawValue])
            if end == storage.length { changeTail(ParagraphFormat()) }
            editingSection = true
            defer { editingSection = false }
            if final + 1 < rows.count {
                let outside = NSAttributedString(string: "\n", attributes: [.padDay: date])
                replaceRich(outside, range: NSRange(location: end + 1, length: 0),
                            selection: NSRange(location: end + 1, length: 0))
            } else {
                replaceRich(insert, range: NSRange(location: end, length: 0))
            }
            return true
        }
        guard current.fold == .body && empty && rows[final].visible == line.location else { return false }
        if line.length == 0 { setTail(ParagraphFormat()) }
        else {
            let content = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: line))
            ParagraphFormat().apply(to: content, range: NSRange(location: 0, length: content.length))
            replaceRich(content, range: line, selection: selectedRange())
        }
        return true
    }

    func sectionBackspace(_ caret: Int, style: ParagraphFormat) -> Bool {
        if style.fold.isTitle { unwrapSection(); return true }
        guard caret > 0, let previous = paragraphs.section(at: caret - 1) else { return false }
        let title = previous.lowerBound
        if paragraphs.rows[title].fold == .folded {
            setSelectedRange(NSRange(location: paragraphs.end(of: title, length: string.utf16.count), length: 0))
            return true
        }
        if style.fold == .plain && paragraphs.rows[paragraphs.index(at: caret)].blank {
            setSelectedRange(NSRange(location: caret - 1, length: 0))
            return true
        }
        return false
    }

    func protectFoldedText(_ range: NSRange, replacement: String?) -> Bool {
        guard !editingSection, !updating, !history.isUndoing, !history.isRedoing,
              let sections = page.sections else { return true }
        let rows = paragraphs.rows
        for item in sections where item.folded && item.bodyCount > 0 {
            let title = item.title
            let end = paragraphs.end(of: title, length: string.utf16.count)
            let last = title + item.bodyCount
            let limit = last + 1 < rows.count ? rows[last + 1].visible : string.utf16.count
            let hitsBody = range.location < limit && NSMaxRange(range) > end
            let erasesTitle = range.location <= rows[title].visible && NSMaxRange(range) >= end
                && replacement?.isEmpty == true
            let joinsTitle = range.location < rows[title].visible && NSMaxRange(range) >= rows[title].visible
                && replacement?.hasSuffix("\n") != true
            if hitsBody || erasesTitle || joinsTitle {
                revealSection(at: rows[title].visible)
                // Let the writer see the affected text before deleting it.
                return false
            }
        }
        return true
    }
}

extension PageEditor {
    func visibleCaret(_ offset: Int) -> Int {
        guard let section = paragraphs.section(at: offset), paragraphs.rows[section.lowerBound].fold == .folded
        else { return offset }
        return min(offset, paragraphs.end(of: section.lowerBound, length: string.utf16.count))
    }

    func fixHiddenSelection() -> Bool {
        guard !editingSection, page.sections != nil, paragraphs.isCurrent(string.utf16.count) else { return false }
        let r = selectedRange()
        guard r.location <= string.utf16.count else { return false }
        let visible = visibleCaret(r.location)
        guard r.location != visible else { return false }
        if r.length > 0 || history.isUndoing || history.isRedoing {
            revealSection(at: r.location)
        } else {
            setSelectedRange(NSRange(location: visible, length: 0))
        }
        return true
    }

    func skipClosedSection(forward: Bool) -> Bool {
        let caret = selectedRange()
        guard caret.length == 0, page.sections != nil else { return false }
        let i = paragraphs.index(at: caret.location)
        let rows = paragraphs.rows
        if forward, rows[i].fold == .folded, let section = currentSection,
           paragraphs.end(of: i, length: string.utf16.count) == caret.location {
            if section.upperBound < rows.count {
                setSelectedRange(NSRange(location: rows[section.upperBound].visible, length: 0))
            }
            return true
        }
        if !forward, i > 0, rows[i].visible == caret.location, rows[i - 1].fold == .hidden {
            setSelectedRange(NSRange(location: visibleCaret(caret.location - 1), length: 0))
            return true
        }
        return false
    }
}
