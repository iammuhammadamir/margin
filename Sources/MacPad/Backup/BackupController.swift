import SwiftUI
import Notebook

@MainActor final class BackupController: ObservableObject {
    private struct Link: Codable {
        var email: String
        var head: String?
        var digest: String?
        var last: Date?
        var daily = true
        var review = false
    }

    struct Preview {
        let copy: DriveCopy
        let notebook: NotebookBackup
    }

    private let account = GoogleAccount()
    private let defaults: UserDefaults
    private let key = "googleBackupLink"
    private weak var model: Model?
    private var timer: Timer?
    private var checked = false
    var showBackup: () -> Void = {}
    var restoreShortcut: (Shortcut) -> Void = { _ in }
    @Published private var link: Link? {
        didSet {
            if let link { defaults.set(try? JSONEncoder().encode(link), forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
    }
    @Published private(set) var copies = [DriveCopy]()
    @Published private(set) var activity: String?
    @Published private(set) var failure: String?
    @Published private(set) var signingIn = false
    @Published private(set) var previous: URL?
    @Published var confirmUpload = false
    @Published var confirmDisconnect = false
    @Published var preview: Preview?
    @Published var configured = GoogleClient.current != nil
    var email: String? { link?.email }
    var last: Date? { checked ? copies.first?.created : link?.last }
    var busy: Bool { activity != nil }
    var review: Bool { link?.review == true }
    var daily: Bool {
        get { link?.daily == true }
        set { link?.daily = newValue; if newValue { tick() } }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        link = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Link.self, from: $0) }
    }

    func start(model: Model) {
        self.model = model
        timer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer.tolerance = 60
        self.timer = timer
        tick()
    }

    func importClient() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose the Desktop OAuth client JSON downloaded from Google Cloud for Margin."
        panel.level = .floating
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            _ = try GoogleClient.read(url)
            try Data(contentsOf: url).write(to: GoogleClient.local, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: GoogleClient.local.path)
            configured = true
            failure = nil
        } catch { failure = error.localizedDescription }
        showBackup()
    }

    func connect() {
        run("Waiting for Google…") {
            self.signingIn = true
            let email: String
            do { email = try await self.account.signIn() }
            catch {
                self.signingIn = false
                self.showBackup()
                throw error
            }
            if email != self.link?.email {
                self.link = Link(email: email)
                self.copies = []
                self.checked = false
            }
            self.signingIn = false
            self.showBackup()
            self.activity = "Checking Drive…"
            let plan = try await self.plan()
            try await self.readHistory(plan)
            if self.copies.isEmpty && self.daily && !self.review {
                self.activity = "Backing up…"
                try await self.upload(manual: false)
            }
        }
    }

    func cancelLogin() { account.cancel() }

    func disconnect() {
        guard !busy else { return }
        do {
            try account.disconnect()
            link = nil
            checked = false
            failure = nil
            copies = []
            preview = nil
        } catch { failure = error.localizedDescription }
    }

    private func plan() async throws -> BackupPlan {
        BackupPlan(storage: try await account.drive())
    }

    func refresh() {
        guard link != nil, preview == nil else { return }
        run("Checking Drive…") { try await self.readHistory(self.plan()) }
    }

    private func readHistory(_ plan: BackupPlan) async throws {
        let result = try await plan.history()
        copies = result
        checked = true
        link?.review = result.first?.id != link?.head
    }

    private func tick() {
        guard daily, !review, !busy, preview == nil, BackupPlan.due(last: link?.last) else { return }
        run("Backing up…") { try await self.upload(manual: false) }
    }

    func backUp() {
        run("Backing up…") { try await self.upload(manual: true) }
    }

    private func upload(manual: Bool) async throws {
        guard let model, let link else { return }
        guard model.flush() else { throw DiskError.invalidState }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // Round-trip the legacy preference for backups opened by older versions.
        let blur = defaults.object(forKey: "desktopBlur") as? Bool ?? true
        let settings = NotebookBackup.Preferences(symbols: model.smartSymbols, blur: blur,
                                                  shortcut: try encoder.encode(model.shortcut))
        let workspace = model.state
        let store = model.store
        let backup = try await Task.detached(priority: .utility) { () throws -> NotebookBackup? in
            let snapshot = try NotebookBackup(workspace: workspace, library: store.contents(), preferences: settings)
            if !manual, let digest = link.digest, try NotebookBackup.digest(snapshot.encoded()) == digest { return nil }
            return snapshot
        }.value
        guard let backup else { return }
        let drive = try await plan()
        guard !review || (manual && checked && link.review) else { throw BackupError.changed }
        let expected = manual && link.review ? copies.first?.id : link.head
        do {
            let result = try await drive.save(backup, expectedHead: expected, manual: manual)
            copies = result
            acceptHead()
            if manual && model.route == .backup { model.toast("Backed up to Google Drive") }
        } catch BackupError.changed {
            try await readHistory(drive)
            throw BackupError.changed
        }
    }

    private func acceptHead() {
        link?.head = copies.first?.id
        link?.digest = copies.first?.digest
        link?.last = copies.first?.created
        link?.review = false
    }

    func inspect(_ copy: DriveCopy) {
        run("Verifying backup…") {
            let data = try await self.plan().fetch(copy)
            if self.model?.route == .backup { self.preview = Preview(copy: copy, notebook: data) }
        }
    }

    func restore() {
        guard let preview, let model, model.route == .backup, !busy, model.flush() else { return }
        do {
            let snapshot = preview.notebook
            previous = try snapshot.restore(to: model.store)
            model.replaceWorkspace(snapshot.workspace)
            model.smartSymbols = snapshot.preferences.symbols
            defaults.set(snapshot.preferences.blur, forKey: "desktopBlur")
            if let data = snapshot.preferences.shortcut,
               let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data), shortcut != model.shortcut {
                restoreShortcut(shortcut)
            }
            acceptHead()
            self.preview = nil
            failure = nil
            model.write()
            model.toast("Notebook restored")
        } catch { failure = error.localizedDescription }
    }

    private func run(_ status: String, _ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        activity = status
        failure = nil
        Task {
            defer { activity = nil }
            do { try await operation() }
            catch {
                if (error as NSError).domain == NSURLErrorDomain {
                    failure = "Can’t reach Google Drive. Your notes are safe on this Mac."
                } else if error is GoogleDriveError || error is BackupError || error is AccountError || error is DiskError {
                    failure = error.localizedDescription
                } else {
                    failure = "The backup operation couldn’t finish. Check your connection and try again."
                }
            }
        }
    }
}
