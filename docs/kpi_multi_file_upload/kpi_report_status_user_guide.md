# KPI Report Status & Actions — User Guide (Draft)

> **For**: Product discussion — covers how statuses, buttons, and the journey step bar work together.
> **Status**: Draft — includes recent status fixes and open questions for alignment.

---

## Table of Contents

1. [Why This Exists](#1-why-this-exists)
2. [The Big Picture](#2-the-big-picture)
3. [The Five Statuses — Explained](#3-the-five-statuses--explained)
4. [Fund Manager Upload Flow](#4-fund-manager-upload-flow)
5. [Portfolio Company Upload Flow](#5-portfolio-company-upload-flow)
6. [Every Button on the Report Page — What It Does and Why](#6-every-button-on-the-report-page--what-it-does-and-why)
7. [KPI Approval and Rejection — The Review Process](#7-kpi-approval-and-rejection--the-review-process)
8. [The Journey Step Bar — Visual Progress Tracker](#8-the-journey-step-bar--visual-progress-tracker)
9. [How Status and Journey Work Together](#9-how-status-and-journey-work-together)
10. [Real-World Scenarios](#10-real-world-scenarios)
11. [What Was Broken and How We Fixed It](#11-what-was-broken-and-how-we-fixed-it)
12. [Open Questions for Product](#12-open-questions-for-product)

---

## 1. Why This Exists

### The Problem

KPI reporting involves two parties — the **fund manager (FM)** and the **portfolio company (portco)**. The FM needs to collect financial KPIs (Revenue, Operating Expenses, Net Income, etc.) from each portfolio company every reporting period. This data feeds into dashboards, performance tables, and growth calculations.

Before the status system, there was no way to answer basic questions at a glance:
- Has the portco been asked to submit their KPIs?
- Did they submit yet, or are they still working on it?
- Has the FM reviewed and approved the data?
- Is this report finalized or still in progress?

The FM would have to check the report page, look at the KPIs grid, check email — piecing together the state from multiple places.

### The Solution

Every KPI report now has a **status badge** that shows exactly where it stands in its lifecycle. This status is visible:
- On the KPI Report show page (as a colored badge)
- In the KPI Reports listing (filterable/sortable)
- Used by automated systems (reminders only go to non-submitted reports, the journey step bar reads the status to show progress)

There are two separate but related tracking mechanisms:
1. **Status badge** — a simple label (Shell Created → Link Sent → Draft Saved → Submitted → Reviewed) that appears on every report
2. **Journey step bar** — a detailed visual checklist (7 steps) that appears on reports with workflow tracking enabled

---

## 2. The Big Picture

### Two Different Workflows

KPI data can enter the system in two ways, and the status lifecycle differs for each:

**Fund Manager Upload Flow** — The FM has the data (from Excel files, internal systems, etc.) and uploads it directly. No portco involvement. This is a simpler 3-step lifecycle:

```
Shell Created ──→ Submitted ──→ Reviewed
```

**Portfolio Company Upload Flow** — The FM asks the portco to self-report their KPIs via a secure magic link sent by email. The portco uploads their workbook, the system imports it, and the FM reviews. This is a 5-step lifecycle:

```
Shell Created ──→ Link Sent ──→ Draft Saved ──→ Submitted ──→ Reviewed
```

The difference exists because the portco flow has intermediate states (waiting for the portco, portco working on a draft) that don't apply when the FM uploads directly.

### The `enable_portco_upload` Flag

Each KPI report has a boolean field called `enable_portco_upload`:
- **false** = FM upload flow (the FM handles everything)
- **true** = portco upload flow (the FM requests data from the portco via magic link)

This flag determines which status transitions apply and which buttons appear on the report page.

### The Forward-Only Rule

Status can only move **forward** in the lifecycle (Shell Created → Link Sent → Draft Saved → Submitted → Reviewed). If a report is already at "Submitted", saving it again (even with changes) will not reset it back to "Draft Saved". This prevents confusing status regressions when someone edits metadata, re-uploads a file, or re-saves without meaningful changes.

The only exception is the **"Reopen & ask to re-upload"** button, which explicitly sends the status backward to "Link Sent" — but this is a deliberate action by the FM with a confirmation dialog, not an accidental side effect of a save.

---

## 3. The Five Statuses — Explained

### Shell Created (Grey badge)

**What it means**: The report exists as an empty shell. No data has been uploaded, no portco has been notified. It's a placeholder.

**How it gets here**: Created via the "New KPI Report" screen, by `KpiReportCreateShell` service (for portco requests), or when a workbook import creates reports for other periods found in the file.

**What can happen next**:
- FM uploads an Excel file + saves → jumps to **Submitted** (fund flow)
- FM sends portco notification → moves to **Link Sent** (portco flow)

**Who sees it**: Only the FM. The portco doesn't know the report exists yet.

---

### Link Sent (Blue badge)

**What it means**: The portco has been emailed a magic link to upload their KPI data. The system is waiting for them to act.

**How it gets here**:
- FM clicks "Send upload request" or "Send Portco Notification"
- FM clicks "Reopen & ask to re-upload" on a submitted/reviewed report (sends it back here with a fresh link)

**What can happen next**:
- Portco opens the link and saves a draft → moves to **Draft Saved**
- Portco opens the link and immediately submits → jumps to **Submitted**

**Who sees it**: Both FM and portco. The portco sees it when they open the magic link.

**Important behaviors**:
- Automated reminders target reports at this status (and Draft Saved) — the system periodically re-sends the magic link email to portcos who haven't submitted yet
- The magic link in the email is valid for **15 days** from when it was sent

---

### Draft Saved (Yellow badge)

**What it means**: The portco has started working on the report — they've opened the magic link, possibly uploaded a file, and clicked "Save Draft". But they haven't submitted yet.

**How it gets here**:
- Portco saves a draft via the magic link edit page
- A portco submission's workbook import fails (the system reopens the report to Draft Saved so the portco can try again)

**What can happen next**:
- Portco continues editing and saves more drafts → stays at **Draft Saved**
- Portco clicks "Submit Report" → moves to **Submitted**

**Who sees it**: Both FM and portco. For the FM, this tells them "the portco is working on it but hasn't finished yet."

**Important behaviors**:
- Automated reminders also target this status — the portco gets gentle nudges to finish and submit
- The portco can save as many drafts as they want before submitting

---

### Submitted (Green badge)

**What it means**: The data has been uploaded and is ready for FM review. This is the main "action needed by FM" status.

**How it gets here**:
- **Fund flow**: FM uploads Excel file(s) and saves the report → the presence of files means the FM is submitting data
- **Portco flow**: Portco clicks "Submit Report" on the magic link page → triggers the background import job

**What can happen next**:
- FM reviews KPIs, approves/rejects them → stays at **Submitted**
- FM clicks "Close Report" → moves to **Reviewed**
- FM clicks "Reopen & ask to re-upload" → goes back to **Link Sent** (portco flow only)

**Who sees it**: Both FM and portco. For the portco, they see "This report can no longer be changed" — the report is locked for editing.

**Important behaviors**:
- For portco submissions, the system sends the FM team a "KPIs submitted" email after the background import finishes (not immediately on submit — only once the data is actually staged)
- The "View Including Staged" button appears at this status, linking to the KPI grid with unapproved values highlighted in orange
- Approving or rejecting individual KPIs does NOT change this status — only "Close Report" or "Reopen" can move it
- Submitted reports are excluded from automated reminder emails

**Behind the scenes** (portco flow only):
- When the portco clicks Submit, the report gets `submitted_at` timestamp and `import_status: 'pending'`
- A background job (`ImportKpiWorkbookJob`) processes the workbook, extracts KPIs, and stages them as unapproved
- If the import succeeds → `import_status` becomes `'imported'` and the FM gets notified
- If the import fails → `import_status` becomes `'failed'` and the report goes back to `'draft_saved'`

---

### Reviewed (Blue primary badge)

**What it means**: The FM has finalized the report. All KPIs have been approved, the report is closed.

**How it gets here**: FM clicks "Close Report" on the report show page. This button does two things in one action:
1. Approves ALL remaining unapproved KPIs for the portfolio company (across all periods, not just this report)
2. Sets the status to Reviewed

**What can happen next**:
- FM clicks "Reopen & ask to re-upload" → goes back to **Link Sent** (portco flow only)
- Optionally, FM clicks "Send completion email" (if the journey template has this step configured)

**Who sees it**: Both FM and portco.

**Important behaviors**:
- Reviewed reports are excluded from automated reminders
- The "Close Report" button disappears once a report is at Reviewed
- "Approve All Staged" does NOT set the status to Reviewed — it only approves KPIs. The FM must explicitly click "Close Report" to finalize. This is by design: the FM might want to approve KPIs and then review the data before officially closing the report.

---

## 4. Fund Manager Upload Flow

### When is this flow used?

When the FM has the KPI data themselves — perhaps they received it via email, extracted it from a financial statement, or it came from an internal system. The FM creates the report and uploads the Excel file(s) directly. No portco involvement.

### How is it identified?

The report has `enable_portco_upload = false`. This flag is set at creation time.

### Step-by-step walkthrough

```
Shell Created ──→ Submitted ──→ Reviewed
   (create)     (upload + save)   (auto — when all KPIs approved)
```

**Step 1 — Create the report**

The FM goes to KPI Reports → New KPI Report. They select the portfolio company, the period (Month, Quarter, Half Year, Year, YTD), the as-of date, and optionally tags (Actual, Budget, IC). On save, the report is created at **Shell Created**.

At this point the report is an empty shell — no data, no files. The FM sees a grey "Shell Created" badge.

**Step 2 — Upload Excel and save**

The FM clicks Edit, uploads one or more Excel workbook files (.xlsx, .xls, or .csv) containing KPI data, and saves. The system:
- Checks the workbook (validates headers, periods, values, KPI name matching)
- Stages the extracted KPIs as unapproved
- Sets the status to **Submitted**

The FM now sees a green "Submitted" badge. The KPIs appear in the grid as unapproved (highlighted in orange).

**Why "Submitted" and not "Draft Saved"?** Because in the FM flow, there is no separate "Submit" step. Uploading files IS the act of submitting data. The FM is both the uploader and the reviewer — they don't need a draft stage.

**Step 3 — Review and approve**

The FM reviews the extracted KPIs on the grid view. They can:
- Approve individual KPIs (click Approve on each)
- Approve all at once (Actions → Approve All Staged)
- Reject bad values (click Reject — this permanently deletes the KPI row)

Approving individual KPIs or rejecting bad values does not change the report status while pending KPIs remain. But once all KPIs for the portfolio company are approved, the status automatically moves to **Reviewed**. There is no separate "Close Report" button in FM flow — the FM is both the uploader and reviewer, so approving all KPIs IS the close action.

The report is now finalized. Dashboards and performance calculations only use approved data, so this is the moment the KPIs become "official."

### What about re-editing?

The FM can always go back and edit a Submitted report — upload new files, change notes, modify the period. The status will stay at Submitted (forward-only rule). There is no "Reopen" button because the FM doesn't need one — they're not sending anything back to anyone.

---

## 5. Portfolio Company Upload Flow

### When is this flow used?

When the FM wants the portfolio company to self-report their KPIs. The FM sends a request, the portco receives a magic link email, uploads their workbook through a simple portal (no login required), and the FM reviews the submitted data.

### How is it identified?

The report has `enable_portco_upload = true`. This is set when the FM uses "Send Portco Notification" to request KPIs.

### Step-by-step walkthrough

```
Shell Created ──→ Link Sent ──→ Draft Saved ──→ Submitted ──→ Reviewed
   (create)    (send notification)  (portco saves)  (portco submits)  (FM closes)
                     ↑                                    │
                     └────────────── Reopen ──────────────┘
```

**Step 1 — FM creates shell and sends notification**

The FM goes to a portfolio company's page → KPI Reports tab → clicks "Send Portco Notification" (or uses the bulk send on the KPI Reports listing). The system:
- Creates a shell report for each requested period (if one doesn't exist)
- Emails the portco's designated users a magic link
- Sets the status to **Link Sent**

The magic link is valid for 15 days. If it expires, the portco needs to contact the FM for a new one.

**Who gets the email?** Users of the portfolio company whose access record has the "Kpi" notification tag. If nobody has that tag, all portco users receive it. The FM can configure this under Stakeholders → Users → edit the user's access record → Notification Topics.

**Step 2 — Portco opens the link and works on it**

The portco user clicks the link in the email. They land on the report edit page — no login required (authenticated via the signed magic link). They see:
- The requested period and KPI names
- A "Download KPI template" button for a pre-filled Excel template
- An upload area for their workbook
- A "Workbook check" panel that validates the file in real time

The portco can click **"Save Draft"** at any point to preserve their progress. This sets the status to **Draft Saved**. They can come back later via the same link and continue.

**Step 3 — Portco submits**

When the portco is ready, they click **"Submit Report"** and confirm. The system:
- Re-checks the workbook on the server
- If the check passes: imports the data, sets status to **Submitted**, locks the report
- If the check fails: nothing is submitted, the report stays at Draft Saved with error details shown

After submission, the portco sees "This report can no longer be changed. If something needs to change, contact your fund manager."

**Step 4 — System processes the submission**

Behind the scenes, a background job (`ImportKpiWorkbookJob`) processes the workbook:
1. Extracts KPIs from the Excel file, matching column headers to KPI mappings
2. Creates or updates KPI rows as unapproved ("staged") values
3. Runs cumulation (calculates quarterly/YTD/annual totals from monthly actuals)
4. If successful → sets `import_status` to `'imported'` and sends the FM team a "KPIs submitted" email
5. If it fails → sets `import_status` to `'failed'`, status back to `'draft_saved'`, and notifies both FM and portco

The FM's email says how many values were staged, across how many KPIs, with any warnings.

**Step 5 — FM reviews**

The FM opens the report and sees the green "Submitted" badge, the "Workbook import" row (Imported, 0 errors, N values staged), and the "View Including Staged" button.

Clicking "View Including Staged" opens the KPI grid view with unapproved values highlighted in orange. The FM can:
- **Approve** individual KPIs — the value becomes official and feeds into dashboards
- **Reject** individual KPIs — the KPI row is permanently deleted
- **Approve All Staged** — bulk approval
- **Reject All Staged** — bulk deletion

None of these change the report status.

**Step 6 — FM closes the report**

The FM clicks "Close Report" to finalize. This approves all remaining unapproved KPIs and sets the status to **Reviewed**.

### The Reopen Flow

If the FM finds problems with the submitted data and wants the portco to fix and re-upload:

1. FM optionally rejects the bad KPIs (they are deleted)
2. FM clicks **"Reopen & ask to re-upload"** (visible at Submitted or Reviewed status)
3. The system resets the report:
   - Status goes to **Link Sent**
   - Clears `submitted_at`, `import_status`, `fund_notified_at`
   - Re-sends the magic link email to the portco
4. The portco gets a fresh email, opens the link, can re-upload and re-submit

**Current limitation**: The portco receives a standard magic link email with no information about what was rejected or why. The rejected KPIs are simply gone. The FM needs to communicate the rejection reason outside the system (email, WhatsApp, phone call).

### Automated Reminders

A periodic background job re-sends reminder emails to portcos whose reports are at **Link Sent** or **Draft Saved** status. Reports at Submitted or Reviewed are automatically excluded — the portco is never nagged after submitting.

---

## 6. Every Button on the Report Page — What It Does and Why

### "Send upload request"

**Purpose**: Start the portco upload flow — email the portco a magic link to upload KPIs.

**Visible when**: The report is at Shell Created, is a portco flow report, and the link hasn't been sent yet.

**What it does**:
- Emails the magic link to the portco's designated users (those with "Kpi" notification tag, or all portco users as fallback)
- Sets status to **Link Sent**
- Sets `link_sent_at` timestamp

**Why it exists**: The FM needs a way to formally request KPIs from the portco. This creates a tracked request with a secure, time-limited link.

---

### "Edit"

**Purpose**: Open the report for editing — change metadata, upload/replace files, modify KPI values.

**Visible when**: Always (if the user has update permission).

**What it does**: Opens the report edit page. Status changes depend on what's saved:
- FM flow with files → **Submitted**
- Portco flow from Shell Created or Link Sent → **Draft Saved**
- Already at a later status → no change (forward-only rule)

**Why it exists**: Both FM and portco need to be able to modify report data. For the portco via magic link, this is their primary interface.

---

### "Reopen & ask to re-upload"

**Purpose**: Send a submitted or reviewed report back to the portco for corrections, with a fresh magic link.

**Visible when**: Status is Submitted or Reviewed AND the report is a portco flow report (`enable_portco_upload = true`). Not visible in FM-only flow.

**What it does**:
1. Resets status to **Link Sent**
2. Clears submission markers (`submitted_at`, `import_status`, `fund_notified_at`)
3. Re-sends the magic link email to the portco

**Why it exists**: The FM reviewed the portco's data and found issues. Rather than correcting it themselves, they want the portco to fix and re-submit with the correct data.

**What the portco experiences**: They receive a standard "please submit your KPIs" email with a magic link. When they open it, they see the report in edit mode. Any KPIs the FM previously rejected are gone (deleted). Any KPIs the FM approved are still there.

---

### "Close report"

**Purpose**: Finalize the report — approve any remaining KPIs and mark the report as done.

**Visible when**: The report has at least one KPI and is NOT yet at Reviewed status. Available for both FM and portco flow reports.

**What it does**:
1. Approves ALL remaining unapproved KPIs for the portfolio company (across ALL periods — a single upload can stage data on multiple reports, one per period found in the workbook)
2. Sets status to **Reviewed**
3. Triggers growth and percentage change recalculations

**Why it exists**: There's a deliberate separation between "approve the data" and "close the report." The FM might want to approve KPIs, verify the numbers in dashboards, and only then officially close. "Close Report" is the final sign-off that says "this period's KPIs are done."

**A confirm popup** shows how many KPIs and periods will be approved, so the FM knows exactly what they're approving.

---

### "View Including Staged"

**Purpose**: Quick link to the KPI grid view filtered to this portfolio company, showing both approved and unapproved (staged) values.

**Visible when**: Status is Submitted.

**What it does**: Opens the KPI grid view with unapproved values highlighted in orange. The FM can review, approve, or reject from here.

**Why it exists**: After a portco submits, the FM needs to see the new staged values alongside existing approved data to decide whether to accept them.

---

### "Refresh"

**Purpose**: Re-run the import job on the existing files without re-uploading.

**Visible when**: The report has uploaded workbook files.

**What it does**: Triggers `ImportKpiWorkbookJob` again on the same files. Useful if KPI mappings were added/changed after the upload.

**Why it exists**: If the FM adds new KPI mappings after a portco has already submitted, the existing workbook may contain values for those new mappings that weren't extracted the first time. Refresh re-imports without asking the portco to re-upload.

---

### "Send completion email" (optional)

**Purpose**: Email the fund team that KPIs for a specific portfolio company and period are complete.

**Visible when**: Status is Reviewed, the journey template has a "Send completion email" step configured, and the email hasn't been sent yet.

**What it does**: Sends a "KPIs for [Company] — [Period] are complete" email to the designated recipients.

**Why it exists**: Some funds have a workflow where specific people need to be notified when a portco's KPIs are fully reviewed and closed. This is an optional step in the journey — a company admin adds it to the KPI Report Review workflow template under Company → Workflows.

---

### "Delete"

**Purpose**: Permanently delete the report and all its KPIs.

**Visible when**: User has destroy permission.

**What it does**: Destroys the KPI report record and all associated KPI rows. This is irreversible.

---

## 7. KPI Approval and Rejection — The Review Process

### How KPIs get into the system

When a workbook is uploaded (by FM or portco), the import job extracts KPI values and creates KPI rows in an **unapproved** ("staged") state. These unapproved values:
- Appear in the KPI grid highlighted in orange with a "Pending" badge
- Are NOT visible in dashboards, performance tables, or growth calculations
- Must be approved by an FM with the `company_admin` or `approver` role to become official

### Approving KPIs

**Individual approve**: On a KPI's show page, click "Approve". The value becomes official, triggers cumulation recalculations, and feeds into dashboards.

**Approve All Staged**: On the KPI grid view (from the portfolio company's page or via "View Including Staged"), use the Actions dropdown → "Approve All Staged". This bulk-approves all unapproved KPIs for that portfolio company in one action.

**Important**: Approving KPIs (individually or in bulk) does NOT change the report status. The report stays at Submitted. This is intentional — the FM might approve some KPIs, check the numbers, and approve more later. Only "Close Report" finalizes.

### Rejecting KPIs

**Individual reject**: On a KPI's show page, click "Reject". This **permanently deletes** the KPI row. The value is gone — it's not marked as rejected, it's destroyed.

**Reject All Staged**: On the KPI grid view, use the Actions dropdown → "Reject All Staged". This destroys all unapproved KPIs for that portfolio company.

**Important**: Rejecting KPIs does NOT change the report status. The report stays at Submitted. If the FM wants the portco to re-submit, they must separately click "Reopen & ask to re-upload."

**Auto-delete empty reports**: If rejecting all KPIs leaves a report with zero KPIs, the system may auto-delete that report entirely.

### Close Report = Approve All + Reviewed

"Close Report" combines two actions:
1. Approves ALL remaining unapproved KPIs for the portfolio company (not just this report — across all periods that the upload filled)
2. Sets the report status to Reviewed

This is the ONLY way to reach "Reviewed" status. There is no other path.

### What happens to rejected KPIs?

Rejected KPIs are **permanently destroyed** — the row is deleted from the database. There is:
- No "rejected" status on individual KPIs
- No rejection note or reason stored
- No audit trail of what was rejected
- No notification to the portco about which specific KPIs were rejected

If the FM rejects KPIs and then reopens the report for re-upload, the portco sees the remaining approved KPIs and the gaps where rejected ones used to be, but no explanation of what happened.

---

## 8. The Journey Step Bar — Visual Progress Tracker

### What is the journey?

The journey is a **visual step bar** that appears at the top of a KPI report's show page. It shows the FM exactly where the report stands in the review lifecycle — which steps are done, which is current, and what's coming next.

Think of it like a shipping tracker for a package: "Order placed ✓ → Shipped ✓ → Out for delivery ● → Delivered ○"

### Why was it built?

Before the journey (implemented October 2026), tracking a KPI report's progress meant checking multiple places: the status badge, the import status badge, the pending-KPIs grid, and email. Capital calls and KYC already had journey tracking, so KPI reports got the same treatment.

### The 7 steps

| # | Step | What it checks | Done when |
|---|------|---------------|-----------|
| 1 | **Set up KPI mappings** | Does the portco have KPI mappings configured? | At least one non-computed mapping exists |
| 2 | **Send upload request** | Has the portco been sent the magic link? | Upload link was sent (n/a if FM uploads directly) |
| 3 | **Submit KPIs** | Has the portco submitted their workbook? | Portco clicked Submit Report (n/a if FM uploads directly) |
| 4 | **Import workbook** | Did the import succeed? | Workbook imported without blocking errors, report has KPIs |
| 5 | **Approve or reject KPIs** | Are all KPIs reviewed? | No unapproved KPIs remain for this portco (across ALL periods) |
| 6 | **Close report** | Has the FM finalized? | Someone clicked Close Report |
| 7 | **Send completion email** | Has the team been notified? | Someone clicked Send completion email (optional — only if the step is configured) |

### Step marks

Each step shows one of these marks:
- **✓** Done — this step is complete
- **●** Current — the report is waiting on this step
- **○** Later — this step hasn't been reached yet
- **↺** Undone — this was done before but was reversed (e.g., a KPI was unapproved, moving step 5 back)
- **n/a** Not applicable — this step doesn't apply to this report (e.g., "Send upload request" on an FM-uploaded report)

### Who sees it?

Only fund users. The portco does NOT see the journey step bar — they only see the status badge and their edit/submit interface.

### Which reports get a journey?

Only reports that were **explicitly requested**:
- Created via "New KPI Report" screen
- Created via "Send Portco Notification"
- Created as a scheduled request

Reports that an import creates as a **by-product** (e.g., a workbook with 3 years of history creates one report per period — potentially 30+ reports) do NOT get a journey. Only the original requested report gets one.

### How to set it up

Company menu (house icon) → Workflows → Set up journeys → Set up KPI report journeys. This creates the "KPI Report Review" workflow template and an auto-assignment rule. Existing reports are not affected; only new reports going forward get the step bar.

### Steps can go backward

Unlike the status (which is forward-only except for Reopen), journey steps CAN go backward:

| Step | Goes back when |
|------|---------------|
| Set up KPI mappings | The last mapping is deleted |
| Submit KPIs | FM clicks Reopen, or the import failed |
| Import workbook | The report's KPIs are deleted, or all KPIs were rejected |
| Approve or reject KPIs | A KPI is unapproved |
| Close report | The report is reopened |
| Send completion email | Any earlier step is undone (the email can be sent again) |

### Reminders

When a step stalls longer than the template's reminder interval, CapHive emails the step's owner. The owner is determined in this order:
1. The portfolio company's **Managed by** employee (set on the stakeholder's edit page)
2. The step's **Owner** in the workflow template
3. Every employee tagged **Kpi**

---

## 9. How Status and Journey Work Together

The status badge and journey step bar are **separate systems** that track the same lifecycle from different angles:

- **Status** is a single field on the KPI report (5 possible values). It's simple, filterable, and drives system behavior (reminders, button visibility, portco access).
- **Journey** is a multi-step progress tracker (7 tasks). It provides more granularity and visual guidance, but it's optional (needs workflow setup) and only visible to fund users.

### How they map to each other

| Status | What the journey typically shows |
|--------|----------------------------------|
| Shell Created | Steps 1-2 may be in progress (setting up mappings, preparing to send request) |
| Link Sent | Step 2 done (request sent), step 3 current (waiting for portco to submit) |
| Draft Saved | Step 2 done, step 3 still current (portco is working but hasn't submitted yet) |
| Submitted | Steps 2-4 done, step 5 current (FM needs to review and approve KPIs) |
| Reviewed | Steps 1-6 done, optionally step 7 (send completion email) |

### Why both exist

The journey provides more granularity within a single status. For example, a report at "Submitted" status could be at different journey stages:
- Import still pending (step 4 in progress — the background job is running)
- Import done, all KPIs awaiting review (step 5 in progress)
- Some KPIs approved, some still pending (step 5 in progress)
- All KPIs approved, waiting for someone to click Close Report (step 6 current)

The status alone can't distinguish these — but the journey can.

---

## 10. Real-World Scenarios

### Scenario A: FM uploads KPIs directly (no portco involvement)

> A fund manager receives quarterly financial data from a portfolio company via email. They create a KPI report and upload the Excel file themselves.

1. FM creates KPI report for Bauraa Technologies, Mar 2026 → **Shell Created**
2. FM clicks Edit, uploads Income_Statement.xlsx, clicks Save
3. The system validates the workbook, extracts 8 KPIs, stages them as unapproved → **Submitted**
4. FM clicks "View Including Staged" → sees 8 KPIs in orange on the grid
5. FM reviews the numbers, clicks "Approve All Staged" → all 8 KPIs approved, status stays **Submitted**
6. FM goes back to the report page, clicks "Close Report" → confirms "8 KPIs across 1 period" → **Reviewed**

### Scenario B: Portco self-reports, everything goes smoothly

> A fund manager requests Q2 2026 KPIs from a portfolio company. The portco uploads their workbook via the magic link.

1. FM goes to portfolio company's page → KPI Reports → clicks "Send Portco Notification" for Q2 2026
2. System creates a shell report and emails the portco user → **Link Sent**
3. Portco opens the email, clicks the magic link, lands on the report edit page
4. Portco downloads the KPI template, fills it in, uploads the completed workbook
5. The "Workbook check" panel shows no errors — Submit Report button is enabled
6. Portco clicks "Submit Report" → confirms → **Submitted**
7. Background job imports the workbook, stages 20 KPI values across 8 KPIs
8. FM receives "KPIs submitted" email: "Bauraa Technologies has submitted their KPI report for Mar 31, 2026. Staged for review: 20 values across 8 KPIs."
9. FM opens the report, clicks "View Including Staged", reviews the grid, approves all → status stays **Submitted**
10. FM clicks "Close Report" → **Reviewed**

### Scenario C: Portco submits bad data, FM rejects and asks to re-upload

> The portco submitted their KPIs, but the Revenue figure is wrong and two KPIs have incorrect values. The FM wants the portco to fix and re-submit.

1. Portco has submitted → **Submitted**
2. FM reviews the grid view, sees Revenue is wrong
3. FM clicks Reject on the bad Revenue KPI → that KPI row is deleted
4. FM also rejects two other incorrect KPIs → those rows are deleted
5. FM clicks "Reopen & ask to re-upload" on the report page → confirms
6. Status resets to **Link Sent**, portco gets a fresh magic link email
7. **Gap**: The portco receives a standard email saying "please submit your KPIs" — it does NOT say which KPIs were rejected or why. The FM should separately email/call/WhatsApp the portco to explain what needs fixing.
8. Portco opens the new link, sees the remaining approved KPIs, notices the gaps
9. Portco uploads a corrected workbook, submits → **Submitted**
10. FM reviews, approves all, closes → **Reviewed**

### Scenario D: Portco submits but the import fails

> The portco's workbook has formatting issues that pass the client-side check but fail during server-side import.

1. Portco submits → **Submitted** (import_status: pending)
2. Background import job hits blocking errors (e.g., KPI name mismatches, date parsing failures)
3. System automatically reopens: status → **Draft Saved** (import_status: failed)
4. FM receives "KPI import failed" email
5. Portco receives email with error details and can try re-uploading
6. Portco fixes the workbook, re-uploads, submits again → **Submitted**

### Scenario E: FM approves all KPIs but forgets to close the report

> An FM approves all staged KPIs but doesn't click "Close Report." The report sits at Submitted indefinitely.

1. Portco submits → **Submitted**
2. FM approves all KPIs individually → status stays **Submitted**
3. The journey step bar shows "Close report" as the current step (●) with "What's needed now: Click Close report"
4. The report stays at Submitted until someone clicks "Close Report"
5. If the journey has reminders configured, the FM's designated owner will get a reminder email after the configured interval

**Key point**: Approving all KPIs does NOT auto-close the report. "Close Report" is a deliberate, separate action. This is by design — the FM might want time to verify the numbers in dashboards before officially closing.

### Scenario F: FM closes a report, then needs to reopen it months later

> Three months after closing, the FM discovers an error in the portco's data and wants them to re-submit.

1. Report is at **Reviewed** (closed months ago)
2. FM opens the report, clicks "Reopen & ask to re-upload"
3. Status resets to **Link Sent**, all submission markers cleared
4. Portco receives a fresh magic link email
5. Portco opens the link, uploads corrected workbook, submits → **Submitted**
6. FM reviews, approves, closes → **Reviewed**

---

## 11. What Was Broken and How We Fixed It

### The problems

Three status transitions were incorrect:

**Problem 1: FM upload stayed at Shell Created**

When an FM uploaded an Excel file and saved the report, the status stayed at "Shell Created" or jumped to "Draft Saved" instead of going to "Submitted." This happened because the status logic only looked at the portco workflow (Shell Created/Link Sent → Draft Saved) and didn't have a separate branch for the FM workflow.

**Impact**: The journey step bar couldn't advance past "Submit KPIs" for FM-uploaded reports. The "View Including Staged" button didn't appear (it only shows at Submitted status). The FM had no visual confirmation that their upload was processed.

**Problem 2: Re-saving could regress the status**

When an FM edited metadata (notes, period, tags) on a report that was already at "Submitted" and saved, the status could jump backward to "Draft Saved." This happened because the save action unconditionally computed a new status without checking if the report was already at a later stage.

**Impact**: Confusing status changes on innocent edits. The journey step bar would go backward unexpectedly.

**Problem 3: Reopen set Draft Saved instead of Link Sent**

When an FM clicked "Reopen & ask to re-upload," the status was set to "Draft Saved" instead of "Link Sent." But the same action also re-sends the magic link to the portco — so the portco is being notified (Link Sent state) but the status says Draft Saved (portco is working on it).

**Impact**: The status didn't match reality. Automated reminders (which target Link Sent and Draft Saved) would still fire, but the status badge was misleading.

### The fixes

| Fix | What changed | Where in code |
|-----|-------------|---------------|
| FM upload → Submitted | Added a fund-workflow branch in `resolve_status_transition` that checks for uploaded files and sets "submitted" | `kpi_reports_controller.rb` — `resolve_status_transition` method |
| Forward-only guard | Added an ordinal comparison: proposed status must be ≥ current status, otherwise no change | `kpi_reports_controller.rb` — `resolve_status_transition` method |
| Reopen → Link Sent | Changed `update_columns(status: 'draft_saved', ...)` to `update_columns(status: 'link_sent', ...)` | `kpi_report.rb` — `reopen_for_portco!` method |

### UI fix applied

The "Reopen & ask to re-upload" confirmation dialog now reads: "A notification will be shared to the portco asking them to reupload files and the status will change to Link Sent. Proceed?" (Previously it said "This puts the report back to Draft Saved...")

---

## 12. Open Questions for Product

### Q1: Reject + Reopen — no communication to portco about what was rejected

**Current behavior**: When FM rejects KPIs and clicks Reopen, the portco gets a standard magic link email. They have no idea which KPIs were rejected or why. The rejected KPIs are permanently destroyed — not marked as rejected, just gone.

**Is this acceptable?** The FM has to communicate rejection reasons outside the system (email, WhatsApp, phone call).

**Options**:
- **(a) Keep as-is** — FM communicates outside the system. Simplest, no dev work.
- **(b) Add a "reason for reopen" text field** in the Reopen confirmation dialog. The reason is included in the magic link email the portco receives. Low-effort change.
- **(c) Soft-reject instead of destroy** — Instead of permanently deleting rejected KPIs, mark them as "rejected" with a note. The portco sees them flagged when they reopen. Higher effort but better UX.

### Q2: Close Report in FM-only flow — is the extra step needed?

"Close Report" appears for both FM and portco flow reports. For FM-only uploads (no portco), it means the FM has to: (1) upload the data, (2) approve it, (3) click Close Report — three steps where the FM is the only actor.

**Question**: Should FM-only reports auto-close after all KPIs are approved? Or is the deliberate "Close Report" step valuable even when there's no portco involved?

### Q3: Approve All vs Close Report — is the distinction clear?

"Approve All Staged" approves all KPIs but does NOT set status to Reviewed. Only "Close Report" does both. Users might expect "Approve All" to also close the report.

**Question**: Should "Approve All" also offer to close the report (e.g., a checkbox or a follow-up prompt)?

### Q4: Email recipient fallback — too many emails

When no employees have the "Kpi" notification tag, the submission notification goes to ALL employees of the fund entity. For a fund with 8 employees, that's 8 identical "KPIs submitted" emails.

**Question**: Should the fallback be narrowed? Options: only company admins, only the first 3 employees, or just show a warning "No Kpi-tagged employees — configure notification recipients."

### Q5: Partial rejection without reopen

If FM rejects some KPIs but does NOT click Reopen (leaves the report at Submitted), the portco has no way to know their data was partially rejected. The report sits at Submitted with some KPIs missing.

**Question**: Is this a valid workflow? (FM rejects bad values and approves the rest, then closes.) Or should rejecting KPIs always require a follow-up action (reopen for re-upload, or close the report)?
