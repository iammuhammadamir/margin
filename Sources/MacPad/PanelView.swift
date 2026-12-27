import SwiftUI
import Notebook

struct PanelView: View {
    @ObservedObject var model: Model
    @ObservedObject var presentation: Presentation
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    
    @FocusState private var focused: Bool
    private var colors: [Color] { Self.palette }
    static let palette = [
        Color(red: 0.23, green: 0.58, blue: 0.48),
        Color(red: 0.85, green: 0.46, blue: 0.32),
        Color(red: 0.53, green: 0.45, blue: 0.77),
        Color(red: 0.30, green: 0.55, blue: 0.77),
        Color(red: 0.79, green: 0.58, blue: 0.21),
        Color(red: 0.76, green: 0.37, blue: 0.51),
        Color(red: 0.48, green: 0.59, blue: 0.26),
        Color(red: 0.30, green: 0.61, blue: 0.66),
        Color(red: 0.61, green: 0.45, blue: 0.34)
    ]
    var body: some View {
        VStack(spacing: 0) {
            switch model.route {
            case .write, .rename, .shortcuts:
                writing
                    .accessibilityHidden(model.route == .shortcuts)
                    .overlay {
                        if model.route == .shortcuts { ShortcutGuide(model: model) }
                    }
            case .library: library
            case .detail(let url), .kept(let url):
                if let entry = model.library.entries.first(where: { $0.url == url }) {
                    detail(entry)
                }
            case .newFolder: nameForm
            case .preferences: preferences
            case .backup:
                header("Cloud Backup")
                Divider()
                BackupView(backup: model.backup)
            }
            if presentation.needsAccessibility {
                Divider()
                HStack(spacing: 10) {
                    Text("Enable Margin in Accessibility to fit windows. Already on? Remove Margin and add this copy again.")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Allow…") { DockSession.requestAccess() }
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    } label: {
                        Image(systemName: "folder")
                    }.help("Show this copy of Margin in Finder").accessibilityLabel("Show Margin in Finder")
                    Button { presentation.needsAccessibility = false } label: {
                        Image(systemName: "xmark")
                    }.buttonStyle(.plain).accessibilityLabel("Dismiss")
                }.padding(14)
            }
            if let warning = model.warning {
                Divider()
                HStack {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    Text(warning).font(.caption)
                    Spacer()
                    if model.dirty {
                        Button("Copy pad") { copyText(model.editor.string) }
                        Button("Retry") { model.flush() }
                    } else {
                        Button("Dismiss") { model.warning = nil }
                    }
                }.padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(scheme == .light ? Color(red: 0.991, green: 0.985, blue: 0.966)
                    : Color(red: 0.119, green: 0.122, blue: 0.125))
        .tint(colors[max(0, model.pad.accent ?? 0) % colors.count])
        .overlay(alignment: .bottom) {
            if let message = model.message {
                Label(message, systemImage: "checkmark")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule()).shadow(color: .black.opacity(0.1), radius: 6)
                    .padding(.bottom, 55).allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.message)
    }

    private var writing: some View {
        VStack(spacing: 0) {
            PadTabs(model: model, colors: colors)
                .frame(height: 46)
            Divider()
            WritingArea(editor: model.editor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack(spacing: 9) {
                Button { model.openLibrary() } label: {
                    Label("Library", systemImage: "books.vertical")
                }.help("Library   ⌘K")
                Menu {
                    if model.inSection {
                        Button("Fold or expand    ⌥⌘T") { model.editor.toggleSection() }
                        Button("Remove toggle") { model.editor.unwrapSection() }
                    } else {
                        Button { model.editor.createSection() } label: {
                            Label(model.selection.isEmpty ? "Toggle section    /toggle" : "Wrap in toggle", systemImage: "chevron.right")
                        }
                    }
                    Divider()
                    ForEach(Format.allCases, id: \.self) { action in
                        Button { model.editor.format(action) } label: {
                            Label(action.rawValue + "    " + action.keys, systemImage: action.symbol)
                        }
                    }
                } label: {
                    Image(systemName: "textformat").font(.system(size: 14, weight: .medium)).frame(width: 28)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Format").help("Format text")
                Spacer()
                Button(action: presentation.hide) {
                    Text("Margin")
                        .font(.system(size: 13, weight: .semibold))
                        .fixedSize()
                        .foregroundStyle(colors[max(0, model.pad.accent ?? 0) % colors.count])
                        .padding(.horizontal, 8).frame(height: 26)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Hide Margin")
                .help("Hide Margin   " + model.shortcut.label)
                Spacer(minLength: 0)
                Color.clear.frame(width: 28, height: 28).overlay { taskBadge }
                let kept = model.keptEntry != nil
                let noun = model.selection.isEmpty ? "page" : "selection"
                Button { model.keep() } label: {
                    let bookmark = Label((kept ? "View kept " : "Keep ") + noun,
                                         systemImage: kept ? "bookmark.fill" : "bookmark")
                    ViewThatFits(in: .horizontal) {
                        bookmark.fixedSize()
                        bookmark.labelStyle(.iconOnly)
                    }
                        .foregroundStyle(kept ? colors[max(0, model.pad.accent ?? 0) % colors.count] : Color.secondary)
                }.disabled(model.selectedPage.isEmpty)
                    .help(kept ? "Open saved copy   ⌘Return" : "Save a copy to Library   ⌘Return")
                Menu {
                    Button("Park pad     ⌘P") { model.parkPad(model.state.active) }
                        .disabled(model.state.pads.count == 1)
                    Button("Rename pad…") { model.startRename(model.state.active) }
                    Button(model.pad.page.isEmpty ? "Close empty pad" : "Archive pad") {
                        model.archivePad()
                    }.disabled(model.pad.page.isEmpty && model.state.pads.count == 1)
                    Divider()
                    Menu("Agent Access · " + model.agentAccess.label) {
                        if model.agentUnavailable {
                            Text("Connection unavailable. Restart Margin.")
                        }
                        Text("This pad only · Claude Code and Codex")
                        Text("Shared text may reach the model provider.")
                        Picker("Agent Access", selection: Binding(get: { model.agentAccess },
                                                                 set: { model.setAgentAccess($0) })) {
                            ForEach(AgentAccess.allCases, id: \.self) { level in
                                Text(level.label).tag(level)
                            }
                        }.pickerStyle(.inline)
                    }
                    Toggle("Smart Symbols", isOn: $model.smartSymbols)
                    Button { model.showGuide() } label: {
                        Label("Keyboard Shortcuts", systemImage: "info.circle")
                    }
                    Button {
                        if model.flush() { model.route = .backup }
                    } label: {
                        Label("Cloud Backup…", systemImage: "icloud.and.arrow.up")
                    }
                    Button("Change Global Shortcut…") { model.route = .preferences }
                    Button("Hide Margin") { model.panel?.performClose(nil) }
                    Button("Quit Margin") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 16))
                        .frame(width: 22, height: 25)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Pad options")
                    .accessibilityLabel("Pad options")
            }.buttonStyle(.plain).font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(.secondary).padding(.horizontal, 21).frame(height: 46)
        }
    }

    @ViewBuilder private var taskBadge: some View {
        let count = model.editor.paragraphs.openTasks
        if count > 0 {
            let red = scheme == .light ? Color(red: 0.72, green: 0.21, blue: 0.2) : Color(red: 1, green: 0.55, blue: 0.51)
            let label = count == 1 ? "1 unfinished to-do" : "\(count) unfinished to-dos"
            Button { model.editor.nextOpenTask() } label: {
                Text(String(count)).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(red).padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19)
                    .background(Color.red.opacity(0.1), in: Capsule())
                    .frame(minWidth: 24, minHeight: 28).contentShape(Rectangle())
            }
            .fixedSize()
            .accessibilityLabel(label + ". Jump to next")
            .help(label + " on this pad · Jump to next")
        }
    }

    private func header(_ title: String) -> some View {
        HStack(spacing: 10) {
            Button { model.back() } label: {
                Image(systemName: "chevron.left").frame(width: 24, height: 26)
            }.buttonStyle(.plain).help("Back   Esc").accessibilityLabel("Back")
            Text(title).font(.headline).lineLimit(1)
            Spacer()
        }.padding(.horizontal, 16).frame(height: 40)
    }

    private var library: some View {
        VStack(spacing: 0) {
            HStack {
                header("Library")
                Menu {
                    Button("All notes") { model.folder = nil }
                    ForEach(model.library.folders, id: \.self) { item in
                        Button(item) { model.folder = item }
                    }
                    Divider()
                    Button("New folder…") { model.route = .newFolder }
                } label: {
                    Label(model.folder ?? "All notes", systemImage: "folder")
                }.fixedSize().frame(maxWidth: 200).clipped()
                Button { model.route = .newFolder } label: {
                    Image(systemName: "folder.badge.plus")
                }.help("New folder").accessibilityLabel("New folder")
            }.padding(.trailing, 20)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search kept notes and archives", text: $model.query)
                    .textFieldStyle(.plain).focused($focused)
                    .onSubmit { if let result = model.results.first { model.route = .detail(result.url) } }
            }.padding(10).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
                .padding(.horizontal, 21).padding(.vertical, 8)
            if model.results.isEmpty {
                Spacer()
                Image(systemName: "bookmark").font(.title).foregroundStyle(.secondary)
                Text(model.library.entries.isEmpty ? "Keep a thought with ⌘Return" : "No notes here")
                    .font(.callout).foregroundStyle(.secondary).padding(.top, 12)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.results) { note in
                            Button { model.route = .detail(note.url) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: note.archive ? "archivebox" : "bookmark")
                                        .foregroundStyle(.secondary).frame(width: 20)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(verbatim: RichMarkdown.title(for: note.page, fallback: note.source)).fontWeight(.medium).lineLimit(1)
                                        Text([note.source, note.folder].compactMap { $0 }.joined(separator: "  ·  "))
                                            .foregroundStyle(.secondary).font(.caption).lineLimit(1)
                                    }
                                    Spacer()
                                    Text(note.created, style: .date).font(.caption).foregroundStyle(.secondary)
                                }.padding(.vertical, 12).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Divider()
                        }
                    }.padding(.horizontal, 24)
                }
            }
        }.onAppear { focused = true }
    }

    private func detail(_ note: Entry) -> some View {
        VStack(spacing: 0) {
            header((note.archive ? "Archived pad" : "Kept note") + "  ·  " + note.source)
            Divider()
            SavedPage(page: note.page).id(note.url)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Button("Copy") { copyText(RichMarkdown.plain(note.page.text)); model.toast("Copied") }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([note.url]) }
                Spacer()
                Menu("Move to") {
                    Button("Library root") { model.move(note, to: nil) }.disabled(note.folder == nil)
                    ForEach(model.library.folders, id: \.self) { item in
                        Button(item) { model.move(note, to: item) }.disabled(note.folder == item)
                    }
                }.fixedSize()
                if note.archive {
                    Button("Restore") { model.newPad(restoring: Pad(note.source, page: note.page)) }
                        .help("Open a copy in a new pad")
                }
            }.padding(15)
        }
    }

    private var nameForm: some View {
        VStack {
            header("New folder")
            HStack {
                TextField("Name", text: $model.input).textFieldStyle(.roundedBorder)
                    .focused($focused).onSubmit { model.submit(model.input) }
                Button("Save") { model.submit(model.input) }.disabled(model.input.trimmingCharacters(in: .whitespaces).isEmpty)
            }.padding(24)
            Spacer()
        }.onAppear { model.input = ""; focused = true }
    }

    private var preferences: some View {
        VStack(spacing: 16) {
            header("Keyboard shortcut")
            Spacer()
            Image(systemName: "keyboard").font(.largeTitle).foregroundStyle(.secondary)
            Text(model.recording ? "Press your shortcut" : model.shortcut.label).font(.title2)
            if model.conflict { Text("Shortcut unavailable. Choose another to continue.").foregroundStyle(.orange) }
            Text("Use ⌘; or combine Control or Option with Space, a letter or a number.")
                .font(.callout).foregroundStyle(.secondary)
            Button(model.recording ? "Cancel" : "Change shortcut") { model.recording.toggle() }
            Spacer()
        }
    }
}
