import Foundation
import Testing
@testable import Notebook

private actor FakeDrive: BackupStorage {
    var items = [DriveCopy]()
    var files = [String: Data]()
    var deletionCount = 0
    var corrupt = false
    var offline = false
    var serial = 0
    func breakDownloads() { corrupt = true }
    func resumeDownloads() { corrupt = false }
    func disconnect() { offline = true }
    func list() throws -> [DriveCopy] {
        if offline { throw URLError(.notConnectedToInternet) }
        return items
    }
    func upload(_ data: Data, digest: String) throws -> DriveCopy {
        serial += 1
        let item = DriveCopy(id: String(serial), created: Date(timeIntervalSince1970: Double(serial)),
                             digest: digest, size: data.count)
        items.append(item)
        files[item.id] = data
        return item
    }
    func download(_ copy: DriveCopy) throws -> Data {
        guard let data = files[copy.id] else { throw BackupError.incomplete }
        return corrupt ? Data("bad".utf8) : data
    }
    func remove(_ copy: DriveCopy) {
        deletionCount += 1
        files[copy.id] = nil
        items.removeAll { $0.id == copy.id }
    }
}

struct BackupTests {
    let prefs = NotebookBackup.Preferences(symbols: true, blur: false, shortcut: Data([99]))
    private func sample(_ text: String = "Research") -> NotebookBackup {
        var workspace = Workspace()
        workspace.pads[0].page = Page(text)
        return NotebookBackup(workspace: workspace, library: Library(), preferences: prefs)
    }

    @Test func restoreWholeNotebook() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = Store(root: root.appendingPathComponent("Source"))
        let destination = Store(root: root.appendingPathComponent("Destination"))
        var workspace = try source.load()
        let page = Page("Research\n- [ ] Read **paper**\n    - [x] <mark>Plan</mark>",
                        dates: Array(repeating: "2026-11-20", count: 3),
                        sections: [PadSection(title: 0, bodyCount: 2, folded: true)])
        workspace.pads[0].page = page
        workspace.addPad(restoring: Pad("Second", page: Page("Notes")))
        _ = workspace.park(0, cursor: 2)
        try source.save(workspace)
        try source.keep(page, source: "One", archive: true)
        try source.createFolder("Ideas")
        try source.createFolder("Empty")
        try source.move(#require(source.contents().entries.first), into: "Ideas")
        try source.keep(Page("Hello 👋"), source: "Two")
        try Data("private".utf8).write(to: source.root.appendingPathComponent("Pads-before-test.json"))
        let original = try NotebookBackup(workspace: source.load(), library: source.contents(), preferences: prefs)
        let data = try original.encoded()
        #expect(!String(decoding: data, as: UTF8.self).contains("private"))
        let restored = try NotebookBackup.decode(data)
        var prior = try destination.load()
        prior.pads[0].page = Page("Keep me")
        try destination.save(prior)
        let rescue = try restored.restore(to: destination)
        #expect(try Store(root: rescue).load() == prior)
        #expect(try destination.load() == workspace)
        let result = try destination.contents()
        #expect(result.folders == ["Empty", "Ideas"])
        #expect(result.entries.first(where: { $0.archive })?.page == page)
        #expect(result.entries.first(where: { $0.archive })?.folder == "Ideas")
        #expect(try NotebookBackup(workspace: destination.load(), library: result,
                                   preferences: restored.preferences).encoded() == data)
    }

    @Test func validateImports() throws {
        let data = try sample().encoded()
        var doc = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        doc["folders"] = ["../Escape"]
        #expect(throws: BackupError.invalid) { try NotebookBackup.decode(JSONSerialization.data(withJSONObject: doc)) }
        doc["folders"] = []
        doc["format"] = 2
        #expect(throws: BackupError.invalid) { try NotebookBackup.decode(JSONSerialization.data(withJSONObject: doc)) }
        #expect(throws: BackupError.invalid) { try NotebookBackup.decode(data.dropLast()) }
        #expect(throws: BackupError.empty) { try sample("").encoded() }
    }

    @Test func dailyCalendarBoundary() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 5 * 3600)!
        let now = Date(timeIntervalSince1970: 19 * 3600 + 30)
        #expect(BackupPlan.due(last: nil, now: now, calendar: calendar))
        #expect(BackupPlan.due(last: now.addingTimeInterval(-60), now: now, calendar: calendar))
        #expect(!BackupPlan.due(last: now.addingTimeInterval(-5), now: now, calendar: calendar))
    }

    @Test func dailyDedupAndOnDemand() async throws {
        let drive = FakeDrive()
        let plan = BackupPlan(storage: drive)
        let initial = try await plan.save(sample(), expectedHead: nil, manual: false)
        let same = try await plan.save(sample(), expectedHead: "1", manual: false)
        #expect(initial == same)
        let manual = try await plan.save(sample(), expectedHead: "1", manual: true)
        #expect(manual.count == 2)
        let updated = try await plan.save(sample("Changed"), expectedHead: "2", manual: false)
        #expect(updated.count == 3)
        let fourth = try await plan.save(sample("Newer"), expectedHead: "3", manual: true)
        #expect(fourth.map(\.id) == ["4", "3", "2"])
        #expect(try await plan.history() == fourth)
        #expect(try await plan.fetch(fourth[1]).workspace.pads[0].page.text == "Changed")
        #expect(await drive.deletionCount == 1)
    }

    @Test func failedVerificationNeverPrunes() async throws {
        let drive = FakeDrive()
        let plan = BackupPlan(storage: drive)
        var head: String?
        for _ in 0..<3 { head = try await plan.save(sample(), expectedHead: head, manual: true).first?.id }
        await drive.breakDownloads()
        await #expect(throws: BackupError.verification) {
            try await plan.save(sample("Next"), expectedHead: head, manual: true)
        }
        #expect(await drive.deletionCount == 0)
        #expect(await drive.files.count == 4)
        let last = try #require(try await plan.history().first)
        await #expect(throws: BackupError.verification) { try await plan.fetch(last) }
        await drive.resumeDownloads()
        let recovered = try await plan.save(sample("Next"), expectedHead: head, manual: false)
        #expect(recovered.map(\.id) == ["4", "3", "2"])
        #expect(await drive.serial == 4)
    }

    @Test func freshOrStaleDeviceCannotPrune() async throws {
        let drive = FakeDrive()
        let plan = BackupPlan(storage: drive)
        _ = try await plan.save(sample(), expectedHead: nil, manual: true)
        await #expect(throws: BackupError.changed) { try await plan.save(sample(), expectedHead: nil, manual: false) }
        await #expect(throws: BackupError.changed) { try await plan.save(sample(), expectedHead: "old", manual: true) }
        await #expect(throws: BackupError.empty) { try await plan.save(sample(""), expectedHead: "1", manual: true) }
        #expect(await drive.files.count == 1)
        await drive.disconnect()
        await #expect(throws: URLError.self) { try await plan.save(sample(), expectedHead: "1", manual: true) }
        #expect(await drive.deletionCount == 0)
    }
}
