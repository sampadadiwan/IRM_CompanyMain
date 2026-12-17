# KPI Report Status — Behavior Guide

This document explains how KPI report statuses work, what each button does, and how the recent status fixes change behavior. Use it to align on intended behavior across fund (FM) and portfolio company (portco) workflows.

---

## Status Lifecycle

Every KPI report has one of five statuses, in this order:

| # | Status | Badge Color | Meaning |
|---|--------|-------------|---------|
| 1 | **Shell Created** | Grey | Report exists but nothing has been uploaded or sent yet |
| 2 | **Link Sent** | Blue | Portco has been emailed a magic link to upload KPIs |
| 3 | **Draft Saved** | Yellow | Portco has started filling in KPIs but hasn't submitted yet |
| 4 | **Submitted** | Green | KPIs have been uploaded/submitted and are ready for FM review |
| 5 | **Reviewed** | Blue (primary) | FM has closed the report — all KPIs approved, report finalized |

**Key rule**: Status can only move forward (higher number), never backward — except through explicit "Reopen" action.

**Reopen confirmation text**: "A notification will be shared to the portco asking them to reupload files and the status will change to Link Sent."

---

## Two Workflows

### A. Fund Manager (FM) Upload Flow

The FM uploads KPI data themselves (no portco involvement). `enable_portco_upload` = false.

`enable_portco_upload` is a boolean flag on the KPI report record. It is NOT a UI toggle — it is set to `true` automatically when the FM sends a portco upload request (via SendPortcoNotification service). If the FM never sends a portco request, the flag stays `false` and the report remains in FM flow.

| Step | FM Action | Status Before | Status After |
|------|-----------|---------------|--------------|
| 1 | Create new KPI report | — | **Shell Created** |
| 2 | Upload Excel file + Save | Shell Created | **Submitted** ✅ |
| 3 | Re-edit and save (with files) | Submitted | **Submitted** (no change) |
| 4 | Re-edit and save (without files) | Submitted | **Submitted** (no change) |
| 5 | Approve individual KPIs | Submitted | **Submitted** (no change while pending KPIs remain) |
| 6 | Reject individual KPIs | Submitted | **Submitted** (no change) |
| 7 | Approve last pending KPI (individual or bulk) | Submitted | **Reviewed** (auto) |

**What changed (fix)**: Previously, FM upload kept the status at Shell Created or jumped to Draft Saved. Now, uploading files correctly sets it to **Submitted**.

**Note**: There is no "Reopen" or "Close Report" button in FM flow. FM can always re-edit and re-upload. The report auto-closes when all KPIs are approved.

> **Product decision**: Close Report should stay for portco uploads only. FM can edit and re-upload at any time anyway. Since the FM is the only reviewer, approving all KPIs should automatically set the status to Reviewed — no separate Close step needed.

#### Why auto-review applies to ALL FM-flow reports for the portco

When an FM uploads an Excel workbook, the import job can create **multiple reports** — one per period found in the file. For example, uploading 3 years of data creates 30+ reports (Jan 2024, Feb 2024, ..., Sep 2026, YTD, Year). All of these are FM-flow reports at Submitted status, with KPIs spread across them.

When the FM clicks "Approve All Staged," it approves **all pending KPIs for the portfolio company** across all reports. After that, every FM-flow report for that portco has zero pending KPIs — so all of them should auto-review to Reviewed, not just the one the FM was looking at.

| Approve action | What auto-reviews |
|----------------|-------------------|
| Individual approve (one KPI) | Only that KPI's report — if no pending KPIs remain for the portco |
| Approve All Staged (bulk) | All FM-flow reports for the portco — the bulk approve clears all pending KPIs across all reports |

---

### B. Portfolio Company (Portco) Upload Flow

The FM requests KPIs from a portco via magic link. `enable_portco_upload` = true.

| Step | Who | Action | Status Before | Status After |
|------|-----|--------|---------------|--------------|
| 1 | FM | Create shell + Send notification | — | **Link Sent** |
| 2 | Portco | Opens magic link, starts editing, saves draft | Link Sent | **Draft Saved** |
| 3 | Portco | Clicks "Submit Report" | Draft Saved | **Submitted** |
| 4 | System | Workbook import runs in background | Submitted | Submitted (import_status: pending → imported) |
| 5 | System | Fund team notified via email | Submitted | Submitted (fund_notified_at set) |
| 6 | FM | Reviews KPIs (approve/reject individual) | Submitted | **Submitted** (no change) |
| 7 | FM | Clicks "Close Report" | Submitted | **Reviewed** |

---

## Button Actions — What Each One Does

### 1. "Send upload request" / "Send Portco Notification"
- **Who sees it**: FM, on Shell Created reports with `enable_portco_upload` = true
- **What it does**: Emails the portco a magic link to upload KPIs
- **Status change**: Shell Created → **Link Sent**
- **Email sent to**: Portco users with "Kpi" tag (falls back to all portco users)

### 2. "Edit" (on report show page)
- **Who sees it**: FM and Portco (via magic link)
- **What it does**: Opens the report for editing — upload files, change KPI values
- **Status change on save**:
  - FM flow: If files present → **Submitted**; if no files → no change
  - Portco flow: If Shell Created or Link Sent → **Draft Saved**; otherwise no change
  - Forward-only: status never goes backward on a re-save

### 3. "Submit Report" (portco magic link page)
- **Who sees it**: Portco user only, on their magic link edit page
- **What it does**: Final submission — portco confirms they're done
- **Status change**: → **Submitted** (always, regardless of current status)
- **Also sets**: `submitted_at` timestamp, triggers background import job

### 4. Approve (individual KPI)
- **Who sees it**: FM, on individual KPI show page
- **What it does**: Approves that one KPI
- **Status change**: **None** — approving KPIs does NOT change report status

> **Product decision**: It should not change status, since some KPIs may still be missing, and the fund may want to resend a link for those. Exception: in FM flow, when the last pending KPI is approved, the report auto-reviews to Reviewed.

### 5. Reject (individual KPI)
- **Who sees it**: FM, on individual KPI show page
- **What it does**: **Destroys** that KPI (deletes the row permanently)
- **Status change**: **None** — rejecting KPIs does NOT change report status

> **Product decision**: Rejecting a few KPIs does not change status. It sends a notification to the portco, with a list of rejected KPIs, asking them to connect with the fund on next steps. *(New feature — not yet implemented.)*

### 6. "Approve All Staged" (from KPI grid view dropdown)
- **Who sees it**: FM, on KPI reports grid view
- **What it does**: Approves all unapproved KPIs for that portfolio company in bulk
- **Status change**: **None** (but in FM flow, if all KPIs are now approved, the report auto-reviews)

### 7. "Reject All Staged" (from KPI grid view dropdown)
- **Who sees it**: FM, on KPI reports grid view
- **What it does**: Destroys all unapproved KPIs. If the report becomes empty, it may auto-delete the report
- **Status change**: **None** (but report may be deleted if no KPIs remain)

> **Product decision**: When `enable_portco_upload` = true, on reject all, a reason for rejection has to be typed. And on reject all, resend the link to portco for upload with details of reason to reject specified on email. *(New feature — not yet implemented.)*

> When only a few KPIs are rejected, and balance are approved, keep the flow as is, where status does not change and the report is not marked as closed. In this case, simply a list of all rejected KPIs is shared with the portco with a revised link to upload the KPIs (same as reject all).

> Only difference here, we will have a tracker counting and defining all KPIs that are rejected, the fund can then look at it once done, and choose to add a reason and notify the portco of the KPIs that are rejected and reason for reject. *(New feature — not yet implemented.)*

> When such a notification is sent, the notification should specify that the entire excel can be re-uploaded, where the platform will identify new/changed values, and same values will remain unchanged.

### 8. "Close Report"
- **Who sees it**: FM, only on portco flow reports (`enable_portco_upload` = true) when report has KPIs and status is not yet Reviewed
- **What it does**:
  1. Approves ALL remaining unapproved KPIs for the portfolio company
  2. Sets status to **Reviewed**
- **Status change**: → **Reviewed**
- **Important**: This is the ONLY way to reach Reviewed status in portco flow. Approve All alone does NOT set Reviewed.

> **Product decision**: Close Report should stay for portco uploads only. FM can edit and re-upload at any time anyway. In FM flow, the report auto-reviews when all KPIs are approved — no Close Report button needed.

### 9. "Reopen & ask to re-upload"
- **Who sees it**: FM, only on portco flow reports (`enable_portco_upload` = true) when status is Submitted or Reviewed
- **What it does**:
  1. Resets status to **Link Sent**
  2. Clears `submitted_at`, `import_status`, `fund_notified_at`
  3. Re-sends the magic link email to the portco
- **Status change**: Submitted/Reviewed → **Link Sent** ✅
- **Confirmation text**: "A notification will be shared to the portco asking them to reupload files and the status will change to Link Sent. Proceed?"
- **What changed (fix)**: Previously set status to Draft Saved. Now correctly sets to **Link Sent** because the portco receives a fresh magic link — they haven't started drafting yet.

### 10. "Refresh"
- **Who sees it**: FM, when report has uploaded files
- **What it does**: Re-runs the import job on the existing files (re-extracts KPIs)
- **Status change**: **None**

### 11. "Delete"
- **Who sees it**: FM with destroy permission
- **What it does**: Permanently deletes the entire KPI report and all its KPIs
- **Status change**: Report is gone

---

## Common Scenarios

### Scenario: FM rejects some KPIs and wants portco to fix them
1. FM reviews submitted KPIs → rejects the bad ones (they are deleted)
2. FM clicks **"Reopen & ask to re-upload"** → status goes to **Link Sent**, magic link re-sent
3. Portco receives email, uploads corrected file, submits → status goes to **Submitted**
4. FM reviews again

> **Product decision**: Rejecting a few KPIs does not change status. It sends a notification to the portco, with a list of rejected KPIs, asking them to reupload. *(New feature — not yet implemented.)*

### Scenario: FM approves all KPIs and closes the report (portco flow)
1. FM reviews KPIs → approves them individually or via "Approve All"
2. Status stays at **Submitted** (approve doesn't change status)
3. FM clicks **"Close Report"** → approves any remaining + sets to **Reviewed**

### Scenario: FM uploads KPIs themselves (no portco) — FM flow
1. FM creates report → **Shell Created**
2. FM uploads Excel + saves → **Submitted**
3. FM reviews, approves all KPIs → auto **Reviewed** (no Close Report needed)

### Scenario: FM uploads, approves some, rejects some (FM flow)
1. FM creates report → **Shell Created**
2. FM uploads Excel + saves → **Submitted**
3. FM approves 8 of 10 KPIs → still **Submitted** (2 pending)
4. FM rejects 2 remaining KPIs (they are deleted) → still **Submitted** (0 pending, but reject doesn't trigger auto-review — only approve does)
5. FM uploads corrected file, new KPIs are staged → still **Submitted**
6. FM approves all → auto **Reviewed**

### Scenario: Portco workbook import fails
1. Portco submits → **Submitted** (import_status: pending)
2. Import job fails → system sets status to **Draft Saved** (import_status: failed)
3. Portco gets notified, can try again

---

## What the Fixes Changed (Summary)

| Behavior | Before (broken) | After (fixed) |
|----------|-----------------|---------------|
| FM uploads Excel + saves | Stayed at Shell Created or jumped to Draft Saved | Correctly goes to **Submitted** |
| FM re-saves a Submitted report | Could regress to Draft Saved | Forward-only guard prevents regression |
| Reopen & ask to re-upload | Set to Draft Saved | Correctly sets to **Link Sent** |
| Close Report on FM flow | Visible for both FM and portco flow | Hidden for FM flow — auto-reviews when all KPIs approved |
| Reopen confirmation dialog | Said "back to Draft Saved" | Says "status will change to Link Sent" |

---

## Open Questions for Product — Resolved

| # | Question | Product Decision | Status |
|---|----------|-----------------|--------|
| 1 | **Reject + Reopen**: Should there be a combined "Reject and ask to re-upload" action? | **Yes** | Not yet implemented |
| 2 | **Partial reject without reopen**: Should there be a notification to the portco about rejected KPIs? | **Yes**, with the option for the fund to send the notification | Not yet implemented |
| 3 | **Close Report on FM flow**: Should Close Report appear for FM-only uploads? | **No** — portco uploads only. FM flow auto-reviews when all KPIs approved | ✅ Implemented |
| 4 | **Email recipients**: Should the fallback (all employees when none tagged "Kpi") be narrowed? | **No** — sending to all tagged as KPI and all users of portco when none are tagged as KPI is good | No change needed |

---

## New Features — Pending Implementation

### A. Reject All with reason + auto-reopen (portco flow)

When `enable_portco_upload` = true and FM clicks "Reject All Staged":
1. FM must type a **reason for rejection** (mandatory)
2. System **resends the magic link** to the portco (like Reopen does)
3. The **rejection reason is included in the email** to the portco
4. The email specifies that the entire excel can be re-uploaded — the platform will identify new/changed values, and same values will remain unchanged

### B. Rejection tracker + notify (partial reject)

When only some KPIs are rejected and others are approved:
1. Status does **not** change — the report is not marked as closed
2. A **rejection tracker** counts and lists all rejected KPIs
3. The FM reviews the tracker once done, **adds a reason** for rejection
4. The FM **triggers a notification** to the portco (not automatic — FM chooses when to send)
5. The notification includes the list of rejected KPIs, the reason, and a revised upload link
6. The notification tells the portco: "You can re-upload the entire excel — the platform will identify new/changed values, and same values will remain unchanged"

### C. Combined "Reject and ask to re-upload" action

A single button that rejects selected KPIs AND reopens the report in one action, instead of requiring two separate steps (reject, then Reopen).
