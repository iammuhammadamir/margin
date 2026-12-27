import AppKit
import ApplicationServices
import OSLog

@MainActor final class DockSession {
    let layout: DockLayout
    let screenNumber: NSNumber?
    private var windows: DockWindows?
    private var permissionTimer: Timer?
    private var authorized: Bool?
    private static let log = Logger(subsystem: "local.focusnotepad.Relay", category: "Dock")
    private static var requestedAccess = false

    init(panel: NSPanel, screen: NSScreen) {
        layout = DockLayout(screen)
        screenNumber = screen.relayNumber
        panel.minSize = .zero
        panel.maxSize = layout.panel.size
        panel.minSize = layout.panel.size
        panel.setFrame(layout.panel, display: true)
    }

    func startFitting(_ presentation: Presentation) {
        guard permissionTimer == nil else { return }
        updateAccess(AXIsProcessTrusted(), presentation)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, timer.isValid else { return }
                self.updateAccess(AXIsProcessTrusted(), presentation)
            }
        }
        permissionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // Respond to changes while the user is in Settings without repeatedly
    // showing a dismissed banner or starting a second window manager.
    func updateAccess(_ granted: Bool, _ presentation: Presentation,
                      include: @escaping (pid_t) -> Bool = { $0 != getpid() }) {
        guard granted != authorized else { return }
        authorized = granted
        presentation.needsAccessibility = !granted
        if granted {
            Self.log.notice("Accessibility authorized. Starting window fitting.")
            windows = DockWindows(layout: layout, include: include)
        } else {
            Self.log.notice("Waiting for Accessibility authorization.")
            windows?.stop()
            windows = nil
        }
    }

    static func requestAccess() {
        guard !AXIsProcessTrusted() else { return }
        // The native dialog already offers a button to open Settings.
        if !requestedAccess {
            requestedAccess = true
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func stop() {
        permissionTimer?.invalidate()
        windows?.stop()
    }
}

private extension NSScreen {
    var relayNumber: NSNumber? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber }
}

extension Delegate {
    func exitDock() {
        guard let dock else { return }
        dock.stop()
        self.dock = nil
        presentation.needsAccessibility = false
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        guard let dock else { return }
        // A disconnected display or a changed work area invalidates the saved geometry.
        if let screen = NSScreen.screens.first(where: { $0.relayNumber == dock.screenNumber }),
           DockLayout(screen) == dock.layout { return }
        hide()
    }
}
