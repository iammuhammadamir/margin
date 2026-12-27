import AppKit
import Notebook

extension Delegate {
    private func taskCheck(_ ok: Bool, _ label: String) {
        guard ok else { print("FAIL: " + label); exit(1) }
        print("PASS: " + label)
    }

    func checkTasks() {
        checkMidnightTasks()
        let v = PageEditor.make()
        let day = Page.day()
        func type(_ text: String) { v.insertText(text, replacementRange: v.selectedRange()) }
        func struck(_ i: Int) -> Bool {
            v.textStorage?.attribute(.strikethroughStyle, at: i, effectiveRange: nil) != nil
        }
        let sample = Page("- [ ] <mark>Test **edits**</mark>\n    - [x] Launch 🚀\nPlain text\n- [ ] Next",
                          dates: ["2025-02-25", day, day, day])
        v.load(sample)
        v.prepare()
        taskCheck(v.string == "Test edits\nLaunch 🚀\nPlain text\nNext" && v.page == sample &&
                  v.paragraphs.openTasks == 2, "to-dos round trip with dates, nesting, highlights and bold")
        taskCheck(!struck(0) && struck(11) && !struck(22), "strike only completed to-dos")
        let caret = NSRange(location: 2, length: 0)
        v.setSelectedRange(caret)
        v.format(.completion)
        taskCheck(v.paragraphs.openTasks == 1 && struck(0) && v.selectedRange() == caret &&
                  v.page.text.hasPrefix("- [x] <mark>Test **edits**</mark>"), "check an item in place")
        v.history.undo()
        taskCheck(v.page == sample && v.paragraphs.openTasks == 2 && !struck(0), "undo task completion")
        v.history.redo()
        taskCheck(struck(0) && v.paragraphs.openTasks == 1, "redo task completion")
        v.setSelectedRange(caret)
        v.format(.todo)
        taskCheck(!struck(0) && v.page.text.hasPrefix("<mark>Test **edits**</mark>"), "remove checkbox without losing rich text")
        v.load(Page())
        v.prepare()
        v.format(.todo)
        taskCheck(v.page.text == "- [ ] " && v.paragraphs.openTasks == 0, "empty checkbox adds no reminder")
        type("Call")
        v.format(.completion)
        v.insertNewline(nil)
        taskCheck(v.page.text == "- [x] Call\n- [ ] " && v.paragraphs.openTasks == 0,
                  "Return after a completed item continues with an empty unchecked item")
        type("Email")
        taskCheck(!struck(5) && v.paragraphs.openTasks == 1, "count after typing into a new task")
        v.insertNewline(nil)
        v.insertNewline(nil)
        type("Ordinary")
        taskCheck(v.page.text == "- [x] Call\n- [ ] Email\nOrdinary", "exit checklist with Return")
        v.load(Page("Read\n- [x] Build\nShip"))
        v.setSelectedRange(NSRange(location: 0, length: v.string.utf16.count))
        v.format(.todo)
        taskCheck(v.page.text == "- [ ] Read\n- [x] Build\n- [ ] Ship" && v.paragraphs.openTasks == 2,
                  "convert selection without reopening finished items")
        v.format(.completion)
        taskCheck(v.paragraphs.openTasks == 0 && struck(0) && struck(11), "complete a selection")
        v.format(.todo)
        taskCheck(v.page.text == "Read\nBuild\nShip" && !struck(0), "toggle selected lines back to text")
        v.load(Page())
        v.prepare()
        for c in "- [ ] Review" { type(String(c)) }
        taskCheck(v.string == "Review" && v.paragraphs.openTasks == 1, "typed Markdown becomes a checkbox")
        v.load(sample)
        v.setSelectedRange(caret)
        v.nextOpenTask()
        taskCheck(v.selectedRange().location == (v.string as NSString).range(of: "Next").location,
                  "remaining count skips finished and plain lines")
        v.nextOpenTask()
        taskCheck(v.selectedRange().location == 0, "remaining count wraps to first task")
        v.layoutManager?.ensureLayout(for: v.textContainer!)
        let nested = v.checkboxRect(v.paragraphs.rows[1])!
        taskCheck(v.checkbox(at: NSPoint(x: nested.midX, y: nested.midY)) == 11,
                  "nested checkbox under a date divider uses the drawn position")
        v.setSelectedRange(NSRange(location: 0, length: v.string.utf16.count))
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        v.copySelection(to: clipboard)
        let copy = PageEditor.make()
        copy.pasteText(from: clipboard)
        taskCheck(copy.page.text == sample.text && copy.paragraphs.openTasks == 2 &&
                  clipboard.string(forType: .string) == v.string, "copy checklist between pads without plain text markup")
        copy.setSelectedRange(NSRange(location: 0, length: copy.string.utf16.count))
        copy.deleteBackward(nil)
        taskCheck(copy.paragraphs.openTasks == 0 && copy.string.isEmpty, "deleting all tasks clears the reminder")
        let reader = SavedPage(page: sample).makeReader()
        reader.format(.completion)
        taskCheck(reader.page == sample && reader.textStorage?.attribute(.strikethroughStyle, at: 11, effectiveRange: nil) != nil,
                  "kept copies retain checklist state and stay read-only")
    }

    private func checkMidnightTasks() {
        let v = PageEditor.make()
        let yesterday = "2026-12-22", today = "2026-12-23"
        v.today = { yesterday }
        v.load(Page("- [ ] Parent\n    - [ ] First"))
        v.prepare()
        let first = v.writingLine!.minY
        v.insertNewline(nil)
        let step = v.writingLine!.minY - first
        func type(_ text: String) { v.insertText(text, replacementRange: v.selectedRange()) }
        type("Second")
        v.today = { today }
        let second = v.writingLine!.minY
        v.insertNewline(nil)
        let pending = v.writingLine!
        taskCheck(step > 0 && pending.minY - second == step && v.tail.level == 1,
                  "Return across midnight keeps nested task spacing")
        let saved = v.page
        v.load(saved)
        v.prepare()
        taskCheck(v.page == saved && v.writingLine == pending, "reopening a pending task keeps its position")
        type("T")
        taskCheck(v.writingLine == pending && v.paragraphs.rows.last?.divider == false &&
                  v.page.dates == [yesterday, yesterday, yesterday, today],
                  "first letter stays in place and keeps the actual task date")
        v.deleteBackward(nil)
        taskCheck(v.writingLine == pending && v.page == saved, "erasing the task leaves the checkbox in place")
        type("Third")
        v.insertNewline(nil)
        taskCheck(v.writingLine!.minY - pending.minY == step, "further tasks continue without a date gap")
        v.insertNewline(nil)
        taskCheck(v.tail.level == 0 && v.writingLine!.minY - pending.minY == step,
                  "outdenting a continued task keeps its position")
        v.insertNewline(nil)
        let plain = v.writingLine
        type("New entry")
        taskCheck(v.writingLine == plain && v.paragraphs.rows.map(\.divider) == [false, false, false, false, true],
                  "the date divider appears at the first paragraph after the checklist")
        let joined = Page("- [x] Earlier\n- [ ] First\n- [ ] Second\n- [ ] Third\nNew entry",
                          dates: [yesterday, today, today, today, today])
        v.load(joined)
        v.setSelectedRange(NSRange(location: 0, length: 0))
        v.format(.todo)
        taskCheck(v.paragraphs.rows.map(\.divider) == [false, true, false, false, false],
                  "separating the old task restores the date above today's checklist")
        v.history.undo()
        taskCheck(v.page == joined && v.paragraphs.rows.map(\.divider) == [false, false, false, false, true],
                  "rejoining a checklist moves the date past all its items")
        v.load(Page("- [ ] Yesterday\n\n- [ ] Today", dates: [yesterday, yesterday, today]))
        taskCheck(v.paragraphs.rows.last?.divider == true, "a blank line keeps separate checklists dated")
    }

    func checkTaskControls() {
        let m = model!
        let v = m.editor
        func press(_ key: String, _ code: UInt16) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
                timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
            panel.sendEvent(event)
        }
        v.setSelectedRange(NSRange(location: 0, length: v.string.utf16.count))
        v.insertText("# Release notes\nCheck the offline flow\n- [x] Update keyboard shortcuts\n- [ ] Test on a second display\n\nWrite down what changed.", replacementRange: v.selectedRange())
        let location = (v.string as NSString).range(of: "Check").location
        v.setSelectedRange(NSRange(location: location, length: 0))
        let oldShortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "T",
            charactersIgnoringModifiers: "T", isARepeat: false, keyCode: 17)!
        taskCheck(!handle(oldShortcut), "old task shortcut is unbound")
        for c in "[] " { v.insertText(String(c), replacementRange: v.selectedRange()) }
        taskCheck(v.paragraphs.openTasks == 2 && v.page.text.contains("- [ ] Check"), "brackets convert an existing line")
        press("\r", 36)
        taskCheck(v.paragraphs.openTasks == 1 && v.page.text.contains("- [x] Check"), "Shift-Command-Return toggles completion")
        v.setSelectedRange(NSRange(location: v.string.utf16.count, length: 0))
        let previous = v.selectedRange()
        v.layoutManager?.ensureLayout(for: v.textContainer!)
        let rect = v.checkboxRect(v.paragraphs.rows[1])!
        let point = NSPoint(x: rect.midX, y: rect.midY)
        taskCheck(v.checkbox(at: point) == location && v.checkbox(at: NSPoint(x: point.x + 25, y: point.y)) == nil,
                  "checkbox hit area excludes text")
        let click = NSEvent.mouseEvent(with: .leftMouseDown, location: v.convert(point, to: nil), modifierFlags: [],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        v.mouseDown(with: click)
        taskCheck(v.paragraphs.openTasks == 2 && v.selectedRange() == previous && m.pad.page.text.contains("- [ ] Check"),
                  "click checkbox without moving the caret")
        m.flush()
        let restored = try! Model(store: m.store)
        taskCheck(restored.editor.paragraphs.openTasks == 2 && restored.pad.page == m.pad.page,
                  "to-do state and remaining count survive relaunch")
    }
}
