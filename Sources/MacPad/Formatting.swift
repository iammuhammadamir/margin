import AppKit
import Notebook

enum Format: String, CaseIterable {
    case bold = "Bold"
    case heading = "Heading"
    case highlight = "Highlight line"
    case todo = "To-do line"
    case completion = "Check or reopen"
    case bullet = "Bulleted list"
    case number = "Numbered list"

    var symbol: String {
        switch self {
        case .bold: return "bold"
        case .heading: return "textformat.size.larger"
        case .highlight: return "highlighter"
        case .todo: return "checklist"
        case .completion: return "checkmark.square"
        case .bullet: return "list.bullet"
        case .number: return "list.number"
        }
    }

    var keys: String {
        switch self {
        case .bold: return "⌘B"
        case .heading: return "⇧⌘H"
        case .highlight: return "⇧⌘L"
        case .todo: return "[] Space"
        case .completion: return "⇧⌘Return"
        case .bullet: return "⇧⌘8"
        case .number: return "⇧⌘7"
        }
    }
}

extension PageEditor {
    func paragraph(at index: Int) -> ParagraphFormat {
        guard let storage = textStorage else { return ParagraphFormat() }
        let r = (string as NSString).paragraphRange(for: NSRange(location: min(index, storage.length), length: 0))
        return r.location == storage.length ? tail : ParagraphFormat(storage, at: r.location)
    }

    func bold(at index: Int) -> Bool {
        guard let s = textStorage, s.length > 0 else { return false }
        let previous = index > 0 && (s.string as NSString).character(at: index - 1) != 10
        let i = previous ? index - 1 : index
        return i < s.length && s.attribute(.padBold, at: i, effectiveRange: nil) != nil
    }

    func format(_ format: Format, at checkbox: Int? = nil) {
        guard isEditable, let storage = textStorage, !hasMarkedText() else { return }
        window?.makeFirstResponder(self)
        breakUndoCoalescing()
        defer { breakUndoCoalescing() }
        let selection = selectedRange()
        if checkbox == nil, paragraph(at: selection.location).fold.isTitle,
           format != .bold && format != .highlight { return }
        if format == .bold && selection.length == 0 {
            pendingBold = !(pendingBold ?? bold(at: selection.location))
            typingAttributes = attributes(at: selection.location)
            return
        }
        let target = checkbox.map { NSRange(location: $0, length: 0) } ?? selection
        let range = format == .bold ? selection : (string as NSString).paragraphRange(for: target)
        let chunk = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        if format == .bold {
            let all = NSRange(location: 0, length: chunk.length)
            var remove = true
            chunk.enumerateAttribute(.padBold, in: all) { value, run, stop in
                if value == nil && !(chunk.string as NSString).substring(with: run).allSatisfy(\.isNewline) {
                    remove = false
                    stop.pointee = true
                }
            }
            if remove { chunk.removeAttribute(.padBold, range: all) }
            else { chunk.addAttribute(.padBold, value: true, range: all) }
        } else {
            var lines: [(NSRange, ParagraphFormat)] = []
            var i = 0
            repeat {
                let line = (chunk.string as NSString).paragraphRange(for: NSRange(location: i, length: 0))
                lines.append((line, chunk.length == 0 ? tail : ParagraphFormat(chunk, at: i)))
                i = NSMaxRange(line)
            } while i < chunk.length
            if format == .completion && !lines.contains(where: { $0.1.taskDone != nil }) { return }
            let remove = lines.allSatisfy { _, style in
                switch format {
                case .heading: return style.heading
                case .highlight: return style.highlighted
                case .todo: return style.taskDone != nil
                case .completion: return style.taskDone != false
                case .bullet: return style.list && style.number == nil && style.taskDone == nil
                case .number: return style.number != nil
                case .bold: return false
                }
            }
            for (index, pair) in lines.enumerated() {
                let (line, current) = pair
                var new = current
                if current.fold.isTitle && format != .highlight { continue }
                switch format {
                case .heading: new.prefix = remove ? "" : "# "
                case .highlight: new.highlighted = !remove
                case .todo:
                    if remove { new.prefix = "" }
                    else if current.taskDone == nil { new.prefix = current.taskPrefix(done: false) }
                case .completion:
                    guard current.taskDone != nil else { continue }
                    new.prefix = current.taskPrefix(done: !remove)
                case .bullet: new.prefix = remove ? "" : current.nested(current.level, marker: "- ")
                case .number: new.prefix = remove ? "" : current.nested(current.level, marker: "\(index + 1). ")
                case .bold: break
                }
                if chunk.length == 0 { setTail(new); return }
                new.apply(to: chunk, range: line)
            }
        }
        replaceRich(chunk, range: range, selection: selection)
    }

    func setTail(_ new: ParagraphFormat) {
        changeTail(new)
        didChangeText()
        typingAttributes = attributes(at: selectedRange().location)
    }

    // The empty final paragraph has no storage character to carry its attributes.
    // Pair its state with the native text undo group for the edit that created it.
    func changeTail(_ new: ParagraphFormat) {
        guard tail != new else { return }
        let old = tail
        history.registerUndo(withTarget: self) { $0.setTail(old) }
        tail = new
    }

    override func insertTab(_ sender: Any?) {
        if !indentList(by: 1) { super.insertTab(sender) }
    }

    override func insertBacktab(_ sender: Any?) {
        if !indentList(by: -1) { super.insertBacktab(sender) }
    }

    @discardableResult
    func indentList(by step: Int) -> Bool {
        guard isEditable, !hasMarkedText(), let storage = textStorage else { return false }
        let r = selectedRange()
        let span = (string as NSString).paragraphRange(for: r)
        if span.length == 0 {
            guard tail.list else { return false }
            var next = tail
            next.prefix = movedPrefix(tail, at: span.location, by: step)
            setTail(next)
            return true
        }
        let chunk = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: span))
        var i = 0, changed = false
        var previous: Int?
        while i < chunk.length {
            let line = (chunk.string as NSString).paragraphRange(for: NSRange(location: i, length: 0))
            var style = ParagraphFormat(chunk, at: i)
            if style.list {
                style.prefix = movedPrefix(style, at: span.location + i, by: step, previous: previous)
                style.apply(to: chunk, range: line)
                previous = style.number
                changed = true
            }
            i = NSMaxRange(line)
        }
        guard changed else { return false }
        breakUndoCoalescing()
        replaceRich(chunk, range: span, selection: r)
        breakUndoCoalescing()
        return true
    }

    private func movedPrefix(_ current: ParagraphFormat, at position: Int, by step: Int, previous: Int? = nil) -> String {
        let depth = current.level + step
        guard depth >= 0 else { return "" }
        guard depth <= 6 else { return current.prefix }
        guard current.number != nil else { return current.nested(depth) }
        var cursor = position
        var last = previous
        while last == nil && cursor > 0 {
            cursor = (string as NSString).paragraphRange(for: NSRange(location: cursor - 1, length: 0)).location
            let neighbor = paragraph(at: cursor)
            guard neighbor.list && neighbor.level >= depth else { break }
            if neighbor.level == depth { last = neighbor.number; break }
        }
        return current.nested(depth, marker: "\((last ?? 0) + 1). ")
    }

    func replaceRich(_ rich: NSAttributedString, range: NSRange, selection: NSRange? = nil) {
        guard let storage = textStorage, shouldChangeText(in: range, replacementString: rich.string) else { return }
        if NSMaxRange(range) == storage.length, rich.length > 0, !rich.string.hasSuffix("\n") {
            changeTail(ParagraphFormat())
        }
        storage.replaceCharacters(in: range, with: rich)
        setSelectedRange(selection ?? NSRange(location: range.location + rich.length, length: 0))
        didChangeText()
    }

    override func insertNewline(_ sender: Any?) {
        breakUndoCoalescing()
        defer { breakUndoCoalescing() }
        let selection = selectedRange()
        let line = (string as NSString).paragraphRange(for: selection)
        let current = paragraph(at: selection.location)
        let raw = (string as NSString).substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
        if selection.length == 0 && current.list && raw.isEmpty {
            indentList(by: -1)
            return
        }
        if selection.length == 0, current.fold != .plain, sectionReturn(current, line: line, empty: raw.isEmpty) { return }
        var next = ParagraphFormat()
        if current.fold != .plain { next.fold = .body }
        if current.taskDone != nil {
            next.prefix = current.taskPrefix(done: false)
        } else if current.list {
            next.prefix = current.number.map { current.nested(current.level, marker: "\($0 + 1). ") } ?? current.prefix
        }
        pendingBold = nil
        let atEnd = NSMaxRange(selection) == string.utf16.count
        let newline = NSMutableAttributedString(string: "\n", attributes: attributes(at: selection.location))
        if atEnd { changeTail(next) }
        newline.removeAttribute(.padBold, range: NSRange(location: 0, length: 1))
        let match = typedSymbol(at: selection)
        if let match { newline.insert(symbolText(match), at: 0) }
        let start = match?.range.location ?? selection.location
        let caret = start + newline.length
        let end = atEnd ? NSMaxRange(selection) : NSMaxRange(line)
        if !atEnd, let storage = textStorage {
            let remainder = NSRange(location: NSMaxRange(selection), length: end - NSMaxRange(selection))
            let continuation = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: remainder))
            next.apply(to: continuation, range: NSRange(location: 0, length: continuation.length))
            newline.append(continuation)
        }
        let range = NSRange(location: start, length: end - start)
        if match != nil {
            replaceShortcut(newline, range: range, caret: caret)
        } else {
            replaceRich(newline, range: range, selection: NSRange(location: caret, length: 0))
        }
    }

    override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
        guard protectFoldedText(range, replacement: replacementString) else { return false }
        guard super.shouldChangeText(in: range, replacementString: replacementString) else { return false }
        motion.stationaryTop = enclosingScrollView != nil && motion.target == nil &&
            NSMaxRange(range) == textStorage?.length ? writingLine?.minY : nil
        // Once the last glyph is erased there is no character left to carry
        // the item's style. Keep its number and indentation until a second
        // Backspace explicitly steps out of the item.
        if replacementString == "", tail == ParagraphFormat(), range.length > 0, NSMaxRange(range) == textStorage?.length,
           !history.isUndoing, !history.isRedoing, !hasMarkedText(),
           (range.location > 0 || selectedRange().length == 0),
           !string.hasSuffix("\n"), (string as NSString).paragraphRange(for: range).location == range.location,
           !(string as NSString).substring(with: range).contains("\n") {
            changeTail(paragraph(at: range.location))
        }
        return true
    }

    override func deleteBackward(_ sender: Any?) {
        if revertShortcut() { return }
        let r = selectedRange()
        if r.length == 0 && r.location == (string as NSString).paragraphRange(for: r).location {
            let style = paragraph(at: r.location)
            if sectionBackspace(r.location, style: style) { return }
            if style.list || style.heading {
                if style.list { indentList(by: -1) } else { format(.heading) }
                return
            }
        }
        super.deleteBackward(sender)
    }
}
