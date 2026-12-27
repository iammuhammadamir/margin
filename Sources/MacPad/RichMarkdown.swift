import AppKit
import Notebook

extension NSAttributedString.Key {
    static let padDay = Self("localWritingDay")
    static let padBlock = Self("relay.block")
    static let padBold = Self("relay.bold")
    static let padFold = Self("relay.section")
    static let padMark = Self("relay.highlight")
}

struct ParagraphFormat: Equatable {
    var prefix = ""
    var highlighted = false
    var fold = FoldRole.plain

    var heading: Bool { prefix.hasPrefix("#") }
    var list: Bool { !prefix.isEmpty && !heading }
    var marker: String { String(prefix.drop(while: { $0 == " " || $0 == "\t" })) }
    var level: Int {
        let spaces = prefix.prefix(while: { $0 == " " || $0 == "\t" })
        return spaces.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } / 4
    }
    // nil is an ordinary paragraph or list item.
    var taskDone: Bool? {
        guard !prefix.isEmpty else { return nil }
        switch marker.dropLast().suffix(3) {
        case "[ ]": return false
        case "[x]", "[X]": return true
        default: return nil
        }
    }
    func taskPrefix(done: Bool) -> String {
        nested(level, marker: done ? "- [x] " : "- [ ] ")
    }
    var number: Int? { Int(marker.prefix(while: \.isNumber)) }
    static let tabWidth: CGFloat = 28
    var markerOffset: CGFloat { fold.offset + CGFloat(level) * Self.tabWidth }
    var headIndent: CGFloat { list ? indent : fold.offset }
    var semibold: Bool { heading || fold.isTitle }
    // A normal tab fits a bullet or two digits and a period. For wider
    // numbers, move the text over without moving the marker off its stop.
    var indent: CGFloat { markerOffset + Self.tabWidth + CGFloat(max(0, label.count - 3)) * 11 }
    func nested(_ depth: Int, marker: String? = nil) -> String {
        String(repeating: "    ", count: max(0, min(6, depth))) + (marker ?? self.marker)
    }
    var label: String { number.map { "\($0)." } ?? (level == 0 ? "•" : "◦") }
    var size: CGFloat { heading ? max(17, 26 - CGFloat(prefix.count * 2)) : 17 }

    init(prefix: String = "", highlighted: Bool = false) {
        self.prefix = prefix
        self.highlighted = highlighted
    }

    init(_ text: NSAttributedString, at i: Int) {
        if i < text.length {
            fold = FoldRole.read(text, at: i)
            prefix = text.attribute(.padBlock, at: i, effectiveRange: nil) as? String ?? ""
            highlighted = text.attribute(.padMark, at: i, effectiveRange: nil) != nil
        }
    }

    func apply(to text: NSMutableAttributedString, range: NSRange) {
        fold.apply(to: text, range: range)
        text.addAttribute(.padBlock, value: prefix, range: range)
        if highlighted { text.addAttribute(.padMark, value: true, range: range) }
        else { text.removeAttribute(.padMark, range: range) }
    }
}

enum RichMarkdown {
    static let block = try! NSRegularExpression(pattern: #"^(#{1,3}|(?:    |\t){0,6}(?:[-*] \[[ xX]\]|[-*•]|[0-9]{1,8}\.))[ \t]"#)
    static let strong = try! NSRegularExpression(pattern: #"\*\*([^*\n]+?)\*\*"#)

    // Only actual content enters NSTextStorage. Decorations are paragraph attributes.
    static func decode(_ page: Page, today: String) -> (NSMutableAttributedString, ParagraphFormat) {
        let output = NSMutableAttributedString()
        let lines = page.text.components(separatedBy: "\n")
        let roles = FoldRole.decode(page.sections, count: lines.count)
        var tail = ParagraphFormat()
        for (i, raw) in lines.enumerated() {
            var body = raw
            var format = ParagraphFormat()
            format.fold = roles[i] ?? .plain
            if let match = block.firstMatch(in: body, range: NSRange(location: 0, length: body.utf16.count)) {
                format.prefix = (body as NSString).substring(with: match.range)
                body = (body as NSString).substring(from: match.range.length)
            }
            if body.hasPrefix("<mark>") && body.hasSuffix("</mark>") && body.count >= 13 {
                body = String(body.dropFirst(6).dropLast(7))
                format.highlighted = true
            }
            let day = i < page.dates.count ? page.dates[i] : today
            let line = NSMutableAttributedString(string: body, attributes: [.padDay: day])
            for match in strong.matches(in: body, range: NSRange(location: 0, length: line.length)).reversed() {
                let inner = (body as NSString).substring(with: match.range(at: 1))
                line.replaceCharacters(in: match.range, with: NSAttributedString(string: inner,
                    attributes: [.padBold: true, .padDay: day]))
            }
            if i < lines.count - 1 {
                line.append(NSAttributedString(string: "\n", attributes: [.padDay: day]))
            } else if line.length == 0 { tail = format }
            format.apply(to: line, range: NSRange(location: 0, length: line.length))
            output.append(line)
        }
        return (output, tail)
    }

    static func encode(_ text: NSAttributedString, tail: ParagraphFormat = ParagraphFormat()) -> String {
        var out = ""
        let source = text.string as NSString
        var start = 0
        while start < text.length {
            let line = source.paragraphRange(for: NSRange(location: start, length: 0))
            let end = NSMaxRange(line)
            let newline = source.character(at: end - 1) == 10
            let body = NSRange(location: start, length: line.length - (newline ? 1 : 0))
            let format = ParagraphFormat(text, at: start)
            out += format.prefix
            if format.highlighted && body.length > 0 { out += "<mark>" }
            text.enumerateAttribute(.padBold, in: body) { value, range, _ in
                let t = source.substring(with: range)
                out += value == nil ? t : "**" + t + "**"
            }
            if format.highlighted && body.length > 0 { out += "</mark>" }
            if newline { out += "\n" }
            start = end
        }
        if source.length == 0 || text.string.hasSuffix("\n") { out += tail.prefix }
        return out
    }

    static func plain(_ markdown: String) -> String {
        let (text, _) = decode(Page(markdown), today: "")
        return text.string
    }

    static func title(for page: Page, fallback: String) -> String {
        for line in page.text.split(whereSeparator: \.isNewline) {
            let title = plain(String(line)).trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { return String(title.prefix(100)) }
        }
        return fallback
    }
}
