# KPI Report Status Fix — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Explain the design with mermaid diagrams and tables. Do NOT paste Ruby/JS
> class bodies, migrations, route blocks or policy code.

---

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

Two fixes: (1) corrects `resolve_status_transition` so fund-uploaded reports move to "Submitted" when files are present, with a forward-only guard against regression; (2) corrects `reopen_for_portco!` to set "Link Sent" directly instead of relying on the intermediate `draft_saved` being overwritten. No new models, tables, or services.

### The idea in one picture

```mermaid
flowchart LR
    S["① Save action<br/>user clicks Save on a KPI report"]
    R["② Resolve status<br/>decides the correct status"]
    G["③ Guard<br/>is this a forward move?"]
    U["④ Update<br/>write status to DB"]
    RE["⑤ Reopen<br/>FM rejects portco submission"]
    S -- "submit_action + report state" --> R
    R -- "proposed status" --> G
    G -- "yes: forward or same" --> U
    G -- "no: would regress" --> NOOP["no status change"]
    RE -- "set link_sent directly" --> U
```

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Status | Lifecycle stage of a KPI report | "shell_created", "submitted", "reviewed" | `kpi_reports.status` |
| Fund workflow | FM creates and uploads directly — no portco involvement | `enable_portco_upload = false` | `kpi_reports.enable_portco_upload` |
| Portco workflow | Fund creates shell, portco uploads via magic link | `enable_portco_upload = true` | `kpi_reports.enable_portco_upload` |
| Status ordinal | Numeric position in lifecycle — used for forward-only guard | shell_created=0, link_sent=1, draft_saved=2, submitted=3, reviewed=4 | Not stored — derived from enum order |
| kpi_files | Excel documents attached to the report | Income_Statement.xlsx, Cash_Flow.xlsx | `documents` table (tag: "kpi_file") |

### Walkthrough: one example, start to finish

**Setup:** FM1 is logged in. Bauraa Technologies has KPI mappings. No existing report for Q1 2026.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | FM clicks "New Kpi Report" | Report created for Bauraa, Q1 2026 | `KpiReportsController#create` saves report with default status | Status: **Shell Created** |
| 2 | FM clicks Edit, uploads Income_Statement.xlsx, clicks Save | Report saved with file attached | Save action (①) calls resolve status (②). Fund workflow + files present → proposed status = "submitted". Guard (③) checks: shell_created → submitted is forward ✓. Update (④) writes "submitted" | Status: **Submitted** |
| 3 | FM goes back to Edit, changes date to 03/31/2026, clicks Save (no file changes) | Metadata updated | Resolve status (②): fund workflow + files still present → proposed "submitted". Guard (③): submitted → submitted is same ✓. No status change needed | Status: **Submitted** (unchanged) |
| 4 | FM clicks "Close report" | All KPIs approved | `KpiReportClose` service sets status directly to "reviewed" (bypasses resolve_status_transition) | Status: **Reviewed** |

**What to notice:**
- Step 2: "Submitted" replaces the old "Draft Saved" for fund uploads with files
- Step 3: Re-save does not regress status — the guard prevents it
- Step 4: Close report bypasses the resolve method entirely — this is existing behaviour, unchanged

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Fund uploads = submitted | For fund workflow, having files means the report is submitted | [②](#②-resolve-status) |
| 2 | Forward-only guard | Status can only stay the same or advance — never regress on a save | [③](#③-guard) |
| 3 | No change for portco flow | The portco workflow's draft_saved → submitted (via "Submit Report" button) is unaffected | [②](#②-resolve-status) |

**FAQ**

| Question | Answer |
|---|---|
| Does this affect the `mark_reviewed` or `reopen` actions? | No — those set status directly via `update!` / `update_columns`, bypassing `resolve_status_transition` |
| What if a fund report has files removed and is re-saved? | If files are still present → "submitted". If all files removed → the guard prevents regression from "submitted" back to "shell_created" (status stays) |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    S["① KpiReportsController#update<br/><i>handles the save action</i>"]:::reuse
    R["② resolve_status_transition<br/><i>decides proposed status</i>"]:::mod
    G["③ forward-only guard<br/><i>compares ordinals</i>"]:::mod
    U["④ @kpi_report.update!<br/><i>persists to DB</i>"]:::reuse
    S -- "submit_action, @kpi_report" --> R
    R -- "{ status: 'submitted' }" --> G
    G -- "merge into update params" --> U
```

Colour = footprint: **amber** modified, **grey** reused unchanged.

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Save action | `KpiReportsController#update` | Handles form save, calls resolve_status_transition | On every report save | Whether to proceed with save | Reused unchanged |
| ② | Resolve status | `resolve_status_transition` private method | Determines the correct target status based on workflow type, files, and submit_action | Called from #update | shell_created, draft_saved, or submitted | [card ② →](#②-resolve-status) |
| ③ | Guard | Inline ordinal comparison in resolve method | Ensures proposed status is same or higher ordinal than current | Inside resolve_status_transition | Allow or block the status change | [card ③ →](#③-guard) |
| ④ | Persist | `@kpi_report.update!` in #update | Writes status (among other attrs) to DB | After resolve returns | N/A | Reused unchanged |
| ⑤ | Reopen | `KpiReport#reopen_for_portco!` | Resets status to link_sent, clears markers, re-notifies portco | FM clicks "Reopen" button | link_sent (was draft_saved) | [card ⑤ →](#⑤-reopen) |
| ⑥ | Auto-review FM flow | `auto_review_fm_flow_report` in KpisController, `auto_review_fm_flow_reports` in KpiApproveAllJob | Auto-sets status to reviewed when all KPIs are approved in FM flow | After approve (individual or bulk) | reviewed if no pending KPIs remain and `enable_portco_upload == false` | Close Report button hidden for FM flow |
| ⑨ | View Including Staged guard | `show.html.erb` conditional on `Kpi.unapproved.exists?` | Disables the "View Including Staged" button when no unapproved KPIs exist | On KPI report show page render | Active (green) or disabled (grey) button | [card ⑨ →](#⑨-view-including-staged-guard) |

### One run, end to end

```mermaid
sequenceDiagram
    actor FM as Fund Manager
    participant C as KpiReportsController#update
    participant R as resolve_status_transition
    participant DB as Database

    FM->>C: Save report (with files)
    C->>R: resolve_status_transition(submit_action)
    Note over R: submit_action != 'final'
    Note over R: Fund workflow? Yes (enable_portco_upload=false)
    Note over R: Has kpi_files? Yes
    R-->>C: { status: 'submitted' }
    Note over C: Current status ordinal (0) <= proposed ordinal (3) ✓
    C->>DB: @kpi_report.update!(status: 'submitted', ...)
    C-->>FM: Redirect to edit page with success notice
```

### Lifecycles

The status lifecycle is unchanged — the same five states, same transitions. Only the **trigger** for shell_created → submitted changes for fund workflow.

```mermaid
stateDiagram-v2
    [*] --> shell_created: report created
    shell_created --> link_sent: notification sent (portco flow only)
    shell_created --> submitted: fund saves with files (NEW — Phase 1)
    link_sent --> draft_saved: portco saves (unchanged)
    shell_created --> draft_saved: portco saves (unchanged)
    draft_saved --> submitted: portco clicks Submit (unchanged)
    submitted --> reviewed: fund clicks Close Report
    submitted --> draft_saved: import fails (unchanged)
    submitted --> link_sent: fund reopens (CHANGED — Phase 2, was draft_saved)
    reviewed --> link_sent: fund reopens (CHANGED — Phase 2, was draft_saved)
```

### What users see

The status badge already renders correctly for all five statuses. The only user-visible changes are **which status value** appears after a fund save, and the **reopen confirmation dialog text**.

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| KPI Report show page — Status badge | "Shell Created" or "Draft Saved" after fund upload | "Submitted" after fund upload with files | Fund managers |
| KPI Reports index — Status column | Same | Same | Fund managers |
| KPI Report show page — Reopen confirmation dialog | "This puts the report back to Draft Saved and emails the portfolio company a fresh upload link. Proceed?" | "A notification will be shared to the portco asking them to reupload files and the status will change to Link Sent. Proceed?" | Fund managers |
| KPI Report show page — View Including Staged button | Always green (active) when status is "submitted" | Green when staged KPIs exist; grey and disabled with tooltip when none exist | Fund managers |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Check `kpi_files.any?` to decide "submitted" for fund flow | Files = data uploaded = submitted; no files = still a shell |
| D2 | Ordinal comparison for forward-only guard | Simple numeric comparison; enum order already matches lifecycle |
| D3 | Leave portco flow's draft_saved transition unchanged | Portco flow needs a separate "Submit Report" gate — changing it is Phase 2 |

#### D1. Fund upload with files → submitted

- **Problem:** When a fund manager uploads Excel and saves, should the status be "Draft Saved" or "Submitted"? There is no separate "Submit" button for fund users.
- **Decision:** Set status to "submitted" when `enable_portco_upload == false` AND `@kpi_report.kpi_files.any?` (after documents are created/attached)
- **Why:**
  - For fund workflow, uploading IS submitting — there is no portco handoff to gate on
  - Product spec explicitly says fund upload → submitted
  - The import job runs regardless of status, so "submitted" is the accurate state
- **Not chosen:** Keep "draft_saved" for fund uploads — because it's misleading; fund uploads are never drafts
- **Where:** `KpiReportsController#resolve_status_transition`

#### D2. Forward-only ordinal guard

- **Problem:** Re-saving a "Submitted" report should not regress it to "Draft Saved" or "Shell Created"
- **Decision:** Compare the proposed status ordinal against the current status ordinal. Only apply the change if proposed >= current. The enum's declaration order provides the ordinal: shell_created=0, link_sent=1, draft_saved=2, submitted=3, reviewed=4
- **Why:**
  - Simple and reliable — no special-case logic per status pair
  - The existing enum order already matches the lifecycle progression
  - Explicit reset actions (reopen, failed import) bypass this method entirely, so they are unaffected
- **Not chosen:** Add per-status guard clauses (e.g. `unless status_submitted?`) — because it's fragile and doesn't scale
- **Where:** `KpiReportsController#resolve_status_transition`

#### D3. Portco flow unchanged in Phase 1

- **Problem:** The portco workflow also has status issues (per product PDF), but the exact flow needs product confirmation
- **Decision:** Do not change `draft_saved` transition for portco workflow. Only change fund workflow.
- **Why:**
  - Portco flow has a separate submit gate ("Submit Report" button) that needs careful handling
  - Product needs to confirm the reopen/reject target status
  - Keeping changes small reduces risk
- **Not chosen:** Fix both flows at once — because portco flow is not yet confirmed
- **Where:** `KpiReportsController#resolve_status_transition` — the portco branch remains as-is

**FAQ**

| Question | Answer |
|---|---|
| Why not use a state machine gem? | Overkill for this. The enum + ordinal guard is simpler and matches the existing pattern |
| What about the `create` action — does it need changes? | No — `create` doesn't call `resolve_status_transition`. Reports are created with the default "shell_created" status, which is correct |

---

## 3. One card per box

### ② Resolve status

The private method `resolve_status_transition` in `KpiReportsController` that decides what status a report should have after a save.

| Owns | Reads / receives | Produces |
|---|---|---|
| Status decision logic | `submit_action` param, `@kpi_report.enable_portco_upload`, `@kpi_report.kpi_files`, `@kpi_report.status` | Hash with `{ status: ..., submitted_at: ... }` or `{}` |

**Current logic (to be modified):**

| Condition | Current result | New result |
|---|---|---|
| `submit_action == 'final'` | `{ status: 'submitted', submitted_at: Time.current }` | Unchanged |
| `status == shell_created or link_sent` | `{ status: 'draft_saved' }` | See new logic below |
| Otherwise | `{}` (no change) | Unchanged |

**New logic:**

| Condition | Result |
|---|---|
| `submit_action == 'final'` (portco submit) | `{ status: 'submitted', submitted_at: Time.current }` |
| Fund workflow (`!enable_portco_upload`) AND has kpi_files | `{ status: 'submitted' }` |
| Fund workflow AND no kpi_files | `{}` (no change — stays shell_created) |
| Portco workflow AND status is shell_created or link_sent | `{ status: 'draft_saved' }` (unchanged from current) |
| Otherwise | `{}` (no change) |

**Forward-only guard:** After computing the proposed status, compare ordinals. If the proposed status ordinal is less than the current status ordinal, return `{}` instead.

**Worked examples:** H1, H2, H3, E1, E2

**FAQ**

| Question | Answer |
|---|---|
| When is `submit_action == 'final'`? | Only when the portco clicks "Submit Report" — the form sends a hidden field `submit_action=final` |
| Does the fund workflow ever use `submit_action == 'final'`? | No — fund forms don't have the Submit Report button, so this branch is never reached for fund reports |

### ③ Guard

The forward-only ordinal comparison embedded in `resolve_status_transition`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Ordinal comparison logic | Current status, proposed status | Allow or suppress the status change |

**Status ordinals** (derived from enum declaration order):

| Status | Ordinal |
|---|---|
| shell_created | 0 |
| link_sent | 1 |
| draft_saved | 2 |
| submitted | 3 |
| reviewed | 4 |

The guard uses the enum's `statuses` hash (which preserves declaration order) to get ordinal positions. If `proposed_ordinal < current_ordinal`, the status change is suppressed.

**Exception:** `submit_action == 'final'` bypasses the guard — a portco submitting should always set "submitted" regardless of current status (this is the existing behaviour and is correct).

**Worked examples:** E1, E2

**FAQ**

| Question | Answer |
|---|---|
| Can a portco's draft_saved → submitted be blocked by the guard? | No — submitted (3) > draft_saved (2), so it's always a forward move |
| What about reopen (submitted → draft_saved)? | Reopen uses `update_columns` directly, bypassing resolve_status_transition entirely |

### ⑤ Reopen

The `reopen_for_portco!` method on `KpiReport` model — resets a submitted/reviewed report so the portco can re-upload.

| Owns | Reads / receives | Produces |
|---|---|---|
| Reopen status reset logic | `@kpi_report.status` (must be submitted or reviewed) | Sets status to `link_sent`, clears submission markers, re-sends notification |

**Current behaviour:** Sets status to `draft_saved` via `update_columns`, then calls `SendPortcoNotification` which overwrites it to `link_sent`. The intermediate `draft_saved` is never visible to users but is semantically wrong.

**New behaviour:** Set status directly to `link_sent` in `update_columns` — making the intent explicit and removing the reliance on `SendPortcoNotification` to fix it.

**Change location:** `KpiReport#reopen_for_portco!` at `app/packs/startups/kpis/models/kpi_report.rb` line ~148 — change `status: 'draft_saved'` to `status: 'link_sent'`.

**Note:** `SendPortcoNotification#enable_self_reporting` has a guard: `unless model.status_submitted? || model.status_reviewed?`. Since we now set `link_sent` before calling it, the guard passes and it sets `link_sent` again (idempotent). No conflict.

**Worked examples:** H4, E4

**FAQ**

| Question | Answer |
|---|---|
| What about `reopen_after_failed_import!`? | That sets `draft_saved` — this is correct because a failed import means the portco needs to fix and re-submit, not start over. The portco is not re-notified. |
| Does the journey undo still work? | Yes — `journey_undo` wraps the `update_columns` call. Changing the status value inside the block doesn't affect the undo mechanism. |

---

## 4. Reference

### Class diagram

No new classes. One modified private method and five notifier call-site fixes:

```mermaid
classDiagram
    namespace KpiReports {
        class KpiReportsController {
            <<Controller>>
            +update()
            -resolve_status_transition(submit_action) Hash
        }
        class KpiReportRejectionNotifier {
            <<Notifier>>
        }
        class KpiReportNotifier {
            <<Notifier>>
        }
    }
    namespace Services {
        class SendPortcoNotification {
            <<Operation>>
            +notify_users()
        }
        class KpiReportCreateShell {
            <<Operation>>
            +notify_users()
        }
    }
    namespace Jobs {
        class GeneratePeriodicKpiReportsJob {
            <<Job>>
            +send_notification()
        }
    }
```

### Data model and schema changes

N/A — no schema changes. The existing `kpi_reports.status` column (string, default "shell_created") and enum definition are unchanged.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① update → ② resolve_status_transition | Passes `submit_action` string; receives Hash to merge into update params | Controller → private method |
| ② resolve_status_transition → ③ guard | Compares proposed vs current ordinal | Internal to method |

### Cross-cutting concerns

#### Transactions and queries

- **New query:** `@kpi_report.kpi_files.any?` — checks if the report has attached Excel documents. This is a simple `EXISTS` subquery on the `documents` table, indexed by `documentable_type` + `documentable_id`. Runs once per save, not in a loop. Negligible cost.
- No new transactions. The existing `update!` call remains the single write.

#### Exception handling and monitoring

N/A — no new failure modes. The status assignment is a simple attribute set.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Change stays within `startups/kpis` pack | Existing controller | `kpi_reports_controller.rb` |
| 2 | Thin controllers | Status logic stays in the existing private method (not moved to a service) | `resolve_status_transition` | Same method, modified |
| 3 | Single responsibility | The resolve method handles all status decisions for saves | Existing pattern | Same |
| 4 | Reuse before you add | Reuses existing enum ordinals — no new column, gem, or service | ActiveRecord enum | `KpiReport.statuses` |
| 5 | Configuration as data | N/A — no configuration | — | — |
| 6 | Explicit state machines | Ordinal guard makes forward-only implicit in the resolve method | — | `resolve_status_transition` |
| 7 | Append-only audit | N/A — status changes are already tracked by PaperTrail on the model | Existing PaperTrail | `kpi_reports` |
| 8 | Background work | N/A — no new jobs | — | — |
| 9 | Notifications | Five portco-targeted notifier call sites now pass `investor_id` for correct folio resolution; three fund-side notification paths now respect `managed_by` cascade | Cards ⑦, ⑧ | H5, H6, H7, H8, E5 |
| 10 | UI | N/A — no UI changes | — | — |
| 11 | Queries and data | One `kpi_files.any?` EXISTS query per save | — | `resolve_status_transition` |
| 12 | AI | N/A — no AI involvement | — | — |
| 13 | Rollout | No feature flag needed — this is a bug fix | — | — |
| 14 | YAGNI / DRY | Minimal change: one method modified, no new abstractions | — | — |

#### Performance

No performance impact. One additional `EXISTS` query per save (sub-millisecond on indexed column).

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| KPI Report update action | 1 report | ≤ existing + 1 (kpi_files.any?) | N/A — single record | N/A |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Unchanged — `authorize @kpi_report` already in update action | Controller | Existing |
| 2 | Tenant isolation | Unchanged — report loaded via `set_kpi_report` with entity scope | Controller | Existing |
| 3 | Mass assignment | Unchanged — status set programmatically, not from params | Controller | Existing |
| 4 | No code from data | N/A — no eval or dynamic code | — | — |
| 5 | Injection | N/A — no user input in status value | — | — |
| 6 | Background jobs | N/A — no new jobs | — | — |
| 7 | Files and documents | N/A — file handling unchanged | — | — |
| 8 | AI / LLM | N/A | — | — |
| 9 | Webhooks, tokens, links | N/A | — | — |
| 10 | Rate limiting and cost | N/A | — | — |
| 11 | Audit and logging | Unchanged — PaperTrail tracks status changes | Model | Existing |
| 12 | Verification | Rubocop + Brakeman clean | CI | Existing |
| 13 | Stored paths and merge fields | N/A | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint, not the button | Status set server-side in controller, not from client param | Controller | H1-H3 |
| 17 | Impersonation | N/A — no impersonation paths affected | — | — |
| 18 | Second person on money | N/A | — | — |
| 19 | Verification flags | N/A | — | — |
| 20 | Security events | N/A — status change is not a security event | — | — |
| 21 | PII and secrets | N/A | — | — |
| 22 | Emails that carry access | N/A | — | — |
| 23 | Front end | N/A — no front-end changes | — | — |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Growth Fund | Investment Fund entity |
| Portfolio Company | Bauraa Technologies | Has 12 KPI mappings |
| KPI Report | Report #3489 | Bauraa, Q1 2026, enable_portco_upload=false |
| Excel file | Income_Statement.xlsx | 4 quarters of data |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Fund upload with files → submitted | Report is shell_created, fund workflow, 1 Excel file attached | FM saves the report | Status becomes "submitted" | Fund upload with files sets submitted | `features/startups/kpi_report_status.feature` |
| H2 | Fund save without files → stays shell_created | Report is shell_created, fund workflow, no files | FM saves the report (metadata only) | Status stays "shell_created" | Fund save without files stays shell_created | `features/startups/kpi_report_status.feature` |
| H3 | Close report → reviewed | Report is submitted, fund workflow | FM clicks "Close report" | Status becomes "reviewed" | Close report sets reviewed | `features/startups/kpi_report_status.feature` |
| H4 | Reopen submitted portco report → link_sent | Report is submitted, portco workflow | FM clicks "Reopen" | Status becomes "link_sent", portco re-notified | Reopen portco report sets link_sent | `features/startups/kpi_report_status.feature` |
| H5 | Rejection email uses correct folio | Portco user has `email_enabled=true` on their `InvestorAccess` for the portfolio company | FM rejects KPIs | `notification_investor` resolves to the portfolio company, `email_enabled` reads the correct folio → email sent | Rejection email sent with investor_id | Manual — verify email arrives on staging |
| H6 | KPI reminder email uses correct folio | Portco user has `email_enabled=true` for the portfolio company | FM sends upload request | `notification_investor` resolves to the portfolio company via `investor_id` → email sent with correct folio check | Reminder email sent with investor_id | Manual — verify email arrives on staging |
| H7 | Submission email goes to managed_by only | Bauraa has managed_by=FM2, FM1+FM3 also tagged Kpi | Portco submits KPIs | `fund_kpi_recipients` returns [FM2] only → FM2 gets submission email, FM1+FM3 do not | Only manager notified | Manual — verify on staging |
| H8 | Submission email falls back to Kpi-tagged | Bauraa has no managed_by set, FM1+FM3 tagged Kpi | Portco submits KPIs | `fund_kpi_recipients` returns [FM1, FM3] → both get submission email | Tagged employees notified | Manual — verify on staging |
| H9 | View Including Staged active when staged KPIs exist | Report is submitted, 5 unapproved KPIs exist | FM views report show page | Button renders as green `btn-outline-success`, links to grid view | Active button visible | Manual — verify on staging |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Re-save submitted report → no regression | Report is submitted, fund workflow | FM edits metadata and saves again | Status stays "submitted" | Re-save submitted does not regress | `features/startups/kpi_report_status.feature` |
| E2 | Re-save shell_created with no files → stays | Report is shell_created, fund workflow, no files | FM edits date and saves | Status stays "shell_created" | Re-save shell without files stays | `features/startups/kpi_report_status.feature` |
| E3 | Portco draft_saved → submitted unchanged | Report is draft_saved, portco workflow | Portco clicks "Submit Report" | Status becomes "submitted" (existing behaviour preserved) | Portco submit still works | `features/startups/kpi_report_status.feature` |
| E4 | Reopen reviewed portco report → link_sent | Report is reviewed, portco workflow | FM clicks "Reopen" | Status becomes "link_sent", portco re-notified | Reopen reviewed portco report sets link_sent | `features/startups/kpi_report_status.feature` |
| E5 | Managed_by user is inactive | Bauraa has managed_by=FM2, but FM2 is deactivated | Portco submits KPIs | `fund_kpi_recipients` skips FM2 (not active), falls back to Kpi-tagged employees | Tagged employees notified, inactive manager skipped | Manual — verify on staging |
| E6 | View Including Staged greyed out when no staged KPIs | Report is submitted, all KPIs already approved (0 unapproved) | FM views report show page | Button renders as grey `btn-outline-secondary disabled` with tooltip "No staged KPIs to review" | Disabled button visible | Manual — verify on staging |

#### Error Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Workbook has blocking errors | Report is shell_created, fund workflow, file has bad headers | FM saves the report | Save is rejected with validation error, status stays "shell_created" | Blocking workbook errors prevent save | `features/startups/kpi_report_status.feature` |

### Testing

Cucumber only. All scenarios in one feature file: `features/startups/kpi_report_status.feature`. Reuses existing step definitions for KPI report creation, file upload, and status checking. May need a new step like `Then the kpi report status should be "submitted"` if one doesn't already exist.

### Risks and open questions

- [Risk] `kpi_files.any?` called before documents are created on the New page → Mitigation: The `create` action doesn't call `resolve_status_transition` — it uses the default "shell_created". The check only runs in `update`, where documents already exist.
- [Risk] Portco workflow accidentally affected → Mitigation: The fund-specific branch explicitly checks `!enable_portco_upload`. Portco flow's `draft_saved` branch is guarded by `enable_portco_upload` being true (implicitly, since it's the else case).

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Should portco reopen target shell_created or link_sent? | link_sent (since notification is re-sent in the same action) | Deferred to Phase 2 |
| 2 | Should fund re-save with all files removed regress to shell_created? | No — once submitted, stay submitted. FM can delete the report if they want to start over | Resolved |

### ⑦ Notification investor_id pass-through

All KPI notifiers that deliver to **portco users** (cross-entity recipients) must pass `investor_id` in `.with()` params so `NotificationExtensions#notification_investor` can resolve the portfolio company's `Investor` record and look up the correct `InvestorAccess` folio.

| Owns | Reads / receives | Produces |
|---|---|---|
| Correct folio resolution for portco-targeted notifications | `KpiReport#portfolio_company_id` (which IS an Investor ID) | `investor_id` param in notifier `.with()` call |

**Why this is needed:**

`KpiReport` has `belongs_to :portfolio_company, class_name: "Investor"` but no `.investor` method. The `notification_investor` fallback chain (line 26-46 in `config/initializers/noticed.rb`) tries:
1. `params[:investor_id]` — explicit param ← **this is what we pass**
2. `model.investor` — `KpiReport` has no such method → `nil`
3. `model.owner` → returns an `Entity`, not an `Investor` → `nil`

Without `investor_id`, the resolution returns `nil`. Then `folio_channel_enabled?` falls to the `else` branch (line 63): `model.entity.investor_accesses.where(user_id: recipient.id).exists?(email_enabled: true)` — a broad check across **all** folios in the fund. This has two problems:
- It may send email based on a **different** folio's setting (wrong investor's opt-in)
- `named_contact_on_folio?` returns `false`, so an explicit opt-out on the correct folio is ignored

**Affected notifiers (portco-targeted):**

| Notifier | Call sites | Recipients | Fix |
|---|---|---|---|
| `KpiReportRejectionNotifier` | `kpi_reports_controller.rb` reject action, `kpis_controller.rb` reject-all | Portco users | Add `investor_id: portfolio_company_id` |
| `KpiReportNotifier` | `send_portco_notification.rb`, `kpi_report_create_shell.rb`, `generate_periodic_kpi_reports_job.rb` | Portco users | Add `investor_id: portfolio_company_id` |

**Not affected (fund-targeted):**

| Notifier | Recipients | Why no fix needed |
|---|---|---|
| `KpiReportSubmittedNotifier` | Fund employees | `model.entity_id == recipient.entity_id` is true → email always enabled |
| `KpiReportImportFailedNotifier` | Fund employees | Same — same-entity check passes |
| `KpiReportCompletedNotifier` | Fund employees/stakeholders | Same — same-entity check passes |

**Worked examples:** H5, H6

### ⑧ Fund-side managed_by recipient cascade

Fund-side KPI notifications ("portco submitted", "import failed") must respect the `Investor#managed_by` dropdown on the portfolio company form before falling back to Kpi-tagged employees.

| Owns | Reads / receives | Produces |
|---|---|---|
| Fund-side recipient resolution for KPI notifications | `portfolio_company.managed_by` (a User), `entity.employees.with_tag('Kpi')` | Recipient list for the notification |

**Why this is needed:**

The "Managed by" dropdown on the Portfolio Company form (New Stakeholder page) sets `Investor#managed_by_user_id` — the relationship manager for that portco. The form help text says: *"Gets KPI reminders and completion emails for this company. Leave empty to use the KPI Journey template / employees tagged Kpi."*

The journey system already respects this via `workflow_override_owners` → `WorkflowAutoReminderJob.owners_for`. But three fund-side notification paths skip straight to `entity.employees.with_tag('Kpi')`:

| Method | Location | Bug |
|---|---|---|
| `notify_fund_of_submission!` | `kpi_report.rb` | Ignores managed_by |
| `reopen_after_failed_import!` | `kpi_report.rb` | Ignores managed_by |
| `notify_fund_on_submission` | `kpi_reports_controller.rb` | Ignores managed_by |

**Fix:** New shared method `KpiReport#fund_kpi_recipients` that follows the same cascade:

| Priority | Source | When used |
|---|---|---|
| 1 | `portfolio_company.managed_by` | If set and active |
| 2 | `entity.employees.with_tag('Kpi')` | If any exist |
| 3 | `entity.employees` | Fallback — all employees |

All three methods now call `fund_kpi_recipients` instead of inline recipient resolution.

**What already works (unchanged):**

| Flow | Why correct |
|---|---|
| Journey reminders | Uses `WorkflowAutoReminderJob.owners_for` → `workflow_override_owners` |
| Completion email | Uses `KpiReportCompletionEmail#resolve_recipients` → `workflow_override_owners` |

**Worked examples:** H7, H8, E5

### ⑨ View Including Staged guard

The "View Including Staged" button on the KPI report show page should be greyed out when there are no unapproved (staged) KPIs for the report's portfolio company.

| Owns | Reads / receives | Produces |
|---|---|---|
| Button enabled/disabled state | `Kpi.unapproved.where(portfolio_company_id:, entity_id:).exists?` | Green active button or grey disabled button with tooltip |

**Why this is needed:**

The button currently shows as active (green `btn-outline-success`) whenever the report's status is "submitted" and the user has `mark_reviewed?` permission — regardless of whether any unapproved KPIs actually exist. Clicking it with no staged KPIs takes the user to an empty grid view, which is confusing.

**Fix:** Check `Kpi.unapproved.exists?` for the portfolio company and entity. When no unapproved KPIs exist, render a disabled grey button (`btn-outline-secondary disabled`) with tooltip "No staged KPIs to review".

**Change location:** `app/packs/startups/kpis/views/kpi_reports/show.html.erb` ~line 228

**Query cost:** One `SELECT 1 ... LIMIT 1` on `kpis` table (indexed by `portfolio_company_id` + `status`). Runs once per show page render. Negligible.

**Worked examples:** H9, E6

### Post-deploy steps

None — this is a pure logic fix with no migration, no feature flag, and no data backfill needed. Existing reports keep their current status.

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| — | all | None — behaviour fix, no post-deploy action needed | No data migration or flag | N/A |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | `resolve_status_transition` method in `kpi_reports_controller.rb` — that's the only method that changes |
| Do I need to run any migration? | No — no schema changes |
| How do I test this locally? | Login as fm1, create a KPI report, upload an Excel file, save — status should show "Submitted" |
