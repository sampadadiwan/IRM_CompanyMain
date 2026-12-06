# Quick Capture — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/quick-capture/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **`quick=1` branches inside three existing create actions** — the most invasive point; each branch must be a one-line `return respond_quick_… if quick_capture_request?` before the existing response. See [Controllers](#controllers-params-and-responses).
- **`NotePolicy#create?` tightened (D10)** — adds `owner_policy.show?` for non-User owners; check the deal-tab notes path (`deal_note_create?`) is untouched. See [Security Detail](#security-detail).
- **`t/n/e` keys inside `app_palette_controller.js#keydown`** — order matters: after `pendingG`, before `g`/`?`. See [Method Contracts](#method-contracts).
- **Breadcrumb path parsing** (`/plural/id`) for the trail — no `recognize_path`. See [Method Contracts](#method-contracts).
- **`Pundit::NotAuthorizedError` rescued only for `quick=1` turbo-stream requests** so a refusal shows in the popup instead of the global access-denied redirect. See [Error Mapping](#error-mapping-and-logging).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/javascript/controllers/app_palette_controller.js` | Modified | `t/n/e` keys; palette "Add …" items |
| ① | `app/packs/core/base/views/layouts/_app_palette.html.erb` | Modified | Help rows T, N, E, Ctrl+Enter; i18n for palette labels |
| ① | `app/packs/core/base/views/layouts/_breadcrumbs.html.erb` | Modified | Render `layouts/quick_menu` in place of the events dropdown |
| ① | `app/packs/core/quick_capture/views/layouts/_quick_menu.html.erb` | New | `+` dropdown: Add ×3 (with keys), lazy counts frame, Coming up, View calendar |
| ② | `app/packs/core/quick_capture/helpers/quick_capture_helper.rb` | New | `quick_capture_targets`, `quick_capture_url(tab, targets)` |
| ③ | `app/packs/core/quick_capture/controllers/quick_captures_controller.rb` | New | `new`, `counts` |
| ③ | `app/packs/core/quick_capture/views/quick_captures/new.html.erb` | New | Modal (via `events/modal` layout), pills, chip, three panes |
| ③ | `app/packs/core/quick_capture/views/quick_captures/_task_tab.html.erb` | New | Task form (`quick_capture_task_fields`) |
| ③ | `app/packs/core/quick_capture/views/quick_captures/_note_tab.html.erb` | New | Note form (`quick_capture_note_fields`) |
| ③ | `app/packs/core/quick_capture/views/quick_captures/_event_tab.html.erb` | New | Event form (`quick_capture_event_fields`) |
| ③ | `app/packs/core/quick_capture/views/quick_captures/_chip.html.erb` | New | Linked-record chip + change list + hidden owner fields |
| ③ | `app/packs/core/quick_capture/views/quick_captures/counts.html.erb` | New | `quick_capture_counts` frame: View tasks/notes links |
| ③ | `app/javascript/controllers/quick_capture_controller.js` | New | Tabs, text carry, chip switch, date/length chips, Ctrl+Enter, More options URL |
| ④ | `app/packs/core/quick_capture/models/quick_capture.rb` | New | `QuickCapture::ATTACHABLE_TYPES` |
| ④ | `app/packs/core/quick_capture/services/quick_capture/owner.rb` | New | `QuickCapture::Owner.resolve` |
| ④ | `app/packs/core/quick_capture/policies/quick_capture_policy.rb` | New | Headless policy: `new?`, `counts?` |
| ④ | `app/packs/core/notes/policies/note_policy.rb` | Modified | D10 |
| ④ | `app/packs/core/notes/models/note.rb` | Modified | `OWNER_TYPES` from allow-list |
| ⑤ | `app/packs/core/tasks/controllers/tasks_controller.rb` | Modified | `quick=1` response in `create` |
| ⑤ | `app/packs/core/notes/controllers/notes_controller.rb` | Modified | `quick=1` response in `create` |
| ⑤ | `app/packs/misc/events/controller/events_controller.rb` | Modified | `quick=1` response in `create` |
| ⑤ | `app/packs/misc/events/model/event.rb` | Modified | `"quick_capture"` in `SOURCES` |
| ⑤ | `app/packs/core/notes/views/notes/_form.html.erb` | Modified | D11 read-only "Linked to" |
| ⑥ | `app/packs/core/quick_capture/controllers/concerns/quick_capture_responder.rb` | New | `quick_capture_request?`, `respond_quick_saved`, `respond_quick_invalid` |
| ⑥ | `app/packs/core/quick_capture/views/quick_captures/saved.turbo_stream.erb` | New | `user_alert` update |
| ⑥ | `config/locales/quick_capture.en.yml` | New | Messages (saved, refused, labels) |
| ⑦ | `config/routes/core.rb` | Modified | `resource :quick_capture, only: :new do get :counts end` |
| Docs | `docs/user_guides/…/quick_capture.md` + shortcuts guide | New / Modified | User guide + FAQ (user-guide-faqs skill) |

**Reviewer checks**
- [ ] Every class in design.md's class diagram has a file here
- [ ] New code sits under `app/packs/core/quick_capture/` like `core/notes`

---

## Schema Detail

N/A — no tables or columns change (owners are already polymorphic and indexed). `Event::SOURCES` is a validated string list, not a DB enum.

**Reviewer checks**
- [ ] No migration in the change

---

## Method Contracts

**`QuickCapture`** (module constant)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `ATTACHABLE_TYPES` | — | frozen `Array<String>` (18 names, [design D5](design.md#d5-one-code-allow-list-quickcaptureattachable_types)) | — | — | n/a |

**`QuickCapture::Owner`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.resolve(user, type, id)` | `User`, `String`, `String/Integer` | record or `nil` | never (bad input → nil) | 1 SELECT + policy | Yes |
| `.resolve_trail(user, pairs)` | `User`, `Array<"Type:id">` (max 4 taken) | `Array<record>` de-duplicated | never | ≤ 4 SELECTs | Yes |

- Shape: `klass = ApplicationRecord.model_class_from_param(type, allowed: ATTACHABLE_TYPES)` → `Pundit.policy_scope!(user, klass).find_by(id: id.to_i)` → keep if `Pundit.policy!(user, rec).show?`.

**`QuickCaptureHelper`** (Helper)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `quick_capture_targets` | — (reads ivars/params) | `{ owner: {type:, id:, label:} or nil, trail: [...] }` | never | none, no DB | Yes |
| `quick_capture_url(tab)` | `"task"/"note"/"event"` | `new_quick_capture_path(tab:, owner_type:, owner_id:, trail: ["Fund:383"])` | — | — | Yes |

- Owner: `type = (@owner_type.presence || controller_name.classify)`, `id = @owner_id.presence || params[:id]`; kept only if `id =~ /\A\d+\z/` and type in allow-list.
- Trail: each `@bread_crumbs` value matching `%r{\A/([a-z_]+)/(\d+)\z}` → `$1.classify`; allow-list; skip the owner; max 4.

**`QuickCaptureResponder`** (Controller concern)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `quick_capture_request?` | — | `params[:quick] == "1" && request.format.turbo_stream?` | — | — | Yes |
| `respond_quick_saved(record, kind)` | record, `:task/:note/:event` | renders `quick_captures/saved` turbo stream | — | `flash.now[:notice]`, `flash_action("View", path, now: true)` | Yes |
| `respond_quick_invalid(record, kind, message: nil)` | as above | `turbo_stream.replace("quick_capture_#{kind}_fields", partial: "quick_captures/#{kind}_tab")`, 422 | — | — | Yes |

**`app_palette_controller.js`** (Stimulus, modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `keydown(event)` | KeyboardEvent | — | — | New branch: after `pendingG`, `["t","n","e"]` and `roleValue !== "investor"` → `openQuickCapture(tab)` | — |
| `openQuickCapture(tab)` | `"task"/"note"/"event"` | — | — | Sets `document.getElementById("event_modal").src` to the menu's `data-quick-capture-<tab>-url` or `/quick_capture/new?tab=<tab>` | Yes |

**`quick_capture_controller.js`** (Stimulus, new)

| Method | Arguments | Returns | Side effects |
|---|---|---|---|
| `switchTab(e)` | click on pill | — | Copies active text into target pane's text (event title sliced to 100) |
| `pickDue(e)` | chip `data-offset="0|1|next_monday"` | — | Sets hidden ISO date + visible label via `formatLocaleDate` |
| `pickLength(e)` | chip `data-minutes` | — | Sets end time; "ends HH:MM" label |
| `chooseOwner(e)` / `clearOwner()` | menu item / ✕ | — | Sets hidden `owner_type/owner_id` in all three forms; chip text via `textContent` |
| `submitShortcut(e)` | keydown Ctrl/⌘+Enter | — | `requestSubmit()` on the active pane's form |
| `moreOptions(e)` | click | — | Builds full-form URL with current values, `Turbo.visit` (top-level) |

**Reviewer checks**
- [ ] `resolve` never raises on junk input (`"Kernel"`, `""`, `"Fund"` + `"abc"`)
- [ ] Every raised error is handled or listed in Error Mapping

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `QuickCapturesController#new` (GET `/quick_capture/new`) | `tab`, `owner_type`, `owner_id`, `trail[]` (read, not mass-assigned) | `authorize :quick_capture, :new?`; owner via `Owner.resolve` | HTML in `event_modal` frame (layout false for frame requests) | Investor → access denied; bad owner → chip "Just for me" |
| `QuickCapturesController#counts` (GET `/quick_capture/counts`) | `owner_type`, `owner_id` | `authorize :quick_capture, :counts?`; owner via `Owner.resolve` | `turbo_frame "quick_capture_counts"` | Owner nil → empty frame |
| `TasksController#create` + `quick=1` | Unchanged `task_params` | Unchanged `authorize @task` | `respond_quick_saved(@task, :task)` | `respond_quick_invalid` (422) |
| `NotesController#create` + `quick=1` | Unchanged `note_params` | Unchanged + D10 | `respond_quick_saved(@note, :note)` | `respond_quick_invalid` (422) |
| `EventsController#create` + `quick=1` (+ `modal=1`) | Unchanged `event_params` | Unchanged (`find_owner` + `authorize @event`) | `respond_quick_saved(@event, :event)` | `respond_quick_invalid` (422) |

- Shell: `layout -> { turbo_frame_request? ? false : "modernize" }` (same as events). No breadcrumbs needed (popup only); a direct non-frame GET renders inside `modernize` with `@bread_crumbs = { "Quick add" => nil }`.
- Personal owners: task `owner_type "User"`, `owner_id` forced to `current_user.id` by the existing normaliser; note same; event omits owner → entity calendar (existing `find_owner`).

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] `quick` / `trail` / `tab` never reach a model via mass assignment
- [ ] Quick creates answer turbo-stream; non-quick creates unchanged (redirects)
- [ ] Shell frame response has no layout chrome

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `Owner.resolve` | `policy_scope(Klass).where(id:).first` | PK | 1 | — |
| `Owner.resolve_trail` | as above, per pair | PK | ≤ 4 | — |
| Shell assignee select | `EntityStaff.picker_options(entity)` (existing) | existing | ≤ 200 | existing |
| `counts` tasks | `policy_scope(Task).where(owner_type:, owner_id:, completed: false).count` | `tasks` owner index | 1 | — |
| `counts` notes | `policy_scope(Note).where(owner_type:, owner_id:).count` | `index_notes_on_owner` | 1 | — |
| Quick menu render | none | — | 0 | Uses `@bread_crumbs` |

**Reviewer checks**
- [ ] Every query entity-scoped via `policy_scope`
- [ ] Query budget rows in design.md (H14 ≤ 15, H15 ≤ 6) asserted by Cucumber
- [ ] `PROSOPITE=1` clean for quick_capture features

---

## Transactions, Locking and Concurrency

N/A — single-record creates as today. Double submit guarded client-side (`data-turbo-submits-with`, button disabled while submitting — E12); no server idempotency key (same as the full forms).

**Reviewer checks**
- [ ] Add button uses `data: { turbo_submits_with: … }`

---

## Background Jobs

N/A — none added. Existing `TaskNotifier.deliver_later` / `EventReminderJob` unchanged.

---

## External Integrations

N/A — none.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `Pundit::NotAuthorizedError` (quick create) | `authorize @task` etc. | `QuickCaptureResponder` `rescue_from`-style guard **only when `quick_capture_request?`** | Refusal under chip ("You can view Beta Fund but can't add tasks to it. Clear the link to save it just for you.") | Rails log info; no alert |
| `Pundit::NotAuthorizedError` (shell, investor) | `authorize :quick_capture` | Global handler (unchanged) | Access denied | as today |
| `ActiveRecord::RecordNotFound` (events `find_owner`) | `EventsController#set_owner` | Global handler | Not found (frame shows error) | as today |
| Validation errors | `save` | `respond_quick_invalid` | Errors under fields | none |

- Refusal text: `t("quick_capture.refused.#{kind}", record: owner.to_s)`; for notes/events (rare) a generic "You can't add a note to <record>…".

**Reviewer checks**
- [ ] The rescue is scoped to quick turbo-stream requests; other requests keep the global handler
- [ ] No bare `rescue => e`

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Shell: headless `QuickCapturePolicy` (`!user.curr_role_investor?` and employee/support); creates: existing policies + D10 |
| Tenant isolation | Owners via `policy_scope`; `entity_id` from `current_user` in creates (existing) |
| Secrets | N/A |
| Input / output sanitisation | Labels rendered with ERB escaping; JS uses `textContent`; no `html_safe` |
| Mass assignment | Existing strong params unchanged |

**Reviewer checks**
- [ ] A user from another entity cannot attach to or count items on another entity's record via any of the five actions

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None (on for fund-side users) |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert; items created stay valid (ordinary tasks/notes/events). Notes on new owner types remain listable via the record's notes URL only while `OWNER_TYPES` includes them — a rollback hides them from the filtered list but they still appear in "All notes". |

**Reviewer checks**
- [ ] Safe to deploy unused and to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/quick_capture/quick_capture.feature` | Frozen clock Fri 04/12/2026 10:12 (`travel_to`) | Existing entity/fund/user/capital_call/investor factories | `quick_capture_steps.rb`: "I press the key {string}", "the quick capture window shows the {string} tab", "the linked record reads {string}", "I switch the linked record to {string}", "the page runs at most {int} database queries" (reuse if exists) |
| `features/security/quick_capture_isolation.feature` | — | as above + second entity | Reuse direct-request steps from `tenant_isolation_batch1.feature` |

- Grep existing step text before adding (dry-run misses ambiguous steps).
- Run with `TEST_ENV_NUMBER=$RANDOM` via pcuc `-n 4`, in background.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `QuickCapturesController` | Thin controller | core/quick_capture | `new`, `counts` | `EventsController#new` |
| `QuickCapture::Owner` | Service (`.resolve`) | core/quick_capture | `.resolve`, `.resolve_trail` | `EventsController#find_owner` |
| `QuickCapturePolicy` | Headless Pundit policy | core/quick_capture | `new?`, `counts?` | existing headless policies |
| `QuickCaptureHelper` | Helper | core/quick_capture | `quick_capture_targets`, `quick_capture_url` | `EventsHelper` |
| `QuickCaptureResponder` | Controller concern | core/quick_capture | 3 methods | `EventsController#respond_saved/#respond_invalid` |
| `quick_capture_controller.js` | Stimulus | app/javascript | actions above | `event_modal_controller.js` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `QuickCapturesController#new` | `QuickCapturePolicy#new?` | `Owner.resolve` (allow-list + `policy_scope` + `show?`) | read-only params | `policy_scope` | X3, X7, E14 |
| `QuickCapturesController#counts` | `QuickCapturePolicy#counts?` | `Owner.resolve`; counts via `policy_scope(Task/Note)` | read-only | `policy_scope` | X3 |
| `TasksController#create` quick | `TaskPolicy#create?` | n/a (new record) | existing `task_params` | `parent_in_users_firms?`, `owner_policy.update?` | X1, X2 |
| `NotesController#create` quick | `NotePolicy#create?` (+ D10 `owner_policy.show?`) | n/a | existing `note_params` | `parent_in_users_firms?` | X5 |
| `EventsController#create` quick | `EventPolicy#create?` + `find_owner` `authorize owner, :show?` | `find_owner` | existing `event_params` | `belongs_to_entity?` | X6 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 4 No code from data | `ApplicationRecord.model_class_from_param(allowed: ATTACHABLE_TYPES)` | `quick_capture/owner.rb`, `notes_controller.rb` | X3 |
| 16 Enforce at the endpoint | Policies on create actions; `QuickCapturePolicy` on shell | as above | X1, X5, X7 |
| 23 Front end | `textContent` for chip labels; ERB escaping | `quick_capture_controller.js`, `_chip.html.erb` | E9 |
| 13–15, 17–22, 24 | N/A — no stored paths, files, hosts, money, flags, security events, PII, emails or inbound | — | — |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | Counts use `.count`; no relation `present?` |
| Dedup in SQL, batch bulk ops | N/A | No bulk ops |
| `account_entries` column selection; no speculative `includes` | N/A | Not touched |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | Due/date labels via `formatLocaleDate` (JS) and `l(...)` (ERB); emails unchanged |
| Date inputs `f.date_field` / JS via `locale_date_format.js` | Applies | "Pick…" uses `f.date_field`; chips set the hidden ISO input |
| Every query entity-scoped; `authorize`/`policy_scope` | Applies | See Security Detail |
| MCP ontology | N/A | No MCP tool changes |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | Two feature files |
| rubocop incl. `IRM/RelationBlankPresent` | Applies | Run on changed files |
| No query in row loops; `PROSOPITE=1` | Applies | No loops over records; budgets H14/H15 |
| Screens copy reference (Screen standards) | Applies | Popup copies `events/new` popup; menu copies events dropdown; no new CSS |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
