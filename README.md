# Margin

**A notebook for the time between prompts.**

[![Margin on macOS. A Checkout pad with a highlighted bug and a to-do to double-tap Pay on slow Wi-Fi.](docs/media/margin.png)](#demo)

[Download the 19-second demo with sound](https://raw.githubusercontent.com/iammuhammadamir/margin/main/docs/media/margin.mp4) · [Build for Mac](#build-for-mac) · [Keyboard shortcuts](docs/guide.md#keyboard-shortcuts)

I’d send a prompt to a coding agent, open a feed for “just a minute,” then come back and reread my own prompt to remember what I was doing.

I built Margin to give my hands something else to do.

Press <kbd>⌘</kbd> <kbd>;</kbd> and a notebook opens on the right side of your Mac. Your work stays in view. Write down the next thing you want to try.

> **Checkout**<br>
> One order, two receipts. Only on a slow connection.
>
> - [x] Check the payment logs
> - [ ] Double-tap Pay on slow Wi-Fi

Press the shortcut again to hide Margin. Tomorrow, that last line tells you where to start.

## Demo

![Margin docks beside a code editor. A task is written in Checkout, then checked off after switching to Inbox and back.](docs/media/demo.gif)

## A pad for each project

| When you want to… | Try this |
| --- | --- |
| Start a project | Press **⌘N** and double-click the tab to name it. |
| Switch projects | Use **⌘1–9**. Each pad has date markers so you can see where yesterday ended. |
| Leave yourself a task | Type `[]` then Space. Click the red count to jump to the next unfinished task. |
| Tuck away the details | Type `/toggle` then Space to create a foldable section. |
| Save a decision | Select it and press **⌘Return**. Find the copy later with **⌘K**. |
| Set a project aside | Press **⌘P** to park the pad. Bring it back from the tray when you’re ready. |

## Build for Mac

Margin currently ships as source. You’ll need macOS 14 or later, Git, and Swift 5.10 or later from Xcode or its Command Line Tools.

```sh
git clone https://github.com/iammuhammadamir/margin.git
cd margin
./scripts/build.sh
open dist/Margin.app
```

The first build downloads AppAuth-iOS and creates a [local signing identity](docs/guide.md#development). Launch Margin once per login. It runs without a Dock or menu bar icon.

**Optional Accessibility access** lets Margin fit other windows into the left 70% of the screen and restore them when you hide the notebook. Without it, Margin stays pinned over your windows. [How Dock Mode works](docs/guide.md#dock-mode)

## Your notes

Margin works offline without an account. Drafts autosave locally, and Library copies are Markdown files. The [notebook folder](docs/guide.md#local-storage) contains plain text.

- **[Google Drive backup](docs/drive-backup.md)** keeps the latest three snapshots for recovery or a move to another Mac. Source builds need your own Google Desktop OAuth client. Backups run daily or on demand and don’t merge changes between Macs.
- **[Claude Code and Codex](docs/agents.md)** can read, append to, or edit individual pads through a local MCP server. Agent access is off by default. Shared text may reach the agent’s model provider.

[Full guide](docs/guide.md) · [Design notes](docs/product-spec.md) · [Privacy](https://iammuhammadamir.github.io/margin-notebook/privacy.html)
