# Margin backups in Google Drive

The Homebrew package includes Margin’s desktop OAuth client. Sign in with your own Google account. All installs share the free project's API quota. If Google throttles requests, keep writing offline and retry the backup later. Your sign-in tokens stay in your Mac’s Keychain.

The app was renamed from Relay to Margin. Keep the same Google Cloud project, desktop OAuth client, Keychain service and original Relay data directory. Existing backups use the original filenames and remain readable.

On the first backup check after the rename, macOS may ask whether Margin can use the existing **Relay · Google Drive backup** item. The app can appear unresponsive while Keychain waits for a response. Check the app and item names before approving. **Always Allow** for that item lets scheduled backups use the saved sign-in unattended. This prompt is separate from Google consent and Dock Mode’s Accessibility permission.

## Using backups

Open **••• → Cloud Backup → Sign in with Google**. Margin requests access to its own hidden app data folder. You won't see the files in My Drive. If the account has no Margin copies yet, signing in turns on daily backup and uploads the current nonempty notebook. To pause uploads, turn off **Daily backup**.

Use **Back up now** before switching computers. Wait until the new time appears. Sign in on the other Mac using the same Google account and a build with the same OAuth configuration. Choose **Review…** beside a copy and confirm **Restore notebook**. Each backup contains the active and parked pads, Library notes, archives, folders, dates, formatting, folds, smart symbols setting, blur preference and shortcut. If the shortcut is unavailable, the Mac keeps its own.

Restoring replaces this Mac’s notebook. Margin validates the copy, stages it on disk, and swaps the notebook directories. The previous notebook stays in a separate `Before restore …` folder under `~/Library/Application Support/Relay/`. Use **Show pre-restore copy in Finder** after restoring. The folder can contain private notes.

## Behavior and limits

- Local autosave works independently. While Margin is running, it checks at launch and approximately every 15 minutes for changes due for backup. It retries offline failures and catches up after launch. A successful manual backup counts for the local calendar day.
- A manual upload creates a new copy even when nothing changed. After a successful read-back, Margin retains the newest three copies and permanently removes older ones. Failed verification or interrupted cleanup can leave extra copies. Google does not offer Trash for app data.
- A new Mac that finds previous backups pauses automatic uploads until you restore or explicitly back up this Mac. If another Mac changes the newest copy, Margin asks you to review before continuing. Use one primary Mac. There is no live merging or multi-device locking.
- A backup covers the notebook as seen in Margin, up to 100 MB in encoded form. Local safety copies, signing keys, OAuth credentials, and unrelated files are excluded. Snapshots are JSON, without an extra end-to-end encryption layer. Keep a separate copy of important material.
- **Account → Disconnect** removes the local sign-in. It leaves the Drive copies in place. Google account settings control app authorization. Deleting Margin’s hidden app data in Google Drive can permanently remove backups.

## One-time developer setup

The [Margin homepage](https://iammuhammadamir.github.io/margin/), [privacy policy](https://iammuhammadamir.github.io/margin/privacy.html) and [terms](https://iammuhammadamir.github.io/margin/terms.html) are published by GitHub Pages from the `docs/` directory on `main`. Keep their URLs consistent with Google Auth Platform → Branding and Cloud Backup. After publishing a previously tested OAuth client, use **Account → Sign in again…** once to request a fresh production authorization.

1. Use a dedicated Google Cloud project or one reserved for Margin. Enable the Google Drive API. No storage subscription or server is required if the account has enough free space.
2. In Google Auth Platform, set up the consent screen for Margin. Use the non-sensitive [Drive app data scope](https://developers.google.com/workspace/drive/api/guides/appdata) `https://www.googleapis.com/auth/drive.appdata`. During testing, add your account to the test users. External apps left in Testing normally receive [seven-day refresh tokens](https://developers.google.com/identity/protocols/oauth2#expiration). Use production status for long-lived access when ready.
3. Create a [Desktop app client](https://developers.google.com/identity/protocols/oauth2/native-app) and download its JSON. Choose that file from **Cloud Backup** on an unconfigured build or put it at `~/Library/Application Support/Relay/GoogleClient.json` with owner-only permissions. Keep it outside Git. Maintainers run `scripts/brew-source.sh` after a build to package committed sources, pinned AppAuth sources and only the desktop client ID and client secret fields. Both fields are extractable from the public archive. A copied desktop client is public application configuration, never a substitute for user authorization.
4. Run `scripts/build.sh`. Keep the same project and desktop client on both Macs. Each Mac signs in independently through the browser. Margin uses AppAuth, a loopback callback with PKCE, and macOS Keychain for the user session.

Run `scripts/test.sh` for offline coverage including snapshot restore, daily scheduling, stale and empty notebook guards, retention, failed verification, Drive REST request handling and OAuth request scope. For live testing, use an isolated Google account with disposable notes. Confirm that a fourth successful upload leaves three copies, that another Mac initially offers restore, and that notes saved offline are included after reconnecting.
