# Quick Capture — Design

> **Audience:** engineers. **Companion:** [Proposal](proposal.md) (behaviour, mockups, messages) · [Spec](specs/quick-capture/spec.md) (requirements) · [LLD](lld.md) (files, methods) · [QA checklist](qa-checklist.md).

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [FAQ](#faq)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
  - [FAQ](#faq-1)
- [3. One card per box](#3-one-card-per-box)
  - [① Entry points](#-entry-points)
  - [② Page-record finder](#-page-record-finder)
  - [③ Quick Capture window](#-quick-capture-window)
  - [④ Gatekeeper](#-gatekeeper)
  - [⑤ Existing save](#-existing-save)
  - [⑥ Confirmation](#-confirmation)
  - [⑦ Where it shows](#-where-it-shows)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)
  - [FAQ](#faq-2)

---

## 1. The idea

### What this adds

- One small popup that adds a task, note or event to the record on screen, opened by `T` / `N` / `E`, a `+` Quick menu on the breadcrumb bar, or the `Ctrl+K` palette.
- It follows the **"Add an event" popup** that already exists: a link loads a form into the shared `event_modal` frame, the existing create action saves it, and a turbo stream closes the popup and shows a flash.
- Nothing new is saved: tasks, notes and events keep their own tables, rules, permissions and emails. Quick Capture is a faster way to reach the existing create actions.

### The idea in one picture

```mermaid
flowchart LR
    E1["① Entry points<br/>T / N / E, + menu, Ctrl+K"] -->|"open, with<br/>page record"| W3["③ Quick Capture window<br/>three tabs, record chip"]
    F2["② Page-record finder<br/>this page's record + its trail"] -->|"record and<br/>trail"| E1
    W3 -->|"check the<br/>record"| G4["④ Gatekeeper<br/>allowed type, can open, can add"]
    G4 -->|"allowed"| S5["⑤ Existing save<br/>task / note / event create"]
    S5 -->|"saved or<br/>errors"| C6["⑥ Confirmation<br/>toast + close, or errors"]
    C6 -->|"View link"| V7["⑦ Where it shows<br/>record's tasks, notes, calendar"]
```

### Key concepts

```mermaid
flowchart LR
    PR["Page record"] --> TR["Breadcrumb trail"]
    PR --> LR["Linked record"]
    TR -->|"switch to"| LR
    LR -->|"cleared"| JM["Just for me"]
    AT["Attachable type"] -->|"filters"| PR
    AT -->|"filters"| TR
    LR --> IT["Captured item<br/>task / note / event"]
    QM["Quick mode"] --> IT
```

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Page record | The record whose page is open, by the breadcrumb bar's existing rule | Capital call 412 "Q3 2026 Drawdown" | Not stored (request) |
| Breadcrumb trail | Records whose pages appear as links in the breadcrumbs | Fund 383 "Alpha AIF I" | `@bread_crumbs` (request) |
| Attachable type | A record type Quick Capture may link to | `Fund`, `CapitalCall` | `QuickCapture::ATTACHABLE_TYPES` (code) |
| Linked record | The record the new item will be attached to (its owner) | Fund 383 | `tasks/notes/events.owner_type, owner_id` |
| Just for me | No record: task / note owned by the user, event on the firm calendar | Meera's own task | `owner_type = "User"` / `"Entity"` |
| Captured item | The task, note or event created | Task "Chase Kotak…" | `tasks`, `notes`, `events` |
| Quick mode | A create request sent from the popup (`quick=1`) — same save, popup-style answer | `POST /tasks?quick=1` | Not stored |
| Quick menu | The `+` dropdown on the breadcrumb bar | `+ › Add task (T)` | Not stored |

#### Linked record — how it is chosen

- **What:** the owner the new item gets. Default = page record; can switch to a trail record or clear to "Just for me".
- **Why:** the page already says which record the user means; re-picking it is the friction being removed.
- **Not covered:** free search for any record (no cross-record search exists — see [D4](#d4-current-record--the-breadcrumb-bars-rule-switch-only-within-the-trail)).

| Kind / trigger | What it does | Example |
|---|---|---|
| Record page | Chip = page record | Fund 383 page → "Fund · 383 Alpha AIF I" |
| Nested record page | Chip = page record; trail offers parents | Capital call 412 → chip CC 412, trail Fund 383 |
| List page / dashboard | Chip = Just for me | `/investors` |
| Page record not attachable | Chip = Just for me; trail still offered if attachable | A `FundFormula` page → Fund 383 in trail |
| Edit / new page of a record | Same rule as the breadcrumb bar today (`params[:id]`) | `/funds/383/edit` → Fund 383 |

```mermaid
sequenceDiagram
    participant Page as Capital call page
    participant Finder as Page-record finder
    participant Win as Quick Capture window
    Page->>Finder: controller capital_calls, id 412, crumbs
    Finder-->>Page: page record CapitalCall 412, trail Fund 383
    Page->>Win: open with CapitalCall 412 + trail
    Win->>Win: user switches chip to Fund 383
    Win->>Win: saves with owner Fund 383
```

- **Rules:** the server re-checks the linked record on every save (never trusts the chip); clearing is always allowed; a trail record the user cannot open is dropped from the list.

#### Quick mode — same save, popup answer

- **What:** a `quick=1` flag on the existing `TasksController#create`, `NotesController#create`, `EventsController#create`.
- **Why:** reuses every validation, permission, callback and email; only the response changes (turbo stream instead of redirect).
- **Not covered:** update / delete — the popup only creates.

| Kind / trigger | What it does | Example |
|---|---|---|
| Saved | Turbo stream: flash "Task added to … · View", popup closes | Task 9051 |
| Invalid | Turbo stream: replace the tab's fields with errors, popup stays | Empty text |
| Refused (policy) | Turbo stream: error under the chip, popup stays | View-only fund |
| No `quick` flag | Unchanged full-page behaviour | Existing forms |

### Walkthrough: one example, start to finish

**Setup:** firm "Caphive Demo GP" (entity 77). Fund 383 "Alpha AIF I". Meera — employee, fund manager on 383. Arjun — employee, ops. Capital call 412 "Q3 2026 Drawdown" on fund 383. Today Fri 04/12/2026, 10:12.

Legend: ✔ done · ▶ current · ○ not reached.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:12 | Meera opens capital call 412 | ② works out page record CapitalCall 412 and trail Fund 383 from the breadcrumbs; ① renders the `+` menu with both | Open popup: ○<br/>Save: ○ |
| 2 | 10:12 | Presses `T` (focus on page body) | ① app palette controller sees `t`, not typing, no popup open → loads ③ into `event_modal` | Open popup: **▶**<br/>Save: ○ |
| 3 | 10:13 | Types "Chase Kotak for signed side letter", clicks **Tomorrow**, picks Arjun | ③ Stimulus sets due 2026-12-05 | Open popup: ✔<br/>Fill: **▶** |
| 4 | 10:13 | Mistake: wants it on the fund, not the call. Clicks *change* → "Fund · 383 Alpha AIF I" | ③ swaps hidden `owner_type/owner_id` to Fund 383 | Fill: **▶** (chip now Fund 383) |
| 5 | 10:13 | `Ctrl+Enter` | ④ TaskPolicy#create? (owner Fund 383 → FundPolicy#update?) passes; ⑤ `TasksController#create quick=1` saves task 9051 | Save: ✔ |
| 6 | 10:13 | Popup closes; toast "Task added to Alpha AIF I · View" | ⑥ turbo stream updates `user_alert`; event-modal controller hides on `submit-end` success | Confirm: ✔ |
| 7 | 10:13 | Arjun gets "task assigned" email | Existing `Task#send_notification` → `TaskNotifier` (Meera as creator and Arjun) | Same as row 6 |
| 8 | 10:20 | Meera presses `N` on fund 383, types "LPAC wants the Q3 valuation memo before the meeting", `Ctrl+Enter` | ④ NotePolicy#create? incl. new "can open owner" rule; ⑤ `NotesController#create quick=1` saves note 3310, owner Fund 383 | Note saved: ✔ |
| 9 | 10:21 | Stall: Meera, view-only on fund 501 "Beta Fund", presses `T` there and saves | ④ TaskPolicy#create? → FundPolicy#update? false → refused | Popup stays; error "You can view Beta Fund but can't add tasks to it. Clear the link to save it just for you." |
| 10 | 10:21 | Clears chip, saves | Owner User Meera → allowed | Task saved as personal: ✔ |
| 11 | 10:30 | Opens `+ › View notes (1)` on fund 383 | ⑦ `/notes?owner_type=Fund&owner_id=383` — allowed now that `Note::OWNER_TYPES` includes Fund | List shows note 3310 |

Snapshot at step 4:

```
┌ Quick add ─────────────────────────────────────────────┐
│ [Task]  Note  Event                                    │
│ Linked to: [Fund · 383 Alpha AIF I ✕]  change ▾        │
│             ├ Capital call · Q3 2026 Drawdown          │
│             └ Fund · 383 Alpha AIF I   ✓               │
│ Chase Kotak for signed side letter                     │
│ Due ( Today ) [Tomorrow] ( Next week )  → 05/12/2026   │
│ Assign [Arjun Rao ▾]           [Cancel] [Add task]     │
└────────────────────────────────────────────────────────┘
```

**What to notice**
- No new table, no new save path: steps 5 and 8 are the existing create actions.
- The record shown in the chip is a suggestion; step 9 shows the server deciding.
- The trail switch (step 4) needs no search and no extra query beyond loading two records.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Popup over existing creates | `quick=1` changes only the response of today's create actions | [⑤](#-existing-save) |
| 2 | Record from the breadcrumb bar | Same rule the events button uses today, plus the trail | [②](#-page-record-finder) |
| 3 | One allow-list | `QuickCapture::ATTACHABLE_TYPES` gates the chip, the notes list and the shell | [④](#-gatekeeper) |
| 4 | One key listener | `T/N/E` live in the existing app palette controller | [①](#-entry-points) |
| 5 | Reuse the event popup frame | `event_modal` frame + `event-modal` controller + `events/_modal` shell | [③](#-quick-capture-window) |

### FAQ

| Question | Answer |
|---|---|
| Why not one new `QuickCapturesController#create` that creates any of the three? | It would duplicate three sets of params, policies and callbacks. `quick=1` on the existing actions keeps one save path per type ([D2](#d2-three-tab-forms-post-to-the-existing-create-actions-quick1)). |
| Why not `Ctrl+T`? | Browsers reserve it; the page never receives the key ([D1](#d1-tne-single-keys-not-ctrlt)). |
| Does a note on a fund change any existing note? | No; only new notes can have new owner types. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    E1["① app_palette_controller.js<br/>+ layouts/_quick_menu"] -->|"GET /quick_capture/new<br/>tab, owner, trail[]"| W3["③ QuickCapturesController#new<br/>+ quick_capture_controller.js"]
    F2["② QuickCaptureHelper<br/>#quick_capture_targets"] -->|"owner + trail<br/>(type, id, label)"| E1
    W3 -->|"POST create<br/>quick=1"| G4["④ QuickCapture::Owner<br/>+ Task/Note/EventPolicy"]
    G4 -->|"authorized<br/>record"| S5["⑤ Tasks/Notes/Events<br/>Controller#create"]
    S5 -->|"turbo stream"| C6["⑥ QuickCaptureResponder<br/>+ layouts/_alerts"]
    C6 -->|"View link"| V7["⑦ tasks / notes / events<br/>index filtered by owner"]
    click E1 "#-entry-points"
    click F2 "#-page-record-finder"
    click W3 "#-quick-capture-window"
    click G4 "#-gatekeeper"
    click S5 "#-existing-save"
    click C6 "#-confirmation"
    click V7 "#-where-it-shows"
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eeeeee,stroke:#757575,color:#000
    class F2,W3 new
    class E1,G4,S5,C6,V7 mod
```

- ① *Listens for T/N/E and draws the `+` Quick menu (replaces the breadcrumb calendar button).* — modified
- ② *Turns the page's controller/id and breadcrumb links into an owner + trail, filtered by the allow-list.* — new
- ③ *Renders the three-tab popup; Stimulus handles tabs, chip, chips for dates/length, Ctrl+Enter.* — new
- ④ *Resolves an owner from type + id against the allow-list and the user's scope; policies decide "can add".* — new resolver, one policy tightened
- ⑤ *Today's create actions, unchanged except the `quick=1` response.* — modified
- ⑥ *Shared turbo-stream answer: flash with View action, or replace fields with errors.* — new concern, reused alerts partial
- ⑦ *Today's index pages; notes index accepts every attachable owner type.* — modified (notes only)

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Entry points | `app_palette_controller.js`, `layouts/_quick_menu.html.erb`, `layouts/_breadcrumbs.html.erb`, `_app_palette.html.erb` | Opens ③ in `event_modal` | Keypress / click | Key ignored while typing or popup open; hidden for investor role | [card ①](#-entry-points) |
| ② | Page-record finder | `QuickCaptureHelper#quick_capture_targets` | Owner + trail from `@owner_type/controller_name`, `@owner_id/params[:id]`, `@bread_crumbs` | Each page render (no queries) | Which types are attachable | [card ②](#-page-record-finder) |
| ③ | Quick Capture window | `QuickCapturesController#new`, `quick_captures/new.html.erb`, `_task_tab`, `_note_tab`, `_event_tab`, `quick_capture_controller.js`, `events/_modal` | Builds blank Task/Note/Event with owner; shows tabs the user may create | GET on open | Which tabs show; assignee options | [card ③](#-quick-capture-window) |
| ④ | Gatekeeper | `QuickCapture::Owner.resolve`, `QuickCapture::ATTACHABLE_TYPES`, `TaskPolicy`, `NotePolicy`, `EventPolicy` | Finds owner within scope, then existing `create?` | GET new + POST create | Allowed or refused | [card ④](#-gatekeeper) |
| ⑤ | Existing save | `TasksController#create`, `NotesController#create`, `EventsController#create` | Save exactly as today | POST | Validations, callbacks, emails | [card ⑤](#-existing-save) |
| ⑥ | Confirmation | `QuickCaptureResponder` concern, `quick_captures/saved.turbo_stream.erb`, `layouts/_alerts`, `event_modal_controller.js` | Flash + close, or errors in place | After save | Message text, View path | [card ⑥](#-confirmation) |
| ⑦ | Where it shows | `TasksController#index`, `NotesController#index`, `EventsController#index`, `QuickCapturesController#counts` | Lists filtered by owner; menu counts | On click / menu open | Which owner types the notes list accepts | [card ⑦](#-where-it-shows) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Meera
    participant Pal as app_palette_controller
    participant QC as QuickCapturesController
    participant Own as QuickCapture::Owner
    participant TC as TasksController
    participant TP as TaskPolicy
    participant Al as user_alert / event_modal
    Meera->>Pal: presses T on /capital_calls/412
    Pal->>QC: GET /quick_capture/new?tab=task&owner=CapitalCall:412&trail[]=Fund:383 (frame event_modal)
    QC->>Own: resolve CapitalCall 412, Fund 383
    Own-->>QC: records in scope, show? true
    QC-->>Al: modal with Task / Note / Event tabs
    Meera->>Al: switches chip to Fund 383, types, Ctrl+Enter
    Al->>TC: POST /tasks?quick=1 owner Fund 383
    TC->>TP: authorize task (create?)
    TP-->>TC: FundPolicy#update? true
    TC->>TC: save task 9051 (TaskNotifier after commit)
    TC-->>Al: turbo stream: flash "Task added to Alpha AIF I · View"
    Al->>Al: submit-end success → hide popup, clear frame
```

### Lifecycles

No stored status is added. The popup has a client-side state only (derived, not stored):

```mermaid
stateDiagram-v2
    [*] --> Closed
    Closed --> Open: T/N/E, + menu,<br/>palette
    Open --> Open: switch tab /<br/>switch chip
    Open --> Saving: Ctrl+Enter /<br/>Add
    Saving --> Closed: saved
    Saving --> Open: invalid or<br/>refused
    Open --> Closed: Esc / ✕<br/>(discard)
```

### What users see

| At a glance | Change |
|---|---|
| Breadcrumb bar (every page, fund-side) | `+` Quick menu replaces the calendar button |
| New popup | Quick Capture (three tabs) |
| `Ctrl+K` palette / `?` help | Three new entries / four new keys |
| Notes list | Accepts any attachable record filter |
| Full note form | Shows a read-only "Linked to" for owners other than Investor / Deal investor / me |

Main journey (mockups and messages are in the [proposal](proposal.md#what-you-see)):

```
 Funds › Alpha AIF I › Q3 2026 Drawdown          ♡ [+]① 🔔 ⓘ
                                                  ┌──────────────────────┐
                                                  │ Add task       T  ②  │
                                                  │ Add note       N     │
                                                  │ Add event      E     │
                                                  │ View tasks (2 open)③ │
                                                  └──────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | Clicks `+` (or presses T) | Menu (or popup directly) |
| ② | Picks Add task | Quick Capture, Task tab, chip "Capital call · Q3 2026 Drawdown" |
| ③ | Opens View tasks | Existing task list filtered to the capital call |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Quick menu | Dropdown | `_breadcrumbs` events dropdown (same markup, `dropdown-menu-end events-breadcrumb-menu`) | n/a | n/a | Counts in a lazy `turbo_frame_tag "quick_capture_counts"` | n/a | n/a | Add ×3, View ×3 | Tooltip "Quick add: T task · N note · E event" | n/a |
| Quick Capture popup | Modal form | `events/new` popup (`events/_modal`, `modal-lg`) + `events/_form_fields` field styling | n/a | Bootstrap `nav-pills` (all three panes in the response; not lazy — each is a few fields) | Loaded into `event_modal`; submit → turbo stream (`user_alert` update / `quick_capture_<tab>_fields` replace) | n/a | n/a | Cancel · Add <item>; "More options" link | Title ⓘ tooltip listing keys; chip tooltip "Change what this is attached to" | n/a |
| Full note form (owner read-only) | Form | Existing `notes/_form` (FormCard) | Unchanged | n/a | Unchanged | n/a | n/a | Unchanged | Tooltip on "Linked to" | Unchanged |
| Notes list by record | Index | Existing `notes/index` | Notes › <record> | Unchanged | Unchanged | Unchanged | Unchanged | Unchanged | Unchanged | Unchanged |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | `T`/`N`/`E` single keys, not `Ctrl+T` | Browsers never deliver `Ctrl+T` to a page |
| D2 | Three tab forms post to the existing create actions (`quick=1`) | One save path per type; no duplicated rules |
| D3 | Reuse the `event_modal` frame, `events/_modal` shell and `event-modal` controller | The popup machinery already works app-wide |
| D4 | Current record = the breadcrumb bar's rule; switch only within the trail | No search exists; zero extra queries on render |
| D5 | One code allow-list `QuickCapture::ATTACHABLE_TYPES`; `Note::OWNER_TYPES` derives from it | One list for chip, shell and notes filter |
| D6 | Quick menu replaces the calendar button; counts lazy-loaded | One `+` button, no per-page COUNT cost |
| D7 | Keys live in `app_palette_controller.js` | It already owns shortcuts and the typing/popup guards |
| D8 | Confirmation via existing flash alerts + `flash_action` "View" | Existing toast with action button |
| D9 | Fund-side users only | Investor role has different task/note rules; out of scope |
| D10 | `NotePolicy#create?` also requires the user can open the owner | Notes may now hang off any record; close a direct-request gap |
| D11 | Full note form shows a read-only "Linked to" for non-picker owners | "More options" must not drop the fund owner |

#### D1. `T`/`N`/`E` single keys, not `Ctrl+T`

- **Problem:** user asked for `Ctrl+T`. Chrome, Edge, Firefox and Safari handle `Ctrl+T`/`Ctrl+N`/`Ctrl+W` before the page; `keydown` never fires.
- **Decision:** unmodified `t`, `n`, `e` (case-insensitive) in `app_palette_controller.js#keydown`, after the existing `isTyping` / `anyModalOpen` guards. Approved 2026-12-04.
- **Why:**
  - Same pattern as Gmail (`c`), GitHub, Linear.
  - The guards already exist and are tested for `?` and `g` sequences.
  - Works identically on Mac.
- **Not chosen:** `Alt+T` (Firefox on Windows opens the Tools menu; macOS types `†`), `Ctrl+Shift+T` (reopen closed tab).
- **Where:** `app_palette_controller.js`, `_app_palette.html.erb` (help list).

#### D2. Three tab forms post to the existing create actions (`quick=1`)

- **Problem:** a task on fund 383 must notify Arjun, stamp `for_entity_id`, run `TaskPolicy` and the assignee-staff validation — exactly as the full form does.
- **Decision:** each tab is a `form_with` posting to `tasks_path`, `notes_path`, `events_path` with hidden `quick=1` (events also `modal=1`); those actions answer through `QuickCaptureResponder` when `quick=1`.
- **Why:**
  - Zero duplicated validations, policies or callbacks.
  - New fields on the full form keep working; quick fields are a subset.
  - Events already have a popup response path (`respond_saved` / `respond_invalid`) to mirror.
- **Not chosen:** one `QuickCapturesController#create` dispatching to three models — duplicates strong params and owner rules; drifts.
- **Where:** `TasksController#create`, `NotesController#create`, `EventsController#create`, `QuickCaptureResponder`.

#### D3. Reuse the `event_modal` frame, `events/_modal` shell and `event-modal` controller

- **Problem:** the popup needs a mount point on every page, show-on-load, close-on-success, cleanup.
- **Decision:** load `/quick_capture/new` into the existing `event_modal` frame (mounted once in `layouts/modernize`), wrap with `render layout: "events/modal"`.
- **Why:**
  - Already handles show, backdrop cleanup, `submit-end` close, frame clearing.
  - No second frame or modal controller.
- **Not chosen:** a new `quick_capture_modal` frame + controller — duplicate code. Renaming `event_modal` to a generic name — churns 8 call sites for no behaviour change (possible later clean-up).
- **Where:** `layouts/modernize.html.erb` (unchanged), `events/_modal.html.erb` (reused), `event_modal_controller.js` (reused).

#### D4. Current record = the breadcrumb bar's rule; switch only within the trail

- **Problem:** "which record is this page about?" must be answered on every page without queries, and the user may want the parent (capital call → fund).
- **Decision:** owner = `@owner_type || controller_name.classify` + `@owner_id || params[:id]` (the events button's rule today); trail = `@bread_crumbs` links matching `/<plural>/<id>`; both filtered by D5. Labels come from the crumb text. No free search.
- **Why:**
  - Zero queries on page render; the shell loads the 1–4 records on open.
  - Same answer the events button already gives, so users see one consistent rule.
- **Not chosen:** a cross-record search box — no such endpoint exists (each pack has its own `search`); would be a project of its own.
- **Where:** `QuickCaptureHelper#quick_capture_targets`, `_breadcrumbs.html.erb`.

#### D5. One code allow-list `QuickCapture::ATTACHABLE_TYPES`

- **Problem:** "any model" cannot mean any class name from the browser (`ApplicationRecord.model_class_from_param` without a list allows every model).
- **Decision:** a frozen list in the quick_capture pack: `Fund Investor CapitalCommitment CapitalCall CapitalRemittance CapitalDistribution InvestorKyc Deal DealInvestor PortfolioInvestment AggregatePortfolioInvestment InvestmentOpportunity SecondarySale Document KpiReport SideLetterObligation ComplianceDuty ComplianceRegisterItem`. `Note::OWNER_TYPES = (["User"] + ATTACHABLE_TYPES).freeze`.
- **Why:**
  - One place to add a type; every consumer agrees.
  - A code constant is enough: no firm needs to switch types on or off (config-as-data not needed).
- **Not chosen:** per-entity settings table — no user need; YAGNI.
- **Where:** `QuickCapture::ATTACHABLE_TYPES`, `Note::OWNER_TYPES`.

#### D6. Quick menu replaces the calendar button; counts lazy-loaded

- **Problem:** "View tasks (2 open)" on every record page would add COUNT queries to every render.
- **Decision:** the `+` dropdown keeps today's "Coming up" and "View calendar"; the counts sit in a `loading: :lazy` turbo frame (`QuickCapturesController#counts`) fetched when the menu opens.
- **Why:** zero cost for users who never open the menu; one button instead of two.
- **Not chosen:** a second `+` button next to the calendar button — crowds the bar.
- **Where:** `layouts/_quick_menu.html.erb`, `QuickCapturesController#counts`.

#### D7. Keys live in `app_palette_controller.js`

- **Problem:** a second global `keydown` listener could fight the palette's guards and `g`-sequences.
- **Decision:** add `t/n/e` handling in the existing `keydown` after the `pendingG` branch (so `g t` still goes to Tasks), reading URLs from the `+` menu's `data-quick-capture-*-url` attributes (fallback: no owner).
- **Why:** one listener, one set of guards, one help list.
- **Not chosen:** a separate `quick_capture_shortcut_controller` — duplicate guards.
- **Where:** `app_palette_controller.js`, `_app_palette.html.erb`.

#### D8. Confirmation via existing flash alerts + `flash_action`

- **Problem:** the user needs "it worked" plus a way to open the new item.
- **Decision:** turbo stream `update "user_alert"` with `layouts/alerts` and `flash.now[:action]` = View → item path.
- **Why:** existing styling, auto-dismiss, action button already built (`WithFlashMessages#flash_action`).
- **Not chosen:** a new toast component.
- **Where:** `QuickCaptureResponder`, `layouts/_alerts`.

#### D9. Fund-side users only

- **Problem:** investor users have their own task rules (`lp_query?`, DealInvestor paths).
- **Decision:** Quick menu and keys hidden when `current_user.curr_role_investor?`; `QuickCapturePolicy#new?` refuses investors.
- **Why:** keeps phase 1 to one audience; investors' rules untouched.
- **Not chosen:** LP support now — would need its own design.
- **Where:** `_quick_menu`, `app_palette_controller.js` (role value), `QuickCapturePolicy`.

#### D10. `NotePolicy#create?` also requires the user can open the owner

- **Problem:** today `create?` passes on `user.id == record.user_id`, so a direct POST could hang a note on a fund in the user's firm that they cannot open. With only Investor owners in practice this rarely mattered; with any record it does.
- **Decision:** for an owner other than the user themselves, add `owner_policy.show?` (company admins and support keep their bypass).
- **Why:** authorization stays in the policy; same "can open it" rule the events owner lookup uses.
- **Not chosen:** a controller guard — rule would be outside the policy.
- **Where:** `NotePolicy#create?`. **Changes an existing policy — approved as part of "notes on any record" (2026-12-04).**

#### D11. Full note form shows a read-only "Linked to" for non-picker owners

- **Problem:** `notes/_form` offers only Investor / Deal investor / User owner pickers; "More options" from a fund note would fall into the investor select and lose the fund.
- **Decision:** when `owner_type` is not one of the three picker types, render "Linked to: Fund · Alpha AIF I" read-only with hidden `owner_type/owner_id`.
- **Why:** smallest change that keeps the owner.
- **Not chosen:** a generic owner picker for every type — needs the search we don't have.
- **Where:** `notes/_form.html.erb`.

#### Changed during the build

| Log # | What changed | Why |
|---|---|---|
| B1 | `QuickCapture::Owner` + `QuickCapture::ATTACHABLE_TYPES` became one flat class `QuickCaptureOwner` (`.resolve`, `.resolve_trail`, `ATTACHABLE_TYPES`, `TRAIL_MAX`) | Every directory under `app/packs` is a Zeitwerk root, so `services/quick_capture/` would not be a namespace |
| B2 | Phase 1 Quick menu keeps today's "Add an event" popup link (and lists "View notes" only for owner types the notes list already accepts) | The Event tab and notes-on-any-record ship in phases 3 and 2 |
| B3 | `TasksController#new` defaults the due date with `||=` | "More options" (H8) must keep the due date picked in the popup |
| B4 | Investors keep the old breadcrumb events button; only fund-side users get the Quick menu | E13 without removing an existing investor control |
| B5 | Refusals on quick saves are rescued in `QuickCaptureResponder` (`rescue_from Pundit::NotAuthorizedError`, hands non-quick requests back to `deny_access`) | X1 message inside the popup |
| B6 | X1 holds only for a user without the general `task_create` permission (`TaskPolicy#create?` → `crud?` passes before `owner_policy.update?`) | Existing task rule, unchanged |
| B7 | Refusals name the record only when the user can open it; otherwise "You can't add tasks/notes to that record" (`QuickCaptureResponder#quick_capture_refusal`) | Phase 1's X2 message named another firm's fund and claimed "you can view" it — fixed in phase 2, X2 now asserts the name is absent |
| B8 | Widening `Note::OWNER_TYPES` also widens `SupportAgent::RUN_TARGET_TYPES` (built from it) | Intended: the notes Summarise button sends the note's owner type; runs stay firm-checked (N8) |
| B9 | Ctrl+Enter waits two animation frames before submitting, and the editor auto-focus skips when the user is already typing | Trix copies keystrokes into its hidden input a frame later: E12 saved "Only once p" |
| B10 | The Quick menu's lazy counts frame carries `target="_top"` itself (and the links `data-turbo-frame="_top"`) | Turbo does not copy `target` from the loaded frame; "View notes" stayed inside the menu (H12) |
| B11 | The popup is one header + Task/Note pills, each tab its own form posting to its own create action; the chip writes every form's owner fields | Keeps D2 (one save path per type) with tabs |
| B12 | Quick menu "Add an event" became "Add event (E)" → the Event tab; the Event tab's More options loads the full "New event" popup into the same frame (title, date, hour, record carried) | One entry per item kind; the full popup keeps attendees, reminders, multi-day |
| B13 | Refusals show in one slot under the chip for every tab (`#quick_capture_refusal`, turbo stream update), not inside each tab's fields | `EventsController#find_owner` refuses before any event exists, so there is nothing to re-render the Event fields from |
| B14 | A cleared chip means owner "User" for tasks/notes but blank (firm calendar) for events — each form's owner field carries `data-personal-type` | Events have no personal owner; blank makes `find_owner` use the user's entity |
| B15 | The Event tab reuses the full event form's `event-form` Stimulus controller (start, length buttons, All day) and shows the end time as an editable "Ends" box instead of an "ends 16:00" label | No second copy of the time logic |
| B16 | Palette entries that open another popup (`afterClose`) run after the palette's `hidden.bs.modal`; the popup tabs are a segmented button group, not nav-pills | Bootstrap won't show a modal while another is fading out (H13); the theme forces nav-pills to 160px each, so three wrapped |
| B17 | The link's ✕ removed; "Linked to:" is one white button (record name only, theme primary text) that opens Change: breadcrumb records + Just for me. Refusals say "Pick Just for me in the Linked to menu…" | User review: two ✕ in the header were confusing; "Fund · Fund 1" redundant on the fund's own page |
| B18 | `+` menu's View tasks / View notes / View calendar and their lazy counts frame replaced by one **Quick view** entry: an offcanvas sidebar (layout `quick_view` frame, `QuickCapturesController#quick_view`) with 5 open tasks due soonest, 5 latest notes, next 5 events, See all + Add per section, refreshed after a quick add | User request: one quick view of everything |
| B19 | Quick view is a non-modal side panel (`data-bs-scroll`, no backdrop) | Bootstrap's offcanvas focus trap otherwise pulls the cursor out of the Quick add popup opened from it |
| B20 | Note tab gains Tags with a ▾ of the 15 most used tags on the user's latest 300 notes, reusing the documents form's `tag-suggest` controller | User request |
| B21 | Popup restyled after review: wider (modal-lg), no Trix toolbar (Ctrl+B/I still work), underline tabs with subtle key badges, one-font header, Due/Assign and Date/Starts/Ends aligned; locale key `note.on` → `note.date` (YAML reads `on:` as true) | User review: cramped, misaligned; "On" label bug |
| B22 | `tasks/new.html.erb` no longer wraps `_new` (already in a NewCard) in a second NewCard | Existing bug: the standalone New Task page was quarter width (seen via More options) |
| B23 | Quick view restyled: primary header, a card per section with coloured icon and count pill, Overdue/Today/Now pills, tag pills, calendar tiles for events, tooltips on titles and actions, 520px wide; Esc closes it from anywhere; picking a note tag puts the cursor back in the Tags box | User review: make it prettier and wider, close on Esc; H20 lost focus after a tag pick |
| B24 | The + menu's "Coming up" list removed; a fund's next events are in Quick view and its deadlines (next 30 days, `FundDeadlines`) in a Fund deadlines part of the Upcoming section; the count badge stays on +, its tooltip pointing to Quick view | User review: events need not show in the dropdown as they're in Quick view |
| B25 | Q opens Quick view (key, menu badge, ? help, Ctrl+K entry); the popup title is an `h5` again (the theme whitens only `.modal-header h5`) | User request; header text was dark / washed out on the blue |
| B26 | Owner types sent from the popup and Quick view use `class.polymorphic_name` (base class), not `class.name` | Found in review: a task on an IndividualKyc was saved as owner_type "IndividualKyc" and no list (Quick view, the KYC's tasks) could find it |
| B27 | The app palette's "a popup is open" guard ignores the Quick view panel | User review: T / N / E did nothing while Quick view was open |
| B28 | `Valuation`, `Approval` and `Entity` added to `ATTACHABLE_TYPES`. Entity resolves only to the user's own firm(s) (`QuickCaptureOwner.scope_for`): its policy scope is empty for staff and its `show?` is true for any company. A task/note on the company is named in the message; an event on it is still the firm calendar | User request |

### FAQ

| Question | Answer |
|---|---|
| Why does the shell need its own controller at all? | It builds three blank records with the owner, checks which tabs the user may create, and loads assignee options — the three `new` actions each render a full page/form. |
| What if a page sets no `@bread_crumbs`? | Owner still comes from controller + id; trail is empty. |
| What if `controller_name.classify` is not a model (e.g. `entities/dashboard`)? | Not in the allow-list → "Just for me". |
| Why are the quick tabs not lazy? | Each pane is 3–4 fields; one request is cheaper than three. |

---

## 3. One card per box

### ① Entry points

The keyboard handler, the `+` Quick menu and the palette entries; all three open the same URL in `event_modal`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `t/n/e` handling; Quick menu markup; palette "Add …" items; help rows | Targets from ②; `role` value; `isTyping`/`anyModalOpen` | `GET /quick_capture/new?tab=…&owner_type=&owner_id=&trail[]=` into `event_modal` |

```mermaid
flowchart TD
    K["keydown"] --> A{"Ctrl/Alt/Meta?"}
    A -- "yes" --> X["existing palette<br/>keys only"]
    A -- "no" --> B{"typing or<br/>popup open?"}
    B -- "yes" --> Z["ignore"]
    B -- "no" --> C{"pending g?"}
    C -- "yes" --> G["go-to (g t = Tasks)"]
    C -- "no" --> D{"t / n / e and<br/>not investor?"}
    D -- "yes" --> O["open quick capture<br/>on that tab"]
    D -- "no" --> Q["existing ? / g"]
```

- Build notes: the menu carries `data-quick-capture-task-url` etc.; the controller reads them (fallback `/quick_capture/new?tab=x` with no owner). Opening = set `src` on `turbo-frame#event_modal`.
- Accessibility: menu entries are `<a>` with `aria-keyshortcuts="t"`.

**Worked examples:** H1, H2, H3, H9, E1, E2, E3, E4, E5, E13.

| Question | Answer |
|---|---|
| Does `g t` still open Tasks? | Yes — the pending-`g` branch runs first. |
| Pages without breadcrumbs? | Keys still work, with no owner (Just for me). |
| Uppercase `T` (Shift)? | Treated as `t`; Shift is not a blocking modifier. |

### ② Page-record finder

A helper that turns what the breadcrumb bar already knows into `[{type:, id:, label:}]` — owner first, then trail — with no database access.

| Owns | Reads / receives | Produces |
|---|---|---|
| Path-to-type parsing; allow-list filter; de-duplication | `@owner_type`, `@owner_id`, `controller_name`, `params[:id]`, `@bread_crumbs` | Owner target (or nil) + trail targets (≤ 4) |

- Trail parsing: crumb path matches `\A/([a-z_]+)/(\d+)\z` → `$1.classify`; kept only if in `ATTACHABLE_TYPES`. Label = crumb label.
- Owner label: last crumb label if the last crumb is the page itself, else `"<Type> #id"` (shell replaces with `to_s` once loaded).

**Worked examples:** H4, E6, E7, E8, E9.

| Question | Answer |
|---|---|
| Why not `recognize_path`? | Costlier and raises on unknown paths; the `/plural/id` shape covers record show pages. |
| Can a crafted crumb inject a type? | Crumbs are built server-side; and ④ re-checks every value anyway. |

### ③ Quick Capture window

`QuickCapturesController#new` renders the three tabs inside `events/_modal`; `quick_capture_controller.js` handles the client behaviour.

| Owns | Reads / receives | Produces |
|---|---|---|
| Tab panes, chip, date/length chips, text carry-over, `Ctrl+Enter`, "More options" URLs | `tab`, owner + trail params; ④ resolved records; assignee options | Three forms posting to ⑤ with `quick=1` |

- Shell steps: authorize `:quick_capture, :new?` → resolve owner and trail via ④ (dropping any not found / not openable) → build `Task.new`, `Note.new`, `Event.new` with owner → show a tab only if its policy `new?` passes; if the owner fails for a type, that tab shows with chip cleared and a hint.
- Assignee options: staff of the owner's firm, as the full task form builds them (reuse the form's existing collection helper).
- Defaults: task due none; note `on` today; event start = next half hour, 60 min, `source: "quick_capture"` (added to `Event::SOURCES`).
- "More options": `new_task_path(task: {…}, owner_type:, owner_id:)`, `new_note_path(note: {…})`, `new_event_path(owner…, title:)` — values copied client-side at click time.

```mermaid
flowchart LR
    T1["Task tab<br/>text"] <-->|"switch tab<br/>copies text"| N1["Note tab<br/>text"]
    N1 <-->|"copies text"| E1["Event tab<br/>title (≤100)"]
```

**Worked examples:** H5, H6, H7, H8, E10, E11, E12, X4.

| Question | Answer |
|---|---|
| Rich text? | Task/note text is a plain textarea saved into the ActionText `details` (plain text is valid ActionText); formatting via More options. |
| What if the text exceeds the event's 100 characters on tab switch? | Title is filled with the first 100 characters; the counter shows it. |

### ④ Gatekeeper

Resolves a type + id from the browser into a record the user may open, then leaves "may add" to the existing policies.

| Owns | Reads / receives | Produces |
|---|---|---|
| `QuickCapture::ATTACHABLE_TYPES`; `QuickCapture::Owner.resolve(user, type, id)`; `QuickCapturePolicy`; `NotePolicy#create?` tightening | type, id strings | Record or nil (shell); policy allow/refuse (creates) |

- `resolve`: `ApplicationRecord.model_class_from_param(type, allowed: ATTACHABLE_TYPES)` → `Pundit.policy_scope!(user, klass).find_by(id:)` → `Pundit.policy!(user, record).show?` → record or nil.
- Create actions keep their own owner checks (`TaskPolicy#create?` → `owner_policy.update?`; `NotePolicy#create?` + D10; `EventsController#find_owner` → `authorize owner, :show?`). The shell's check is for display; the create's check is the authority.

| Role | Shell (`new`) | Task create | Note create | Event create |
|---|---|---|---|---|
| Employee with update on fund | ✔ | ✔ | ✔ | ✔ |
| Employee view-only on fund | ✔ (chip shown) | ✖ refused | ✔ | ✔ (EventPolicy: same firm) |
| Company admin | ✔ | ✔ | ✔ | ✔ |
| Other firm's user | owner dropped | ✖ (`parent_in_users_firms?`) | ✖ | ✖ (`find_owner` not found) |
| Investor role | ✖ | n/a | n/a | n/a |

All rows scoped by `entity_id = current_user.entity_id` (or group-company children) through the existing policies.

**Worked examples:** X1, X2, X3, X5, X6, X7, E14.

| Question | Answer |
|---|---|
| Why can a view-only user add a note but not a task? | Existing rules: tasks need update on the owner; notes need firm + (now) "can open". Unchanged except D10. |
| Why `policy_scope` before `show?`? | Root cause 1 of the security review: never a bare `find`. |

### ⑤ Existing save

The three create actions, unchanged apart from honouring `quick=1` in their response.

| Owns | Reads / receives | Produces |
|---|---|---|
| Validations, callbacks, notifications | Form params + `quick=1` | Saved record or errors → ⑥ |

- Tasks: `entity_id`, `for_entity_id`, `user` set as today; owner `User` when personal.
- Notes: owner `User` when personal; `on` from the form.
- Events: personal → `owner` = the user's entity (today's entity-wide calendar rule).
- No transaction changes; each create is one save as today.

**Worked examples:** H1, H2, H3, H10, X8.

| Question | Answer |
|---|---|
| Does `quick=1` skip anything? | No; it only changes the response format. |

### ⑥ Confirmation

`QuickCaptureResponder` (controller concern) answers a `quick=1` create.

| Owns | Reads / receives | Produces |
|---|---|---|
| Message text; View path; error re-render | Saved record or errors; kind (task/note/event) | Turbo stream: `update "user_alert"` (notice + `flash_action` View) — or `replace "quick_capture_<kind>_fields"` with errors, status 422 |

- Success message: `t("quick_capture.saved.<kind>", record: owner_label)` or `…_personal`.
- The `event-modal` controller already closes on `submit-end` success; on 422 the popup stays.
- Policy refusal inside a `quick=1` request renders the same fields-replace with the refusal text (rescue `Pundit::NotAuthorizedError` in the concern for quick requests only).

**Worked examples:** H1, H11, X1, X4.

| Question | Answer |
|---|---|
| Does the page reload? | No — only `user_alert` and the frame change. |

### ⑦ Where it shows

Existing lists filtered by owner, plus the Quick menu counts frame.

| Owns | Reads / receives | Produces |
|---|---|---|
| `QuickCapturesController#counts`; notes index owner filter widened | owner type + id | "View tasks (n open)", "View notes (n)" links; lists |

- Counts: `policy_scope(Task).where(owner:).incomplete.count`, `policy_scope(Note).where(owner:).count` — 2 COUNTs on `index_tasks_on_owner…` / `index_notes_on_owner`.
- Notes index already filters by `owner_type/owner_id` through `Note::OWNER_TYPES` (now derived from D5).

**Worked examples:** H12, H13, E15.

| Question | Answer |
|---|---|
| Activity tab? | Out of scope (proposal). |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace quick_capture {
        class QuickCapture {
            <<module>>
            ATTACHABLE_TYPES
        }
        class Owner {
            <<service>>
            +resolve(user, type, id) ApplicationRecord
        }
        class QuickCapturesController {
            <<controller>>
            +new()
            +counts()
        }
        class QuickCapturePolicy {
            <<policy>>
            +new?()
            +counts?()
        }
        class QuickCaptureHelper {
            <<helper>>
            +quick_capture_targets() Array
        }
        class QuickCaptureResponder {
            <<concern>>
            +quick_capture_request?() bool
            +respond_quick_saved(record, kind)
            +respond_quick_invalid(record, kind)
        }
    }
    namespace existing {
        class TasksController
        class NotesController
        class EventsController
        class NotePolicy {
            +create?()
        }
        class Note {
            OWNER_TYPES
        }
    }
    TasksController ..> QuickCaptureResponder
    NotesController ..> QuickCaptureResponder
    EventsController ..> QuickCaptureResponder
    QuickCapturesController ..> Owner
    Owner ..> QuickCapture
    Note ..> QuickCapture
```

### Data model and schema changes

N/A — no tables or columns change. `tasks`, `notes` and `events` already have polymorphic `owner_type/owner_id` with indexes. Changes to existing models:
- `Note::OWNER_TYPES` becomes `["User"] + QuickCapture::ATTACHABLE_TYPES`.
- `Event::SOURCES` gains `"quick_capture"` (string column, validated inclusion).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ② → ① | `[{type:, id:, label:}]`, owner first | Server-render only; no DB |
| ① → ③ | `GET /quick_capture/new?tab=task|note|event&owner_type=&owner_id=&trail[]=Type:id` into frame `event_modal` | Browser values untrusted |
| ③ → ④ | `QuickCapture::Owner.resolve(user, type, id)` | Returns record or nil, never raises for bad input |
| ③ → ⑤ | `POST /tasks|/notes|/events` with model params + `quick=1` (+ `modal=1` for events) | Same strong params as today |
| ⑤ → ⑥ | `respond_quick_saved(record, kind)` / `respond_quick_invalid(record, kind)` | Only when `quick=1` and turbo-stream format |
| ⑥ → ⑦ | View link = `task_path` / `note_path` / `event_path` (event in `event_modal`) | GET |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Task assigned (`TaskNotifier`) — unchanged | Task saved from Quick Capture | Task creator (when no response) + assignee — existing `Task#send_notification` | Email + bell (existing) | No (internal) | On | `after_commit` once per save; quick save is one save |
| Event invitation / reminder (`EventNotifier`) — unchanged | Event saved | Creator + attendees (quick form has no attendees → creator only); reminder only if set via More options | Email (existing) | No | As today | `EventReminderJob` drops stale reminders (existing) |
| Notes | — | — | — | — | No notification today, none added | — |

- **Investors:** nothing is sent to investors or their advisors — tasks, notes and events here are internal fund-side records; no `CustomNotification` path is touched.
- **Internal:** no new notification; Quick Capture must not add or suppress any.

### Cross-cutting concerns

#### Transactions and queries

N/A — each save is the existing single-record create; no new multi-row writes.

#### Exception handling and monitoring

N/A — no jobs or notifiers added; errors in quick requests render in the popup; unexpected exceptions follow the normal ExceptionNotifier path.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New pack `app/packs/core/quick_capture` (controller, policy, helper, concern, views, service); depends on core tasks/notes/events | `core/notes` pack layout | `package.yml` |
| 2 | Thin controllers | Shell controller authorizes, resolves, renders; logic in `QuickCapture::Owner` service | `EventsController#find_owner` | ③ ④ |
| 3 | Single responsibility | Finder (②), resolver (④), responder (⑥) each one job | — | ② ④ ⑥ |
| 4 | Reuse before you add | Reuses create actions, policies, `event_modal`, `events/_modal`, `event-modal`, `layouts/_alerts`, `flash_action`, `model_class_from_param`, app palette | listed | all; existing-model changes flagged: `Note::OWNER_TYPES`, `NotePolicy#create?`, `Event::SOURCES` |
| 5 | Configuration as data | Not needed — allow-list is a code constant; no per-firm need | — | D5 |
| 6 | Explicit state machines | Not needed — no stored status | — | — |
| 7 | Append-only audit | Not needed — creates only; existing auditing of tasks/notes/events unchanged | — | — |
| 8 | Background work | Not needed — no slow work; emails already async | `TaskNotifier.deliver_later` | ⑤ |
| 9 | Notifications | Existing Noticed notifiers only | `TaskNotifier`, `EventNotifier` | ⑤ |
| 10 | UI | Turbo frame + streams, Stimulus `quick_capture_controller`, no new CSS beyond reuse of events popup classes | `events/new` popup | ③ ⑥ |
| 11 | Queries and data | Lazy counts, indexed owner COUNTs, no N+1 | — | ⑦ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Shipped to all fund-side users; phased: tasks+menu → notes any record → events+palette | — | tasks.md |
| 14 | YAGNI / DRY | No search, no drafts, no new save path | — | D2, D4 |

#### Performance

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Any page's breadcrumb bar (Quick menu) | 0 | +0 vs today | Targets from `@bread_crumbs` | No record loads at render |
| `GET /quick_capture/new` | Owner + ≤ 4 trail records; ≤ 200 assignees | ≤ 15 | Assignees in one query (existing collection) | Each trail record loaded once by id; one policy per record |
| `GET /quick_capture/counts` | 0 (2 numbers) | ≤ 6 | Two COUNTs | — |
| `POST /tasks?quick=1` etc. | 1 | Today's create + ≤ 2 (responder label) | — | — |
| Notes index filtered by fund | n notes | Unchanged from today's investor filter | Unchanged | Unchanged |

- Each row gets a "runs at most N database queries" Cucumber assertion (H14, H15).
- Nothing here gets slower as data grows: counts use the owner indexes; shell load is bounded by trail length.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Shell `authorize :quick_capture`; owner via `policy_scope` + `show?`; creates keep `authorize @task/@note/@event`; D10 in `NotePolicy` | ③ ④ | X1, X2, X5, X6 |
| 2 | Tenant isolation | Owners from `policy_scope`; `entity_id` set from `current_user`; `parent_in_users_firms?` in policies | ④ ⑤ | X2, X6 |
| 3 | Mass assignment | Existing strong params unchanged; `quick` is a plain param, not a model attribute | ⑤ | X8 |
| 4 | No code from data | Type names only through `model_class_from_param(allowed: ATTACHABLE_TYPES)` | ④ | X3 |
| 5 | Injection | No SQL built from params; counts via AR `where(owner:)` | ⑦ | X3 |
| 6 | Background jobs | N/A — no new jobs | — | — |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | View link is an app path built by route helpers; no redirect from params | ⑥ | H1 |
| 10 | Rate limiting and cost | N/A — same cost as existing creates; covered by existing rack-attack | — | — |
| 11 | Audit and logging | Tasks/notes/events keep existing auditing; no PII logged | ⑤ | — |
| 12 | Verification | Brakeman + bundler-audit; `features/security/quick_capture_isolation.feature` (other firm refused, owner allowed, direct POST refused) | — | X2, X5, X6 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | N/A — no fetch/URL from stored values | — | — |
| 16 | Enforce at the endpoint | Hidden tab ≠ protection; create actions refuse by policy (X1, X5) and investor role refused by `QuickCapturePolicy` (X7) | ④ | X1, X5, X7 |
| 17 | Impersonation | Support "login as": creates record the support user as today (`support?` in policies); no tokens issued | ④ | — |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | N/A — no role/credential/export change | — | — |
| 21 | PII and secrets | N/A — no new columns | — | — |
| 22 | Emails that carry access | Existing task/event emails unchanged | ⑤ | — |
| 23 | Front end | Labels set with `textContent`; chip labels from server-escaped ERB; no `innerHTML` with names | ① ③ | E9 |
| 24 | Inbound and switch-on | N/A — nothing inbound, no flag | — | — |

### Worked examples

Shared setup:

| Record | Name | Key data |
|---|---|---|
| Entity | Caphive Demo GP (77) | Fund-side firm |
| Entity | Other GP (78) | Another firm |
| Fund | 383 Alpha AIF I | Entity 77 |
| Fund | 501 Beta Fund | Entity 77; Meera view-only |
| Fund | 600 Gamma | Entity 78 |
| Fund | 700 Delta | Entity 77; Meera has no access |
| Capital call | 412 Q3 2026 Drawdown | Fund 383 |
| Investor | Kotak Mahindra Trustee | Entity 77 |
| User | Meera | Employee, update on 383, view on 501 |
| User | Arjun | Employee, entity 77 |
| User | Priya | Investor role |
| Date | Fri 04/12/2026 10:12 | Frozen clock |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Task via T on a fund | Meera on fund 383 | `T`, text, Tomorrow, Arjun, Ctrl+Enter | Task owner Fund 383, due 05/12/2026, assignee Arjun; toast "Task added to Alpha AIF I · View"; no reload | T on a record page opens the Task tab; Task saved with Tomorrow; Save without reload | quick_capture.feature |
| H2 | Note via N on a fund | Meera on fund 383 | `N`, text, Ctrl+Enter | Note owner Fund 383 | N and E open their tabs; Note on a fund | quick_capture.feature |
| H3 | Event via E | Meera on fund 383 | `E`, "LPAC call", 10/12/2026 15:00, 60 min | Event 15:00–16:00 on fund 383 calendar; popup showed "ends 16:00" | Event length | quick_capture.feature |
| H4 | Capital call page links the call | Meera on CC 412 | `T` | Chip "Capital call · Q3 2026 Drawdown" | Capital call page links to the capital call | quick_capture.feature |
| H5 | Switch to trail record | Meera on CC 412 | change → Fund 383, save task | Task owner Fund 383 | Switching to a breadcrumb record | quick_capture.feature |
| H6 | Text carries across tabs | Typed "Call Meera re LPAC" on Task | Click Note tab | Note text "Call Meera re LPAC" | Wrong key pressed | quick_capture.feature |
| H7 | Next week chip | Meera on fund 383 | `T`, Next week | Due shows 07/12/2026 | Next week chip | quick_capture.feature |
| H8 | More options pre-fills | Text, Tomorrow, Arjun typed | More options | Full Task form: text, 05/12/2026, Arjun, owner Fund 383 | Full task form pre-filled | quick_capture.feature |
| H9 | Quick menu on fund | Fund 383 with 2 open tasks | Open `+` | Add task (T), Add note (N), Add event (E), Quick view; Coming up | Quick menu on a fund page | quick_capture.feature |
| H10 | Clear chip → personal | Meera on fund 383 | `T`, ✕ chip, save | Task owner User Meera; toast "Task added · View" | Clearing the chip | quick_capture.feature |
| H11 | Add note from menu | Meera on fund 383 | `+ › Add note` | Popup on Note tab | Clicking Add note | quick_capture.feature |
| H12 | Fund's notes in Quick view | Note added on 383 | `+ › Quick view`, then Notes → See all (1) | Sidebar lists the note; the notes list filtered by the fund shows it | Notes list filtered by a fund | quick_capture.feature |
| H13 | Palette entry | Meera on fund 383 | Ctrl+K, "add task", Enter | Popup Task tab | Palette entry | quick_capture.feature |
| H14 | Shell query budget | CC 412 page, 3 trail crumbs, 50 staff | Open popup | ≤ 15 queries | — (performance) | quick_capture.feature |
| H15 | Quick view query budget | Fund 383, 12 open + 6 done tasks | Open `+ › Quick view` | ≤ 20 queries until the three sections show | — (performance) | quick_capture.feature |
| H16 | Shortcuts help | Any page | `?` | Lists T, N, E, Ctrl+Enter | Shortcuts help | quick_capture.feature |
| H17 | More options on the Note tab (D11) | Meera on fund 383, N, text typed | More options, then Save | Full note form shows read-only "Linked to: Fund · Alpha AIF I"; saved note is on fund 383 | Notes list filtered by a fund | quick_capture.feature |
| H18 | Quick view: 5 open tasks due soonest | Open tasks due +9, +3, +1, +12, +5, +2, +7 days; 1 done | Open Quick view | Tasks: +1, +2, +3, +5, +7 in that order; "7 open"; "See all (7)" | — (Quick view) | quick_capture.feature |
| H19 | Quick view: next 5 events | Events at −2, +4, +1, +10, +6, +2, +8 days | Open Quick view | Upcoming events: +1, +2, +4, +6, +8; "6 upcoming" (past one left out) | — (Quick view) | quick_capture.feature |
| H20 | Note tags dropdown | A fund note tagged "LPAC, Valuation" | N, type, pick "LPAC" from the Tags ▾, save | Tags box reads "LPAC"; note saved with tags "LPAC" | — (note tags) | quick_capture.feature |
| H21 | Quick view refreshes after a quick add | Quick view open, no tasks | Tasks → + Add, type, Ctrl+Enter | The new task appears in the open sidebar | — (Quick view) | quick_capture.feature |
| H22 | Quick view: fund deadlines | Capital call due in 3 weeks on fund 383 | Open Quick view | "Fund deadlines - next 30 days" lists "Capital call due: Q3 2026 Drawdown", linked | — (Quick view) | quick_capture.feature |
| H23 | Q opens and closes Quick view | Meera on fund 383 | `q`, then `q` again | Quick view opens, then closes | — (Quick view) | quick_capture.feature |
| H24 | Task on an approval | Approval "Board consent for the LPAC"; approvals on | Popup for the approval; type; Add task | Linked to shows the approval's title; task saved on it | — (attachable types) | quick_capture.feature |
| H25 | Task on a valuation | A valuation on fund 383 | Popup for the valuation; type; Add task | Linked to shows the valuation; task saved on it | — (attachable types) | quick_capture.feature |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Typing in a box | Cursor in search box | type `t` | "t" typed; no popup | Typing in a text box does not open the window | quick_capture.feature |
| E2 | Popup already open | Confirmation popup open | `T` | Nothing | Another popup is open | quick_capture.feature |
| E3 | `g t` still navigates | Fund page | `g` then `t` | Goes to Tasks list; no popup | — (regression) | quick_capture.feature |
| E4 | Rich-text editor focused | Cursor in a Trix editor | `n` | Letter typed | Typing in a text box does not open the window | quick_capture.feature |
| E5 | Ctrl+T | Any page | Ctrl+T | Page does nothing (browser's own tab) — assert no popup | — (D1) | quick_capture.feature |
| E6 | List page | `/investors` | `T`; open `+` | Linked to "Just for me"; no Quick view entry | Quick menu on a list page | quick_capture.feature |
| E7 | Non-attachable page record | A fund formula page under fund 383 | `T` | Chip "Just for me"; change lists Fund 383 | Record type not attachable | quick_capture.feature |
| E8 | Edit page | `/funds/383/edit` | `T` | Chip Fund 383 | Capital call page links to the capital call | quick_capture.feature |
| E9 | Name with markup | Investor named `<b>Kotak</b>` | `T` on its page | Chip shows literal text | — (security 23) | quick_capture.feature |
| E10 | Title over 100 chars | Task text 140 chars | Switch to Event tab | Title = first 100 chars | Wrong key pressed | quick_capture.feature |
| E11 | Esc discards | Text typed | Esc, then `T` | Popup empty; nothing saved | Escape | quick_capture.feature |
| E12 | Double Ctrl+Enter | Valid task | Ctrl+Enter twice fast | One task saved (submit button disabled while submitting) | Save without reload | quick_capture.feature |
| E13 | Investor role | Priya logged in | `T` / look for `+` | Nothing opens; no Quick menu | Investor users have no shortcut | quick_capture.feature |
| E14 | Trail record not openable | Meera on CC 412 | Popup URL edited to add `trail[]=Fund:600` (other firm) | Fund 600 not in change list | Tampered record type or id | quick_capture.feature |
| E15 | Note with existing Investor owner | Kotak note list | `/notes?owner_type=Investor&owner_id=…` | Unchanged behaviour | Notes list filtered by a fund | quick_capture.feature |
| E16 | Due Today chip on a Friday | 04/12/2026 | Today | Due 04/12/2026, not delayed | Task saved with Tomorrow | quick_capture.feature |
| E17 | Quick view of an empty record | Fund with no tasks, notes or events | Open Quick view | "No open tasks. Press T to add one.", "No notes yet. Press N to add one.", "Nothing coming up. Press E to add an event." | — (Quick view) | quick_capture.feature |
| E18 | Esc closes Quick view | Quick view open, focus on the page | Esc | Sidebar closes (a popup open over it closes first) | — (Quick view) | quick_capture.feature |
| E19 | Q on a list page | `/funds` | `q` | Nothing opens (no record) | — (Quick view) | quick_capture.feature |
| E20 | A subclass record (Individual KYC) | KYC 233 is an IndividualKyc | `t`, save; open Quick view | Task stored as owner `InvestorKyc:233`; listed in Quick view | — (STI) | quick_capture.feature |
| E21 | Keys with Quick view open | Quick view open on fund 383 | `n`, type, Ctrl+Enter | Note saved; it appears in the open sidebar | — (Quick view) | quick_capture.feature |
| E22 | Task on my company | Meera on Caphive Demo GP's page | `t`, type, Ctrl+Enter | Linked to the company; task saved on Entity 77 | — (attachable types) | quick_capture.feature |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | View-only fund task | Meera on fund 501 | `T`, text, save | Popup stays; "You can view Beta Fund but can't add tasks to it. Clear the link to save it just for you."; nothing saved; no one alerted | View-only record | quick_capture.feature |
| X2 | Other firm's record by direct POST | Meera | POST `/tasks?quick=1` owner Fund 600 | Refused; nothing saved | Tampered record type or id | security/quick_capture_isolation.feature |
| X3 | Non-allow-listed type | Meera | GET `/quick_capture/new?owner_type=User&owner_id=1` / `owner_type=Kernel` | Owner dropped → Just for me / 404 for notes list | Tampered record type or id | security/quick_capture_isolation.feature |
| X4 | Empty task text | Popup | Ctrl+Enter empty | "Please type the task."; popup stays | Empty task text | quick_capture.feature |
| X5 | Note on unopenable record by direct POST | Meera without access to fund 700 (same firm, no rights) | POST `/notes?quick=1` owner Fund 700 | Refused (D10) | Tampered record type or id | security/quick_capture_isolation.feature |
| X6 | Event on other firm's record by direct POST | Meera | POST `/events?quick=1` owner Fund 600 | Not found; nothing saved | Tampered record type or id | security/quick_capture_isolation.feature |
| X7 | Investor opens shell URL directly | Priya | GET `/quick_capture/new` | Access denied | Investor users have no shortcut | security/quick_capture_isolation.feature |
| X8 | End before start | Event tab | End 14:00 < start 15:00 (via More options-equivalent manual times) | Existing "end before start" message; popup stays | End before start | quick_capture.feature |
| X9 | Quick view of another firm's record | Meera | Open the Quick view address for fund 600 | "This record can't be shown here."; its name not shown | — (Quick view) | security/quick_capture_isolation.feature |
| X10 | Another firm's company | Meera | Popup address for Entity 78 | Linked to "Just for me" (companies are linkable only as your own firm) | — (attachable types) | security/quick_capture_isolation.feature |

### Testing

- Cucumber only, every When drives the browser. New: `features/quick_capture/quick_capture.feature` (H*, E*, X1, X4, X8), `features/security/quick_capture_isolation.feature` (X2, X3, X5–X7, direct requests). Reuse fund / user / login steps; new steps in `features/step_definitions/quick_capture_steps.rb` (grep for clashes first).
- Traceability: each scenario has a `# H1 — …` / `# E3 — Edge case: …` comment; code comments name the IDs of the paths they implement.

### Risks and open questions

- **`t/n/e` collides with a page's own single-key shortcut** → grep found none outside the palette; the guard order keeps `g`-sequences first.
- **Breadcrumb rule picks the wrong record on unusual pages** (e.g. `@owner_type` set for another purpose) → E7/E8 cover the rule; non-attachable types fall back to "Just for me".
- **`event_modal` naming** now also hosts Quick Capture → noted in D3; rename is a later clean-up.
- **D10 tightens `NotePolicy#create?`** → existing notes UI only creates on Investor / Deal investor the user can see; run the notes features to confirm no regression.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| — | None | — | — |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| qa-checklist | staging_in | Run `qa-checklist.md` and record the sign-off | Manual pass over the popup, Quick view and the + menu | Every row Pass, or each Fail has a defect link |

No flags, migrations, data or rake tasks: Quick Capture is on for all fund-side users when deployed. File: `post_deploy_steps/quick-capture-notes-tasks-events.md`.

### FAQ

| Question | Answer |
|---|---|
| Can we add a record type later? | Add it to `QuickCapture::ATTACHABLE_TYPES`; its policy's `show?`/`update?` already govern it. |
| Why are tasks on view-only records refused but notes allowed? | Existing policies differ (task needs update on owner); unchanged by design. |
| Does this touch the large tables? | No — tasks/notes/events are small; no `account_entries` access. |
