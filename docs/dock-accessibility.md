# Dock Mode lost Accessibility access after an update

**22 December 2026 · macOS 27.2.1 · Fixed in Relay 0.11.1**

## What happened

After upgrading from 0.10.0 to 0.11.0, pressing **⇧⌘;** still pinned Relay on the right. Other windows stayed full width. System Settings showed Relay enabled, but Relay kept displaying **Allow…**.

The shortcut and panel worked. Relay could position its own window without permission. Moving another app's windows required Accessibility access. `AXIsProcessTrusted()` returned false, so Relay never started the window fitter.

## Why the switch was misleading

The build script used ad hoc signing (`codesign --sign -`). macOS saved a rule called the *designated requirement* when the user approved Relay. For the old build, that rule matched one exact code directory hash (CDHash). The update kept the same bundle identifier and path but changed that hash. Settings still showed the previous approval.

| Evidence from the incident | Result |
| --- | --- |
| Relay 0.10.0, the approved build | CDHash began with `b87c8434` |
| Relay 0.11.0, the running build | CDHash began with `97d5a8aa` |
| macOS privacy service (`tccd`) | Checked 0.11.0 against the old hash and returned `-67050` |
| Relay 0.11.1 after fresh approval | The bundle identifier and signing certificate matched. The check returned `0`. |

Each old build could pass `codesign --verify --strict` individually. The missing test was whether the **new build satisfied the rule saved for the old one**. The window integration test also ran under a terminal's permission, so it could pass while the installed app lacked access.

## Fix and recovery

Relay was renamed to Margin in 0.15.0. Its bundle identifier and signing identity remain unchanged.

Local builds now reuse a per-user signing certificate. The requirement binds `local.focusnotepad.Relay` to that certificate. Preserve `~/Library/Application Support/Relay/Signing` across updates. Deleting the directory can create a new identity on the next build. Keep its contents private.

If the symptom returns, inspect the running copy with `codesign -dr- dist/Margin.app` and run `scripts/verify-signing.sh dist/Margin.app`. Check for a different copy or a changed certificate before asking the user to approve again.

For a confirmed stale entry, remove only Margin from **System Settings → Privacy & Security → Accessibility**. Add the current app using the folder button in Margin to locate it, then enable it. Leave Dock Mode open. Margin watches for the grant and starts fitting automatically. Avoid resetting permissions during routine builds or tests.

## Regression checks

- `scripts/test.sh` runs the permission-state checks and [signing regression](../scripts/test-signing.sh). The latter uses a temporary home directory, disposable signing identity, and two app bundles with different build numbers. It checks distinct CDHashes and verifies both builds against each other's requirements. It also checks that a missing keychain stops signing and reproduces the old failure with ad hoc copies.
- `scripts/build.sh` runs [release verification](../scripts/verify-signing.sh) on the finished bundle. A valid signature with the wrong update rule fails the build.
- `scripts/test-dock.sh` uses a disposable process to test fitting and restoring existing and new windows. Run it with Accessibility access and Margin undocked so two fitters cannot compete.

### Manual check after changing signing or permissions

1. Launch a signed build from Finder, grant access once, and confirm **⌘;** fits a regular window. Hide and quit.
2. Install a changed build signed with the same identity. Launch it from Finder without touching Settings.
3. Press **⌘;**. Check that no permission banner appears and both existing and newly opened windows fit on the left. Press it again and verify their original frames return.

This last check exercises macOS's saved permission. The automated tests leave that permission alone. During the incident, ChatGPT and Claude each resized from 1,728 to 1,210 points, returned to full width, then fitted again without another prompt.

See Apple's [Inside Code Signing: Requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements) for how macOS recognizes updates.
