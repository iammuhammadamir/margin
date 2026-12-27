import SwiftUI
import Notebook

struct BackupView: View {
    @ObservedObject var backup: BackupController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let preview = backup.preview {
                    restore(preview)
                } else if let email = backup.email {
                    account(email)
                } else {
                    welcome
                }
                if let activity = backup.activity {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(activity).foregroundStyle(.secondary)
                        if backup.signingIn { Button("Cancel") { backup.cancelLogin() } }
                    }
                }
                if let failure = backup.failure {
                    Label(failure, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if let previous = backup.previous {
                    Button("Show pre-restore copy in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([previous])
                    }.buttonStyle(.link)
                }
                if backup.preview == nil {
                    HStack(spacing: 16) {
                        Link("Privacy Policy", destination: URL(string: "https://iammuhammadamir.github.io/margin-notebook/privacy.html")!)
                        Link("Terms of Service", destination: URL(string: "https://iammuhammadamir.github.io/margin-notebook/terms.html")!)
                    }.font(.caption)
                }
            }
            .frame(maxWidth: 460, alignment: .leading).padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear { backup.refresh() }
        .onDisappear { backup.preview = nil }
        .alert("Back up this Mac?", isPresented: $backup.confirmUpload) {
            Button("Cancel", role: .cancel) {}
            Button("Back up this Mac") { backup.backUp() }
        } message: {
            Text("This Mac will become the source for daily backups. Only the three newest copies will remain in Drive.")
        }
        .alert("Disconnect Google Drive?", isPresented: $backup.confirmDisconnect) {
            Button("Cancel", role: .cancel) {}
            Button("Disconnect") { backup.disconnect() }
        } message: {
            Text("This removes the saved sign-in on this Mac. Your notebook and existing Drive backups will stay in place.")
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "arrow.up.doc").font(.system(size: 30)).foregroundStyle(.tint)
            Text("Bring your notes to your next Mac").font(.title2.weight(.semibold))
            Text("Keep the last three copies of your notebook in Google Drive. Margin saves locally first and backs up changes daily while it’s running.")
            Text("Margin can only access its own app folder. Sign in with the same account on another Mac to restore.")
                .foregroundStyle(.secondary)
            if backup.configured {
                Button("Sign in with Google") { backup.connect() }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(backup.busy)
            } else {
                Text("This build needs a Google Desktop OAuth client before you can sign in.")
                    .foregroundStyle(.secondary)
                Button("Choose Google client JSON…") { backup.importClient() }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func account(_ email: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("Google Drive").font(.headline)
                Text(email).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Menu("Account") {
                Button("Sign in again…") { backup.connect() }
                Button("Disconnect…") { backup.confirmDisconnect = true }
            }.fixedSize().disabled(backup.busy)
        }
        Toggle("Daily backup", isOn: $backup.daily).toggleStyle(.switch).disabled(backup.busy)
        if backup.review {
            Text("Drive has changed. Restore a copy below or back up this Mac to resume daily backups.")
                .foregroundStyle(.secondary)
        } else {
            Text("Changes are backed up once a day while Margin is running. Your notebook always works offline.")
                .foregroundStyle(.secondary)
        }
        HStack {
            if let last = backup.last {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last backup").font(.caption).foregroundStyle(.secondary)
                    Text(last.formatted(date: .abbreviated, time: .shortened))
                }
            }
            Spacer()
            Button("Back up now") {
                if backup.review { backup.confirmUpload = true }
                else { backup.backUp() }
            }.buttonStyle(.borderedProminent).disabled(backup.busy)
        }
        Divider()
        HStack {
            Text("Restore a backup").font(.headline)
            Spacer()
            Button { backup.refresh() } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.plain).help("Refresh backups").accessibilityLabel("Refresh backups").disabled(backup.busy)
        }
        if backup.copies.isEmpty && !backup.busy && backup.failure == nil {
            Text("No backups yet").foregroundStyle(.secondary)
        }
        ForEach(backup.copies) { item in
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.created.formatted(date: .abbreviated, time: .standard))
                    Text(ByteCountFormatter.string(fromByteCount: Int64(item.size), countStyle: .file))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Review…") { backup.inspect(item) }.disabled(backup.busy)
            }
        }
        Text("Margin keeps the latest three backups in Google Drive.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private func restore(_ preview: BackupController.Preview) -> some View {
        let snapshot = preview.notebook
        return VStack(alignment: .leading, spacing: 16) {
            Text("Restore this notebook?").font(.title2.weight(.semibold))
            Text(preview.copy.created.formatted(date: .long, time: .standard)).foregroundStyle(.secondary)
            Text("\(snapshot.workspace.pads.count) active pads · \(snapshot.workspace.parked.count) parked · \(snapshot.noteCount) saved notes")
            Text("This replaces your current pads, Library, and writing preferences. Margin keeps the previous notebook in a separate folder on this Mac.")
            HStack {
                Button("Cancel") { backup.preview = nil }
                Button("Restore notebook") { backup.restore() }.buttonStyle(.borderedProminent)
            }
        }
    }
}
