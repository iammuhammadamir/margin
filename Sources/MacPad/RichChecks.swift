import AppKit
import Notebook

extension Delegate {
    func checkRichEditing() {
        let view = PageEditor.make()
        func check(_ ok: Bool, _ label: String) {
            guard ok else {
                print("FAIL: " + label, view.string.debugDescription, view.page.text.debugDescription)
                exit(1)
            }
            print("PASS: " + label)
        }
        func type(_ text: String) {
            for char in text { view.insertText(String(char), replacementRange: view.selectedRange()) }
        }
        let sample = Page("# Heading\n- This is **bold** text\n1. Test\n2. Next\n- ", dates: Array(repeating: Page.day(), count: 5))
        view.load(sample)
        view.prepare()
        check(view.page == sample && view.string == "Heading\nThis is bold text\nTest\nNext\n", "read old Markdown with no marker positions")
        let word = (view.string as NSString).range(of: "bold")
        view.setSelectedRange(NSRange(location: word.location - 1, length: 0))
        for _ in 0..<6 { view.moveRight(nil) }
        check(view.selectedRange().location == NSMaxRange(word) + 1, "arrow keys cross only visible letters")
        view.moveLeft(nil)
        view.deleteBackward(nil)
        check(view.page.text.contains("**bol** text"), "backspace deletes a letter across bold boundary")
        view.load(Page())
        view.prepare()
        type("# Header")
        view.insertNewline(nil)
        type("A **bold** word")
        check(view.string == "Header\nA bold word" && view.page.text == "# Header\nA **bold** word", "typed heading and bold")
        view.setSelectedRange(NSRange(location: 0, length: view.string.utf16.count))
        view.format(.highlight)
        check(view.page.text == "# <mark>Header</mark>\n<mark>A **bold** word</mark>", "highlight applies to selected lines")
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        view.copySelection(to: board)
        check(board.string(forType: .string) == "Header\nA bold word", "plain clipboard omits markup")
        let destination = PageEditor.make()
        destination.pasteText(from: board)
        check(destination.page.text == view.page.text && destination.string == view.string,
              "copy between pads preserves rich formatting")
        view.format(.highlight)
        check(view.page.text == "# Header\nA **bold** word", "remove multiline highlight")
        view.load(Page())
        view.prepare()
        view.format(.heading)
        type("New")
        view.insertNewline(nil)
        view.format(.bullet)
        type("bullet")
        view.insertNewline(nil)
        type("next")
        view.insertNewline(nil)
        view.insertNewline(nil)
        type("plain")
        check(view.page.text == "# New\n- bullet\n- next\nplain", "format before typing and exit list")
        view.load(Page("a\nb\nc"))
        view.setSelectedRange(NSRange(location: 2, length: 0))
        view.format(.highlight)
        check(view.page.text == "a\n<mark>b</mark>\nc", "highlight leaves neighbors unchanged")
        view.setSelectedRange(NSRange(location: 3, length: 0))
        view.insertNewline(nil)
        type("ordinary")
        check(view.page.text == "a\n<mark>b</mark>\nordinary\nc", "highlight stops on Return")
        view.load(Page("## 👋🏼 Hi\nSome **words**"))
        check(view.string == "👋🏼 Hi\nSome words", "Unicode heading")
        view.setSelectedRange(NSRange(location: 0, length: view.string.utf16.count))
        view.insertText("1. **One**\n2. Two", replacementRange: view.selectedRange())
        check(view.page.text == "1. **One**\n2. Two" && view.string == "One\nTwo", "pasted numbered Markdown")
        let title = String(repeating: "a", count: 120)
        check(RichMarkdown.title(for: Page("# <mark>**\(title)**</mark>"), fallback: "") == String(title.prefix(100)),
              "long library titles render before truncation")
    }
}
