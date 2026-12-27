import SwiftUI
import Notebook
import AppAuth

extension Delegate {
    func checkBackupView() {
        let controller = BackupController(defaults: UserDefaults(suiteName: testDomain)!)
        controller.configured = true
        let view = NSHostingView(rootView: BackupView(backup: controller).background(Color(nsColor: .windowBackgroundColor)))
        view.frame = NSRect(x: 0, y: 0, width: 390, height: 460)
        view.layoutSubtreeIfNeeded()
        guard controller.email == nil, !controller.daily, !controller.busy,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            print("FAIL: new installs start offline"); exit(1)
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/backup.png"))
        print("PASS: new installs start offline and show backup setup at dock width")

        let client = GoogleClient.Desktop(client_id: "demo.apps.googleusercontent.com", client_secret: "test")
        let request = GoogleAccount.request(client, redirect: URL(string: "http://127.0.0.1:4321/")!)
        let query = URLComponents(url: request.authorizationRequestURL(), resolvingAgainstBaseURL: false)?.queryItems ?? []
        func field(_ key: String) -> String? { query.first { $0.name == key }?.value }
        guard field("scope") == "https://www.googleapis.com/auth/drive.appdata",
              field("access_type") == "offline", field("state") != nil, field("code_challenge_method") == "S256",
              field("code_challenge") != nil, field("client_secret") == nil else {
            print("FAIL: OAuth configuration"); exit(1)
        }
        print("PASS: sign-in uses PKCE and requests only Margin app data")
    }
}
