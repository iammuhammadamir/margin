import AppKit
import Notebook

extension Delegate {
    // The smoke-test delegate always starts with a disposable store and defaults.
    func checkAgent() {
        let m = model!
        func check(_ ok: Bool, _ label: String) {
            guard ok else { print("FAIL: " + label); exit(1) }
            print("PASS: " + label)
        }
        func call(_ action: String, _ extra: [String: Any] = [:]) -> [String: Any] {
            var args = extra
            args["action"] = action
            args["pad"] = m.pad.agentID?.uuidString
            let data = try! JSONSerialization.data(withJSONObject: args)
            return try! JSONSerialization.jsonObject(with: m.agentResponse(data)) as! [String: Any]
        }
        func empty() -> Bool { (call("list_pads")["pads"] as? [Any])?.isEmpty == true }
        check(empty(), "agent starts with no shared pads")
        m.setAgentAccess(.read)
        check(!empty() && call("append_note", ["text": "abc"])["error"] != nil, "agent read-only denies append")
        m.setAgentAccess(.append)
        let old = Page("Title\n- [ ] task", dates: ["2025-10-01", "2025-10-01"],
                       sections: [PadSection(title: 0, bodyCount: 1, folded: true)])
        m.editor.load(old)
        m.editor.changed(old)
        m.editor.prepare()
        let original = m.editor.page
        m.editor.setSelectedRange(NSRange(location: 2, length: 0))
        let initial = call("read_pad")["revision"]!
        let added = call("append_note", ["text": "New **thought**"])
        check(added["saved"] as? Bool == true && m.pad.page.sections == original.sections &&
              m.pad.page.dates == ["2025-10-01", "2025-10-01", Page.day()], "agent append preserves folds and dates")
        check(m.editor.selectedRange().location == 2, "agent append leaves the insertion point in place")
        let current = call("list_todos")["revision"]!
        check(call("complete_todo", ["revision": current, "line": 2])["error"] != nil, "append-only denies edits")
        m.setAgentAccess(.edit)
        check(call("edit_note", ["revision": initial, "line": 1, "text": "Oops"])["error"] != nil,
              "agent rejects stale edits")
        check(call("complete_todo", ["revision": current, "line": 2])["saved"] as? Bool == true &&
              m.pad.page.text.contains("[x] task"), "agent completes folded todo")
        m.editor.history.undo()
        check(m.pad.page.text.contains("[ ] task"), "agent edit undo")
        m.editor.history.redo()
        check(m.pad.page.text.contains("[x] task"), "agent edit redo")
        let id = m.pad.agentID!.uuidString
        m.newPad()
        m.parkPad(0)
        check(empty(), "parked pads are hidden from agents")
        m.resumePad(0)
        m.setAgentAccess(.off)
        check(empty() && m.pad.agentID?.uuidString == id && call("read_pad")["error"] != nil,
              "existing agent handles cannot bypass revocation")
        if CommandLine.arguments.contains("--agent-fixture") {
            m.setAgentAccess(.edit)
            let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            agentListener = try! AgentListener(directory: root.appendingPathComponent("IPC"), model: m)
            return
        }
        m.replaceWorkspace(Workspace())
        m.dirty = true
        check(m.flush(), "reset disposable agent test workspace")
        m.message = nil
        m.write()
    }
}
