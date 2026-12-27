import SwiftUI
import Notebook

@MainActor final class Model: ObservableObject {
    enum Route: Equatable { case write, shortcuts, library, kept(URL), detail(URL), preferences, rename, newFolder, backup }
    @Published var route = Route.write
    @Published var state: Workspace
    @Published var library = Library()
    @Published var selection = ""
    @Published private(set) var inSection = false
    @Published var input = ""
    @Published var query = ""
    @Published var folder: String?
    @Published var warning: String?
    @Published var message: String?
    @Published var dirty = false
    @Published var shortcut = Shortcut.current
    @Published var smartSymbols = UserDefaults.standard.object(forKey: "smartSymbols") as? Bool ?? true {
        didSet { UserDefaults.standard.set(smartSymbols, forKey: "smartSymbols") }
    }
    @Published var recording = false
    @Published var conflict = false
    private var pendingSave: DispatchWorkItem?
    private var pendingToast: DispatchWorkItem?
    let backup: BackupController
    let store: Store
    let agentDefaults: UserDefaults
    @Published var agentUnavailable = false
    private(set) var editors: [PageEditor] = []
    private var parkedEditors: [PageEditor?] = []
    weak var panel: NSPanel?
    var editor: PageEditor { editors[state.active] }
    var pad: Pad { state.pads[state.active] }
    var selectedPage: Page { selection.isEmpty ? pad.page : Page(selection) }
    var keptEntry: Entry? {
        let current = selectedPage
        guard !current.isEmpty else { return nil }
        return library.entries.first {
            !$0.archive && $0.source == pad.name && $0.page.text == current.text &&
            ($0.page.sections ?? []).elementsEqual(current.sections ?? []) {
                $0.title == $1.title && $0.bodyCount == $1.bodyCount
            }
        }
    }

    var results: [Entry] {
        library.entries.filter { (folder == nil || $0.folder == folder) && $0.matches(query) }
    }
    init(store: Store, backupDefaults: UserDefaults = .standard) throws {
        agentDefaults = backupDefaults
        backup = BackupController(defaults: backupDefaults)
        self.store = store
        let saved = try store.load()
        state = saved
        editors = saved.pads.map(makeEditor)
        parkedEditors = Array(repeating: nil, count: saved.parked.count)
        refreshLibrary()
    }

    func replaceWorkspace(_ saved: Workspace) {
        pendingSave?.cancel()
        dirty = false
        agentDefaults.removeObject(forKey: "marginAgentGrants")
        state = saved
        editors = saved.pads.map(makeEditor)
        parkedEditors = Array(repeating: nil, count: saved.parked.count)
        folder = nil
        query = ""
        selection = ""
        refreshLibrary()
    }

    private func makeEditor(for pad: Pad) -> PageEditor {
        let v = PageEditor.make()
        let palette = PanelView.palette
        v.insertionPointColor = NSColor(palette[max(0, pad.accent ?? 0) % palette.count])
        v.symbolsEnabled = { [weak self] in self?.smartSymbols ?? true }
        v.load(pad.page)
        // Indices can change when a different pad closes. Resolve the live editor by identity.
        v.changed = { [weak self, weak v] page in
            guard let self, let v, let index = editors.firstIndex(where: { $0 === v }) else { return }
            state.pads[index].page = page
            scheduleSave()
        }
        v.selectionChanged = { [weak self, weak v] s in
            guard let self, let v, editor === v else { return }
            if selection != s { selection = s }
            let inside = v.currentSection != nil
            if inSection != inside { inSection = inside }
        }
        return v
    }

    func scheduleSave() {
        dirty = true
        pendingSave?.cancel()
        let task = DispatchWorkItem { [weak self] in _ = self?.flush() }
        pendingSave = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: task)
    }

    @discardableResult func flush() -> Bool {
        pendingSave?.cancel()
        guard dirty else { return true }
        do {
            try store.save(state)
            dirty = false
            warning = nil
            return true
        } catch {
            warning = "Draft unsaved. " + error.localizedDescription
            return false
        }
    }

    func toast(_ text: String) {
        pendingToast?.cancel()
        message = text
        let task = DispatchWorkItem { [weak self] in self?.message = nil }
        pendingToast = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7, execute: task)
    }

    func write(_ index: Int? = nil) {
        if let index, !state.pads.indices.contains(index) { return }
        if let index, index != state.active {
            state.active = index
            dirty = true
            flush()
        }
        recording = false
        selection = ""
        route = .write
        editor.prepare(resume: true)
        inSection = editor.currentSection != nil
        if editor.window != nil { panel?.makeFirstResponder(editor) }
        DispatchQueue.main.async { [weak self] in
            guard let self, route == .write else { return }
            panel?.makeFirstResponder(editor)
            editor.revealPosition()
            editor.cuePosition()
        }
    }

    func keep() {
        guard !selectedPage.isEmpty else { NSSound.beep(); return }
        do {
            if let existing = keptEntry {
                // Check the actual file too, in case it was moved or edited in Finder.
                if (try? String(contentsOf: existing.url, encoding: .utf8)) != existing.page.text {
                    library = try store.contents()
                }
                if let note = keptEntry {
                    message = nil
                    flush()
                    route = .kept(note.url)
                } else {
                    warning = "The saved copy changed or moved. Use Keep again to save a new copy."
                }
                return
            }
            let page = selectedPage
            let url = try store.keep(page, source: pad.name)
            library.entries.insert(Entry(url: url, created: Date(), source: pad.name, archive: false,
                                         folder: nil, page: page), at: 0)
            toast(selection.isEmpty ? "Page saved to Library" : "Selection saved to Library")
        } catch { warning = error.localizedDescription }
    }

    func newPad(restoring restored: Pad? = nil) {
        finishRename(save: true, refocus: false)
        var next = state
        next.addPad(restoring: restored)
        do {
            try store.save(next)
            editors.append(makeEditor(for: next.pads[next.active]))
            state = next
            dirty = false
            write()
            if restored != nil { toast("Restored") }
        } catch { warning = error.localizedDescription }
    }

    func parkPad(_ index: Int) {
        finishRename(save: true, refocus: false)
        guard editors.indices.contains(index), !editors[index].hasMarkedText() else { return }
        guard state.pads.count > 1 else { NSSound.beep(); return }
        var next = state
        let cursor = NSMaxRange(editors[index].selectedRange())
        guard let destination = next.park(index, cursor: cursor) else { return }
        do {
            try store.save(next)
            let wasActive = index == state.active
            parkedEditors.insert(editors.remove(at: index), at: destination)
            state = next
            dirty = false
            if wasActive { write() }
            else { panel?.makeFirstResponder(editor) }
            toast("Pad parked")
        } catch { warning = error.localizedDescription }
    }

    func resumePad(_ index: Int) {
        finishRename(save: true, refocus: false)
        var next = state
        guard let entry = next.resume(index) else { return }
        do {
            try store.save(next)
            let view = parkedEditors.remove(at: index) ?? makeEditor(for: entry.pad)
            editors.insert(view, at: next.active)
            state = next
            dirty = false
            write()
            if entry.pad.page.dates.last == Page.day(),
               (0...view.string.utf16.count).contains(entry.cursor) {
                view.setSelectedRange(NSRange(location: entry.cursor, length: 0))
            }
        } catch { warning = error.localizedDescription }
    }

    func archivePad() {
        finishRename(save: true, refocus: false)
        let wasEmpty = pad.page.isEmpty
        guard !wasEmpty || state.pads.count > 1 else { return }
        do {
            let next = try store.archive(state)
            editors.remove(at: state.active)
            if editors.isEmpty { editors.append(makeEditor(for: next.pads[0])) }
            state = next
            dirty = false
            write()
            if !wasEmpty { toast("Archived") }
        } catch { warning = error.localizedDescription }
    }

    func openLibrary() {
        flush()
        folder = nil
        query = ""
        refreshLibrary()
        route = .library
    }

    func refreshLibrary() {
        do { library = try store.contents() }
        catch { warning = error.localizedDescription }
    }

    func move(_ note: Entry, to name: String?) {
        do {
            try store.move(note, into: name)
            refreshLibrary()
            route = .library
            toast("Moved")
        } catch { warning = error.localizedDescription }
    }

    func startRename(_ index: Int) {
        if state.active != index { write(index) }
        input = pad.name
        route = .rename
    }

    func finishRename(save: Bool, refocus: Bool = true) {
        guard route == .rename else { return }
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        route = .write
        if save && !name.isEmpty && name != pad.name {
            state.pads[state.active].name = name
            dirty = true
            flush()
        }
        if refocus { panel?.makeFirstResponder(editor) }
    }

    func submit(_ value: String) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        do {
            try store.createFolder(text)
            refreshLibrary()
            route = .library
            toast("Folder created")
        } catch { warning = error.localizedDescription }
    }

    func showGuide() {
        finishRename(save: true, refocus: false)
        panel?.makeFirstResponder(nil)
        route = .shortcuts
    }

    func closeGuide() {
        guard route == .shortcuts else { return }
        route = .write
        panel?.makeFirstResponder(editor)
    }

    func back() {
        if recording { recording = false; return }
        switch route {
        case .detail, .newFolder: route = .library
        case .backup where backup.preview != nil: backup.preview = nil
        case .kept:
            route = .write
            DispatchQueue.main.async { [weak self] in
                guard let self, route == .write else { return }
                panel?.makeFirstResponder(editor)
            }
        case .rename: finishRename(save: false)
        case .shortcuts: closeGuide()
        case .preferences where conflict: recording = true
        default: write()
        }
    }
}
