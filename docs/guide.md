# Margin guide

[Back to Margin](../README.md) · [Keyboard shortcuts](#keyboard-shortcuts) · [Dock Mode](#dock-mode) · [Development](#development)

**Upgrading from Relay?** Quit Relay before opening Margin for the first time. Both builds use the same notebook, preferences, Google Drive backups, Keychain service and signing identity. Keep the existing `~/Library/Application Support/Relay/` directory in place.

Open `dist/Margin.app` once per login. Margin stays available in the background without a Dock or menu bar icon. Press **⌘;** to show or hide it. If the shortcut is taken, choose another when Margin opens.

## Keyboard shortcuts

Open **⋯ → ⓘ Keyboard Shortcuts** to see the current shortcuts. Esc returns to the same place in your pad.

| Action | Keys |
| --- | --- |
| Return to the previous view or hide the pad | Esc |
| Create a pad | ⌘N or ＋ |
| Park the current pad | ⌘P |
| Switch to an existing pad | ⌘1 through ⌘9 |
| Keep the selection, or the whole pad if nothing is selected | ⌘Return |
| Search the library | ⌘K |
| Show or hide the right dock | ⌘; |
| Bold | ⌘B |
| Heading | ⇧⌘H |
| Create a section at the beginning of a line | `/toggle` then Space |
| Fold or expand the current section | ⌥⌘T |
| Toggle line highlight | ⇧⌘L |
| Start a to-do at the beginning of a line | `[]` then Space |
| Check or reopen to-dos | ⇧⌘Return |
| Indent or outdent list items | Tab or ⇧Tab |
| Bulleted list | ⇧⌘8 |
| Numbered list | ⇧⌘7 |
| Change the shortcut | ⌘, |
| Quit | ⌘Q |

Double-click a pad name to edit it in place. Press Return to save or Esc to cancel. The ellipsis menu lets you archive a written pad or close an empty one. At least one pad always stays open. Restore an archive to open a copy in a new tab. The dropdown lists every pad when the tabs no longer fit.

## Dock Mode

Press **⌘;**. Margin pins to the right 30% of the current display, with a minimum width of 390 points. The desktop stays clear and you can switch apps without hiding your notes.

To fit other apps beside Margin, click **Allow…** and enable Margin in **System Settings → Privacy & Security → Accessibility**. Without access, Margin stays pinned and other windows can extend behind it.

If an older, ad hoc build was already enabled, macOS may still show its switch as on. Remove that old entry with **−** once. Use the folder button on the permission banner to locate this copy of Margin and add it with **+**. Dock Mode checks for the change while open and begins fitting windows automatically.

See [why Dock Mode lost access after an update](dock-accessibility.md) for the incident, recovery steps, and regression checks.

While docked, Margin checks window positions about every 0.4 seconds. It moves overlapping windows left and narrows them only when needed. A new window can briefly appear behind the pad. Full-screen apps, dialogs, and windows with minimum size requirements can limit the split.

Press **⌘;** again or click **Margin** in the footer to hide the notebook. On exit, Margin returns each adjusted window to its previous size and position. If an app is unavailable, Margin retries briefly and again when you switch back, unhide the app, or change Spaces. Moving or resizing a window yourself cancels its pending restore. Pending restores only last while Margin is running.

## Foldable sections

Start a plain line with `/toggle` and Space. Type a title and press Return to write inside. Return on an empty final line takes you back to the margin. Inside a list, finish the list first. An empty line in the middle of a section stays inside.

Click the chevron or press **⌥⌘T** from the title or body. Return at the end of a closed title starts a normal line below the whole section. A red count beside a closed title shows unfinished tasks inside it. Clicking the footer task count opens the section containing the next task.

Select existing paragraphs from one day and choose **Aa → Wrap in toggle** to give them a title. Use **Aa → Remove toggle** to keep the text without folding. Sections are one level deep. Headings and nested lists inside a section keep their own formatting.

Margin remembers folded sections across launches. Library copies open expanded so search matches are visible. Markdown files retain the full text. Margin stores the section boundaries and fold state with the date metadata.

## To-dos

Type `[]` followed by Space at the beginning of a line to create a to-do. Use **Aa → To-do line** to toggle existing lines or a selection. Click a checkbox or press **⇧⌘Return** to cross out a finished item or reopen it. Return continues with an unchecked line. Return on an empty item leaves the list.

The red number in the footer counts unfinished, nonempty to-dos across all dates on the current pad. Click it to jump to the next one. It disappears at zero. Tasks are stored as Markdown with `- [ ]` and `- [x]`. Kept copies preserve the state at the time you saved them.

## Saved copies

Keep saves a separate copy in the library. A filled bookmark means the current text or selection matches a saved copy from the same pad name. Click it or press ⌘Return again to view that copy. Esc returns to the pad. Editing the text or changing the pad name makes Keep available again. Find previous copies with ⌘K.

## Parking

With two or more active pads, press ⌘P, choose **⋯ → Park pad**, or hover over a tab and click the minus that replaces its dot. Click the tray and count at the top right to resume a parked pad. It returns to its place among the remaining tabs. Parked pads stay off the strip across restarts until you resume them. The number shortcuts follow the visible tab order.

## Smart Symbols

Type a combination and press Space or Return. Immediately press Backspace to restore the original characters. Pasted text skips these conversions. Switch them off in **⋯ → Smart Symbols**.

| Type | Result | Status | Result |
| --- | --- | --- | --- |
| `->` | → | `(v)` | ✓ |
| `<-` | ← | `(x)` | ✗ |
| `<->` | ↔ | `(!)` | ⚠ |
| `=>` | ⇒ | `(*)` | ★ |

Start status marks at the beginning of a line or after whitespace so expressions like `fn(x)` stay intact.

## Writing

Type `-` and Space to start a round bullet (•). Tab nests it as a hollow circle (◦).

Margin remembers each pad’s insertion point while the app is running. Reopening after selecting text places the cursor at the end so typing cannot overwrite the selection. A new day still starts below the previous entry.

The writing column adapts to the window up to 612 points. On long pads, typing at the end keeps the active line about two-thirds down the window. Editing earlier text leaves scrolling under your control. The active line takes a faint tint from its tab, briefly stronger when you return. macOS Reduce Motion disables animated scrolling, cursor effects and the opening cue.

Tab indents a list item or a selection of items, up to six levels. Shift-Tab moves them back one level. Press Return on an empty nested item to resume its parent list.

Use **Aa** or the keyboard shortcuts to format text directly. **Highlight line** applies a yellow highlight to the current line or every selected line. Repeat to remove it. Return starts an unhighlighted line and continues a list. Return on an empty item ends the list.

Margin displays headings, bold, lists and highlights in both pads and saved notes. The editor keeps formatting out of the caret path. Copy a selection between pads with ⌘C and ⌘V to retain formatting. Plain-text copies omit formatting and date labels. The underlying Markdown uses `#` through `###`, `**bold**`, list prefixes and inline HTML `<mark>` for highlights. Existing notes open directly.

## Google Drive backup

For builds from this repository, [configure your own Google Desktop OAuth client](drive-backup.md#one-time-developer-setup) first. Open **⋯ → Cloud Backup** to sign in, back up now, or review and restore a copy. Margin backs up changed notebooks daily while running and keeps the latest three copies. See [setup, recovery, and limits](drive-backup.md).

## Local storage

The first upgrade from the fixed four-pad version creates a backup named `Pads-before-dynamic-<id>.json` beside the drafts and removes only unused default slots. Drafts autosave to `~/Library/Application Support/Relay/Notebook/Pads.json`. Library entries are UTF-8 Markdown files inside `Library` under that same directory. The adjacent `Origins` folder holds source names, dates and archive metadata. Back up the entire Notebook directory. Google Drive backup is optional. Local edits are never merged across Macs. Notes are plain text on disk.

## Development

Requires macOS 14+ and Swift 5.10 or later. Tested on Apple silicon. Swift Package Manager fetches [AppAuth-iOS](https://github.com/openid/AppAuth-iOS) for Google sign-in on the first build.

- Run `scripts/test.sh` for storage, offscreen editor, Dock Mode permission, and signing tests. Run `scripts/test-signing.sh` alone to check update compatibility with disposable signed bundles.
- Optionally run `scripts/test-dock.sh` from a terminal with Accessibility access while Margin is hidden. It uses two disposable apps with invisible windows to test fitting, delayed restoration, quick re-docking, and manual resizing.
- Run `scripts/build.sh` to build and locally sign `dist/Margin.app`. The first run creates a per-user, self-signed development identity in `~/Library/Application Support/Relay/Signing`. Its dedicated keychain and unlock file rely on user-only file permissions. Keep these files private and outside the repository. This does not install a trusted root. These builds are for local use only. If you have configured Google Drive, the script also copies your local GoogleClient.json into the bundle. Keep that build private.
- Keep the same signing directory across rebuilds. Replacing the certificate or signing ad hoc changes the app identity and can invalidate the Accessibility grant. Compare builds with `codesign -dr- dist/Margin.app` and check that the certificate fingerprint stays the same.
- Quit any running copy before replacing it. Run `open dist/Margin.app` to start it again.
- Run `scripts/test-agent.sh` with `uv` installed to exercise two MCP clients against a disposable notebook.

See [the product spec](product-spec.md) for the design and trial criteria.

## Local agent access

Choose **… → Agent Access** on a pad to share it with Claude Code and Codex. All pads start private. See [setup, permissions and examples](agents.md).

## Packaging a disk image

Run `scripts/package-dmg.sh` on macOS with uv installed. It builds for Apple silicon and Intel, strips local debug paths, excludes Google client configuration, and signs with your local development identity. The script creates `dist/Margin.dmg` and a SHA-256 checksum. It does not perform Apple Developer ID signing or notarization.
