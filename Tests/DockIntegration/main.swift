// Run with scripts/test-dock.sh. Only the two disposable child PIDs are eligible for fitting.
import AppKit
import ApplicationServices

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let screen = NSScreen.screens[0]
let area = screen.visibleFrame
let layout = MainActor.assumeIsolated { DockLayout(screen) }
let left = layout.workspace
let fm = FileManager.default
let marker = URL(fileURLWithPath: CommandLine.arguments[1])
let ready = marker.appendingPathComponent("ready")
let signal = marker.appendingPathComponent("go")
let small = CGRect(x: area.maxX - 445, y: area.midY - 140, width: 420, height: 280)
let untouched = CGRect(x: area.minX + 5, y: area.minY + 10, width: 300, height: 215)

let background = CommandLine.arguments.contains("--background")
if CommandLine.arguments.contains("--child") || background {
    app.finishLaunching()
    NSWindow.allowsAutomaticWindowTabbing = false
    var windows = [NSWindow]()
    func add(_ name: String, _ rect: CGRect, minimum: CGFloat = 135) {
        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable],
                         backing: .buffered, defer: false)
        w.tabbingMode = .disallowed
        w.title = name
        w.isReleasedWhenClosed = false
        w.alphaValue = 0
        w.hasShadow = false
        w.minSize = NSSize(width: minimum, height: 100)
        w.setFrame(rect, display: false)
        w.orderFront(nil)
        windows.append(w)
    }
    add("existing", area)
    if !background { add("left", untouched) }
    fm.createFile(atPath: ready.path, contents: nil)
    let start = Date()
    var opened = false
    while Date().timeIntervalSince(start) < 35 {
        if !background, fm.fileExists(atPath: signal.path), !opened {
            opened = true
            add("new", small)
            add("wide", area, minimum: left.width + 50)
            add("manual", small.offsetBy(dx: 0, dy: 30))
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.025))
    }
    exit(0)
}

guard AXIsProcessTrusted() else { print("This optional test needs Accessibility access"); exit(2) }
let process = Process()
process.executableURL = Bundle.main.executableURL!
process.arguments = [marker.path, "--child"]
try process.run()
let other = Process()
other.executableURL = Bundle.main.executableURL!
let otherPath = marker.appendingPathComponent("other")
try fm.createDirectory(at: otherPath, withIntermediateDirectories: true)
other.arguments = [otherPath.path, "--background"]
try other.run()
let otherPID = other.processIdentifier
let otherAX = AXUIElementCreateApplication(otherPID)
let pid = process.processIdentifier
let ax = AXUIElementCreateApplication(pid)
func attr<T>(_ w: AXUIElement, _ key: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(w, key as CFString, &value) == .success else { return nil }
    return value as? T
}
func windows(_ ax: AXUIElement = ax) -> [String: AXUIElement] {
    let all: [AXUIElement] = attr(ax, kAXWindowsAttribute) ?? []
    var named = [String: AXUIElement]()
    for w in all {
        if let title: String = attr(w, kAXTitleAttribute) { named[title] = w }
    }
    return named
}
func frames(_ ax: AXUIElement = ax) -> [String: CGRect] {
    windows(ax).compactMapValues { w in
        guard let pos: AXValue = attr(w, kAXPositionAttribute),
              let size: AXValue = attr(w, kAXSizeAttribute) else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(pos, .cgPoint, &p), AXValueGetValue(size, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }
}
func waitFor(_ condition: () -> Bool) -> Bool {
    let deadline = Date(timeIntervalSinceNow: 3)
    while !condition() {
        if Date() >= deadline { print("Failed at", frames()); return false }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    return true
}
func run() -> Bool {
    var suspended = false
    defer {
        if suspended { other.resume() }
        if other.isRunning { other.terminate() }
        if process.isRunning { process.terminate() }
    }
    guard waitFor({ frames(otherAX).count == 1 }) else { return false }
    let originalA = frames(otherAX)["existing"]!
    let include: (pid_t) -> Bool = { $0 == pid || $0 == otherPID }
    guard waitFor({ fm.fileExists(atPath: ready.path) && frames().count == 2 }) else { return false }
    let before = frames()
    let fit = DockWindows(layout: layout, include: include)
    guard waitFor({ frames(otherAX)["existing"] == left && frames()["existing"] == left && frames()["left"] == before["left"] }) else { return false }
    print("PASS existing window fitted and left window untouched")
    fm.createFile(atPath: signal.path, contents: nil)
    guard waitFor({
        let f = frames()
        return f["new"]?.maxX == left.maxX && f["new"]?.width == small.width &&
            f["wide"]?.width == left.width + 50 && f["manual"]?.maxX == left.maxX
    }), let manual = windows()["manual"] else { return false }
    print("PASS new windows and minimum width")
    var point = CGPoint(x: left.minX + 15, y: left.minY + 55)
    AXUIElementSetAttributeValue(manual, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &point)!)
    // App A cannot answer Accessibility requests while App B undocks.
    guard other.suspend() else { return false }
    suspended = true
    fit.stop()
    DockWindows.waitForRestore()
    let after = frames()
    guard after["existing"] == before["existing"], after["wide"] == before["existing"],
          after["new"]?.minX == small.minX, after["manual"]?.origin == point,
          after["left"] == before["left"] else { print("Restore failed", after); return false }
    print("PASS app B restored original frames and preserved manual move")
    // Keep A unresponsive past both short retry delays. Activation itself
    // must still recover it, even after the original DockSession is gone.
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.6))
    DockWindows.waitForRestore()
    guard other.resume() else { return false }
    suspended = false
    guard frames(otherAX)["existing"] == left,
          let appA = NSRunningApplication(processIdentifier: otherPID) else { return false }
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                                              userInfo: [NSWorkspace.applicationUserInfoKey: appA])
    guard waitFor({ frames(otherAX)["existing"] == originalA }) else {
        print("FAIL app A stayed compressed:", frames(otherAX))
        return false
    }
    print("PASS app A recovered on activation after a timed-out restore")

    func missRestore() -> Bool {
        let session = DockWindows(layout: layout, include: { $0 == otherPID })
        guard waitFor({ frames(otherAX)["existing"] == left }), other.suspend() else { return false }
        suspended = true
        session.stop()
        DockWindows.waitForRestore()
        guard other.resume() else { return false }
        suspended = false
        return frames(otherAX)["existing"] == left
    }

    guard missRestore() else { return false }
    let redock = DockWindows(layout: layout, include: { $0 == otherPID })
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.85))
    guard frames(otherAX)["existing"] == left else { print("FAIL expanded while docked"); return false }
    redock.stop()
    DockWindows.waitForRestore()
    guard frames(otherAX)["existing"] == originalA else { print("FAIL lost original on redock"); return false }
    print("PASS quick redock suppresses stale retries and retains original frame")

    guard missRestore(), let window = windows(otherAX)["existing"] else { return false }
    var custom = CGSize(width: left.width - 110, height: left.height - 40)
    guard AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString,
                                       AXValueCreate(.cgSize, &custom)!) == .success else { return false }
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
    guard frames(otherAX)["existing"]?.size == custom else { print("FAIL resized a manual window"); return false }
    // Even moving it back to the old fitted size must not revive a cancelled restore.
    var fitted = left.size
    guard AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString,
                                       AXValueCreate(.cgSize, &fitted)!) == .success else { return false }
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didUnhideApplicationNotification, object: nil,
                                              userInfo: [NSWorkspace.applicationUserInfoKey: appA])
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.9))
    guard frames(otherAX)["existing"] == left else { print("FAIL resurrected discarded change"); return false }
    print("PASS user resize cancels pending restore permanently")
    return true
}
exit(run() ? 0 : 1)
