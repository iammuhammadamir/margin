import AppKit
import Notebook

extension Delegate {
    func checkSymbols() {
        let v = PageEditor.make()
        func type(_ text: String) {
            for c in text { v.insertText(String(c), replacementRange: v.selectedRange()) }
        }
        func start(_ text: String = "") {
            v.load(Page(text, dates: Array(repeating: Page.day(), count: text.components(separatedBy: "\n").count)))
            v.prepare()
        }
        func check(_ ok: Bool, _ label: String) {
            guard ok else {
                print("FAIL: " + label, v.string.debugDescription, v.page.text.debugDescription, v.selectedRange())
                exit(1)
            }
            print("PASS: " + label)
        }
        for (raw, output) in [("->","→"), ("<-","←"), ("<->","↔"), ("=>","⇒"),
                              ("(v)","✓"), ("(x)","✗"), ("(!)","⚠"), ("(*)","★")] {
            start("Plan 🚀 ")
            type(raw)
            check(v.string.hasSuffix(raw), "wait for a delimiter after " + raw)
            type(" ")
            check(v.string == "Plan 🚀 " + output + " " && v.page.text == v.string,
                  "convert on Space " + output)
            v.deleteBackward(nil)
            check(v.string == "Plan 🚀 " + raw, "immediate Backspace restores " + raw)
            type(" ")
            check(v.string.hasSuffix(raw + " "), "keep literal after reverting " + raw)
            start()
            type(raw)
            v.insertNewline(nil)
            check(v.string == output + "\n", "convert on Return " + output)
            v.deleteBackward(nil)
            check(v.string == raw, "revert Return " + raw)
        }

        start()
        let literal = "fn(x) test(v) key(*) value(!) --> ... != >= foo[] "
        type(literal)
        check(v.string == literal, "preserve code and unrequested punctuation")
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        start()
        clipboard.setString("-> (v) <-> (!) (*) (x) =>", forType: .string)
        v.pasteText(from: clipboard)
        type(" ")
        check(v.string == "-> (v) <-> (!) (*) (x) => ", "preserve pasted symbols even before a typed space")
        start()
        v.symbolsEnabled = { false }
        type("-> (!) ")
        check(v.string == "-> (!) ", "Smart Symbols switch disables arrows and status marks")
        v.symbolsEnabled = { true }

        start()
        type("[] ")
        check(v.string.isEmpty && v.tail.taskDone == false && v.page.text == "- [ ] ", "brackets on an empty row")
        v.deleteBackward(nil)
        check(v.string == "[]" && v.page.text == "[]", "restore literal brackets with Backspace")
        type(" ")
        check(v.string == "[] ", "allow literal brackets after reverting")
        start()
        type("[] Ship -> ")
        check(v.page.text == "- [ ] Ship → " && v.paragraphs.openTasks == 1, "arrows inside tasks")
        type("(v)")
        v.insertNewline(nil)
        check(v.page.text == "- [ ] Ship → ✓\n- [ ] " && v.tail.taskDone == false, "Return continues task after status mark")
        v.deleteBackward(nil)
        check(v.page.text == "- [ ] Ship → (v)" && v.paragraphs.openTasks == 1, "reverting Return removes empty task")
        start("    - <mark>Ship **it**</mark>")
        v.setSelectedRange(NSRange(location: 0, length: 0))
        type("[] ")
        check(v.page.text == "    - [ ] <mark>Ship **it**</mark>", "preserve nested indentation and formatting")
        v.deleteBackward(nil)
        check(v.page.text == "    - <mark>[]Ship **it**</mark>", "restore nested list on Backspace")
        start("1. Draft here")
        v.setSelectedRange(NSRange(location: 6, length: 0))
        type("<->")
        v.insertNewline(nil)
        check(v.page.text == "1. Draft ↔\n2. here" && v.selectedRange().location == 8,
              "convert before existing text and continue numbering")
        v.deleteBackward(nil)
        check(v.page.text == "1. Draft <->here" && v.selectedRange().location == 9,
              "restore text and caret across a numbered split")
        // Simulate separate keystroke events inside this single smoke-test event.
        let undoView = PageEditor.make()
        undoView.history.groupsByEvent = false
        for c in "-> " {
            undoView.history.beginUndoGrouping()
            undoView.insertText(String(c), replacementRange: undoView.selectedRange())
            undoView.history.endUndoGrouping()
        }
        undoView.history.undo()
        check(undoView.string == "->", "Undo reverses a symbol conversion")
        undoView.history.redo()
        check(undoView.string == "→ ", "Redo restores the symbol")
        start()
        type("-> A")
        v.deleteBackward(nil)
        check(v.string == "→ ", "later edits cancel shortcut reversal")
        start()
        type("- Note")
        v.insertNewline(nil)
        v.insertTab(nil)
        type("Nested")
        check(v.paragraphs.rows.map(\.label) == ["•", "◦"] && v.page.text == "- Note\n    - Nested",
              "solid and hollow round list marks with Markdown preserved")
    }
}
