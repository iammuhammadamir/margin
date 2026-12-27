import AppKit
import ApplicationServices

/// All cross-process calls run on the same serial queue, including teardown.
/// A quick off/on can never capture frames before the previous restore finishes.
final class DockWindows {
    private static let queue = DispatchQueue(label: "Margin.DockWindows", qos: .userInitiated)
    // Keep failed restores alive after the panel and its DockSession go away.
    private static let recovery = DockRecovery(queue: queue)
    private let timer = DispatchSource.makeTimerSource(queue: queue)
    private let layout: DockLayout
    private let include: (pid_t) -> Bool
    private var skipped = [CGWindowID: CGRect]()

    init(layout: DockLayout, include: @escaping (pid_t) -> Bool = { $0 != getpid() }) {
        self.layout = layout
        self.include = include
        Self.recovery.begin()
        timer.setEventHandler { [weak self] in self?.scan() }
        timer.schedule(deadline: .now(), repeating: .milliseconds(400), leeway: .milliseconds(60))
        timer.resume()
    }

    func stop() {
        timer.cancel()
        Self.recovery.end()
    }

    // Only block when the process is about to exit. Normal undocking is asynchronous.
    static func waitForRestore() {
        queue.sync {}
    }

    private struct Candidate {
        let id: CGWindowID
        let frame: CGRect
    }

    // Look only at on-screen window geometry. This also picks up new apps, Space
    // changes and maximized windows without installing per-process event taps.
    private func scan() {
        guard !CGEventSource.buttonState(.combinedSessionState, button: .left),
              let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return }
        var candidates = [pid_t: [Candidate]]()
        var remaining = [CGWindowID: CGRect]()
        for row in rows {
            guard row[kCGWindowLayer as String] as? Int == 0,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t, include(pid),
                  let id = row[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  layout.fit(rect) != nil else { continue }
            if skipped[id] == rect {
                remaining[id] = rect
            } else {
                candidates[pid, default: []].append(Candidate(id: id, frame: rect))
            }
        }
        skipped = remaining
        for (pid, frames) in candidates {
            guard !timer.isCancelled else { return }
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.2)
            guard let windows: [AXUIElement] = app.read(kAXWindowsAttribute) else { continue }
            for window in windows {
                guard !timer.isCancelled else { return }
                AXUIElementSetMessagingTimeout(window, 0.2)
                guard let frame = window.bounds,
                      let match = frames.first(where: { $0.frame.matches(frame) }),
                      let target = layout.fit(frame) else { continue }
                guard window.isStandard, window.canSet(kAXPositionAttribute) else {
                    skipped[match.id] = match.frame
                    continue
                }
                guard !timer.isCancelled, !CGEventSource.buttonState(.combinedSessionState, button: .left)
                else { return }
                let actual = window.place(target, from: frame) ?? target
                if layout.fit(actual) != nil { skipped[match.id] = actual }
                guard actual != frame else { continue }
                // Stacked windows can have identical frames. Only keep a Quartz
                // fallback ID when the mapping is unambiguous.
                let unique = frames.filter { $0.frame.matches(frame) }.count == 1
                Self.recovery.record(window, pid: pid, id: unique ? match.id : nil, original: frame, applied: actual)
            }
        }
    }
}

/// All mutable state lives on the same queue as the fitter. While docked, no
/// queued activation or delayed retry can expand a window under the notebook.
private final class DockRecovery {
    fileprivate struct Change {
        var window: AXUIElement
        let pid: pid_t
        let id: CGWindowID?
        let original: CGRect
        var applied: CGRect
        let generation: Int
    }

    private let queue: DispatchQueue
    private var changes = [Change]()
    private var docked = false
    private var generation = 0
    private var observers = [NSObjectProtocol]()

    init(queue: DispatchQueue) {
        self.queue = queue
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didTerminateApplicationNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let pid = app?.processIdentifier
                self?.queue.async { [weak self] in
                    guard let self, !self.changes.isEmpty else { return }
                    if name == NSWorkspace.didTerminateApplicationNotification {
                        self.changes.removeAll { $0.pid == pid }
                    } else if !self.docked {
                        // macOS can post activation before a Space transition finishes.
                        self.retry(after: 0.1, pid: pid)
                        self.retry(after: 0.65, pid: pid)
                    }
                }
            }
            observers.append(token)
        }
    }

    func begin() {
        queue.async {
            self.generation += 1
            self.docked = true
        }
    }

    func record(_ window: AXUIElement, pid: pid_t, id: CGWindowID?, original: CGRect, applied: CGRect) {
        if let i = changes.firstIndex(where: { CFEqual($0.window, window) }) {
            if changes[i].generation == generation || changes[i].applied.matches(original) {
                changes[i].applied = applied
                return
            }
            // The user changed it between sessions. This fit has a new baseline.
            changes.remove(at: i)
        }
        changes.append(Change(window: window, pid: pid, id: id, original: original,
                              applied: applied, generation: generation))
    }

    func end() {
        queue.async {
            self.docked = false
            self.restore(pid: nil)
            if !self.changes.isEmpty {
                self.retry(after: 0.4, pid: nil)
                self.retry(after: 1.4, pid: nil)
            }
        }
    }

    private func retry(after delay: TimeInterval, pid: pid_t?) {
        let scheduled = generation
        queue.asyncAfter(deadline: .now() + delay) {
            guard self.generation == scheduled, !self.docked else { return }
            self.restore(pid: pid)
        }
    }

    private func restore(pid: pid_t?) {
        for i in changes.indices.reversed() {
            guard pid == nil || pid == changes[i].pid else { continue }
            guard !CGEventSource.buttonState(.combinedSessionState, button: .left) else { return }
            if changes[i].restore() { changes.remove(at: i) }
        }
    }
}

private extension DockRecovery.Change {
    // True means the restore is complete or no longer safe to attempt.
    mutating func restore() -> Bool {
        let current: CGRect
        switch window.readFrame() {
        case .unavailable: return false
        case .invalid:
            guard let id else { return true }
            switch replacement(for: id) {
            case .gone: return true
            case .unavailable: return false
            case .found(let live):
                window = live
                guard let frame = window.bounds else { return false }
                current = frame
            }
        case .frame(let frame): current = frame
        }
        guard window.isStandard, !CGEventSource.buttonState(.combinedSessionState, button: .left) else { return false }
        // A different frame means the user or another app has taken over.
        guard current.matches(applied) else { return true }
        guard let result = window.place(original, from: current) else { return false }
        if result.matches(original) { return true }

        // Size and position are separate AX writes. If only one succeeded,
        // the second attempt should finish the other half of our own change.
        let resized = CGRect(origin: applied.origin, size: original.size)
        let moved = CGRect(origin: original.origin, size: applied.size)
        if result.matches(resized) || result.matches(moved) { applied = result }
        return false
    }

    private enum Replacement {
        case found(AXUIElement), unavailable, gone
    }

    // A title or a matching rectangle alone cannot identify a window. Only
    // reconnect when the same process still owns the original Quartz ID and
    // both Quartz and Accessibility identify a single window at that frame.
    private func replacement(for id: CGWindowID) -> Replacement {
        guard let rows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID)
                as? [[String: Any]] else { return .unavailable }
        let owned = rows.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid }
        guard let row = owned.first(where: { $0[kCGWindowNumber as String] as? CGWindowID == id })
        else { return .gone }
        guard row[kCGWindowIsOnscreen as String] as? Bool == true,
              let bounds = row[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else { return .unavailable }
        guard frame.matches(applied) else { return .gone }
        guard owned.filter({ item in
            guard let value = item[kCGWindowBounds as String] as? NSDictionary else { return false }
            return CGRect(dictionaryRepresentation: value)?.matches(frame) == true
        }).count == 1 else { return .unavailable }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        guard let windows: [AXUIElement] = app.read(kAXWindowsAttribute) else { return .unavailable }
        let candidates = windows.filter { window in
            AXUIElementSetMessagingTimeout(window, 0.2)
            return window.bounds?.matches(frame) == true
        }
        guard candidates.count == 1, let window = candidates.first else { return .unavailable }
        return .found(window)
    }
}

private extension AXUIElement {
    func read<T>(_ key: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &value) == .success else { return nil }
        return value as? T
    }

    var isStandard: Bool {
        read(kAXSubroleAttribute) as String? == kAXStandardWindowSubrole &&
        read(kAXMinimizedAttribute) as Bool? != true && read("AXFullScreen") as Bool? != true
    }

    func canSet(_ key: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, key as CFString, &settable) == .success && settable.boolValue
    }

    enum FrameRead {
        case frame(CGRect), invalid, unavailable
    }

    var bounds: CGRect? {
        if case .frame(let frame) = readFrame() { return frame }
        return nil
    }

    func readFrame() -> FrameRead {
        var origin = CGPoint.zero, size = CGSize.zero
        var position: CFTypeRef?, dimensions: CFTypeRef?
        let p = AXUIElementCopyAttributeValue(self, kAXPositionAttribute as CFString, &position)
        guard p == .success else { return p == .invalidUIElement ? .invalid : .unavailable }
        let s = AXUIElementCopyAttributeValue(self, kAXSizeAttribute as CFString, &dimensions)
        guard s == .success else { return s == .invalidUIElement ? .invalid : .unavailable }
        guard let position, let dimensions, CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(dimensions) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(dimensions as! AXValue, .cgSize, &size) else { return .unavailable }
        return .frame(CGRect(origin: origin, size: size))
    }

    func place(_ target: CGRect, from current: CGRect) -> CGRect? {
        var size = target.size, origin = target.origin
        if current.size != size, canSet(kAXSizeAttribute), let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, value)
        }
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, value)
        }
        return bounds
    }
}
