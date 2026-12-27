import AppKit

struct DockLayout: Equatable {
    // AppKit measures from the bottom left. Quartz and Accessibility use the top left.
    let panel: CGRect
    let display: CGRect
    let workspace: CGRect

    init(frame: CGRect, visible: CGRect, primaryTop: CGFloat) {
        func quartz(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
        }
        let width = min(visible.width, max(390, (visible.width * 0.30).rounded()))
        let (right, left) = visible.divided(atDistance: width, from: .maxXEdge)
        panel = right
        display = quartz(frame)
        workspace = quartz(left)
    }

    @MainActor init(_ screen: NSScreen) {
        self.init(frame: screen.frame, visible: screen.visibleFrame,
                  primaryTop: NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY)
    }

    func fit(_ rect: CGRect) -> CGRect? {
        guard rect.maxX > workspace.maxX, workspace.width > 0,
              display.contains(CGPoint(x: rect.midX, y: rect.midY)),
              rect.minY < workspace.maxY, rect.maxY > workspace.minY else { return nil }
        let width = min(rect.width, workspace.width)
        return CGRect(x: workspace.maxX - width, y: rect.minY, width: width, height: rect.height)
    }
}

extension CGRect {
    func matches(_ other: CGRect) -> Bool {
        abs(minX - other.minX) <= 1 && abs(minY - other.minY) <= 1 &&
        abs(width - other.width) <= 1 && abs(height - other.height) <= 1
    }
}
