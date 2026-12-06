# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**; (b) **N+1 check** under Prosopite; (c) the phase's Cucumber features green.
> Do not start the next phase until all three pass.
>
> Test runs: `TEST_ENV_NUMBER=$RANDOM pcuc -n 4 <features>` in the background (Redis up on 6379);
> wait on the run's PID, never a `while pgrep` loop; no code edits while a run is going.
> Every scenario carries a `# <ID> — <Happy path|Edge case|Error case>: …` comment; code names the IDs of its paths.

## 1. Quick menu, popup shell and the Task tab

- [x] 1.1 Add `QuickCaptureOwner::ATTACHABLE_TYPES` and `QuickCaptureOwner.resolve / resolve_trail` (flat class — design.md B1) (LLD › Method Contracts). Verify: `bin/rails runner` resolving `("Fund", id)` as Meera returns the fund, `("Kernel", 1)` and another firm's fund return nil.
- [x] 1.2 Add headless `QuickCapturePolicy` (`new?`, `counts?`: fund-side only) and routes `resource :quick_capture, only: :new { get :counts }` (LLD › Controllers). Verify: `bin/rails routes | grep quick_capture`.
- [x] 1.3 Add `QuickCaptureHelper#quick_capture_targets` / `#quick_capture_url` (breadcrumb rule + trail parsing, no DB; LLD › Method Contracts). Verify: fund, capital call, list and edit pages give the targets in design.md card ②.
- [x] 1.4 Add `layouts/_quick_menu` and render it from `_breadcrumbs.html.erb` in place of the events dropdown (keeps Coming up + View calendar; lazy `quick_capture_counts` frame; hidden for investor role). Verify: fund page shows `+` with the old calendar entries.
- [x] 1.5 Add `QuickCapturesController#new` + `#counts`, `quick_captures/new` (in `events/modal` layout), `_chip`, `_task_tab`, `counts` views (LLD › File Map ③). Verify: clicking `+ › Add task` opens the popup with the chip.
- [x] 1.6 Add `quick_capture_controller.js` (tabs, chip switch/clear, due chips via `formatLocaleDate`, Ctrl/⌘+Enter, More options URL). Verify: chips set the hidden ISO date; Ctrl+Enter submits.
- [x] 1.7 Add `QuickCaptureResponder` concern + `saved.turbo_stream.erb` + `config/locales/quick_capture.en.yml`; wire `quick=1` into `TasksController#create` incl. the scoped `Pundit::NotAuthorizedError` refusal (LLD › Error Mapping). Verify: a quick task saves with toast; a view-only fund shows the refusal in the popup; non-quick create still redirects.
- [x] 1.8 Add `t` (`n`/`e` arrive with their tabs in phases 2 and 3) to `app_palette_controller.js#keydown` after the `pendingG` branch, reading the menu's `data-quick-capture-*-url` (D7). Verify: `T` opens the popup; `g t` still goes to Tasks; typing in a box types.
- [x] 1.9 Write `features/quick_capture/quick_capture.feature` (header links design.md#worked-examples) covering H1, H4, H5, H7, H8, H9, H10, H14, H15, E1, E2, E3, E4, E5, E6, E7, E8, E9, E11, E12, E13, E16, X1, X4; and `features/security/quick_capture_isolation.feature` covering X2, X3, X7, E14.
- [x] 1.10 UI review: screenshot the `+` menu beside today's events dropdown and the popup beside the "Add an event" popup (design.md *Screen standards*); apply the UI self-review checklist; fix differences.
- [x] 1.11 N+1 check (fixed `QuickCaptureOwner.resolve_trail` → one query per type; listed, not edited: shared `Task#send_notification` renders the mail per recipient, task.rb:148, reached from `TasksController#create`): truncate `log/prosopite.log`, run `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM pcuc -n 4 features/quick_capture/quick_capture.feature`, fix every N+1 in this change's code.
- [x] 1.12 Run `TEST_ENV_NUMBER=$RANDOM pcuc -n 4 features/quick_capture/quick_capture.feature features/security/quick_capture_isolation.feature` plus the existing tasks and events features green before starting phase 2.

## 2. Notes on any record

- [x] 2.1 `Note::OWNER_TYPES = (["User"] + QuickCaptureOwner::ATTACHABLE_TYPES).freeze` (D5). Verify: `/notes?owner_type=Fund&owner_id=<id>` lists that fund's notes instead of 404.
- [x] 2.2 `NotePolicy#create?`: require `owner_policy.show?` for owners other than the user (admins/support keep bypass) (D10). Verify: existing investor / deal-investor note features still pass (run in 2.8).
- [x] 2.3 `notes/_form.html.erb`: read-only "Linked to" with hidden owner fields for non-picker owner types (D11). Verify: More options from a fund note opens the full form linked to the fund.
- [x] 2.4 Add `_note_tab` (text + date default today) and wire `quick=1` into `NotesController#create`; enable `N`. Verify: `N` on a fund saves a note; toast shows.
- [x] 2.5 Tab switching carries text Task ↔ Note (H6). Verify by hand.
- [x] 2.6 Add to `quick_capture.feature`: H2, H6, H11, H12, H17 (new: note More options, D11), E15; to `quick_capture_isolation.feature`: X5 (and X2 now asserts the other firm's fund is not named — B7).
- [x] 2.7 UI review: popup Note tab and full note form "Linked to" beside their references.
- [x] 2.8 N+1 check under Prosopite for the notes scenarios (none in this change's code; listed, not edited: `Note#update_investor` note.rb:58 on the full-form save, `WithFolder#setup_folder_from_path`, `Task#send_notification`); then run `quick_capture.feature`, `quick_capture_isolation.feature` and the existing notes features (`grep -rl "note" features --include=*.feature`) green before starting phase 3.

## 3. Event tab, palette and shortcuts help

- [x] 3.1 Add `"quick_capture"` to `Event::SOURCES`; add `_event_fields` (reuses the `event-form` controller — B15); Quick menu "Add an event" → "Add event (E)" (B12); (title, date, start, 30/60/120 chips, All day; `ends HH:MM`); wire `quick=1` into `EventsController#create`; enable `E`. Verify: `E` saves an event on the fund calendar.
- [x] 3.2 Tab switching carries text into the event title (first 100 characters) (E10).
- [x] 3.3 Palette "Add task / note / event" items and `?` help rows T, N, E, Ctrl+Enter in `app_palette_controller.js` / `_app_palette.html.erb`. Verify: Ctrl+K "add task" opens the popup.
- [x] 3.4 Add to `quick_capture.feature`: H3, H13, H16, E10, X8; to `quick_capture_isolation.feature`: X6.
- [x] 3.5 UI review: Event tab beside the "Add an event" popup; palette and help.
- [x] 3.6 N+1 check under Prosopite; run both quick capture features and the existing events features green.

## 4. Whole-change checks

- [x] 4.1 User guide: add the Quick Capture guide + FAQ and update the keyboard-shortcuts guide (user-guide-faqs skill; lint with UserGuideLint).
- [x] 4.2 Coverage: every H/E/X ID in design.md has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 4.3 Security checklist: each of the 24 rows in design.md's Security table implemented as written and its test green (or its N/A holds); Brakeman and bundler-audit clean.
- [x] 4.4 `bundle exec rubocop` on changed Ruby files (incl. `IRM/RelationBlankPresent`) clean.
- [x] 4.5 Post-deploy steps: write `post_deploy_steps/quick-capture-notes-tasks-events.md` (one step: staging_in QA checklist; no flags, migrations or data steps); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM pcuc -n 4 features/core/post_deploy_steps.feature` green.
- [ ] 4.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.

## 5. Review follow-ups (built after phase 3, from screen review)

- [x] 5.1 Quick view sidebar (Q, + menu, Ctrl+K): 5 open tasks due soonest, 5 latest notes, next 5 events, fund deadlines; See all / + Add per section; refreshes after a quick add; Esc and Q close it; non-modal (design.md B18, B19, B23–B25, B27). Features: H12, H15, H18–H23, E17–E19, E21, X9.
- [x] 5.2 Note Tags with a dropdown of most-used tags (B20). Feature: H20.
- [x] 5.3 Popup polish: wider, no Trix toolbar, underline tabs with key badges, one-font white header, Linked to as a white name button with a Just for me option, aligned fields (B17, B21).
- [x] 5.4 Owner types use the base class (`polymorphic_name`) so subclass records (IndividualKyc) are found (B26). Feature: E20.
- [x] 5.5 Standalone New Task page no longer quarter width (B22).
