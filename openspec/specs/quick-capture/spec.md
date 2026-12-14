# quick-capture Specification

## Purpose
Lets a fund-side user add a task, note or calendar event to the record they are looking at (or to themselves) from any page, with one key or one click, without leaving the page.

## Requirements

### Requirement: Keyboard shortcuts open Quick Capture
The system SHALL open the Quick Capture window when a fund-side user presses `T` (Task tab), `N` (Note tab) or `E` (Event tab) with no Ctrl, Alt or Meta modifier. The keys SHALL be ignored while focus is in a text input, textarea, select or rich-text editor, and while any other popup or side panel is open.

#### Scenario: T on a record page opens the Task tab
- **WHEN** a fund user on a fund's page, with focus on the page body, presses `T`
- **THEN** the Quick Capture window opens on the Task tab with the text box focused

#### Scenario: N and E open their tabs
- **WHEN** the user presses `N`, or `E`
- **THEN** the window opens on the Note tab, or the Event tab, respectively

#### Scenario: Typing in a text box does not open the window
- **WHEN** the user's cursor is in a search box or form field and they type `t`
- **THEN** the letter is typed and no window opens

#### Scenario: Another popup is open
- **WHEN** a confirmation popup is open and the user presses `T`
- **THEN** nothing opens

#### Scenario: Investor users have no shortcut
- **WHEN** a user in the investor (LP) role presses `T`
- **THEN** nothing opens

### Requirement: Quick menu on the breadcrumb bar
The system SHALL show a Quick menu (`+`) on the breadcrumb bar of every page that has breadcrumbs, for fund-side users. It SHALL offer Add task, Add note and Add event, each labelled with its shortcut key, and each SHALL open the same Quick Capture window as the key. On a record page it SHALL also offer View tasks (with the open count), View notes (with the count) and View calendar for that record, and the "Coming up" list the calendar button shows today. It SHALL replace the existing calendar button on the breadcrumb bar.

#### Scenario: Quick menu on a fund page
- **WHEN** a fund user opens the Quick menu on fund 383 Alpha AIF I with 2 open tasks and 1 note
- **THEN** it lists Add task (T), Add note (N), Add event (E), View tasks (2 open), View notes (1), View calendar and the fund's upcoming events

#### Scenario: Quick menu on a list page
- **WHEN** a fund user opens the Quick menu on the Investors list
- **THEN** it lists only Add task, Add note and Add event

#### Scenario: Clicking Add note
- **WHEN** the user clicks Add note in the Quick menu
- **THEN** the Quick Capture window opens on the Note tab

### Requirement: Command palette entries
The command palette (Ctrl/⌘+K) SHALL list "Add task", "Add note" and "Add event" for fund-side users, opening the Quick Capture window on the matching tab, and the keyboard shortcuts help (`?`) SHALL list `T`, `N`, `E` and Ctrl/⌘+Enter.

#### Scenario: Palette entry
- **WHEN** the user opens the palette, types "add task" and presses Enter
- **THEN** the Quick Capture window opens on the Task tab

#### Scenario: Shortcuts help
- **WHEN** the user presses `?`
- **THEN** the help lists T (add task), N (add note), E (add event) and Ctrl+Enter (save)

### Requirement: Linked record defaults to the page's record
The Quick Capture window SHALL show a linked-record chip "<record type> · <record name>". On a record's own page it SHALL default to that record — the same record the breadcrumb bar's events button uses today. On a page with no single record (lists, dashboards) it SHALL read "Just for me". The user SHALL be able to clear the chip (personal item) or switch it to another record of an attachable type in the page's breadcrumb trail. There SHALL be no free search for other records.

#### Scenario: Capital call page links to the capital call
- **WHEN** the user presses `T` on capital call "Q3 2026 Drawdown" of fund 383 Alpha AIF I
- **THEN** the chip reads "Capital call · Q3 2026 Drawdown", not the fund

#### Scenario: Clearing the chip
- **WHEN** the user clicks ✕ on the chip
- **THEN** it reads "Just for me" and the saved item has no record

#### Scenario: Switching to a breadcrumb record
- **WHEN** on capital call "Q3 2026 Drawdown" the user clicks change and picks "Fund · 383 Alpha AIF I"
- **THEN** the chip reads "Fund · 383 Alpha AIF I" and the saved item is linked to the fund

#### Scenario: Record type not attachable
- **WHEN** the page's record is of a type not on the attachable list
- **THEN** the chip reads "Just for me"

### Requirement: Task tab
The Task tab SHALL have a required text box, due-date chips Today, Tomorrow, Next week (Monday of next week) and Pick…, and an assignee defaulting to the current user, offering only staff of the linked record's firm (or of the user's own firm when personal). Saving SHALL create a task with the same rules, notifications and permissions as the full Task form.

#### Scenario: Task saved with Tomorrow
- **WHEN** on Fri 04/12/2026 the user types "Chase Kotak for signed side letter", clicks Tomorrow, picks Arjun and saves
- **THEN** a task linked to the fund is created, due 05/12/2026, assigned to Arjun, and Arjun receives the existing task-assigned email

#### Scenario: Next week chip
- **WHEN** on Fri 04/12/2026 the user clicks Next week
- **THEN** the due date shows Mon 07/12/2026

#### Scenario: Empty task text
- **WHEN** the user saves with an empty text box
- **THEN** the window stays open, shows "Please type the task." under the box, and nothing is saved

### Requirement: Note tab
The Note tab SHALL have a required text box and an optional date defaulting to today. Saving SHALL create a note linked to the chosen record — any attachable record type, not only Investor or Deal investor — or to the user when personal, with the full Note form's permissions.

#### Scenario: Note on a fund
- **WHEN** the user presses `N` on fund 383 Alpha AIF I, types "LPAC wants the Q3 valuation memo before the meeting" and saves
- **THEN** a note is saved on the fund and appears in that fund's notes list

#### Scenario: Notes list filtered by a fund
- **WHEN** the user opens View notes from the fund's Quick menu
- **THEN** the notes list shows that fund's notes instead of a "not found" error

### Requirement: Event tab
The Event tab SHALL have a required title (≤ 100 characters), a date, a start time defaulting to the next half hour, length chips 30 min / 60 min / 2 h (default 60 min) and All day. Saving SHALL create an event linked to the chosen record — or the firm-wide calendar when personal — with the same rules, reminders and emails as today's "Add an event" popup.

#### Scenario: Event length
- **WHEN** the user enters "LPAC call", 10/12/2026, 15:00 and picks 60 min
- **THEN** the window shows "ends 16:00" and the saved event runs 15:00–16:00 on the fund's calendar

#### Scenario: End before start
- **WHEN** an event's end is before its start
- **THEN** the window shows the existing "end before start" message and stays open

### Requirement: Tab switching keeps text
Switching between Task, Note and Event tabs SHALL carry the typed text to the other tab's text box or title, and SHALL keep the linked record.

#### Scenario: Wrong key pressed
- **WHEN** the user typed "Call Meera re LPAC" on the Task tab and clicks the Note tab
- **THEN** the Note text box contains "Call Meera re LPAC"

### Requirement: Saving and confirmation
Ctrl+Enter (⌘+Enter on Mac) or the Add button SHALL save. On success the window SHALL close without reloading the page underneath and SHALL show a confirmation "<Task|Note|Event> added to <record name> · View" (or "… added · View" when personal), whose View link opens the new item. On failure the window SHALL stay open with the typed values kept and the error under the field. Esc or ✕ SHALL close without saving and discard what was typed.

#### Scenario: Save without reload
- **WHEN** the user saves a valid task halfway down a long fund page
- **THEN** the window closes, the confirmation appears, and the page keeps its scroll position

#### Scenario: Escape
- **WHEN** the user presses Esc
- **THEN** the window closes and nothing is saved

### Requirement: More options opens the full form
"More options" SHALL open the existing full Task, Note or Event form, pre-filled with the text, date, assignee or times and linked record entered so far.

#### Scenario: Full task form pre-filled
- **WHEN** the user has typed text, picked Tomorrow and Arjun, and clicks More options
- **THEN** the full Task form opens with that text, due date 05/12/2026, assignee Arjun and the fund as the record

### Requirement: Attachment is permission-checked on the server
The system SHALL accept a linked record only if its type is on the single attachable-types list, the record exists, the user can open it, it belongs to one of the user's firms, and the user may add that kind of item to it under the existing task, note and event permission rules. A refused record SHALL NOT be saved under any other record, and the refusal SHALL say so.

#### Scenario: View-only record
- **WHEN** a user who can view but not add tasks to fund 383 Alpha AIF I saves a task linked to it
- **THEN** nothing is saved and the window shows "You can view 383 Alpha AIF I but can't add tasks to it. Clear the link to save it just for you."

#### Scenario: Tampered record type or id
- **WHEN** a request names a record type not on the attachable list, or a record of another firm
- **THEN** nothing is saved and the response is "not found"
