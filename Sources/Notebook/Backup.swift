import Foundation
import CryptoKit
import Darwin

public enum BackupError: LocalizedError {
    case invalid, empty, verification, changed, incomplete, tooLarge
    public var errorDescription: String? {
        switch self {
        case .invalid: return "This backup is incomplete or incompatible. Try another copy."
        case .empty: return "Write a note before backing up. Existing backups are safe."
        case .verification: return "Verification failed. Margin kept the previous backups."
        case .changed: return "Another backup appeared in Drive. Review the copies before backing up this Mac."
        case .incomplete: return "Google returned an incomplete backup list. Try again."
        case .tooLarge: return "This notebook exceeds Margin’s 100 MB backup limit."
        }
    }
}

public struct NotebookBackup: Codable {
    public struct Preferences: Codable {
        public let symbols: Bool
        public let blur: Bool
        public let shortcut: Data?
        public init(symbols: Bool, blur: Bool, shortcut: Data?) {
            self.symbols = symbols
            self.blur = blur
            self.shortcut = shortcut
        }
    }

    struct Note: Codable {
        let name: String
        let folder: String?
        let source: String
        let created: Date
        let archive: Bool
        let page: Page
    }

    let format: Int
    public let workspace: Workspace
    public let preferences: Preferences
    let folders: [String]
    let notes: [Note]
    public var noteCount: Int { notes.count }
    public static let limit = 100 * 1024 * 1024

    public init(workspace: Workspace, library: Library, preferences: Preferences) {
        format = 1
        self.workspace = workspace
        self.preferences = preferences
        folders = library.folders.sorted()
        notes = library.entries.map {
            Note(name: $0.url.lastPathComponent, folder: $0.folder, source: $0.source,
                 created: $0.created, archive: $0.archive, page: $0.page)
        }.sorted { ($0.folder ?? "", $0.name) < ($1.folder ?? "", $1.name) }
    }

    private func validate() throws {
        func safe(_ name: String) -> Bool {
            !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") &&
                !name.contains(":") && !name.contains("\0")
        }
        let all = workspace.pads + workspace.parked.map(\.pad)
        guard format == 1, workspace.version == 2 || workspace.version == 3,
              workspace.pads.indices.contains(workspace.active),
              workspace.validParkedPositions, folders.allSatisfy(safe),
              Set(folders.map { $0.lowercased() }).count == folders.count else { throw BackupError.invalid }
        guard !notes.isEmpty || all.contains(where: { !$0.page.isEmpty }) else { throw BackupError.empty }
        var names = Set<String>()
        for note in notes {
            guard safe(note.name), note.name.lowercased().hasSuffix(".md"),
                  names.insert(note.name.lowercased()).inserted,
                  note.folder.map(folders.contains) ?? true else { throw BackupError.invalid }
        }
    }

    public func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.limit else { throw BackupError.tooLarge }
        return data
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= limit else { throw BackupError.tooLarge }
        guard let backup = try? JSONDecoder().decode(Self.self, from: data) else { throw BackupError.invalid }
        try backup.validate()
        return backup
    }

    public static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // Assemble and read back a sibling directory before touching the active notebook.
    public func restore(to store: Store) throws -> URL {
        try validate()
        let previous = store.root.deletingLastPathComponent()
            .appendingPathComponent("Before restore " + UUID().uuidString, isDirectory: true)
        let staged = Store(root: previous)
        try FileManager.default.createDirectory(at: previous, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        do {
            _ = try staged.load()
            try staged.save(workspace)
            for folder in folders { try staged.createFolder(folder) }
            for note in notes {
                let directory = note.folder.map { staged.library.appendingPathComponent($0) } ?? staged.library
                let url = directory.appendingPathComponent(note.name)
                let origin = Store.Origin(created: note.created, source: note.source, archive: note.archive,
                                          dates: note.page.dates, sections: note.page.sections)
                let name = url.deletingPathExtension().lastPathComponent + ".json"
                try JSONEncoder().encode(origin).write(to: staged.metadata.appendingPathComponent(name), options: .withoutOverwriting)
                try Data(note.page.text.utf8).write(to: url, options: .withoutOverwriting)
            }
            let checked = try Self(workspace: staged.load(), library: staged.contents(), preferences: preferences)
            guard try checked.encoded() == encoded() else { throw BackupError.verification }
            // A single filesystem operation leaves either the old or the new directory live.
            guard renamex_np(previous.path, store.root.path, UInt32(RENAME_SWAP)) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } catch {
            try? FileManager.default.removeItem(at: previous)
            throw error
        }
        return previous
    }
}
