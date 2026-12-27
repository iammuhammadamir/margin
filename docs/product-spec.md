# Margin

## The moment to design for

You send a prompt to a coding agent. A minute opens up. You check a feed, and when the agent replies you have to reconstruct what you were doing.

Margin gives you a place to write a thought during that minute. You can leave halfway through a sentence and pick up exactly where you left off.

## Picking a project back up

Keep two or three projects close at hand. Your own phrasing and the familiar location of each pad help you remember what you learned and what to try next.

For example, while waiting on a build, you might write two lines in the Sync pad.

> Offline edits are safe. The badge still says “syncing” because the retry never finishes.  
> Next time, turn off Wi-Fi halfway through an upload and watch the badge.

You switch to another project. When you switch back, those lines should be enough to resume without rereading the agent conversation. A journal entry, a question, or a single unfinished phrase is equally valid. No required template.

## First trial

Try the notebook during ordinary coding sessions. Before installing it, tally where the next ten noticeable waits go. Repeat for ten comparable waits with the notebook available. Use a paper tally with four options — wrote something, opened a feed, stayed with the project, or did something else. Count the first action only.

Look for fewer feed visits and more writing. Afterward, answer three questions.

- Did I remember the notebook before opening the feed?
- When I opened it, was anything in the way of typing?
- When work resumed, did I lose my place in either app?

If the first answer is no, test a more comfortable shortcut before adding editor features. If the second or third answer is yes, fix that interruption first. Keep this trial manual. The app needs no browser history, agent integration, or usage tracking.

Also try returning to each of two projects after a day away. Can I identify the next action from my pad in ten seconds without opening the chat history? Record whether finding the right pad or finding the right line slowed me down.

## Proposed interaction

1. Press ⌘; by default. The global shortcut is configurable. Open the notebook docked to the right of the current display. Omit menu bar and desktop launchers.
2. Start typing immediately. No title, destination, formatting choice, or click is required. The code or agent response remains visible beside the panel.
3. Press Escape or repeat the shortcut to hide it. Return keyboard focus to the previous app. Switching apps saves the draft and leaves the notebook in place. Keep the panel open if saving fails.
4. Come back later. Text survives dismissal, quitting, and restarting the Mac.

### Dock Mode

Pin the pad along the right 30% of the display. Preserve writing focus, text and selection. Repeat ⌘; or click **Margin** in the footer to hide the pad.

With Accessibility permission, move or resize overlapping standard windows on that display, including windows opened while docked. Leave windows on other displays alone. Allow the user to finish dragging before fitting. Respect minimum sizes and native full screen. Without permission, keep the pad pinned and offer an inline way to grant access. Restore frames on undock, hide, and normal quit unless the user has since moved or resized a window.

### Opening and switching pads

Open directly into the last active pad with the others visible in compact, centered tabs at the top. Double-click a name to select it for inline editing. Return saves and Escape cancels. Keep their positions stable, even when one is used more often. Each pad holds independent text and undo history. On entry, show the latest few lines with room to type below them. Switching saves the outgoing draft and keeps keyboard focus in the incoming editor.

Start with one active pad. Click ＋ or press ⌘N to start writing in a new numbered pad. Names stay manual. Preserve each pad’s accent when other tabs close. If tabs overflow, keep the current pad and ＋ visible and offer a dropdown listing all pads. All writing happens in ordinary pads. None has a special role. Show short pad names alongside their accents so every destination is identifiable before switching. Click a pad or press ⌘1 through ⌘9 to switch to an existing pad. Unused numbers do nothing. Keep ⌘← and ⌘→ for line navigation. Show the active name and a selection indicator so color alone is never required.

### A continuous page with dates

Each pad scrolls as one document. Right-align each date above the first paragraph of its day. The first date stands alone. A thin rule leads into later dates. Show the actual date for older entries. Skip empty days. Midnight alone never moves text or changes focus. Dates are display metadata, so copying a paragraph into a prompt leaves them behind.

Keep yesterday’s writing in view, or the latest entry if days were skipped. Place the caret on a fresh line just below it. Create today’s divider only once the user writes. Editing an older paragraph preserves its original date. Within the same day, resume at the previous insertion point while Margin is running. If text was selected, start at the end to protect it. A click or keyboard navigation can place the caret anywhere.

Skip separate daily pages, a calendar, and date filters in the first trial. If users spend time scrolling to find a known day, try a jump-to-date action before adding a second reading view.

### Parking a pad

Use ⌘P or the minus on hover to set a pad aside until the user manually resumes it from the tray. Preserve at least one active pad. Keep parked pads in the workspace with their names, text, dates, colors and positions. Parking creates no library copy. ⌘W still hides Margin.

### A fresh start

Offer **Archive pad** for written pads and **Close empty pad** for empty ones. Preserve the complete dated pad in the library before removing its tab. If archiving fails, leave the original untouched. Always keep one pad available. Restoring an archive opens a new pad without replacing another. No timed resets.

### Scratch and Keep

Treat “safe to close” and “worth finding again” as separate decisions. Autosave handles the first. **Keep** handles the second.

Imagine the pad contains a test command, a rough next prompt, and the line “Show the last successful sync time when offline.” Select that line and press ⌘Return. The idea now has its own copy. The command and prompt stay on the pad. Later, search for “offline” to find the idea even if the entire pad has since been erased.

| Action | Proposed behavior |
| --- | --- |
| Open | Resume at the last insertion point, defaulting to the end on launch. A previous selection never receives the first keystroke. |
| Keep | Copy the selection, or the entire active pad when nothing is selected, to an independent note at the library root with its source pad and date. Never prompt for a folder. Label the action “Keep selection” or “Keep page” to make the scope clear. Disable it for whitespace alone. |
| Find a kept note | ⌘K opens the library with all notes, newest first, including those in folders. Use the first nonempty line as a title and show the date. Search the full text. Return opens a result for reading or copying. Escape steps back to the pad. |
| Organize later | Create a folder in the library. Move a note into it or back to the root without changing its text, duplicating it, or touching the source pad. |
| Return to work | The global shortcut always hides the panel, including from search. The next invocation starts in the editor. |

Pads and folders are independent. Renaming or reusing a pad leaves saved notes where they are. Start with one level of optional folders for the trial. Revisit nesting if real notes need it.

Proposed storage is local to this Mac. Keep each saved idea as a separate UTF-8 Markdown file with a unique name and a Show in Finder action. Store each working pad separately. A kept file survives subsequent edits to the pad. Local storage alone does not protect against losing the device. Confirm backup and cross-device needs before settling on the storage location.

### Formatting

Keep writing in a single rich text editor. Show headings, bold, bullets, numbered lists and highlighted lines directly in pads and saved copies. Save the underlying Markdown without giving its delimiters cursor positions. Keep the plain-text clipboard free of formatting syntax and date labels.

Type `[]` followed by Space at the start of a line to create a to-do. Use Aa → To-do line to toggle a selection or convert a task back to text. Preserve inline bold, highlights, and writing dates. Click the checkbox or press ⇧⌘Return to mark done or reopen. Completed items stay in place with a checkmark and muted strikethrough. Show the current pad’s unfinished count in a small red footer badge. Skip empty items, hide the count at zero, and let a click jump to the next unfinished item.

Smart Symbols converts `->`, `<-`, `<->`, `=>` to →, ←, ↔, ⇒ and standalone `(v)`, `(x)`, `(!)`, `(*)` to ✓, ✗, ⚠, ★ after Space or Return. Backspace immediately restores the typed sequence. Leave pasted text alone. Offer an off switch in the pad menu. Draw solid bullets at the top level and hollow circles on nested lines.

Offer all formatting through Aa. ⇧⌘L toggles a warm yellow highlight on the current paragraph or the paragraphs touched by a selection. A new line starts without a highlight. Return continues a list and Return on an empty item exits it. Never renumber later items automatically.

### Foldable sections

Use `/toggle` followed by Space at the start of a plain line. Create a semibold title with a disclosure chevron. Return enters the body. Show its extent with a faint vertical guide. Return on an empty final paragraph exits one level, finishing lists first. A closed title sends Return below the entire section. Keep indentation and heading levels independent of folding.

Click the chevron or press ⌥⌘T to fold or expand from within the section. Store one level of sections as paragraph ranges with open or closed state. Allow Aa to wrap existing lines from the same day or unwrap a section. Preserve text when unwrapping. Start new days outside the previous section.

Keep folded content searchable and included in task totals. Show the number of unfinished tasks alongside a closed title, and expand it before a task jump. Skip hidden lines during navigation and reveal hidden text before a destructive edit. Keep full Markdown in exports and store layout metadata separately.

### Writing rhythm

Use 17-point body text with 4 points of additional line spacing and 6 more points after each paragraph. Cap the centered column at 612 points. When typing at the end of a long pad, keep the writing line at 65% of the viewport. Stop following when the user scrolls or edits earlier lines. Use a pad-colored caret and a faint tint on the active line. Keep the caret, tint and list marker vertically aligned as the first character appears or disappears. Reserve room for a new day’s divider before typing. Respect Reduce Motion. Tab and Shift-Tab adjust list depth. List markers and plain text share 28-point tab stops, starting at the left writing margin. Return on an empty nested item returns to its parent level.

Track paragraph positions in both the visible text and its Markdown. Ordinary edits update the affected paragraphs and check the next date boundary. Verify edits against full serialization, including Unicode and nested formatting.

### What should feel good

Aim for a minimal native Mac panel with a little character. Try warm ivory or deep charcoal, generous line spacing, and a readable system font. Give each pad a muted accent such as sage, terracotta, iris, or slate blue. Use the accent on a small dot and active underline. Keep the writing surface neutral. Keep controls out of the writing area. A short opening transition can make the page feel tangible. Accept input from the first frame and respect Reduce Motion. Provide keyboard access and VoiceOver labels for every control.

Reserve the most satisfying feedback for keeping an idea. After a successful write, confirm the destination and fill the bookmark. When the selected text or page matches a kept copy under the same pad name, offer “View kept selection” or “View kept page”. Repeating the action opens that copy. Never require dismissal. Leave out streaks, sounds on every keystroke, and prompts to write more. The user should feel free to leave.

## Prototype checks

| Situation | Pass condition |
| --- | --- |
| Invoke while coding | With the app running, target under 200 ms from shortcut to editable text in 19 of 20 attempts on the target Mac. Type immediately each time and check for a missing first character. |
| Work full screen or on another display | The panel appears on the working display in the current Space without switching desktops. |
| Agent finishes while typing | Escape returns to the previous app in one action. Reopening recovers the unfinished sentence. |
| Switch projects | Write in three pads, switch rapidly, then quit and reopen. Verify the active pad, distinct content, and opening positions. Undo in one pad never affects another. |
| Keep and organize | Keep a line at the root, archive its source pad, move the note into a folder, and find it by text. Move it back to the root. Confirm exactly one saved copy remains after relaunch. |
| Cross midnight | Leave a pad open, finish a sentence, then start a new paragraph. Verify a single new divider and no interruption or extra dates in copied text. |
| Quit immediately after typing | Relaunch shows the last edit. |
| Shortcut is already taken | Keep shortcut setup open until a working binding is registered. Preserve any working binding during reassignment. Reopening the app from Finder allows repair if registration fails. |
| Storage fails | Keep unsaved text available, show a persistent warning, and offer Retry and Copy. Never display a success indicator for a failed write. |

## Later experiments

If users struggle to recall other projects from tab names alone, try a vertical preview of the other pads on the right. Keep the active editor immediately available.

## Implementation references

Start with a small native Swift prototype. Validate window placement, input focus, and returning to work before investing in visual polish.

- [Tot keyboard controls](https://iconfactory.happyfox.com/kb/article/6-tot-keyboard-shortcuts/) demonstrate quick navigation and actions on a selection.
- [Scrap window controller](https://github.com/Anubhavdxt/scrap/blob/934e2818249de7df609dfbb3e40b8ce165e0ab85/Sources/ScrapApp/EditorWindowController.swift) keeps a window around between visits and flushes edits on hide. Its [storage layer](https://github.com/Anubhavdxt/scrap/blob/934e2818249de7df609dfbb3e40b8ce165e0ab85/Sources/ScrapCore/PadStore.swift) writes plain files atomically.
- [Fecni](https://github.com/miklosp/fecni) illustrates direct capture to a Markdown folder. A useful reference if portability matters.

Keep the first build independent of these projects. A full fork would bring along decisions about navigation, formatting, and settings before the writing experience has been tested.
