import AppKit
import Notebook

extension Delegate {
    func checkSections() {
        let v = PageEditor.make()
        let day = "2026-12-15"
        v.today = { day }
        func type(_ text: String) {
            for c in text {
                if c == "\n" { v.insertNewline(nil) }
                else { v.insertText(String(c), replacementRange: v.selectedRange()) }
            }
        }
        func check(_ condition: Bool, _ message: String) {
            if !condition {
                print("FAIL: " + message, v.page, v.selectedRange(), v.paragraphs.rows.map(\.fold))
                exit(1)
            }
            print("PASS: " + message)
        }
        func go(_ offset: Int) { v.setSelectedRange(NSRange(location: offset, length: 0)) }
        func rect(_ index: Int) -> CGRect {
            v.layoutManager!.ensureLayout(for: v.textContainer!)
            return v.layoutManager!.lineFragmentRect(forGlyphAt:
                v.layoutManager!.glyphIndexForCharacter(at: v.paragraphs.rows[index].visible), effectiveRange: nil)
        }
        v.load(Page())
        v.prepare()
        type("/toggle ")
        check(v.string.isEmpty && v.tail.fold == .title, "slash command creates an empty toggle title")
        type("Plan\nFirst\n[] Call\n")
        check(v.tail.taskDone == false && v.tail.fold == .body, "to-dos continue inside the fold")
        v.insertNewline(nil)
        check(v.tail.fold == .body && !v.tail.list, "Return exits the list first")
        v.insertNewline(nil)
        type("Outside")
        check(v.page.text == "Plan\nFirst\n- [ ] Call\nOutside" && v.page.sections == [PadSection(title: 0, bodyCount: 2)],
              "second Return exits without swallowing the next note")
        let opened = v.page
        let task = v.paragraphs.rows[2].visible
        let outside = v.paragraphs.rows[3].visible
        let original = rect(3)
        go(task)
        v.toggleSection()
        check(v.selectedRange().location == 4 && v.page.sections?.first?.folded == true &&
              v.page.text == opened.text && v.page.dates == opened.dates, "fold from body keeps text, dates and caret safe")
        check(rect(1).height == 0 && rect(2).height == 0 && rect(3).minY < original.minY &&
              abs(rect(3).minY - rect(0).maxY) < 1, "fold consumes zero height")
        let closed = v.page
        check(v.paragraphs.openTasks == 1 && v.checkboxRect(v.paragraphs.rows[2]) == nil,
              "folded task counts but cannot be clicked through")
        v.moveRight(nil)
        check(v.selectedRange().location == outside, "right arrow skips folded text")
        v.moveLeft(nil)
        check(v.selectedRange().location == 4, "left arrow skips folded text")
        go(outside)
        v.deleteBackward(nil)
        check(v.page == closed && v.selectedRange().location == 4, "Backspace after a closed section does not merge")
        v.insertNewline(nil)
        check(v.page.text == "Plan\nFirst\n- [ ] Call\n\nOutside" && v.page.sections == closed.sections &&
              v.paragraph(at: v.selectedRange().location).fold == .plain, "closed title Return inserts outside")
        v.load(closed)
        v.prepare()
        check(v.page == closed && rect(1).height == 0, "fold state survives reload")
        v.nextOpenTask()
        check(v.selectedRange().location == task && v.page == opened && rect(3) == original,
              "task jump expands the owner and restores spacing")
        go(0)
        v.deleteBackward(nil)
        check(v.page.text == opened.text && v.page.sections == nil, "Backspace on title unwraps safely")
        v.load(closed)
        v.setSelectedRange(NSRange(location: 0, length: v.string.utf16.count))
        v.deleteBackward(nil)
        check(v.page == opened, "destructive selection reveals hidden writing before editing")
        v.load(Page("Before\n- One\n- **Two**\nAfter"))
        v.setSelectedRange((v.string as NSString).range(of: "One\nTwo"))
        v.createSection()
        type("Options")
        check(v.page.text == "Before\nOptions\n- One\n- **Two**\nAfter" &&
              v.page.sections == [PadSection(title: 1, bodyCount: 2)], "wrap selected paragraphs with rich text intact")
        v.insertNewline(nil)
        check(v.selectedRange().location == v.paragraphs.rows[2].visible && v.page.sections?.first?.bodyCount == 2,
              "Return from a wrapped title enters the first existing child")
        v.toggleSection()
        go(0)
        type("More\n")
        check(v.page.sections == [PadSection(title: 2, bodyCount: 2, folded: true)], "edits above shift the section safely")
        v.load(Page())
        v.prepare()
        type("/toggle Journal\nDraft")
        v.toggleSection()
        let lastClosed = v.page
        v.load(lastClosed)
        v.prepare()
        check(v.selectedRange().location == 7, "opening a pad ending in a fold never lands on a hidden line")
        v.insertNewline(nil)
        type("Next")
        check(v.page.text == "Journal\nDraft\nNext" && v.page.sections == lastClosed.sections,
              "Return below the last folded title appends ordinary text")
        v.load(lastClosed)
        v.today = { "2026-12-16" }
        v.prepare()
        type("Tomorrow")
        check(v.page.text == "Journal\nDraft\nTomorrow" && v.page.dates == [day, day, "2026-12-16"] &&
              v.page.sections == lastClosed.sections, "new day starts outside yesterday's section")
        v.load(closed)
        let reader = SavedPage(page: closed).makeReader()
        check(reader.page == opened && !reader.isEditable, "library opens all text for search without changing the snapshot")
        v.setSelectedRange(NSRange(location: task, length: 4))
        check(v.page == opened, "search selection reveals folded text")
        v.load(opened)
        go(task)
        type("A")
        v.toggleSection()
        v.history.undo()
        check(v.page.text == opened.text && v.page.sections == opened.sections,
              "undo inside a hidden section reveals the edit")
        v.history.redo()
        check(v.page.text.contains("ACall"), "redo inside a section restores task text")
        v.load(opened)
        go(0)
        v.unwrapSection()
        v.history.undo()
        check(v.page == opened, "undo restores an unwrapped section")
        v.load(closed)
        go(2)
        type("X")
        check(v.page.text.hasPrefix("PlXan") && v.page.sections == closed.sections && rect(1).height == 0,
              "renaming a folded section keeps its children hidden")
        v.load(opened)
        go(5)
        v.insertNewline(nil)
        check(v.page.sections?.first?.bodyCount == 3 && v.paragraphs.rows[1].blank, "mid-body blank line stays inside")
        v.load(closed)
        go(4)
        v.moveDown(nil)
        check(v.selectedRange().location >= outside, "down arrow lands after a closed section")
        v.moveUp(nil)
        check(v.selectedRange().location <= 4, "up arrow skips hidden rows")
        v.load(Page())
        v.prepare()
        type("Not /toggle ")
        check(v.string == "Not /toggle " && v.page.sections == nil, "inline command stays literal")
    }

    func checkSectionControls() {
        let v = model.editor
        let sample = Page("Review offline mode\n- [ ] Retry the upload\n- Check the badge\nNext steps\n- [ ] Test the release build\n- [x] Update the docs\n\nPick this up after lunch.",
                          dates: Array(repeating: Page.day(), count: 8),
                          sections: [PadSection(title: 0, bodyCount: 2), PadSection(title: 3, bodyCount: 2)])
        v.load(sample)
        v.prepare()
        v.layoutManager!.ensureLayout(for: v.textContainer!)
        let box = v.sectionBox(v.paragraphs.rows[3])!
        let event = NSEvent.mouseEvent(with: .leftMouseDown,
            location: v.convert(NSPoint(x: box.midX, y: box.midY), to: nil), modifierFlags: [],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        v.mouseDown(with: event)
        guard v.page.sections?.last?.folded == true else { print("FAIL: fold chevron click"); exit(1) }
        print("PASS: fold chevron click")
        v.setSelectedRange(NSRange(location: v.paragraphs.rows[3].visible, length: 0))
        guard model.inSection else { print("FAIL: section menu when caret enters"); exit(1) }
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .option],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "t",
            charactersIgnoringModifiers: "t", isARepeat: false, keyCode: 17)!
        panel.sendEvent(key)
        guard v.page.sections == sample.sections else { print("FAIL: fold shortcut"); exit(1) }
        panel.sendEvent(key)
        v.setSelectedRange(NSRange(location: v.string.utf16.count, length: 0))
        guard !model.inSection else { print("FAIL: section menu when caret exits"); exit(1) }
        print("PASS: section menu follows the caret")
        print("PASS: Option-Command-T toggles section")
    }
}
