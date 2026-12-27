"""Exercise real SDK clients against a temporary MacPad workspace, never the live app."""
import asyncio
import json
from pathlib import Path
import runpy
import subprocess
from unittest.mock import patch
import sys
from tempfile import TemporaryDirectory

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


async def test(folder, app):
    path = Path(folder) / "IPC/margin.sock"
    for _ in range(120):
        if path.exists():
            break
        assert app.poll() is None
        await asyncio.sleep(.1)
    assert path.exists() and path.stat().st_mode & 0o777 == 0o600
    adapter = Path(__file__).resolve().with_name("margin-mcp")
    params = StdioServerParameters(command=str(adapter), args=["--test-socket", str(path)])
    async with stdio_client(params) as one, stdio_client(params) as two:
        async with ClientSession(*one) as a, ClientSession(*two) as b:
            await asyncio.gather(a.initialize(), b.initialize())
            assert len((await a.list_tools()).tools) == 6

            async def call(client, name, **kwargs):
                answer = await client.call_tool(name, kwargs)
                assert not answer.isError, answer.content
                return json.loads(answer.content[0].text)

            pads = (await call(a, "list_pads"))["pads"]
            assert len(pads) == 1
            pad = pads[0]["pad"]
            before = await call(b, "read_pad", pad=pad)
            await call(a, "append_note", pad=pad, text="Test 🐙\n- [ ] Test task")
            stale = await b.call_tool("edit_note", dict(pad=pad, line=1, text="oops", revision=before["revision"]))
            assert stale.isError and "changed" in stale.content[0].text
            todo = await call(b, "list_todos", pad=pad)
            assert len(todo["lines"]) == 1
            line = todo["lines"][0]["line"]
            done = await call(b, "complete_todo", pad=pad, revision=todo["revision"], line=line)
            await call(a, "edit_note", pad=pad, line=line-1, revision=done["revision"], text="# Updated")
            page = await call(b, "read_pad", pad=pad, start=line-1)
            assert [item["text"] for item in page["lines"]] == ["# Updated", "- [x] Test task"]
            print("PASS: two MCP clients, six tools, live updates, stale-write rejection")


def check_background_launch(folder):
    connect = runpy.run_path(str(Path(__file__).with_name("server.py")))["connect"]
    with patch.dict(connect.__globals__, APP=Path(folder)), patch("socket.socket") as sock, \
            patch("subprocess.run") as launch:
        sock.return_value.connect.side_effect = [FileNotFoundError(), None]
        connect().close()
        launch.assert_called_once()
        assert launch.call_args.args[0] == ["/usr/bin/open", "-g", folder, "--args", "--hidden"]
        print("PASS: background launch keeps macOS app visible to Dock Mode")


with TemporaryDirectory(dir="/tmp") as folder:
    check_background_launch(folder)
    process = subprocess.Popen([str(Path(sys.argv[1]).resolve()), "--smoke-test", "--agent-fixture"],
                               cwd=folder, stdout=subprocess.DEVNULL)
    try:
        asyncio.run(asyncio.wait_for(test(folder, process), timeout=35))
    finally:
        process.terminate()
        process.wait(timeout=5)
