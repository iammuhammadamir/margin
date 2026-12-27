import Foundation
import Testing
import Notebook

struct StoreTests {
    private func sample(_ run: (Store) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = Store(root: root)
        _ = try store.load()
        try run(store)
    }

    @Test func dates() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let west = TimeZone(secondsFromGMT: -3600)!
        let sameMoment = Date(timeIntervalSince1970: 0)
        #expect(Page.day(sameMoment, zone: utc) == "1970-01-01")
        #expect(Page.day(sameMoment, zone: west) == "1969-12-31")
        #expect(!Page().needsNewLine(today: "2026-10-02"))
        #expect(Page("one", dates: ["2026-10-01"]).needsNewLine(today: "2026-10-02"))
        #expect(!Page("one\n", dates: ["2026-10-01"]).needsNewLine(today: "2026-10-02"))
    }

    @Test func toggleSectionsSurviveStorage() throws {
        try sample { db in
            let section = PadSection(title: 0, bodyCount: 2, folded: true)
            let page = Page("Review\n- [ ] Test\nNotes\nOutside", dates: Array(repeating: Page.day(), count: 4),
                            sections: [section])
            var workspace = Workspace()
            workspace.pads[0].page = page
            try db.save(workspace)
            #expect(try db.load().pads[0].page == page)
            let url = try db.keep(page, source: "Project")
            #expect(try String(contentsOf: url, encoding: .utf8) == page.text)
            let kept = try #require(db.contents().entries.first)
            #expect(kept.page == page)
            #expect(kept.matches("Test"))
            _ = try db.archive(workspace)
            #expect(try db.contents().entries.first(where: { $0.archive })?.page == page)
        }
    }

    @Test func keepMoveAndFind() throws {
        try sample { db in
            let body = "🧠\nTry OFFLINE mode"
            let url = try db.keep(Page(body), source: "Sync")
            #expect(try String(contentsOf: url, encoding: .utf8) == body)
            let note = try #require(db.contents().entries.first)
            #expect(note.matches("offline"))
            #expect(note.matches("sync"))
            #expect(note.folder == nil)
            try db.createFolder("Research")
            try db.move(note, into: "Research")
            let moved = try #require(db.contents().entries.first)
            #expect(moved.folder == "Research")
            try db.move(moved, into: nil)
            let result = try db.contents()
            #expect(result.entries.count == 1)
            #expect(result.entries.first?.url.resolvingSymlinksInPath() == url.resolvingSymlinksInPath())
            #expect(result.entries.first?.source == "Sync")
            #expect(throws: DiskError.self) { try db.createFolder("../bad") }
            #expect(throws: DiskError.self) { try db.keep(Page("  "), source: "Bad") }
        }
    }

    @Test func archiveAndRestore() throws {
        try sample { db in
            var state = Workspace()
            state.pads[0] = Pad("Sync", page: Page("alpha\nbeta", dates: ["2026-08-01","2026-08-04"]))
            try db.save(state)
            var fresh = try db.archive(state)
            #expect(try db.load() == Workspace())
            let old = try #require(db.contents().entries.first)
            #expect(old.archive)
            fresh.pads[0].page = Page("new")
            fresh.addPad(restoring: Pad(old.source, page: old.page))
            #expect(fresh.pads.count == 2)
            #expect(fresh.pads[0].page.text == "new")
            #expect(fresh.pads[1].page == state.pads[0].page)
            #expect(fresh.active == 1)
        }
    }

    @Test func migrateOldPads() throws {
        try sample { db in
            let pads = [Pad("Atlas"), Pad("Pad 2"), Pad("Orbit"), Pad("Pad 4", page: Page("keep me"))]
            struct Legacy: Codable { let pads: [Pad]; let active: Int }
            let file = db.root.appendingPathComponent("Pads.json")
            let data = try JSONEncoder().encode(Legacy(pads: pads, active: 2))
            try data.write(to: file)
            var saved = try db.load()
            #expect(saved.pads.map(\.name) == ["Atlas","Orbit","Pad 4"])
            #expect(saved.pads.map(\.accent) == [0,2,3])
            #expect(saved.pads.last?.page.text == "keep me")
            #expect(saved.active == 1)
            let files = try FileManager.default.contentsOfDirectory(at: db.root, includingPropertiesForKeys: nil)
            let backup = try #require(files.first(where: { $0.lastPathComponent.hasPrefix("Pads-before-") }))
            #expect(try Data(contentsOf: backup) == data)
            saved.addPad()
            #expect(saved.pads.last?.name == "Pad 5")
            try db.save(saved)
            #expect(try db.load() == saved)
        }
    }

    @Test func parkingPersistsUntilManualResume() throws {
        try sample { db in
            var state = Workspace()
            #expect(state.park(0, cursor: 0) == nil)
            for _ in 1...3 { state.addPad() }
            state.pads[2].page = Page("Resume me", dates: ["2026-01-02"])
            let original = state.pads
            #expect(state.park(2, cursor: 4) == 0)
            #expect(state.park(0, cursor: 0) == 0)
            #expect(state.pads[state.active] == original[3])
            try db.save(state)
            var loaded = try db.load()
            #expect(loaded == state)
            #expect(try db.contents().entries.isEmpty)
            loaded.addPad()
            #expect(loaded.pads.last?.accent == 4)
            #expect(loaded.pads.last?.name == "Pad 5")
            #expect(loaded.resume(1)?.cursor == 4)
            #expect(loaded.pads[loaded.active] == original[2])
            #expect(loaded.resume(0)?.pad == original[0])
            #expect(Array(loaded.pads.prefix(4)) == original)
            #expect(loaded.resume(0) == nil)
        }
    }

    @Test func archivingWithParkedPads() throws {
        try sample { db in
            var state = Workspace()
            state.addPad()
            state.addPad()
            let original = state.pads
            _ = state.park(0, cursor: 0)
            _ = state.park(1, cursor: 0)
            state.pads[0].page = Page("archive only this")
            var next = try db.archive(state)
            #expect(next.pads.count == 1)
            #expect(next.parked.count == 2)
            #expect(try db.load() == next)
            _ = next.resume(0)
            _ = next.resume(0)
            #expect(next.pads[0] == original[0])
            #expect(next.pads[1] == original[2])
            #expect(try db.contents().entries.count == 1)
        }
    }

    @Test func manyPads() throws {
        try sample { db in
            var state = Workspace()
            for _ in 1..<18 { state.addPad() }
            try db.save(state)
            #expect(try db.load() == state)
            #expect(state.active == 17)
            state.active = 4
            let next = try db.archive(state)
            #expect(next.pads[4] == state.pads[5])
            #expect(try db.contents().entries.isEmpty)
        }
    }

    @Test func failedArchiveLeavesDraftIntact() throws {
        try sample { db in
            var state = Workspace()
            state.pads[0].page = Page("still here")
            try db.save(state)
            try FileManager.default.removeItem(at: db.library)
            #expect(throws: (any Error).self) { try db.archive(state) }
            #expect(try db.load() == state)
        }
    }
}
