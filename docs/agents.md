# Using Margin with Claude Code and Codex

Open a pad and choose **… → Agent Access**. Start with **Read & append** for a project log. In a fresh Claude Code or Codex session, try “Read the latest notes in my Margin pad called Project. Append a short summary of what changed and one next step when you finish.”

| Setting | What the tools can do |
| --- | --- |
| Off (default) | The pad and its name are hidden. |
| Read only | List the pad, read Markdown (including folded lines) and list unfinished tasks. |
| Read & append | Also add notes and new tasks. |
| Read & edit | Also replace one line or complete an existing task. |

Permissions follow the pad through renames. Parking hides it until resumed. Restoring a notebook resets all access. Library entries and backups have no MCP tools. Off blocks future calls, but it cannot recall content already read. Agent changes participate in normal autosave, undo and any enabled backups.

**Privacy.** The permissions apply to all clients of this Mac account's local socket, across projects. A client can send tool results to its model provider. Only share pads you would include in a prompt. These settings govern the Margin interface alone. An agent with separate filesystem permissions could access local files independently.

## Setup on another Mac

Install and run Margin via [Homebrew](../README.md#install) or build with `scripts/build.sh`. Clone the repository for the adapter. Install uv and use these commands from the project root. Keep this folder in place because clients launch the adapter by absolute path.

```sh
uv sync --project agent --frozen
codex mcp add margin -- "$PWD/agent/margin-mcp"
claude mcp add -s user --transport stdio margin -- "$PWD/agent/margin-mcp"
```

Check with `codex mcp get margin` and `claude mcp get margin`. Start a new session after changing configuration. Each client manages its own stdio adapter. The first tool request launches Margin hidden if necessary. If Margin is already open but unavailable, restart it.

To unregister, run `codex mcp remove margin` and `claude mcp remove margin -s user`. Turn Agent Access off on each shared pad to remove the local grants too.

## Implementation

The Python MCP SDK handles stdio. Each invocation sends one newline-delimited JSON request over a Unix socket in `~/Library/Application Support/Relay/IPC/`. Margin checks peer UID, serializes requests on the model thread and checks current access for each operation. No network listener or Google connection is required. The adapter uses a locked local Python environment.

- `list_pads` returns shared pad UUIDs. Titles need not be unique.
- `read_pad` and `list_todos` return numbered lines and a revision. Start at line 1 and follow `next_start` when present. Long lines are marked as truncated.
- `append_note` adds Markdown to the current end of a pad. Use `- [ ] task` for a task. Appends are not idempotent. Check the pad before retrying a dropped connection.
- `edit_note` and `complete_todo` require a current revision and a 1-based line. Read again if a change conflicts. The server limits agent access to 2 MB per pad and 64 KiB per write.

Run `scripts/test.sh` for app checks and `scripts/test-agent.sh` for two SDK clients connected to a disposable smoke-test app.
