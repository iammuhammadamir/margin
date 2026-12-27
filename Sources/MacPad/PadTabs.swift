import SwiftUI
import AppKit

struct PadTabs: NSViewRepresentable {
    @ObservedObject var model: Model
    let colors: [Color]
    func makeNSView(context: Context) -> TabBar {
        TabBar(model: model, colors: colors.map { NSColor($0) })
    }
    func updateNSView(_ view: TabBar, context: Context) { view.refresh() }
}

final class TabBar: NSView, NSTextFieldDelegate {
    weak var model: Model?
    private(set) var buttons: [PadButton] = []
    private let colors: [NSColor]
    private var firstVisible = 0
    let add = NSButton()
    let overflow = NSButton()
    let parked = NSButton()
    private let field = NSTextField()
    private var editing: Int?

    init(model: Model, colors: [NSColor]) {
        self.model = model
        self.colors = colors
        super.init(frame: .zero)
        configureControl(add, icon: "plus", title: "New pad   ⌘N", action: #selector(create))
        configureControl(overflow, icon: "chevron.down", title: "All pads", action: #selector(allPads))
        configureControl(parked, icon: "tray", title: "Parked pads", action: #selector(showParked))
        parked.imagePosition = .imageLeading
        parked.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        field.delegate = self
        field.isHidden = true
        field.isBezeled = false
        field.focusRingType = .none
        field.drawsBackground = false
        field.font = PadButton.fontSelected
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel("Pad name")
        addSubview(field)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func configureControl(_ button: NSButton, icon: String, title: String, action: Selector) {
        button.image = NSImage(systemSymbolName: icon, accessibilityDescription: title)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.target = self
        button.action = action
        addSubview(button)
    }

    @objc private func create() { model?.newPad() }

    func parkedMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Resume pad", action: nil, keyEquivalent: "")
        for (index, entry) in (model?.state.parked ?? []).enumerated() {
            let item = menu.addItem(withTitle: entry.pad.name, action: #selector(resume(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
            let color = colors[max(0, entry.pad.accent ?? 0) % colors.count]
            item.image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { _ in
                color.setFill()
                NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 8, height: 8)).fill()
                return true
            }
        }
        return menu
    }

    @objc private func showParked() {
        parkedMenu().popUp(positioning: nil, at: NSPoint(x: parked.frame.minX, y: 0), in: self)
    }

    @objc private func resume(_ sender: NSMenuItem) { model?.resumePad(sender.tag) }

    @objc private func allPads() {
        guard let model else { return }
        let menu = NSMenu()
        for (index, pad) in model.state.pads.enumerated() {
            let item = menu.addItem(withTitle: pad.name, action: #selector(choose(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
            item.state = model.state.active == index ? .on : .off
        }
        menu.popUp(positioning: nil, at: NSPoint(x: overflow.frame.minX, y: 0), in: self)
    }

    @objc private func choose(_ sender: NSMenuItem) {
        model?.finishRename(save: true)
        model?.write(sender.tag)
    }

    func refresh() {
        guard let model else { return }
        let next = model.route == .rename ? model.state.active : nil
        let pads = model.state.pads
        let count = model.state.parked.count
        parked.isHidden = count == 0
        if parked.title != String(count) {
            parked.title = String(count)
            parked.toolTip = "Resume a parked pad"
            parked.setAccessibilityLabel("Parked pads, \(count)")
        }
        while buttons.count > pads.count { buttons.removeLast().removeFromSuperview() }
        for (i, pad) in pads.enumerated() {
            let color = colors[max(0, pad.accent ?? i) % colors.count]
            if buttons.count == i {
                let button = PadButton(index: i, color: color)
                button.model = model
                addSubview(button, positioned: .below, relativeTo: field)
                buttons.append(button)
            }
            let b = buttons[i]
            if b.color != color { b.color = color; b.needsDisplay = true }
            b.canPark = pads.count > 1
            b.configure(name: pad.name, active: i == model.state.active, editing: i == next)
        }
        if next != editing {
            editing = next
            field.isHidden = next == nil
            if let next {
                field.stringValue = model.input
                DispatchQueue.main.async { [weak self] in
                    guard let self, editing == next else { return }
                    field.selectText(nil)
                }
            }
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let model, !buttons.isEmpty, bounds.width > 0 else { return }
        let gap: CGFloat = 5
        let trayWidth = parked.isHidden ? 0 : max(44, parked.intrinsicContentSize.width + 6)
        parked.frame = NSRect(x: bounds.width - trayWidth - 16, y: floor(bounds.midY - 14),
                              width: trayWidth, height: 28)
        let available = bounds.width - 36 - trayWidth * 2
        let needsMenu = CGFloat(buttons.count) * (76 + gap) + 28 > available
        overflow.isHidden = !needsMenu
        let controls: CGFloat = needsMenu ? 58 : 28
        let count = min(buttons.count, max(1, Int((available - controls) / (76 + gap))))
        let active = min(model.state.active, buttons.count - 1)
        firstVisible = min(firstVisible, buttons.count - count, active)
        firstVisible = max(firstVisible, active - count + 1)
        let range = firstVisible..<(firstVisible + count)
        for button in buttons { button.isHidden = !range.contains(button.index) }
        let limit = min(152, max(76, floor((available - controls) / CGFloat(count)) - gap))
        let widths = buttons[range].map { button -> CGFloat in
            if button.index == editing { return limit }
            let text = button.title as NSString
            return min(limit, max(76, ceil(text.size(withAttributes: [.font: PadButton.fontSelected]).width) + 39))
        }
        let total = widths.reduce(0, +) + gap * CGFloat(count) + controls
        var x = floor((bounds.width - total) / 2)
        let y = floor(bounds.midY - 14)
        for (button, width) in zip(buttons[range], widths) {
            button.frame = NSRect(x: x, y: y, width: width, height: 28)
            if button.index == editing {
                field.frame = NSRect(x: x + 24, y: y + 5, width: width - 32, height: 18)
            }
            x += width + gap
        }
        if needsMenu {
            overflow.frame = NSRect(x: x, y: y, width: 28, height: 28)
            x += 30
        }
        add.frame = NSRect(x: x, y: y, width: 28, height: 28)
    }

    func controlTextDidChange(_ obj: Notification) { model?.input = field.stringValue }
    func controlTextDidEndEditing(_ obj: Notification) {
        guard let model, model.route == .rename, model.state.active == editing else { return }
        model.finishRename(save: true, refocus: false)
    }
}

final class PadButton: NSButton, NSMenuItemValidation {
    static let fontSelected = NSFont.systemFont(ofSize: 13, weight: .semibold)
    weak var model: Model?
    let index: Int
    var color: NSColor
    private var active = false
    private var editing = false
    private var hovered = false
    var canPark = false {
        didSet { if oldValue != canPark { needsDisplay = true } }
    }
    private var showsMinus: Bool { canPark && hovered && !editing }
    private var tracking: NSTrackingArea?

    init(index: Int, color: NSColor) {
        self.index = index
        self.color = color
        super.init(frame: .zero)
        isBordered = false
        target = self
        action = #selector(selectPad)
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "Rename pad…", action: #selector(rename), keyEquivalent: "")
        item.target = self
        let parkItem = menu.addItem(withTitle: "Park pad", action: #selector(park), keyEquivalent: "")
        parkItem.target = self
        self.menu = menu
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(name: String, active: Bool, editing: Bool) {
        guard title != name || self.active != active || self.editing != editing else { return }
        title = name
        self.active = active
        self.editing = editing
        let shortcut = index < 9 ? "   ⌘\(index+1)" : ""
        toolTip = name + shortcut + "   ·   Double-click to rename"
        setAccessibilityLabel(name)
        setAccessibilitySelected(active)
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        tracking = area
        addTrackingArea(area)
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }
    override func mouseDown(with event: NSEvent) {
        if showsMinus && convert(event.locationInWindow, from: nil).x < 24 {
            if event.clickCount == 1 { park() }
            return
        }
        if event.clickCount == 2 { rename() } else { selectPad() }
    }
    @objc private func selectPad() {
        guard let model else { return }
        model.finishRename(save: true)
        if model.state.active != index { model.write(index) }
    }
    @objc private func park() { model?.parkPad(index) }
    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(park) || canPark
    }
    @objc private func rename() { model?.startRename(index) }

    override func draw(_ dirtyRect: NSRect) {
        if active || hovered {
            let fill = active ? color.withAlphaComponent(0.13) : NSColor.labelColor.withAlphaComponent(0.045)
            fill.setFill()
            let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
            shape.fill()
            if editing { color.setStroke(); shape.stroke() }
        }
        color.setFill()
        if showsMinus {
            NSBezierPath(roundedRect: NSRect(x: 10, y: bounds.midY - 1, width: 11, height: 2),
                         xRadius: 1, yRadius: 1).fill()
        } else {
            NSBezierPath(ovalIn: NSRect(x: 12, y: bounds.midY - 3.5, width: 7, height: 7)).fill()
        }
        guard !editing else { return }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let caption = NSAttributedString(string: title, attributes: [
            .font: active ? Self.fontSelected : NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: active ? NSColor.labelColor : NSColor.secondaryLabelColor,
            .paragraphStyle: style
        ])
        caption.draw(in: NSRect(x: 25, y: floor(bounds.midY - caption.size().height / 2),
                                width: bounds.width - 35, height: ceil(caption.size().height)))
    }
}
