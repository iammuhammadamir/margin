import Foundation
import Testing
@testable import Notebook

// Exercise the real REST client without a Google account or a network.
private final class DriveStub: URLProtocol {
    static let body = Data("Test data".utf8)
    static let hash = NotebookBackup.digest(body)
    static let file: [String: Any] = [
        "id": "id_01", "name": "Relay-\(hash).json", "createdTime": "2026-01-01T00:00:00.000Z",
        "size": String(body.count), "appProperties": ["relayBackup": "1", "digest": hash], "sha256Checksum": hash
    ]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func field(_ name: String) -> String? { params.first { $0.name == name }?.value }
        func reply(_ code: Int, _ data: Data = Data(), _ headers: [String: String] = [:]) {
            let http = HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: headers)!
            client!.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client!.urlProtocol(self, didLoad: data)
            client!.urlProtocolDidFinishLoading(self)
        }
        func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject: object) }
        guard url.scheme == "https", url.host == "www.googleapis.com" else { return reply(400) }
        switch request.value(forHTTPHeaderField: "Authorization") {
        case "Bearer test": break
        case "Bearer full": return reply(403, Data("storageQuotaExceeded".utf8))
        default: return reply(401)
        }
        switch (request.httpMethod, url.path) {
        case ("GET", "/drive/v3/about"):
            reply(200, json(["user": ["emailAddress": "user@example.com"]]))
        case ("GET", "/drive/v3/files"):
            guard field("spaces") == "appDataFolder", field("q")?.contains("relayBackup") == true else { return reply(400) }
            if field("pageToken") == nil {
                reply(200, json(["nextPageToken": "a+b", "files": []]))
            } else if field("pageToken") == "a+b" {
                reply(200, json(["files": [Self.file]]))
            } else { reply(400) }
        case ("POST", "/upload/drive/v3/files"):
            guard field("uploadType") == "resumable" else { return reply(400) }
            reply(200, Data(), ["Location": "https://www.googleapis.com/upload/drive/v3/files?upload_id=test"])
        case ("PUT", "/upload/drive/v3/files"):
            guard field("upload_id") == "test" else { return reply(400) }
            reply(200, json(Self.file))
        case ("GET", "/drive/v3/files/id_01") where field("alt") == "media":
            reply(200, Self.body)
        case ("DELETE", "/drive/v3/files/id_01"): reply(204)
        default: reply(400)
        }
    }
}

struct DriveHTTPTests {
    private func drive(_ token: String) -> GoogleDrive {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DriveStub.self]
        return GoogleDrive(token: token, session: URLSession(configuration: config))
    }

    @Test func privateFolderRequests() async throws {
        let service = drive("test")
        #expect(try await service.email() == "user@example.com")
        let item = try await service.upload(DriveStub.body, digest: DriveStub.hash)
        #expect(try await service.list() == [item])
        #expect(try await service.download(item) == DriveStub.body)
        try await service.remove(item)
    }

    @Test func accountErrors() async {
        await #expect(throws: GoogleDriveError.reconnect) { try await drive("expired").list() }
        await #expect(throws: GoogleDriveError.full) { try await drive("full").list() }
    }
}
