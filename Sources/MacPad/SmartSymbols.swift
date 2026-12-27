import AppKit

struct SmartSymbols {
    // Check the longer arrow before its suffix. Status marks require a word
    // boundary so a call like transform(x) stays intact in a project note.
    static let arrows = [("<->", "↔"), ("->", "→"), ("<-", "←"), ("=>", "⇒")]
    static let status = [("(v)", "✓"), ("(x)", "✗"), ("(!)", "⚠"), ("(*)", "★")]

    struct Match {
        let range: NSRange
        let symbol: String
    }

    struct Reversal {
        let before: NSAttributedString
        let replaced: NSRange
        let caret: NSRange
        let after: NSRange
    }

    var typedEnd: Int?
    var reversal: Reversal?
    var isPasting = false

    mutating func reset() {
        typedEnd = nil
        reversal = nil
    }

    func match(in text: NSString, at caret: NSRange) -> Match? {
        guard !isPasting, caret.length == 0, caret.location == typedEnd,
              caret.location <= text.length, caret.location >= 2 else { return nil }
        let end = caret.location
        let isStatus = text.character(at: end - 1) == 41
        for (raw, symbol) in isStatus ? Self.status : Self.arrows {
            let start = end - raw.utf16.count
            guard start >= 0 else { continue }
            let range = NSRange(location: start, length: end - start)
            guard text.substring(with: range) == raw else { continue }
            if start > 0, let previous = UnicodeScalar(text.character(at: start - 1)) {
                if isStatus && !CharacterSet.whitespacesAndNewlines.contains(previous) { return nil }
                if !isStatus && "<>=-".unicodeScalars.contains(previous) { return nil }
            }
            return Match(range: range, symbol: symbol)
        }
        return nil
    }
}

extension PageEditor {
    func typedSymbol(at caret: NSRange) -> SmartSymbols.Match? {
        guard !hasMarkedText(), smartTyping.typedEnd == caret.location, symbolsEnabled() else { return nil }
        return smartTyping.match(in: string as NSString, at: caret)
    }

    func symbolText(_ match: SmartSymbols.Match) -> NSAttributedString {
        let attrs = textStorage?.attributes(at: match.range.location, effectiveRange: nil)
        return NSAttributedString(string: match.symbol, attributes: attrs)
    }

    // Save only the replaced fragment. A mid-line Return can restyle the rest
    // of that paragraph, so it belongs to the same reversible edit.
    func replaceShortcut(_ replacement: NSAttributedString, range: NSRange, caret: Int) {
        guard let storage = textStorage else { return }
        let original = storage.attributedSubstring(from: range)
        let previous = selectedRange()
        let next = NSRange(location: caret, length: 0)
        breakUndoCoalescing()
        replaceRich(replacement, range: range, selection: next)
        breakUndoCoalescing()
        guard selectedRange() == next else { return }
        smartTyping.reversal = .init(before: original,
                                     replaced: NSRange(location: range.location, length: replacement.length),
                                     caret: previous, after: next)
    }

    func revertShortcut() -> Bool {
        guard let edit = smartTyping.reversal, edit.after == selectedRange(),
              !hasMarkedText(), NSMaxRange(edit.replaced) <= string.utf16.count else { return false }
        smartTyping.reset()
        breakUndoCoalescing()
        replaceRich(edit.before, range: edit.replaced, selection: edit.caret)
        breakUndoCoalescing()
        return true
    }
}
