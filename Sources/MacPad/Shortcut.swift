import Carbon
import AppKit

struct Shortcut: Codable, Equatable {
    let code: UInt32
    let modifiers: UInt32
    let label: String

    static let standard = Shortcut(code: UInt32(kVK_ANSI_Semicolon),
                                   modifiers: UInt32(cmdKey), label: "⌘;")
    static var current: Shortcut {
        guard let data = UserDefaults.standard.data(forKey: "shortcut"),
              let saved = try? JSONDecoder().decode(Shortcut.self, from: data)
        else { return standard }
        return saved
    }

    static func capture(_ event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags
        if UInt32(event.keyCode) == standard.code,
           flags.intersection([.control, .option, .command, .shift]) == .command { return standard }
        guard !flags.intersection([.control, .option, .command]).isEmpty,
              let key = event.characters(byApplyingModifiers: [])?.uppercased(),
              key.count == 1, " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".contains(key) else { return nil }
        var label = ""
        var mask: UInt32 = 0
        for (flag, bit, icon) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"),
                                   (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")] {
            if flags.contains(flag) { mask |= UInt32(bit); label += icon }
        }
        if mask == UInt32(cmdKey) { return nil }
        return Shortcut(code: UInt32(event.keyCode), modifiers: mask, label: label + (key == " " ? "Space" : key))
    }
}

final class HotKey {
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var current: Shortcut?
    var toggle: () -> Void = {}
    private let identifier: UInt32

    init(identifier: UInt32 = 1) {
        self.identifier = identifier
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            let key = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == 0x50414453, id.id == key.identifier else { return OSStatus(eventNotHandledErr) }
            key.toggle()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    func register(_ key: Shortcut) -> Bool {
        if current == key { return true }
        var next: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x50414453, id: identifier)
        guard handler != nil, RegisterEventHotKey(key.code, key.modifiers, id, GetApplicationEventTarget(),
                                                  0, &next) == noErr else { return false }
        if let reference { UnregisterEventHotKey(reference) }
        reference = next
        current = key
        return true
    }
    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}
