import AppKit
import Carbon

extension Delegate {
    func captureDockPreview(completion: @escaping () -> Void) {
        model.message = nil
        show()
        presentation.needsAccessibility = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let host = self.panel.contentView!
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/dock.png"))
            }
            completion()
        }
    }

    func checkDock(check: (Bool, String) -> Void) {
        let caret = model.editor.selectedRange()
        let text = model.editor.string
        let other = CGRect(x: -1440, y: 240, width: 1440, height: 940)
        let layout = DockLayout(frame: other, visible: other.insetBy(dx: 0, dy: 25), primaryTop: 1100)
        check(layout.panel == CGRect(x: -432, y: 265, width: 432, height: 890) &&
              layout.workspace == CGRect(x: -1440, y: -55, width: 1008, height: 890),
              "Dock uses visible space and converts secondary display coordinates")
        check(layout.fit(CGRect(x: 0, y: 0, width: 1100, height: 800)) == nil &&
              layout.fit(layout.workspace) == nil, "Dock ignores other displays and windows already on the left")
        check(layout.fit(CGRect(x: -360, y: 50, width: 310, height: 220)) ==
              CGRect(x: -742, y: 50, width: 310, height: 220), "Dock moves small windows without shrinking")

        // Send directly to this application's Carbon handlers, never to other apps.
        func hotKeyEvent(_ identifier: UInt32) -> OSStatus {
            var event: EventRef?
            guard CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                              0, 0, &event) == noErr, let event else { return -1 }
            defer { ReleaseEvent(event) }
            var id = EventHotKeyID(signature: 0x50414453, id: identifier)
            SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              MemoryLayout<EventHotKeyID>.size, &id)
            return SendEventToEventTarget(event, GetApplicationEventTarget())
        }
        hide()
        check(hotKeyEvent(2) != noErr && dock == nil, "Retired dock shortcut has no handler")
        check(hotKeyEvent(1) == noErr && dock != nil, "Primary shortcut opens the right dock")
        check(panel.frame == dock?.layout.panel && !panel.isMovable && panel.minSize == panel.maxSize,
              "Dock locks the right edge at full usable height")
        dock?.updateAccess(false, presentation)
        check(presentation.needsAccessibility, "show the access banner while waiting for permission")
        presentation.needsAccessibility = false
        dock?.updateAccess(false, presentation)
        check(!presentation.needsAccessibility, "do not repeat a dismissed permission request")
        dock?.updateAccess(true, presentation, include: { _ in false })
        dock?.updateAccess(false, presentation)
        check(presentation.needsAccessibility, "detect revoked permission while docked")
        dock?.updateAccess(true, presentation, include: { _ in false })
        check(!presentation.needsAccessibility, "granting access hides the banner without a relaunch")
        check(model.editor.selectedRange() == caret && panel.firstResponder === model.editor,
              "Dock preserves caret and keyboard focus")
        panel.alphaValue = 0
        panel.orderFront(nil)
        check(hotKeyEvent(1) == noErr && dock == nil && !panel.isVisible,
              "Primary shortcut hides the dock with no floating panel")
        panel.alphaValue = 1
        _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        check(dock != nil && panel.frame == dock?.layout.panel &&
              model.editor.string == text && model.editor.selectedRange() == caret,
              "Reopening Margin always docks and preserves the draft")
        presentation.hide()
        check(dock == nil && !panel.isVisible, "Footer hides Margin and ends window fitting")
        show()
    }
}
