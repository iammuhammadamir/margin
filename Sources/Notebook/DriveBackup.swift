import Foundation

public struct DriveCopy: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let created: Date
    public let digest: String
    public let size: Int

    static func newestFirst(_ a: Self, _ b: Self) -> Bool {
        a.created == b.created ? a.id > b.id : a.created > b.created
    }
}

public protocol BackupStorage {
    func list() async throws -> [DriveCopy]
    func upload(_ data: Data, digest: String) async throws -> DriveCopy
    func download(_ copy: DriveCopy) async throws -> Data
    func remove(_ copy: DriveCopy) async throws
}

public struct BackupPlan {
    public static let limit = 3
    public let storage: BackupStorage
    public init(storage: BackupStorage) { self.storage = storage }

    public static func due(last: Date?, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let last else { return true }
        return !calendar.isDate(last, inSameDayAs: now)
    }

    public func history() async throws -> [DriveCopy] {
        try await storage.list().sorted(by: DriveCopy.newestFirst)
    }

    public func fetch(_ copy: DriveCopy) async throws -> NotebookBackup {
        let data = try await storage.download(copy)
        guard data.count == copy.size, NotebookBackup.digest(data) == copy.digest else {
            throw BackupError.verification
        }
        return try NotebookBackup.decode(data)
    }

    // A Mac must know which backup it is advancing. A new installation or
    // a different Mac's upload requires a restore or an explicit decision.
    public func save(_ backup: NotebookBackup, expectedHead: String?, manual: Bool) async throws -> [DriveCopy] {
        let data = try backup.encoded()
        let digest = NotebookBackup.digest(data)
        var copies = try await history()
        // A lost response after upload can leave an extra copy. Only adopt it if
        // this Mac recognizes its predecessor and can verify the exact bytes.
        let interrupted = !manual && expectedHead != nil && copies.count > Self.limit &&
            copies.first?.digest == digest && copies.dropFirst().first?.id == expectedHead
        guard copies.first?.id == expectedHead || interrupted else { throw BackupError.changed }
        if let latest = copies.first, latest.digest == digest && !manual {
            if copies.count <= Self.limit { return copies }
            _ = try await fetch(latest)
        } else {
            let uploaded = try await storage.upload(data, digest: digest)
            guard uploaded.digest == digest, uploaded.size == data.count,
                  try await storage.download(uploaded) == data else { throw BackupError.verification }
            copies.insert(uploaded, at: 0)
        }
        for old in copies.dropFirst(Self.limit).reversed() {
            try Task.checkCancellation()
            try await storage.remove(old)
        }
        return Array(copies.prefix(Self.limit))
    }
}

public enum GoogleDriveError: LocalizedError, Equatable {
    case reconnect, denied, full, unavailable(Int)
    public var errorDescription: String? {
        switch self {
        case .reconnect: return "Sign in again to resume Google Drive backups."
        case .denied: return "Google Drive denied access. Check the Drive API and Margin’s app data permission."
        case .full: return "Google Drive is full. Free some space to resume backups."
        case .unavailable(let status): return "Google Drive couldn’t complete the request (\(status)). Try again."
        }
    }
}

public struct GoogleDrive: BackupStorage {
    private let token: String
    private let session: URLSession
    // Keep the original Relay filenames and appProperties so every version sees
    // the same three backups, including after the app was renamed to Margin.
    private let base = "https://www.googleapis.com/drive/v3/files"
    private let fields = "id,name,createdTime,size,appProperties,sha256Checksum"

    public init(token: String, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.token = token
        self.session = session
    }

    private struct Listing: Decodable {
        let nextPageToken: String?
        let incompleteSearch: Bool?
        let files: [File]
    }

    private struct File: Decodable {
        let id: String
        let name: String
        let createdTime: String
        let size: String?
        let appProperties: [String: String]?
        let sha256Checksum: String?

        func copy() throws -> DriveCopy {
            let iso = ISO8601DateFormatter()
            iso.formatOptions.insert(.withFractionalSeconds)
            guard let date = iso.date(from: createdTime) ?? ISO8601DateFormatter().date(from: createdTime),
                  let bytes = Int(size ?? ""), bytes > 0,
                  appProperties?["relayBackup"] == "1",
                  let hash = appProperties?["digest"], hash.count == 64, hash.allSatisfy(\.isHexDigit),
                  name == "Relay-\(hash).json", !id.isEmpty,
                  id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") })
            else { throw BackupError.incomplete }
            guard sha256Checksum == nil || sha256Checksum == hash else { throw BackupError.verification }
            return DriveCopy(id: id, created: date, digest: hash, size: bytes)
        }
    }

    private func send(_ path: String, query: [String: String] = [:], method: String = "GET",
                         body: Data? = nil, type: String? = nil) async throws -> (Data, HTTPURLResponse) {
        var url = URLComponents(string: path)!
        if !query.isEmpty {
            url.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
            url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        var request = URLRequest(url: url.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw BackupError.incomplete }
        let status = http.statusCode
        switch status {
        case 200..<300: return (data, http)
        case 401: throw GoogleDriveError.reconnect
        case 403:
            if data.range(of: Data("storageQuotaExceeded".utf8)) != nil { throw GoogleDriveError.full }
            throw GoogleDriveError.denied
        case 404 where method == "DELETE": return (Data(), http)
        default: throw GoogleDriveError.unavailable(status)
        }
    }

    public func email() async throws -> String {
        struct About: Decodable {
            struct User: Decodable { let emailAddress: String }
            let user: User
        }
        let (data, _) = try await send("https://www.googleapis.com/drive/v3/about", query: ["fields": "user(emailAddress)"])
        return try JSONDecoder().decode(About.self, from: data).user.emailAddress
    }

    public func list() async throws -> [DriveCopy] {
        var query = ["spaces": "appDataFolder", "pageSize": "100",
                     "q": "trashed = false and appProperties has { key='relayBackup' and value='1' }",
                     "fields": "nextPageToken,incompleteSearch,files(\(fields))"]
        var result = [DriveCopy]()
        repeat {
            let data = try await send(base, query: query).0
            let page = try JSONDecoder().decode(Listing.self, from: data)
            guard page.incompleteSearch != true else { throw BackupError.incomplete }
            result += try page.files.map { try $0.copy() }
            query["pageToken"] = page.nextPageToken
        } while query["pageToken"] != nil
        guard Set(result.map(\.id)).count == result.count else { throw BackupError.incomplete }
        return result
    }

    public func upload(_ data: Data, digest: String) async throws -> DriveCopy {
        let metadata: [String: Any] = ["name": "Relay-\(digest).json", "parents": ["appDataFolder"],
                                       "appProperties": ["relayBackup": "1", "digest": digest]]
        let (_, response) = try await send("https://www.googleapis.com/upload/drive/v3/files",
                                           query: ["uploadType": "resumable", "fields": fields], method: "POST",
                                           body: JSONSerialization.data(withJSONObject: metadata), type: "application/json")
        guard let location = response.value(forHTTPHeaderField: "Location"),
              let url = URL(string: location), url.scheme == "https", url.host == "www.googleapis.com",
              url.port == nil, url.path == "/upload/drive/v3/files" else { throw BackupError.incomplete }
        let (result, _) = try await send(location, method: "PUT", body: data, type: "application/json")
        return try JSONDecoder().decode(File.self, from: result).copy()
    }

    public func download(_ copy: DriveCopy) async throws -> Data {
        guard copy.size <= NotebookBackup.limit else { throw BackupError.tooLarge }
        return try await send(base + "/" + copy.id, query: ["alt": "media"]).0
    }

    public func remove(_ copy: DriveCopy) async throws {
        _ = try await send(base + "/" + copy.id, method: "DELETE")
    }
}
