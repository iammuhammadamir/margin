import AppKit
import Notebook

enum AgentAccess: Int, CaseIterable {
    case off, read, append, edit
    var label: String {
        switch self {
        case .off: return "Off"
        case .read: return "Read only"
        case .append: return "Read & append"
        case .edit: return "Read & edit"
        }
    }
}

private struct Request: Decodable {
    let action: String
    let pad: UUID?
    let revision: String?
    let text: String?
    let line: Int?
    let start: Int?
    let limit: Int?
}

private struct Problem: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

extension Model {
    private var grants: [String: Int] {
        agentDefaults.dictionary(forKey: "marginAgentGrants") as? [String: Int] ?? [:]
    }

    private func access(_ pad: Pad) -> AgentAccess {
        guard let id = pad.agentID, let raw = grants[id.uuidString] else { return .off }
        return AgentAccess(rawValue: raw) ?? .off
    }

    var agentAccess: AgentAccess { access(pad) }

    func setAgentAccess(_ level: AgentAccess) {
        var updated = grants
        let id = pad.agentID ?? UUID()
        if level == .off {
            updated.removeValue(forKey: id.uuidString)
        } else {
            guard !agentUnavailable else { warning = "Restart Margin to reconnect agents."; return }
            let index = state.active
            state.pads[index].agentID = id
            dirty = true
            guard flush() else { return }
            updated[id.uuidString] = level.rawValue
        }
        objectWillChange.send()
        agentDefaults.set(updated, forKey: "marginAgentGrants")
        toast("Agent access · " + level.label)
    }

    func agentResponse(_ data: Data) -> Data {
        let body: [String: Any]
        do {
            let request = try JSONDecoder().decode(Request.self, from: data)
            body = try execute(request)
        } catch let failure as Problem {
            body = ["error": failure.message]
        } catch { body = ["error": "Invalid request."] }
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    private func revision(_ page: Page) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(NotebookBackup.digest(try encoder.encode(page)).prefix(24))
    }

    private func execute(_ request: Request) throws -> [String: Any] {
        if request.action == "list_pads" {
            let visible = state.pads.compactMap { item -> [String: String]? in
                guard let id = item.agentID, access(item) != .off else { return nil }
                return ["pad": id.uuidString, "name": item.name, "access": access(item).label]
            }
            return ["pads": visible]
        }
        guard let id = request.pad,
              let index = state.pads.firstIndex(where: { $0.agentID == id }),
              access(state.pads[index]) != .off else {
            throw Problem("Pad unavailable. Check Agent Access in Margin and list shared pads again.")
        }
        let view = editors[index]
        guard !view.hasMarkedText(), !view.updating else { throw Problem("Typing in progress. Retry later.") }
        let level = access(state.pads[index])
        let original = view.page
        guard original.text.utf8.count <= 2_000_000 else { throw Problem("Pad exceeds agent size limit.") }
        var lines = original.text.components(separatedBy: "\n")
        let rev = try revision(original)
        let listTasks = request.action == "list_todos"
        if request.action == "read_pad" || listTasks {
            let start = request.start ?? 1, limit = request.limit ?? 60
            guard start > 0, lines.indices.contains(start - 1), (1...200).contains(limit) else {
                throw Problem("Use a valid 1-based start and a limit of 1–200.")
            }
            var result = [[String: Any]]()
            var output: [String: Any] = ["revision": rev, "total_lines": lines.count]
            var size = 0
            for i in (start - 1)..<lines.count {
                if listTasks && !(view.paragraphs.rows.indices.contains(i) && view.paragraphs.rows[i].isOpenTask) { continue }
                if result.count >= limit || size >= 16000 { output["next_start"] = i + 1; break }
                var entry: [String: Any] = ["line": i + 1, "text": String(lines[i].prefix(16000))]
                if lines[i].count > 16000 { entry["truncated"] = true }
                if original.dates.indices.contains(i) { entry["date"] = original.dates[i] }
                size += lines[i].utf8.count
                result.append(entry)
            }
            output["lines"] = result
            return output
        }
        let append = request.action == "append_note"
        guard level == .edit || (append && level == .append) else { throw Problem("Write not permitted for this pad.") }
        guard !backup.busy, !view.history.isUndoing, !view.history.isRedoing else {
            throw Problem("Notebook busy. Try again.")
        }
        var next = original
        let text = request.text ?? ""
        guard text.utf8.count <= 65536, !text.contains("\0"),
              !text.unicodeScalars.contains(where: { $0 != "\n" && CharacterSet.newlines.contains($0) })
        else { throw Problem("Use LF line breaks and at most 64 KB.") }
        var affected: Int?
        if append {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Problem("Empty note.") }
            if lines.last == "", (original.text.isEmpty || view.selectedRange().location < view.string.utf16.count), !(original.sections ?? []).contains(where: { $0.title + $0.bodyCount >= lines.count - 1 }) {
                lines.removeLast()
            }
            next.dates = Array(original.dates.prefix(lines.count))
            let added = text.components(separatedBy: "\n")
            next.dates += Array(repeating: Page.day(), count: added.count)
            lines += added
        } else {
            guard request.revision == rev else { throw Problem("Pad changed. Read again before editing.") }
            guard let number = request.line, number > 0, number <= lines.count else { throw Problem("Invalid line.") }
            let i = number - 1
            affected = i
            switch request.action {
            case "edit_note":
                guard request.text != nil, !text.contains("\n"), lines[i].count <= 16000 else {
                    throw Problem("Replace one complete, untruncated Markdown line.")
                }
                lines[i] = text
            case "complete_todo":
                guard view.paragraphs.rows.indices.contains(i), view.paragraphs.rows[i].isOpenTask,
                      let marker = lines[i].range(of: "[ ]") else { throw Problem("No open task on this line.") }
                lines[i].replaceSubrange(marker, with: "[x]")
            default: throw Problem("Unknown tool.")
            }
        }
        next.text = lines.joined(separator: "\n")
        guard next.text.utf8.count <= 2_000_000 else { throw Problem("Pad exceeds agent size limit.") }
        if next.text != original.text {
            try view.applyAgentEdit(next, affected: affected)
            guard flush() else { throw Problem("Changed in memory but save failed. Do not retry. Check Margin.") }
            if panel?.isVisible == true { toast("Agent updated " + state.pads[index].name) }
        }
        return ["revision": try revision(view.page), "saved": true]
    }
}

extension PageEditor {
    fileprivate func applyAgentEdit(_ next: Page, affected: Int?) throws {
        // Validate the Markdown round trip before touching the live editing session.
        let decoded = RichMarkdown.decode(next, today: today())
        guard RichMarkdown.encode(decoded.0, tail: decoded.1) == next.text else {
            throw Problem("Ambiguous Markdown. Edit this pad in Margin.")
        }
        var selection = selectedRange()
        if let affected, paragraphs.rows.indices.contains(affected) {
            let start = paragraphs.rows[affected].visible
            let end = paragraphs.rows.indices.contains(affected + 1)
                ? paragraphs.rows[affected + 1].visible : string.utf16.count + 1
            let delta = decoded.0.length - RichMarkdown.plain(page.text).utf16.count
            if selection.location >= end {
                selection.location += delta
            } else if NSMaxRange(selection) >= start && delta != 0 {
                selection = NSRange(location: start, length: 0)
            }
        }
        breakUndoCoalescing()
        history.beginUndoGrouping()
        swapAgentPage(next, selection: selection)
        history.setActionName("Agent edit")
        history.endUndoGrouping()
    }

    private func swapAgentPage(_ next: Page, selection: NSRange) {
        let previous = page, oldSelection = selectedRange()
        history.registerUndo(withTarget: self) { $0.swapAgentPage(previous, selection: oldSelection) }
        load(next, preservingHistory: true)
        prepare(restoring: selection)
        changed(page)
        reportSelection()
    }
}
