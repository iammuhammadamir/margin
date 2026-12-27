import AppKit
import Notebook

// Offsets in the editor and in the Markdown diverge at every formatting boundary.
// Keep both in UTF-16, matching NSTextStorage. An empty final line owns the tail style.
struct ParagraphIndex {
    struct Row {
        var visible: Int
        var markdown: Int
        var day: String?
        // The most recent date heading. A checklist can span midnight without
        // splitting the list or changing the date saved on each task.
        var dateGroup: String?
        var blank: Bool
        var showsDate: Bool
        var divider: Bool
        var label: String?
        var markerOffset: CGFloat
        var taskDone: Bool?
        var fold: FoldRole
        var isOpenTask: Bool { taskDone == false && !blank }

        func needsDivider(before next: ParagraphFormat, day: String) -> Bool {
            guard let dateGroup, dateGroup != day else { return false }
            let continuesChecklist = !blank && taskDone != nil && next.taskDone != nil && fold == next.fold
            return !continuesChecklist
        }
    }

    private(set) var rows: [Row] = []
    private(set) var openTasks = 0
    private var length = 0
    private var pending: NSRange?
    private var rebuild = true
    func isCurrent(_ size: Int) -> Bool { pending == nil && length == size && !rows.isEmpty }

    mutating func record(_ range: NSRange, delta: Int) {
        guard pending == nil, range.length >= delta else { rebuild = true; return }
        pending = NSRange(location: range.location, length: range.length - delta)
    }

    // Latest paragraph starting at or before the character.
    func index(at offset: Int) -> Int {
        var lo = 0, hi = rows.count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if rows[mid].visible <= offset { lo = mid + 1 } else { hi = mid }
        }
        return max(0, lo - 1)
    }

    mutating func update(_ storage: NSTextStorage, page: inout Page, tail: ParagraphFormat, tailDay: String?,
                         today: String, transient: Bool, showsDates: Bool,
                         style: (NSRange, ParagraphFormat, String, Bool) -> Void) {
        let source = storage.string as NSString
        let delta = storage.length - length
        let change = pending ?? NSRange(location: 0, length: length)
        let whole = rebuild || pending == nil || NSMaxRange(change) > length || rows.isEmpty
        let first = whole ? 0 : index(at: change.location)
        var after = whole ? rows.count : index(at: NSMaxRange(change)) + 1
        // A change in the first nonblank paragraph of a day can move its divider.
        if after < rows.count {
            while after < rows.count && rows[after].blank { after += 1 }
            if after < rows.count { after += 1 }
        }
        // A removed or unfolded title can affect every following child.
        if !whole && rows[first..<after].contains(where: { $0.fold.isTitle }) {
            while after < rows.count && rows[after].fold.isBody { after += 1 }
        }
        var previous = first > 0 ? rows[first - 1] : nil
        let hadSections = page.sections != nil
        let start = first == 0 ? 0 : rows[first].visible
        var end = after == rows.count ? storage.length : rows[after].visible + delta
        let oldStart = first == 0 ? 0 : rows[first].markdown
        var replacement = [Row]()
        var markdown = ""
        var location = start
        var offset = oldStart
        storage.beginEditing()
        while location < end {
            let range = source.paragraphRange(for: NSRange(location: location, length: 0))
            var format = ParagraphFormat(storage, at: location)
            format.fold = format.fold.following(previous?.fold ?? .plain)
            let inherited = format.fold.isBody ? previous?.day : nil
            let day = inherited ?? storage.attribute(.padDay, at: location, effectiveRange: nil) as? String ?? today
            let blank = source.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let dated = !blank || (format.fold.isTitle && location + range.length < source.length)
            let divider = dated && previous?.needsDivider(before: format, day: day) == true
            let startsGroup = dated && (previous?.dateGroup == nil || divider)
            let group = startsGroup ? day : previous?.dateGroup
            style(range, format, day, showsDates && divider)
            replacement.append(Row(visible: location, markdown: offset, day: day, dateGroup: group, blank: blank,
                                   showsDate: showsDates && startsGroup, divider: showsDates && divider, label: format.list ? format.label : nil,
                                   markerOffset: format.markerOffset, taskDone: format.taskDone, fold: format.fold))
            previous = replacement.last
            let encoded = RichMarkdown.encode(storage.attributedSubstring(from: range))
            markdown += encoded
            offset += encoded.utf16.count
            location = NSMaxRange(range)
            // Splitting or joining a checklist can move the heading past its
            // last item. Stop as soon as the following date group is stable.
            if location == end && after < rows.count && group != rows[after - 1].dateGroup {
                after += 1
                end = after == rows.count ? storage.length : rows[after].visible + delta
            }
        }
        storage.endEditing()
        if after == rows.count && (source.length == 0 || source.character(at: source.length - 1) == 10) {
            let inherited = tail.fold.isBody ? previous?.day : nil
            let date = tail.prefix.isEmpty && tail.fold == .plain ? nil : (inherited ?? tailDay ?? today)
            replacement.append(Row(visible: end, markdown: offset, day: date, dateGroup: previous?.dateGroup,
                                   blank: true, showsDate: false, divider: false, label: nil, markerOffset: tail.markerOffset, taskDone: tail.taskDone, fold: tail.fold.following(previous?.fold ?? .plain)))
            markdown += tail.prefix
            if transient && markdown.hasSuffix("\n") { markdown.removeLast() }
        }
        let oldEnd = after == rows.count ? page.text.utf16.count : rows[after].markdown
        let shift = markdown.utf16.count - (oldEnd - oldStart)
        if delta != 0 || shift != 0 {
            for i in after..<rows.count {
                rows[i].visible += delta
                rows[i].markdown += shift
            }
        }
        if whole {
            page = Page(markdown, dates: replacement.compactMap(\.day))
        } else {
            // Offsets are at paragraph boundaries, or the very end.
            let lower = String.Index(utf16Offset: oldStart, in: page.text)
            let upper = String.Index(utf16Offset: oldEnd, in: page.text)
            page.text.replaceSubrange(lower..<upper, with: markdown)
            page.dates.replaceSubrange(first..<min(after, page.dates.count), with: replacement.compactMap(\.day))
        }
        for row in rows[first..<after] where row.isOpenTask { openTasks -= 1 }
        for row in replacement where row.isOpenTask { openTasks += 1 }
        rows.replaceSubrange(first..<after, with: replacement)
        if hadSections || replacement.contains(where: { $0.fold != .plain }) {
            page.sections = sections
        }
        length = source.length
        pending = nil
        rebuild = false
    }
}

extension PageEditor: NSTextStorageDelegate {
    nonisolated func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        MainActor.assumeIsolated { if !updating { paragraphs.record(editedRange, delta: delta) } }
    }
}
