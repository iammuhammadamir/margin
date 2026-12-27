import AppKit
import SwiftUI
import Notebook

final class PadPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var keyAction: ((NSEvent) -> Bool)?
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && keyAction?(event) == true { return }
        super.sendEvent(event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if keyAction?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let hotKey = HotKey()
    var dock: DockSession?
    var agentListener: AgentListener?
    let testDomain = "relay.test." + UUID().uuidString
    let presentation = Presentation()
    var model: Model!
    var panel: PadPanel!
    let testing = CommandLine.arguments.contains("--smoke-test")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let root = testing ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            : base.appendingPathComponent("Relay/Notebook")
        do {
            model = try Model(store: Store(root: root), backupDefaults: testing ? UserDefaults(suiteName: testDomain)! : .standard)
        } catch {
            let alert = NSAlert(error: error)
            alert.informativeText += "\nMargin left your files untouched. Check \(root.path)."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        panel = PadPanel(contentRect: .zero,
                         styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        panel.delegate = self
        panel.title = "Margin"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
        panel.isMovable = false
        panel.animationBehavior = .none
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        let hosting = NSHostingView(rootView: PanelView(model: model, presentation: presentation).ignoresSafeArea())
        hosting.sizingOptions = []
        panel.contentView = hosting
        model.panel = panel
        panel.keyAction = { [weak self] event in self?.handle(event) ?? false }
        hotKey.toggle = { [weak self] in self?.toggle() }
        presentation.hide = { [weak self] in self?.hide() }
        if testing {
            DispatchQueue.main.async { self.runChecks() }
            return
        }
        do {
            agentListener = try AgentListener(directory: base.appendingPathComponent("Relay/IPC"), model: model)
        } catch { model.agentUnavailable = true }
        model.backup.showBackup = { [weak self] in
            guard let self else { return }
            if !panel.isVisible { show() }
            if !model.conflict { model.route = .backup }
        }
        model.backup.restoreShortcut = { [weak self] shortcut in
            guard let self else { return }
            guard shortcut.modifiers != 0, shortcut.code <= 127, hotKey.register(shortcut) else {
                model.warning = "The saved shortcut is unavailable. Margin kept this Mac’s shortcut."
                return
            }
            model.shortcut = shortcut
            UserDefaults.standard.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut")
        }
        model.backup.start(model: model)
        model.conflict = !hotKey.register(model.shortcut)
        if !CommandLine.arguments.contains("--hidden") || model.conflict { show() }
    }

    func show() {
        if dock == nil {
            let pointerScreen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            guard let screen = pointerScreen ?? NSScreen.main else { return }
            dock = DockSession(panel: panel, screen: screen)
            if model.conflict {
                model.route = .preferences
                model.recording = true
            } else { model.write() }
            panel.contentView?.layoutSubtreeIfNeeded()
        }
        if !testing {
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            panel.makeKeyAndOrderFront(nil)
            dock?.startFitting(presentation)
        }
        if model.route == .write {
            panel.makeFirstResponder(model.editor)
            model.editor.revealPosition()
        }
    }

    func toggle() {
        if dock != nil && panel.isVisible && !NSApp.isHidden { hide() } else { show() }
    }

    func hide() {
        model.finishRename(save: true, refocus: false)
        guard model.flush(), !model.conflict else { return }
        panel.orderOut(nil)
        exitDock()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { hide(); return false }
    func windowDidResignKey(_ notification: Notification) { model?.flush() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if panel != nil { show() }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model?.flush() == false {
            show()
            return .terminateCancel
        }
        exitDock()
        DockWindows.waitForRestore()
        return .terminateNow
    }

    func handle(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let flags = event.modifierFlags.intersection([.control, .option, .command, .shift])
        if event.keyCode == 53 {
            if (panel.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
            if model.route == .write { hide() } else { model.back() }
            return true
        }
        if model.route == .rename && (event.keyCode == 36 || event.keyCode == 76) {
            if (panel.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
            model.finishRename(save: true)
            return true
        }
        if flags == .command && key == "q" { NSApp.terminate(nil); return true }
        if model.recording {
            if let shortcut = Shortcut.capture(event), hotKey.register(shortcut) {
                model.shortcut = shortcut
                UserDefaults.standard.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut")
                model.recording = false
                model.conflict = false
                model.warning = nil
                model.write()
                model.toast("Shortcut changed")
            } else { model.warning = "Choose another combination. Try Control + Option and a letter." }
            return true
        }
        if model.route == .write {
            if flags == [.command, .option] && event.keyCode == 17 {
                if !event.isARepeat { model.editor.toggleSection() }
                return true
            }
            if flags == .command && key == "b" { model.editor.format(.bold); return true }
            if flags == [.command, .shift] {
                switch event.keyCode {
                case 36, 76:
                    if !event.isARepeat { model.editor.format(.completion) }
                    return true
                case 37: model.editor.format(.highlight); return true
                case 4: model.editor.format(.heading); return true
                case 28: model.editor.format(.bullet); return true
                case 26: model.editor.format(.number); return true
                default: break
                }
            }
        }
        if flags == [.command, .shift], key == "z", let u = panel.firstResponder?.undoManager {
            u.redo()
            return true
        }
        guard flags == .command else { return false }
        switch key {
        case "w": hide()
        case "k": if !model.conflict { model.openLibrary() }
        case ",": model.route = .preferences
        case "p" where model.route == .write:
            if !event.isARepeat { model.parkPad(model.state.active) }
        case "n":
            if !model.conflict && !event.isARepeat { model.newPad() }
        case "1", "2", "3", "4", "5", "6", "7", "8", "9":
            if !model.conflict { model.write(Int(key)! - 1) }
        case "\r" where model.route == .write: model.keep()
        case "z": panel.firstResponder?.undoManager?.undo()
        case "a": panel.firstResponder?.tryToPerform(#selector(NSText.selectAll(_:)), with: nil)
        case "x": panel.firstResponder?.tryToPerform(#selector(NSText.cut(_:)), with: nil)
        case "c": panel.firstResponder?.tryToPerform(#selector(NSText.copy(_:)), with: nil)
        case "v": panel.firstResponder?.tryToPerform(#selector(NSText.paste(_:)), with: nil)
        default: return false
        }
        return true
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = Delegate()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
