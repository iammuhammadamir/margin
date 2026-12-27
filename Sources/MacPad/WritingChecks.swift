import AppKit
import Notebook

extension Delegate {
    func checkWriting() {
        let v = PageEditor.make()
        func check(_ ok: Bool, _ label: String) {
            guard ok else {
                print("FAIL: " + label, v.string.debugDescription.prefix(150), v.page.text.debugDescription.prefix(150))
                exit(1)
            }
            print("PASS: " + label)
        }
        func type(_ text: String) { v.insertText(text, replacementRange: v.selectedRange()) }
        let sample = "1. Parent\n    1. Child\n        - Task\nPlain\n\tTabbed\n\t\tTwice\n10. Tenth"
        v.load(Page(sample))
        let layout = v.layoutManager!
        layout.ensureLayout(for: v.textContainer!)
        func x(_ word: String) -> CGFloat {
            let offset = (v.string as NSString).range(of: word).location
            return layout.location(forGlyphAt: layout.glyphIndexForCharacter(at: offset)).x
        }
        let rows = v.paragraphs.rows
        check(rows[0].markerOffset == x("Plain"), "top-level number starts at the plain caret margin")
        check(rows[1].markerOffset == x("Tabbed") && x("Parent") == x("Tabbed"),
              "one tab aligns the caret, nested number and parent text")
        check(rows[2].markerOffset == x("Twice") && x("Child") == x("Twice"),
              "two tabs align the caret, nested bullet and child text")
        check(x("Tenth") == x("Parent") && v.page.text == sample, "two-digit numbering keeps alignment and Markdown")
        v.load(Page("1. Parent"))
        v.prepare()
        v.insertNewline(nil)
        v.insertTab(nil)
        type("Child")
        v.insertNewline(nil)
        type("Next")
        check(v.page.text == "1. Parent\n    1. Child\n    2. Next", "Tab nests numbered lines and continues numbering")
        v.insertNewline(nil)
        v.insertBacktab(nil)
        type("Sibling")
        check(v.page.text.hasSuffix("2. Next\n2. Sibling"), "Shift-Tab resumes outer numbering")
        v.setSelectedRange((v.string as NSString).range(of: "Child\nNext"))
        v.format(.highlight)
        let nested = v.page
        v.load(nested)
        v.prepare()
        check(v.page == nested && v.string == "Parent\nChild\nNext\nSibling", "nested highlights reopen without markup")
        v.setSelectedRange(NSRange(location: 3, length: 0))
        v.prepare(resume: true)
        check(v.selectedRange().location == 3, "return to exact mid-sentence location")
        v.setSelectedRange(NSRange(location: 1, length: 4))
        v.prepare(resume: true)
        check(v.selectedRange() == NSRange(location: v.string.utf16.count, length: 0), "resume never overwrites a selection")
        v.load(Page("- Parent"))
        v.prepare()
        v.insertNewline(nil)
        v.history.undo()
        check(v.page.text == "- Parent", "undo list continuation")
        v.history.redo()
        check(v.page.text == "- Parent\n- ", "redo restores pending list item")
        v.load(Page("Yesterday\nToday\nAgain", dates: ["2025-01-01", "2025-01-02", "2025-01-02"]))
        check(v.paragraphs.rows.map(\.showsDate) == [true, true, false] &&
              v.paragraphs.rows.map(\.divider) == [false, true, false], "first day has a date label without a rule")
        v.setSelectedRange(NSRange(location: 10, length: 5))
        type("")
        check(v.paragraphs.rows.map(\.divider) == [false, false, true] && v.page.dates.count == 3,
              "blanking the first line moves the date divider")
        type("Replaced")
        check(v.paragraphs.rows.map(\.divider) == [false, true, false], "retyping restores the date divider")
        v.load(Page("\nFirst\nLast", dates: ["2025-01-01", "2025-01-02", "2025-01-02"]))
        check(v.paragraphs.rows.map(\.showsDate) == [false, true, false] &&
              !v.paragraphs.rows.contains(where: \.divider), "leading blank lines do not introduce a divider")
        v.setSelectedRange(NSRange(location: 4, length: 0))
        let band = v.writingLine!
        let glyph = v.layoutManager!.glyphIndexForCharacter(at: 4)
        let used = v.layoutManager!.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
        let caret = v.caretRect(used.offsetBy(dx: v.textContainerOrigin.x, dy: v.textContainerOrigin.y))
        check(band.minX == v.textContainerOrigin.x && band.width == v.textContainer!.containerSize.width,
              "active tint aligns with both text margins")
        check(caret.midY == band.midY && caret.height < used.height, "caret excludes line spacing and centers in tint")
        v.setSelectedRange(NSRange(location: v.string.utf16.count, length: 0))
        check(v.writingLine?.height == band.height, "tint height is identical before Return and at the end")
        for (kind, prefix) in [("plain", ""), ("bullet", "- "), ("nested number", "    1. "), ("heading", "# ")] {
            v.load(Page("1. <mark>First</mark>\n" + prefix + "\nNext"))
            v.setSelectedRange(NSRange(location: 6, length: 0))
            let empty = v.writingLine
            type("X")
            check(empty != nil && v.writingLine == empty, "typing into a blank " + kind + " row keeps its position")
            v.deleteBackward(nil)
            check(v.writingLine == empty, "erasing the last letter keeps the " + kind + " row in place")
        }
        v.load(Page("1. <mark>Parent</mark>"))
        v.prepare()
        v.insertNewline(nil)
        let startingRow = v.writingLine
        v.insertTab(nil)
        let pending = v.page
        type("X")
        v.deleteBackward(nil)
        check(v.page == pending && v.tail.level == 1 && v.writingLine == startingRow,
              "erasing the last letter in a nested final item preserves its marker and row")
        v.insertBacktab(nil)
        check(v.tail.number == 2 && v.writingLine == startingRow, "outdent keeps the active row stable")
        v.load(Page("Previous", dates: ["2025-01-01"]))
        v.prepare()
        let todayRow = v.writingLine
        type("Today")
        check(v.writingLine == todayRow && v.paragraphs.rows.last?.divider == true,
              "first character of the day leaves the caret in place")
        v.load(Page("**Bold**"))
        v.prepare()
        v.insertNewline(nil)
        type("ordinary")
        check(v.page.text == "**Bold**\nordinary", "bold ends on Return")
        v.load(Page("# Heading\n<mark>Line</mark>\n- item\n- other\nFinal"))
        v.prepare()
        var seed: UInt64 = 32567
        func next(_ bound: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1
            return Int((seed >> 16) % UInt64(bound))
        }
        for step in 0..<240 {
            let source = v.string
            let start = source.index(source.startIndex, offsetBy: next(source.count + 1))
            let end = source.index(start, offsetBy: next(min(5, source.distance(from: start, to: source.endIndex)) + 1))
            v.setSelectedRange(NSRange(start..<end, in: source))
            switch next(12) {
            case 0: v.format(.bold)
            case 1: v.format(.highlight)
            case 2: v.format(.bullet)
            case 3: v.deleteBackward(nil)
            case 4: v.insertNewline(nil)
            case 5: type("☕️\n- **text**\n")
            default: type("café")
            }
            let full = RichMarkdown.encode(v.textStorage!, tail: v.tail)
            if full != v.page.text {
                print("expected",full.debugDescription)
                check(false, "incremental Markdown at step \(step)")
            }
        }
        check(true, "240 mixed edits match full Markdown encoding")
        let viewport = PaperScrollView(frame: NSRect(x: 0, y: 0, width: 860, height: 520))
        let lines = (1...80).map { "Thought number \($0)" }.joined(separator: "\n")
        v.load(Page(lines))
        viewport.documentView = v
        v.setFrameSize(viewport.contentSize)
        v.fitPaper()
        v.sizeToFit()
        v.prepare()
        viewport.layoutSubtreeIfNeeded()
        let clip = viewport.contentView
        func relativeLine() -> CGFloat {
            ((v.writingLine?.midY ?? 0) - clip.bounds.minY) / clip.bounds.height
        }
        check(abs(relativeLine() - 0.65) < 0.025, "long pad settles at 65 percent height")
        check(abs(v.textContainer!.containerSize.width - 612) < 2, "comfortable column at default width")
        v.insertNewline(nil)
        v.revealPosition()
        check(abs(relativeLine() - 0.65) < 0.025, "new line has breathing room below")
        clip.scroll(to: NSPoint(x: 0, y: clip.bounds.minY - 55))
        let manualPosition = clip.bounds.minY
        type("Continue")
        check(clip.bounds.minY == manualPosition && v.motion.target == nil,
              "same-line typing retains the current scroll position")
        v.format(.highlight)
        check(clip.bounds.minY == manualPosition && v.motion.target == nil,
              "highlighting keeps the same scroll position")
        clip.scroll(to: .zero)
        v.setSelectedRange(NSRange(location: 6, length: 0))
        type("test")
        check(clip.bounds.minY == 0 && v.motion.target == nil, "no typewriter scrolling on earlier edits")
        viewport.setFrameSize(NSSize(width: 500, height: 340))
        viewport.layoutSubtreeIfNeeded()
        check(v.textContainerInset.width == 26, "small windows reclaim the margins")
    }
}
