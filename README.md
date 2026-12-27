# Margin

[![Margin — A notebook for the time between prompts.](docs/media/margin.png)](#demo)

**[Install with Homebrew](#install)** · macOS 14+ · Apple silicon and Intel

[Watch the demo](#demo) · [Download MP4 with sound](https://raw.githubusercontent.com/iammuhammadamir/margin/main/docs/media/margin.mp4) · [Keyboard shortcuts](docs/guide.md#keyboard-shortcuts)

I’d send a prompt to a coding agent, open a feed for “just a minute,” then come back and reread my own prompt to remember what I was doing.

I built Margin to give my hands something else to do.

Press <kbd>⌘</kbd> <kbd>;</kbd> and a notebook opens on the right side of your Mac. While the agent builds a looping animation, you can jot down the question you want to ask the next person who tries it.

> **“Is it still loading?”**<br>
> Three people asked the same thing.
>
> **Next test · no hints**<br>
> Do people tap it or wait?

Press the shortcut again to hide Margin. Switch projects and come back a few minutes later. The question is right where you left it.

## Demo

![Margin docks beside Claude Code. Amir writes a user testing question, switches pads and returns to the question.](docs/media/demo.gif)

The demo uses a simulated Claude Code session and sample notes. Margin works alongside any app.

## Install

You’ll need [Homebrew](https://brew.sh/) and Swift 5.10 or newer from Xcode or its Command Line Tools. Quit any running copy of Margin first.

```sh
brew install iammuhammadamir/tap/margin
margin
```

Homebrew compiles Margin from source. The first `margin` command signs a copy locally and opens `~/Applications/Margin.app`. Launch it once per login. Press **⌘;** to show or hide your pads. Margin runs without a Dock or menu bar icon.

To update, quit Margin and run `brew upgrade iammuhammadamir/tap/margin && margin`. To uninstall, quit Margin, run `brew uninstall margin` and remove `~/Applications/Margin.app`. Your notes stay on your Mac.

**Optional Accessibility access** lets Margin fit other windows into the left 70% of the screen and restore them when you hide the notebook. Without it, Margin stays pinned over your windows. [How Dock Mode works](docs/guide.md#dock-mode)

## A pad for each project

| When you want to… | Try this |
| --- | --- |
| Start a project | Press **⌘N** and double-click the tab to name it. |
| Switch projects | Use **⌘1–9**. Each pad has date markers so you can see where yesterday ended. |
| Leave yourself a task | Type `[]` then Space. Click the red count to jump to the next unfinished task. |
| Tuck away the details | Type `/toggle` then Space to create a foldable section. |
| Save a decision | Select it and press **⌘Return**. Find the copy later with **⌘K**. |
| Set a project aside | Press **⌘P** to park the pad. Bring it back from the tray when you’re ready. |

## Build manually

To build from source, you’ll need macOS 14 or later, Git, and Swift 5.10 or later from Xcode or its Command Line Tools.

```sh
git clone https://github.com/iammuhammadamir/margin.git
cd margin
./scripts/build.sh
open dist/Margin.app
```

The first build downloads AppAuth-iOS and creates a [local signing identity](docs/guide.md#development). For Drive backup in a manual Git checkout, [configure a desktop client](docs/drive-backup.md#one-time-developer-setup).

## Your notes

Margin works offline without an account. Drafts autosave locally, and Library copies are Markdown files. The [notebook folder](docs/guide.md#local-storage) contains plain text.

- **[Google Drive backup](docs/drive-backup.md)** keeps the latest three snapshots for recovery or a move to another Mac. Homebrew includes the Google client. Choose **⋯ → Cloud Backup → Sign in with Google** to use your own Drive. Backups run daily or on demand and don’t merge changes between Macs.
- **[Claude Code and Codex](docs/agents.md)** can read, append to, or edit individual pads through a local MCP server. Agent access is off by default. Shared text may reach the agent’s model provider.

[Full guide](docs/guide.md) · [Design notes](docs/product-spec.md) · [Website](https://iammuhammadamir.github.io/margin/) · [Privacy](https://iammuhammadamir.github.io/margin/privacy.html) · [Terms](https://iammuhammadamir.github.io/margin/terms.html)
