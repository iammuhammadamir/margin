import Foundation

public struct Page: Codable, Equatable {
    public var text: String
    public var dates: [String]
    public var sections: [PadSection]?

    public init(_ text: String = "", dates: [String] = [], sections: [PadSection]? = nil) {
        self.text = text
        self.dates = dates
        self.sections = sections
    }

    public var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static func day(_ date: Date = Date(), zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    public func needsNewLine(today: String) -> Bool {
        !text.isEmpty && !text.hasSuffix("\n") && dates.last != today
    }
}

public struct Pad: Codable, Equatable {
    public var name: String
    public var page: Page
    public var accent: Int?
    // Identity only. Grants are local to this Mac and never stored in a pad.
    public var agentID: UUID?
    public init(_ name: String, page: Page = Page(), accent: Int? = nil) {
        self.name = name
        self.page = page
        self.accent = accent
    }
}

public struct ParkedPad: Codable, Equatable {
    public let pad: Pad
    public let cursor: Int
    fileprivate var position: Int
}

public struct Workspace: Codable, Equatable {
    public private(set) var version: Int? = 2
    public var pads = [Pad("Pad 1", accent: 0)]
    public var active = 0
    // Older workspaces have no parked collection.
    private var parkedPads: [ParkedPad]?
    public var parked: [ParkedPad] { parkedPads ?? [] }
    public init() {}

    mutating func migrateFixedPads() throws {
        guard version == nil, pads.count == 4 else { throw DiskError.invalidState }
        let keep = pads.indices.filter { i in
            let pad = pads[i]
            return pad.name != "Pad \(i + 1)" || !pad.page.text.isEmpty || !pad.page.dates.isEmpty
        }
        if keep.isEmpty {
            self = Workspace()
            return
        }
        let previous = active
        pads = keep.map { i in
            var pad = pads[i]
            pad.accent = i
            return pad
        }
        active = keep.firstIndex(of: previous) ?? 0
        version = 2
    }

    public mutating func addPad(restoring restored: Pad? = nil) {
        let all = pads + parked.map(\.pad)
        let names = Set(all.map(\.name))
        var n = pads.count + 1
        while names.contains("Pad \(n)") { n += 1 }
        var next = restored ?? Pad("Pad \(n)")
        let used = Set(all.compactMap(\.accent))
        next.accent = (0...all.count).first { !used.contains($0) }
        pads.append(next)
        active = pads.count - 1
    }

    // Full positions include hidden tabs, so resuming in any order restores the strip.
    private func position(of visibleIndex: Int) -> Int {
        var position = visibleIndex
        for item in parked where item.position <= position { position += 1 }
        return position
    }

    public mutating func park(_ index: Int, cursor: Int) -> Int? {
        guard pads.count > 1, pads.indices.contains(index) else { return nil }
        let slot = position(of: index)
        var hidden = parked
        let destination = hidden.firstIndex { $0.position > slot } ?? hidden.count
        hidden.insert(ParkedPad(pad: pads.remove(at: index), cursor: cursor, position: slot),
                      at: destination)
        parkedPads = hidden
        version = 3  // Prevent older builds from silently dropping parked pads.
        if index < active { active -= 1 }
        active = min(active, pads.count - 1)
        return destination
    }

    public mutating func resume(_ index: Int) -> ParkedPad? {
        guard parked.indices.contains(index) else { return nil }
        var hidden = parked
        let entry = hidden.remove(at: index)
        let destination = entry.position - index
        guard (0...pads.count).contains(destination) else { return nil }
        parkedPads = hidden.isEmpty ? nil : hidden
        pads.insert(entry.pad, at: destination)
        active = destination
        return entry
    }

    mutating func removeActive() {
        let slot = position(of: active)
        pads.remove(at: active)
        for i in parked.indices where parked[i].position > slot {
            parkedPads?[i].position -= 1
        }
        if pads.isEmpty { addPad() }
        else { active = min(active, pads.count - 1) }
    }
}

public struct Entry: Identifiable {
    public let url: URL
    public let created: Date
    public let source: String
    public let archive: Bool
    public let folder: String?
    public let page: Page
    public init(url: URL, created: Date, source: String, archive: Bool, folder: String?, page: Page) {
        self.url = url
        self.created = created
        self.source = source
        self.archive = archive
        self.folder = folder
        self.page = page
    }

    public var id: URL { url }
    public var title: String {
        let first = page.text.split(whereSeparator: \.isNewline)
            .lazy.map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? source
        return String(first.prefix(100))
    }
    public func matches(_ query: String) -> Bool {
        query.isEmpty || source.localizedCaseInsensitiveContains(query)
            || page.text.localizedCaseInsensitiveContains(query)
    }
}

public struct Library {
    public var folders: [String] = []
    public var entries: [Entry] = []
    public init() {}
}

public enum DiskError: LocalizedError {
    case invalidState, invalidFolder, blank
    public var errorDescription: String? {
        switch self {
        case .invalidState: return "The pad file could not be read safely. It was left untouched."
        case .invalidFolder: return "Choose a new folder name without a leading dot, slash or colon."
        case .blank: return "Write something first."
        }
    }
}

public struct Store {
    public let root: URL
    private var file: URL { root.appendingPathComponent("Pads.json") }
    public var library: URL { root.appendingPathComponent("Library", isDirectory: true) }
    var metadata: URL { root.appendingPathComponent("Origins", isDirectory: true) }
    private let fm = FileManager.default
    struct Origin: Codable {
        let created: Date
        let source: String
        let archive: Bool
        let dates: [String]
        let sections: [PadSection]?
    }

    public init(root: URL) { self.root = root }

    public func load() throws -> Workspace {
        try fm.createDirectory(at: library, withIntermediateDirectories: true)
        try fm.createDirectory(at: metadata, withIntermediateDirectories: true)
        guard fm.fileExists(atPath: file.path) else { return Workspace() }
        var value = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: file))
        guard value.pads.indices.contains(value.active) else { throw DiskError.invalidState }
        if value.version == nil {
            try value.migrateFixedPads()
            let backup = root.appendingPathComponent("Pads-before-dynamic-\(UUID().uuidString).json")
            try fm.copyItem(at: file, to: backup)
            try save(value)
        }
        guard value.version == 2 || value.version == 3 else { throw DiskError.invalidState }
        return value
    }

    public func save(_ value: Workspace) throws {
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }

    @discardableResult
    public func keep(_ page: Page, source: String, archive: Bool = false) throws -> URL {
        guard !page.isEmpty else { throw DiskError.blank }
        let name = "\(Page.day())-\(UUID().uuidString)"
        let url = library.appendingPathComponent(name + ".md")
        let info = metadata.appendingPathComponent(name + ".json")
        let origin = Origin(created: Date(), source: source, archive: archive, dates: page.dates, sections: page.sections)
        try JSONEncoder().encode(origin).write(to: info, options: .atomic)
        do {
            try page.text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            try? fm.removeItem(at: info)
            throw error
        }
        return url
    }

    // Store the old page first. Even if the workspace write fails, the draft survives.
    public func archive(_ state: Workspace) throws -> Workspace {
        let old = state.pads[state.active]
        if !old.page.isEmpty { try keep(old.page, source: old.name, archive: true) }
        var next = state
        next.removeActive()
        try save(next)
        return next
    }

    private func directory(_ folder: String) throws -> URL {
        guard !folder.isEmpty, !folder.hasPrefix("."), !folder.contains("/"), !folder.contains(":")
        else { throw DiskError.invalidFolder }
        return library.appendingPathComponent(folder, isDirectory: true)
    }

    public func createFolder(_ name: String) throws {
        try fm.createDirectory(at: directory(name), withIntermediateDirectories: false)
    }

    public func move(_ entry: Entry, into folder: String?) throws {
        if folder == entry.folder { return }
        let target = try folder.map(directory) ?? library
        guard try target.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
        else { throw DiskError.invalidFolder }
        try fm.moveItem(at: entry.url, to: target.appendingPathComponent(entry.url.lastPathComponent))
    }

    public func contents() throws -> Library {
        var result = Library()
        func scan(_ dir: URL, folder: String?) throws {
            let files = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil,
                                                    options: .skipsHiddenFiles)
            for url in files {
                let attrs = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .creationDateKey])
                if attrs.isSymbolicLink == true { continue }
                if attrs.isDirectory == true {
                    if folder == nil {
                        result.folders.append(url.lastPathComponent)
                        try scan(url, folder: url.lastPathComponent)
                    }
                    continue
                }
                guard url.pathExtension.lowercased() == "md" else { continue }
                let name = url.deletingPathExtension().lastPathComponent
                let info = metadata.appendingPathComponent(name + ".json")
                let origin = try? JSONDecoder().decode(Origin.self, from: Data(contentsOf: info))
                let body = try String(contentsOf: url, encoding: .utf8)
                result.entries.append(Entry(
                    url: url, created: origin?.created ?? attrs.creationDate ?? .distantPast,
                    source: origin?.source ?? name, archive: origin?.archive ?? false,
                    folder: folder, page: Page(body, dates: origin?.dates ?? [], sections: origin?.sections)
                ))
            }
        }
        try scan(library, folder: nil)
        result.entries.sort { $0.created > $1.created }
        result.folders.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        return result
    }
}

extension Workspace {
    var validParkedPositions: Bool {
        let positions = parked.map(\.position)
        return positions == positions.sorted() && Set(positions).count == positions.count &&
            positions.allSatisfy { (0..<(pads.count + parked.count)).contains($0) }
    }
}
