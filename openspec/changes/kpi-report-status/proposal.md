# KPI Report Status Fix — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The KPI report status should reflect **where the report is in its lifecycle** — but currently it does not advance correctly for either workflow
- **Fund workflow:** When a fund manager uploads Excel files and saves a report, the status stays at "Shell Created" or jumps to "Draft Saved" — it should become **"Submitted"** because uploading IS submitting for fund users
- **Portco workflow:** When a fund manager rejects/reopens a portco's submitted report, the status goes to "Draft Saved" — it should go to **"Link Sent"** because the portco is re-notified with a fresh magic link in the same action
- When a fund manager edits metadata on a report and re-saves, the status jumps from "Shell Created" to "Draft Saved" even though no real progress occurred — the status should not regress or advance on a no-op save
- Product has defined the correct lifecycle (see source PDF) and the code needs to match it

---

## What Changes

- **Fund workflow (Phase 1):** Saving a report with Excel files now moves the status to **"Submitted"** (instead of "Draft Saved")
- **Fund workflow (Phase 1):** Saving a report without Excel files keeps the status at **"Shell Created"** (instead of jumping to "Draft Saved")
- **Portco workflow (Phase 2):** When FM reopens/rejects a submitted report, the status goes to **"Link Sent"** (instead of "Draft Saved") — because the portco is re-notified with a fresh magic link
- **Guard against regression:** Re-saving a report at a later stage (e.g. already "Submitted") no longer resets the status backward
- **Notification fix (Phase 3):** All portco-targeted KPI notifiers (`KpiReportRejectionNotifier`, `KpiReportNotifier`) now pass `investor_id` so `email_enabled` checks the correct portfolio company's folio — not a random folio in the fund
- **Managed by fix (Phase 4):** When a portfolio company has a "Managed by" person set, fund-side KPI emails (submission, import failure) go only to that person — not to every Kpi-tagged employee. Falls back to Kpi-tagged employees when managed_by is empty, then to all employees.
- **View Including Staged guard (Phase 5):** The "View Including Staged" button on the report show page is now greyed out when no unapproved KPIs exist, instead of linking to an empty grid view
- No other UI changes — the status badge on the report show page already renders all five statuses with correct colours
- No permission changes — the existing permission matrix by status remains identical

### Key concepts

| Concept | What it means for you | Example |
|---|---|---|
| Shell Created | Report exists but nobody has uploaded data yet | FM creates a blank report for Bauraa Technologies Q1 2026 |
| Link Sent | Portco was emailed a magic link to upload files | FM sends upload request → portco gets email with link |
| Draft Saved | Portco saved their work but hasn't submitted yet | Portco opens magic link, uploads Excel, clicks Save |
| Submitted | Data has been uploaded — ready for review | FM uploads Income_Statement.xlsx and saves (fund flow), or portco clicks "Submit Report" (portco flow) |
| Reviewed | Fund approved all KPIs and closed the report | FM clicks "Close report" → status becomes "Reviewed" |
| Fund workflow | The fund uploads directly (no portco involvement) | FM creates and fills the report themselves — 3 statuses: Shell Created → Submitted → Reviewed |
| Portco workflow | Portco uploads via magic link (fund reviews) | 5 statuses: Shell Created → Link Sent → Draft Saved → Submitted → Reviewed |

### Flow Diagram

**Before (current behaviour — fund workflow):**

```mermaid
flowchart LR
    A["FM creates report"] --> B["Shell Created"]
    B --> C["FM uploads Excel + saves"]
    C --> D["Draft Saved"]
    D --> E["FM clicks Close Report"]
    E --> F["Reviewed"]
    classDef wrong fill:#fdecea,stroke:#c62828,color:#000
    class D wrong
```

**After (correct behaviour — fund workflow):**

```mermaid
flowchart LR
    A["FM creates report"] --> B["Shell Created"]
    B --> C["FM uploads Excel + saves"]
    C --> D["Submitted"]
    D --> E["FM clicks Close Report"]
    E --> F["Reviewed"]
    classDef correct fill:#d4edda,stroke:#2e7d32,color:#000
    class D correct
```

**Before (current behaviour — portco workflow, reopen):**

```mermaid
flowchart LR
    A["Portco submits"] --> B["Submitted"]
    B --> C["FM clicks Reopen"]
    C --> D["Draft Saved"]
    classDef wrong fill:#fdecea,stroke:#c62828,color:#000
    class D wrong
```

**After (correct behaviour — portco workflow, reopen):**

```mermaid
flowchart LR
    A["Portco submits"] --> B["Submitted"]
    B --> C["FM clicks Reopen"]
    C --> D["Link Sent"]
    D --> E["Portco re-uploads + submits"]
    E --> F["Submitted"]
    classDef correct fill:#d4edda,stroke:#2e7d32,color:#000
    class D correct
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| FM | Fund manager (Investment Fund employee) | Creates KPI reports, uploads Excel files, reviews and closes reports |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z1["Portco has KPI mappings set up"]
    end
    subgraph PA["Part A — Create report"]
        A1["A1 FM creates new KPI report"] --> A2{"A2 Excel files attached?"}
        A2 -- "no" --> A3["A3 Status: Shell Created"]
        A2 -- "yes" --> A4["A4 Status: Submitted"]
    end
    subgraph PB["Part B — Review and close"]
        B1["B1 FM reviews extracted KPIs"] --> B2["B2 FM clicks Close Report"]
        B2 --> B3["B3 Status: Reviewed"]
    end
    P0 --> A1
    A3 --> A1
    A4 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Portfolio company exists | Report links to a portco | Created under Investments → Portfolio Companies |
| KPI mappings configured | The importer needs to know which KPIs to extract from Excel | Set up under the portco's KPI Mappings section |

### Part A — Create and upload

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | FM | KPI Reports → New Kpi Report | Fills in entity, portco, date, period | Creates a new report record | Report show page with status "Shell Created" |
| A2 | FM | Edit report page | Uploads one or more Excel files, clicks Save | Saves the report and enqueues KPI import job | If files attached: status badge shows "Submitted". If no files: status stays "Shell Created" |

### Part B — Review and close

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | FM | Report show page → Analyze | Reviews extracted KPI values | KPIs displayed in the grid | KPI values with approve/reject options |
| B2 | FM | Report show page → Close Report | Clicks "Close report" | Approves all pending KPIs, sets status to "Reviewed" | Status badge shows "Reviewed", completion email button appears |

### What you see

```
┌─────────────────────────────────────────────────────────────────┐
│  Kpi Report Bauraa Technologies : Portfolio Company : 03/31/2026│
│                                                                 │
│  Entity          Growth Fund                                    │
│  Portfolio Co    Bauraa Technologies Pvt. Ltd.                  │
│  As Of           03/31/2026                                     │
│  Period          Quarter                                        │
│  Status          [Submitted]  ← was "Shell Created" before fix  │
│  Tags            Actual                                         │
│                                                                 │
│  [Analyze] [Edit] [Refresh] [Delete]                            │
└─────────────────────────────────────────────────────────────────┘
```

### What goes wrong

- **FM saves without uploading any files:** Status stays at "Shell Created" — this is correct. FM can come back later and upload files.
- **FM re-edits a "Submitted" report (changes date or notes) and saves again:** Status remains "Submitted" — it does NOT regress to "Draft Saved" or "Shell Created".

### Part C — Portco workflow (Phase 2): reopen resets to link_sent

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | FM | Report show page (status: Submitted) | Clicks "Reopen" | Clears submission markers, re-sends magic link to portco, sets status to "Link Sent" | Status badge shows "Link Sent", flash says "Report reopened and the portfolio company has been asked to upload again" |
| C2 | Portco | Magic link (email) | Opens link, re-uploads Excel, clicks Save | Report saved with new files | Status: "Draft Saved" |
| C3 | Portco | Edit page (magic link) | Clicks "Submit Report" | Submission processed, import job runs | Status: "Submitted" |
| C4 | FM | Report show page | Reviews and clicks "Close report" | All KPIs approved | Status: "Reviewed" |

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create KPI report | FM | Once per portco per period |
| 2 | Upload Excel file(s) and save | FM | Once (or re-upload to replace) |
| 3 | Close report | FM | Once per report |

---

## User Stories

### US-1: Fund upload sets status to Submitted

**As a** fund manager,
**I want** the KPI report status to become "Submitted" when I upload Excel files and save,
**So that** the status accurately reflects that data has been provided and is ready for review.

**Acceptance criteria:**
- Saving a fund-uploaded report (`enable_portco_upload = false`) with one or more Excel files sets status to "Submitted"
- Saving the same report without files (metadata-only change) keeps status at "Shell Created"
- The import job runs after save (existing behaviour, unchanged)

### US-2: Reopen sets status to Link Sent (Phase 2)

**As a** fund manager,
**I want** the KPI report status to become "Link Sent" when I reopen a portco's submitted report,
**So that** the status accurately reflects that the portco has been re-notified and is expected to re-upload.

**Acceptance criteria:**
- Clicking "Reopen" on a submitted portco-upload report (`enable_portco_upload = true`) sets status to "Link Sent"
- Clicking "Reopen" on a reviewed portco-upload report also sets status to "Link Sent"
- The confirmation dialog text reads: "A notification will be shared to the portco asking them to reupload files and the status will change to Link Sent. Proceed?"
- The portco notification is re-sent (existing behaviour, unchanged)
- `submitted_at`, `import_status`, `fund_notified_at` are cleared (existing behaviour, unchanged)

### US-3: Portco-targeted notifications use correct folio

**As a** portco user,
**I want** KPI notification emails (reminders and rejection notices) to check my email preference on the correct portfolio company's folio,
**So that** I receive emails when opted in for that specific portco, and don't receive them when opted out.

**Acceptance criteria:**
- `KpiReportRejectionNotifier.with(...)` passes `investor_id: portfolio_company_id` at both call sites (single reject and reject-all)
- `KpiReportNotifier.with(...)` passes `investor_id: portfolio_company_id` at all three call sites (send notification, create shell, periodic job)
- `notification_investor` resolves to the portfolio company `Investor` record, not `nil`
- `email_enabled` checks the correct `InvestorAccess` folio, not any random folio in the fund
- Fund-targeted notifiers (`KpiReportSubmittedNotifier`, `KpiReportImportFailedNotifier`, `KpiReportCompletedNotifier`) are unaffected — they pass the same-entity check

### US-4: Status does not regress on re-save

**As a** fund manager,
**I want** the report status to stay at its current stage when I re-save the report,
**So that** status accurately reflects the lifecycle stage and doesn't jump backward.

**Acceptance criteria:**
- A "Submitted" report re-saved (with or without file changes) stays "Submitted"
- A "Reviewed" report is not affected by saves (existing guard already prevents this)
- Only specific actions advance or reset status (Close → Reviewed, Reopen → backward)

---

## UI Behavior

No UI changes. The existing status badge on the KPI report show page already renders all five statuses with appropriate colours:

| Status | Badge colour |
|---|---|
| Shell Created | Grey |
| Link Sent | Blue |
| Draft Saved | Yellow |
| Submitted | Green |
| Reviewed | Blue/Primary |

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| New UI elements or buttons | No UI changes needed |
| Permission matrix changes | Permissions remain tied to existing status values |
| Portco "Draft Saved" → "Submitted" transition (the submit button) | Already works correctly — no change needed |
| Auto-created report status (periodic job) | Those use `KpiReportCreateShell` which already sets shell_created → link_sent correctly |

---

## Validation Rules

No new validation rules. Status is set programmatically, not via user input.

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| **Fund workflow (Phase 1)** | |
| FM creates report, no files uploaded, saves | Status: "Shell Created" |
| FM creates report, uploads Excel, saves | Status: "Submitted" |
| FM re-edits "Submitted" report, changes metadata, saves | Status stays: "Submitted" (no regression) |
| FM re-edits "Submitted" report, adds more files, saves | Status stays: "Submitted" |
| FM approves all KPIs (individually or bulk) | Status: auto-"Reviewed" (no Close Report button in FM flow) |
| FM approves some but not all KPIs | Status stays: "Submitted" (pending KPIs remain) |
| FM re-edits "Shell Created" report, no files, saves | Status stays: "Shell Created" (no premature advance) |
| **Portco workflow (Phase 2)** | |
| FM clicks "Reopen" on a "Submitted" portco report | Status: "Link Sent" (portco re-notified) |
| FM clicks "Reopen" on a "Reviewed" portco report | Status: "Link Sent" (portco re-notified) |
| Portco opens magic link, uploads Excel, saves | Status: "Draft Saved" |
| Portco clicks "Submit Report" | Status: "Submitted" |
| FM clicks "Close report" | Status: "Reviewed" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Should fund upload go to "Draft Saved" or "Submitted"? | "Submitted" — for fund workflow, uploading IS submitting. There is no separate submit step. |
| 2 | Should saving without files advance status? | No — a save without files is metadata-only and should not change status. |
| 3 | Should re-saving a report regress status? | No — status should only advance forward or be explicitly reset by actions like "Reopen". |
| 4 | What status should reopen/reject land on? | "Link Sent" — because `reopen_for_portco!` re-sends the portco notification in the same action, so the portco immediately gets a fresh magic link. The intermediate `draft_saved` from `update_columns` is overwritten by `SendPortcoNotification` to `link_sent`. We make this explicit by setting `link_sent` directly. |
| 5 | Should reopen from "Reviewed" also go to "Link Sent"? | Yes — same logic applies. The portco is re-notified regardless of whether the report was submitted or reviewed. |
| 6 | Should "Close Report" button appear for FM-flow reports? | No — FM flow should auto-review when all KPIs are approved. The FM is both uploader and reviewer, so a separate Close step is unnecessary. Close Report stays for portco flow only. |

---

## Capabilities

### New Capabilities

None — this is a behaviour fix, not a new capability.

### Modified Capabilities

- `startups/kpi-report-status`: Status transition logic corrected for fund workflow

---

## Impact

- **Controller:** `KpiReportsController#resolve_status_transition` — the central method that determines status on save; also `KpiReportsController#reject` and `KpisController#approve_all` reject branch — now pass `investor_id` to `KpiReportRejectionNotifier`
- **Model:** `KpiReport` — no model changes expected (enum and methods remain the same)
- **Services:** `SendPortcoNotification`, `KpiReportCreateShell` — now pass `investor_id` to `KpiReportNotifier`
- **Jobs:** `GeneratePeriodicKpiReportsJob` — now passes `investor_id` to `KpiReportNotifier`
- **Tests:** Cucumber scenarios needed for the corrected fund workflow status transitions; manual testing for notification folio resolution

---

## Benefits

1. KPI report status accurately reflects where the report is in its lifecycle
2. Fund managers see "Submitted" immediately after uploading, confirming their data was received
3. No more confusing "Draft Saved" status on fund-uploaded reports that are not drafts
4. Status stability — re-saving doesn't cause unexpected status jumps

---

## FAQ

| Question | Answer |
|---|---|
| Does this change how the portco upload flow works? | No — portco flow is unchanged in this phase. Phase 2 will address it after product confirmation. |
| Will existing reports in "Draft Saved" be affected? | No — this only changes future saves. Existing report statuses stay as-is. |
| Does this change any permissions? | No — the permission matrix remains identical. The same statuses still gate the same actions. |
| What about auto-created reports from the periodic job? | Those use the portco workflow (`enable_portco_upload = true`) and are out of scope for Phase 1. |
| Does the KPI report journey (step bar) need changes? | The journey's "Fund Uploaded" skip check already handles fund-uploaded reports. The status change aligns the badge with the journey's understanding. |

---

## Design Principle for the Next Phase

The change is small and surgical — only the `resolve_status_transition` method needs modification. Keep it simple: add a conditional check for fund-uploaded reports with files, and add a guard against status regression. No new abstractions, no new services, no refactoring.
