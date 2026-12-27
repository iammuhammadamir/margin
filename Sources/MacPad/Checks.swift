import AppKit
import Notebook

extension Delegate {
    func runChecks() {
        show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.checkAgent()
            if CommandLine.arguments.contains("--agent-fixture") { return }
            self.checkBackupView()
            self.checkSections()
            self.checkSymbols()
            self.checkTasks()
            self.checkRichEditing()
            self.checkWriting()
            self.checkGuide()
        }
    }

    private func checkGuide() {
        let m = model!
        let original = m.shortcut
        m.shortcut = Shortcut(code: 49, modifiers: 6144, label: "⌃⌥Space")
        m.editor.insertText("Draft", replacementRange: m.editor.selectedRange())
        let selection = NSRange(location: 1, length: 3)
        m.editor.setSelectedRange(selection)
        m.showGuide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let host = self.panel.contentView!
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/guide.png"))
            }
            guard m.route == .shortcuts, self.panel.firstResponder !== m.editor else {
                print("FAIL: shortcut guide should suspend editing"); exit(1)
            }
            let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: self.panel.windowNumber, context: nil,
                characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
            self.panel.sendEvent(escape)
            guard m.route == .write, self.panel.firstResponder === m.editor,
                  m.editor.selectedRange() == selection, m.pad.page.text == "Draft" else {
                print("FAIL: restored editor selection"); exit(1)
            }
            print("PASS: shortcut guide restores editor focus, selection and draft on Escape")
            m.shortcut = original
            m.editor.insertText("", replacementRange: NSRange(location: 0, length: 5))
            self.checkNewPads()
        }
    }

    private func checkNewPads() {
        func bar(in view: NSView) -> TabBar? {
            if let value = view as? TabBar { return value }
            for child in view.subviews {
                if let result = bar(in: child) { return result }
            }
            return nil
        }
        guard let tabs = bar(in: panel.contentView!) else { print("FAIL: missing tabs"); exit(1) }
        let m = model!
        guard m.state.pads.count == 1 else { print("FAIL: new workspace"); exit(1) }
        func command(_ key: String, _ code: UInt16) {
            panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!)
        }
        command("9", 25)
        guard m.state.pads.count == 1, m.state.active == 0 else { print("FAIL: unused slot"); exit(1) }
        print("PASS: unused number does not create a pad")
        tabs.add.performClick(nil)
        guard m.state.active == 1, m.pad.name == "Pad 2" else { print("FAIL: plus button"); exit(1) }
        print("PASS: plus creates a new pad")
        command("n", 45)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard self.panel.firstResponder === m.editor, m.state.active == 2, m.pad.name == "Pad 3" else {
                print("FAIL: Command-N should focus blank pad"); exit(1)
            }
            print("PASS: Command-N focuses new pad")
            let originalEditor = m.editor
            let pad = m.pad
            command("p", 35)
            tabs.refresh()
            guard m.state.pads.count == 2, m.state.parked.first?.pad == pad,
                  !tabs.parked.isHidden, tabs.parked.title == "1",
                  (try? m.store.load()) == m.state else {
                print("FAIL: Command-P"); exit(1)
            }
            print("PASS: Command-P parks the selected pad and shows the tray")
            let menu = tabs.parkedMenu()
            menu.performActionForItem(at: 1)
            tabs.refresh()
            guard m.state.active == 2, m.state.parked.isEmpty, m.editor === originalEditor,
                  tabs.parked.isHidden else { print("FAIL: resume via tray"); exit(1) }
            print("PASS: tray restores the original editor and tab")
            m.parkPad(0)
            guard m.editor === originalEditor, m.state.active == 1 else {
                print("FAIL: park another pad"); exit(1)
            }
            m.resumePad(0)
            m.write(2)
            for _ in 3..<12 { m.newPad() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                tabs.layoutSubtreeIfNeeded()
                guard !tabs.overflow.isHidden, tabs.buttons.count == 12,
                      !tabs.buttons[11].isHidden, tabs.add.frame.maxX <= tabs.bounds.maxX else {
                    print("FAIL: tab overflow"); exit(1)
                }
                print("PASS: overflow keeps selected tab and plus visible")
                command("9", 25)
                guard m.state.active == 8 else { print("FAIL: Command-9"); exit(1) }
                print("PASS: Command-9")
                while m.state.pads.count > 4 {
                    let count = m.state.pads.count
                    m.archivePad()
                    guard m.state.pads.count < count else { print("FAIL: close empty pad"); exit(1) }
                }
                m.write(0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.checkRename(tabs) }
            }
        }
    }

    private func checkRename(_ tabs: TabBar) {
        let button = tabs.buttons[2]
        func click(_ count: Int) {
            let point = button.convert(NSPoint(x: 32, y: 13), to: nil)
            let event = NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: self.panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: count, pressure: 1)!
            button.mouseDown(with: event)
        }
        func key(_ code: UInt16) {
            let value = code == 36 ? "\r" : "\u{1b}"
            self.panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: self.panel.windowNumber, context: nil, characters: value,
                charactersIgnoringModifiers: value, isARepeat: false, keyCode: code)!)
        }
        let m = model!
        click(1)
        click(2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard m.state.active == 2, m.route == .rename,
                  let input = self.panel.firstResponder as? NSTextView, input.isFieldEditor,
                  input.selectedRange().length == 5 else {
                print("FAIL: inline field selection"); exit(1)
            }
            print("PASS: double-click selects name on inactive pad")
            input.insertText("Planning", replacementRange: input.selectedRange())
            key(36)
            guard m.pad.name == "Planning", (try? m.store.load()) == m.state, m.pad.page.isEmpty,
                  m.route == .write else { print("FAIL: saving name"); exit(1) }
            print("PASS: Return saves pad name without editing note")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                click(2)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    guard let input = self.panel.firstResponder as? NSTextView, input.isFieldEditor else {
                        print("FAIL: renaming active pad"); exit(1)
                    }
                    input.insertText("Discard", replacementRange: input.selectedRange())
                    key(53)
                    guard m.pad.name == "Planning", m.route == .write else {
                        print("FAIL: Escape should cancel"); exit(1)
                    }
                    print("PASS: Escape cancels rename")
                    m.write(0)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.checkEditor() }
                }
            }
        }
    }

    func checkEditor() {
        let m = model!
        let v = m.editor
        let path = m.store.root
        func check(_ ok: Bool, _ reason: String) {
            if !ok { print("FAIL: " + reason, v.string.debugDescription, v.page.text.debugDescription); exit(1) }
            print("PASS: " + reason)
        }
        check(panel.firstResponder === v, "initial keyboard focus")
        check(dock != nil && panel.frame == dock?.layout.panel, "Launch opens on the right")
        func commandKey(_ key: String, _ code: UInt16) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
        }
        check(Shortcut.capture(commandKey(";", 41)) == Shortcut.standard, "Command-semicolon shortcut")
        check(Shortcut.capture(commandKey(" ", 49)) == nil, "Command-Space remains available to Raycast")
        v.today = { "2025-03-22" }
        v.insertText("Try offline mode halfway through an upload.", replacementRange: v.selectedRange())
        check(m.pad.page.dates == ["2025-03-22"], "first writing date")
        v.setSelectedRange(NSRange(location: 6, length: 0))
        hide()
        show()
        check(v.selectedRange() == NSRange(location: 6, length: 0), "hide and summon preserve insertion point")
        checkDock(check: check)
        windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
        check(dock != nil && !m.dirty && (try? m.store.load()) == m.state,
              "Switching apps saves and keeps Margin docked")
        func arrow(_ code: UInt16, _ flags: NSEvent.ModifierFlags) -> NSEvent {
            let key = code == 123 ? "\u{F702}" : "\u{F703}"
            return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
        }
        check(!handle(arrow(123, .command)) && !handle(arrow(124, .command)), "Command arrows left to editor")
        check(!handle(arrow(123, [.option, .command])) && !handle(arrow(124, [.option, .command])),
              "Option-Command arrows left to editor")
        let original = m.pad
        for n in [2, 3, 4, 1] {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                characters: String(n), charactersIgnoringModifiers: String(n), isARepeat: false, keyCode: UInt16(17 + n))!
            panel.sendEvent(event)
            check(m.state.active == n - 1, "Command-\(n) selects pad \(n)")
        }
        check(m.pad == original, "number shortcuts preserve draft")
        check(v.selectedRange().location == 6, "switching tabs preserves insertion point")
        v.today = { Page.day() }
        hide()
        check((try? m.store.load()) == m.state && !m.dirty, "dismissal flushes pending edits")
        show()
        check(v.string.hasSuffix("\n") && !m.pad.page.text.hasSuffix("\n"), "transient new day")
        v.insertText("The retry works now. Check the badge next.", replacementRange: v.selectedRange())
        check(m.pad.page.dates == ["2025-03-22", Page.day()], "separate day markers")
        v.setSelectedRange(NSRange(location: 4, length: 7))
        m.keep()
        check((try? m.store.contents().entries.first?.page.text) == "offline", "keep selected words")
        check(m.keptEntry?.page.text == "offline", "selection has a persistent filled bookmark")
        m.keep()
        check(m.route == .kept(m.keptEntry!.url) && (try? m.store.contents().entries.count) == 1,
              "second click opens the saved selection without duplicating it")
        m.back()
        v.prepare()
        check(m.keptEntry == nil, "kept selection does not mark the full page")
        m.write(1)
        m.editor.insertText("Other pad", replacementRange: m.editor.selectedRange())
        m.flush()
        check((try? m.store.load()) == m.state, "saved state")
        m.write(0)
        m.message = nil
        v.insertText("\nReview\n- Test **offline** mode", replacementRange: v.selectedRange())
        v.setSelectedRange((v.string as NSString).range(of: "Review"))
        v.format(.heading)
        v.prepare()
        check(!v.string.contains("#") && v.page.text.contains("# Review"), "heading rendered without markup")
        check(v.string.hasSuffix("Review\nTest offline mode") && v.page.text.hasSuffix("- Test **offline** mode"),
              "bold and bullet are attributes, not characters")
        let target = (v.string as NSString).range(of: "Test offline mode")
        v.setSelectedRange(NSRange(location: target.location + 5, length: 0))
        v.format(.highlight)
        check(v.page.text.contains("- <mark>Test **offline** mode</mark>"), "highlight current line")
        v.format(.highlight)
        check(!v.page.text.contains("<mark>"), "toggle highlight off")
        v.format(.highlight)
        v.prepare()
        let loaded = PageEditor.make()
        loaded.load(v.page)
        check(loaded.string == v.string && loaded.page == v.page, "rich Markdown round trip")
        check(v.page.dates.first == "2025-03-22", "heading preserves other dates")
        m.keep()
        check(m.keptEntry?.page == m.pad.page, "whole page bookmark")
        let reader = SavedPage(page: m.keptEntry!.page).makeReader()
        check(!reader.isEditable && reader.string == v.string &&
              reader.textStorage?.attribute(.backgroundColor, at: target.location, effectiveRange: nil) != nil,
              "saved note displays the same highlighted text without Markdown")
        m.flush()
        let reloaded = try! Model(store: m.store)
        check(reloaded.keptEntry?.page == m.pad.page, "bookmark after relaunch")
        m.parkPad(2)
        m.message = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let host = self.panel.contentView!
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/preview.png"))
            }
            check(self.panel.firstResponder === v, "focus after parking an inactive tab")
            m.resumePad(0)
            m.write(0)
            v.insertNewline(nil)
            check(m.keptEntry == nil, "editing enables keeping the new version")
            check(v.page.text.hasSuffix("\n- ") && v.string.hasSuffix("\n"), "continue bullet")
            v.insertNewline(nil)
            check(v.string.hasSuffix("mode\n"), "leave bullet")
            v.format(.number)
            v.insertText("One", replacementRange: v.selectedRange())
            v.insertNewline(nil)
            check(v.page.text.hasSuffix("1. One\n2. ") && v.string.hasSuffix("One\n"), "continue numbering")
            v.insertText("Two", replacementRange: v.selectedRange())
            v.setSelectedRange((v.string as NSString).range(of: "One"))
            v.format(.bold)
            check(v.page.text.hasSuffix("1. **One**\n2. Two") && v.string.hasSuffix("One\nTwo"), "bold selection")
            v.format(.bold)
            check(v.page.text.hasSuffix("1. One\n2. Two"), "remove bold")
            let both = (v.string as NSString).range(of: "One\nTwo")
            v.setSelectedRange(both)
            v.format(.bullet)
            check(v.page.text.hasSuffix("- One\n- Two") && v.string.hasSuffix("One\nTwo"), "format multiple lines")
            check(m.state.pads[1].page.text == "Other pad", "independent pad text")
            v.history.undo()
            check(m.state.pads[1].page.text == "Other pad" && !v.page.text.hasSuffix("- Two"), "undo isolated to current pad")
            v.history.redo()
            check(v.page.text.hasSuffix("- One\n- Two"), "redo formatting")
            v.prepare()
            v.insertText("\n", replacementRange: v.selectedRange())
            v.format(.bold)
            for c in "hello" { v.insertText(String(c), replacementRange: v.selectedRange()) }
            v.format(.bold)
            v.insertText("!", replacementRange: v.selectedRange())
            check(v.page.text.hasSuffix("**hello**!") && v.string.hasSuffix("hello!"), "bold while typing")
            v.setSelectedRange(NSRange(location: 0, length: 0))
            v.format(.heading)
            check(v.page.dates.first == "2025-03-22", "editing yesterday retains date")
            let old = m.pad
            let neighbor = m.state.pads[1]
            m.archivePad()
            check(m.state.pads.count == 3 && m.pad == neighbor, "archive removes only current pad")
            m.editor.insertText(" retained", replacementRange: m.editor.selectedRange())
            check(m.state.pads[0].page.text == "Other pad retained", "editor remains bound after shifting")
            let note = try! m.store.contents().entries.first(where: { $0.archive })!
            m.newPad(restoring: Pad(note.source, page: note.page))
            check(m.pad == old && m.state.pads[0].page.text == "Other pad retained",
                  "restore opens copy without replacing another pad")
            check((try? m.store.load()) == m.state, "relaunch preserves dynamic tabs")
            let registration = self.hotKey.register(m.shortcut)
            print(registration ? "PASS: registered " + m.shortcut.label : "CONFLICT: " + m.shortcut.label)
            self.checkTaskControls()
            self.checkSectionControls()
            self.captureDockPreview {
                UserDefaults.standard.removePersistentDomain(forName: self.testDomain)
                try? FileManager.default.removeItem(at: path)
                NSApp.terminate(nil)
            }
        }
    }
}
