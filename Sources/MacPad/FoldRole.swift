import AppKit
import Notebook

enum FoldRole: Int {
    case plain, title, folded, body, hidden
    var isTitle: Bool { self == .title || self == .folded }
    var isBody: Bool { self == .body || self == .hidden }
    var offset: CGFloat { self == .plain ? 0 : 24 }

    static func read(_ text: NSAttributedString, at i: Int) -> Self {
        guard let value = text.attribute(.padFold, at: i, effectiveRange: nil) as? Int else { return .plain }
        return Self(rawValue: value) ?? .plain
    }

    func apply(to text: NSMutableAttributedString, range: NSRange) {
        if self == .plain { text.removeAttribute(.padFold, range: range) }
        else { text.addAttribute(.padFold, value: rawValue, range: range) }
    }

    static func decode(_ sections: [PadSection]?, count: Int) -> [Int: Self] {
        var roles = [Int: Self]()
        var previous = -1
        for section in sections ?? [] {
            let i = section.title
            guard i > previous, i < count, section.bodyCount >= 0,
                  section.bodyCount < count - i else { continue }
            previous = i + section.bodyCount
            roles[i] = section.folded && section.bodyCount > 0 ? .folded : .title
            for j in (i + 1)..<(previous + 1) { roles[j] = section.folded ? .hidden : .body }
        }
        return roles
    }

    func following(_ previous: FoldRole) -> FoldRole {
        guard isBody else { return self }
        switch previous {
        case .plain: return .plain
        case .folded, .hidden: return .hidden
        case .title, .body: return .body
        }
    }
}

extension ParagraphIndex {
    var sections: [PadSection]? {
        var result = [PadSection]()
        for (i, row) in rows.enumerated() {
            if row.fold.isTitle {
                result.append(PadSection(title: i, folded: row.fold == .folded))
            } else if row.fold.isBody, !result.isEmpty {
                result[result.count - 1].bodyCount += 1
            }
        }
        return result.isEmpty ? nil : result
    }

    func section(at offset: Int) -> Range<Int>? {
        guard !rows.isEmpty else { return nil }
        var first = index(at: offset)
        while first > 0 && rows[first].fold.isBody { first -= 1 }
        guard rows[first].fold.isTitle else { return nil }
        var end = first + 1
        while end < rows.count && rows[end].fold.isBody { end += 1 }
        return first..<end
    }

    func end(of row: Int, length: Int) -> Int {
        row + 1 < rows.count ? rows[row + 1].visible - 1 : length
    }
}
