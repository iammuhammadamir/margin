import AppKit
import AppAuth
import Notebook
import Security

enum AccountError: LocalizedError {
    case missingClient, keychain, cancelled, failed
    var errorDescription: String? {
        switch self {
        case .missingClient: return "Choose the Google Desktop OAuth client JSON for Margin to enable sign-in."
        case .keychain: return "Margin couldn’t access your sign-in in the login keychain."
        case .cancelled: return "Google sign-in was cancelled."
        case .failed: return "Google sign-in didn’t finish. Check the app data permission and try again."
        }
    }
}

struct GoogleClient: Decodable {
    struct Desktop: Decodable {
        let client_id: String
        let client_secret: String
    }
    let installed: Desktop

    static let local = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Relay/GoogleClient.json")

    static func read(_ url: URL) throws -> Self {
        guard let data = try? Data(contentsOf: url),
              let client = try? JSONDecoder().decode(Self.self, from: data),
              client.installed.client_id.hasSuffix(".apps.googleusercontent.com"),
              !client.installed.client_secret.isEmpty else { throw AccountError.missingClient }
        return client
    }

    static var current: Self? {
        if let url = Bundle.main.url(forResource: "GoogleClient", withExtension: "json") {
            return try? read(url)
        }
        return try? read(local)
    }
}

// Only the signed app's OAuth session lives in the login keychain. Never put
// access or refresh tokens in defaults, the notebook or a backup.
private enum AccountKeychain {
    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.focusnotepad.Relay.GoogleDrive",
         kSecAttrAccount as String: "backup"]
    }

    static func read() throws -> OIDAuthState {
        var options = query
        options[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(options as CFDictionary, &item)
        if status == errSecItemNotFound { throw GoogleDriveError.reconnect }
        guard status == errSecSuccess, let data = item as? Data,
              let state = try NSKeyedUnarchiver.unarchivedObject(ofClass: OIDAuthState.self, from: data)
        else { throw AccountError.keychain }
        return state
    }

    static func save(_ state: OIDAuthState) throws {
        let data = try NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: true)
        let values: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrLabel as String: "Margin · Google Drive backup"]
        var result = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if result == errSecItemNotFound {
            var item = query
            item.merge(values) { _, new in new }
            result = SecItemAdd(item as CFDictionary, nil)
        }
        guard result == errSecSuccess else { throw AccountError.keychain }
    }

    static func clear() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw AccountError.keychain }
    }
}

@MainActor final class GoogleAccount {
    private var listener: OIDRedirectHTTPHandler?
    private var session: OIDAuthState?
    private static let scope = "https://www.googleapis.com/auth/drive.appdata"

    static func request(_ client: GoogleClient.Desktop, redirect: URL) -> OIDAuthorizationRequest {
        let config = OIDServiceConfiguration(
            authorizationEndpoint: URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!,
            tokenEndpoint: URL(string: "https://oauth2.googleapis.com/token")!)
        return OIDAuthorizationRequest(configuration: config, clientId: client.client_id,
            clientSecret: client.client_secret, scopes: [scope], redirectURL: redirect, responseType: OIDResponseTypeCode,
            additionalParameters: ["access_type": "offline", "prompt": "consent select_account"])
    }

    func signIn() async throws -> String {
        guard let client = GoogleClient.current?.installed else { throw AccountError.missingClient }
        let handler = OIDRedirectHTTPHandler(successURL: nil)
        var listenerError: NSError?
        let redirect = handler.startHTTPListener(&listenerError)
        guard listenerError == nil else { throw AccountError.failed }
        let request = Self.request(client, redirect: redirect)
        listener = handler
        let timeout = Task {
            try await Task.sleep(for: .seconds(300))
            handler.cancelHTTPListener()
        }
        defer { timeout.cancel(); listener = nil }
        let signed: OIDAuthState = try await withCheckedThrowingContinuation { continuation in
            // Use the default browser with AppAuth's loopback receiver and PKCE.
            handler.currentAuthorizationFlow = OIDAuthState.authState(byPresenting: request,
                externalUserAgent: MarginBrowser()) { state, error in
                if let state, state.refreshToken != nil {
                    continuation.resume(returning: state)
                } else {
                    let cancelled = (error as NSError?)?.domain == OIDGeneralErrorDomain
                    continuation.resume(throwing: cancelled ? AccountError.cancelled : AccountError.failed)
                }
            }
        }
        guard let token = signed.lastTokenResponse?.accessToken else { throw AccountError.failed }
        let email = try await GoogleDrive(token: token).email()
        try AccountKeychain.save(signed)
        session = signed
        return email
    }

    func cancel() { listener?.cancelHTTPListener() }

    func drive() async throws -> GoogleDrive {
        let state = try session ?? AccountKeychain.read()
        session = state
        let last = state.lastTokenResponse
        let token: String = try await withCheckedThrowingContinuation { continuation in
            state.performAction { token, _, error in
                if let token { continuation.resume(returning: token) }
                else if let error, state.isAuthorized { continuation.resume(throwing: error) }
                else { continuation.resume(throwing: GoogleDriveError.reconnect) }
            }
        }
        if last !== state.lastTokenResponse { try AccountKeychain.save(state) }
        return GoogleDrive(token: token)
    }

    func disconnect() throws {
        try AccountKeychain.clear()
        session = nil
    }
}

// A Desktop OAuth client uses a loopback URL. Open the system browser directly
// so the user can select an existing profile without a custom scheme.
private final class MarginBrowser: NSObject, OIDExternalUserAgent {
    func present(_ request: OIDExternalUserAgentRequest, session: OIDExternalUserAgentSession) -> Bool {
        guard let url = request.externalUserAgentRequestURL(), url.scheme == "https",
              url.host == "accounts.google.com" else { return false }
        return NSWorkspace.shared.open(url)
    }

    func dismiss(animated: Bool, completion: @escaping () -> Void) { completion() }
}
