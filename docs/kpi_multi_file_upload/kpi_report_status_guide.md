# KPI Report Status — How It Works

## Overview

Every KPI report has a status that tracks where it is in the lifecycle. There are **5 statuses**, progressing left to right:

```
Shell Created → Link Sent → Draft Saved → Submitted → Reviewed
```

> **Note:** The multi-file upload feature did NOT change any status transition logic. All status behavior described here is pre-existing.

---

## The Two Workflows

### Workflow 1: Portco Upload (fund creates shell, portco fills it in)

This is the main workflow. The report has `enable_portco_upload = true`.

| Step | Who | What happens | Status becomes |
|------|-----|-------------|---------------|
| 1 | Fund | Creates a shell report for a portfolio company | **Shell Created** |
| 2 | Fund | Clicks "Send upload request" — portco gets a magic link email | **Link Sent** |
| 3 | Portco | Opens magic link, uploads their Excel files, clicks Save | **Draft Saved** |
| 4 | Portco | Reviews validation, acknowledges warnings, clicks "Submit Report" | **Submitted** |
| 5 | Fund | Reviews extracted KPIs, approves values, clicks "Close report" | **Reviewed** |

### Workflow 2: Fund Uploads Directly (no portco involvement)

The fund handles everything. The report has `enable_portco_upload = false`.

| Step | Who | What happens | Status becomes |
|------|-----|-------------|---------------|
| 1 | Fund | Creates a new KPI report | **Shell Created** |
| 2 | Fund | Uploads Excel files, fills in details, clicks Save | **Draft Saved** |
| 3 | Fund | Reviews extracted KPIs, clicks "Close report" | **Reviewed** |

No "Link Sent" or "Submitted" in this flow — the fund skips those steps.

---

## What Each Status Means

### Shell Created (grey badge)
- Report exists but nobody has worked on it yet
- Just a placeholder with metadata (period, portfolio company, KPI mappings)
- Set automatically when a report is created

### Link Sent (blue badge)
- The portco was emailed a magic link to upload their KPI files
- Only applies to portco-upload reports
- Set when the fund clicks "Send upload request"

### Draft Saved (yellow badge)
- Someone saved the report form at least once
- The report is a work-in-progress
- Set on the first Save (from Shell Created or Link Sent)

### Submitted (green badge)
- **The big gate** — portco clicked "Submit Report"
- Portco is **locked out** — they see a read-only confirmation page and cannot make changes
- KPI extraction runs in the background
- Fund gets notified that the portco submitted
- Automated reminders stop for this report

### Reviewed (blue/primary badge)
- Fund clicked "Close report" — all KPIs are approved
- This is the final state
- "Send completion email" button appears
- Fund can still reopen if needed (sends report back to Draft Saved)

---

## What Permissions Change at Each Status

| Capability | Shell Created | Link Sent | Draft Saved | Submitted | Reviewed |
|-----------|:---:|:---:|:---:|:---:|:---:|
| Portco can edit | Yes | Yes | Yes | **No** | **No** |
| Fund can edit | Yes | Yes | Yes | Yes | Yes |
| Reminders sent to portco | Yes | Yes | Yes | No | No |
| "Send upload request" button | Yes | No | No | No | No |
| "Reopen" button | No | No | No | Yes | Yes |
| "Close report" button | Yes | Yes | Yes | Yes | No |
| "Send completion email" button | No | No | No | No | Yes |

**Key takeaway:** The first three statuses (Shell Created, Link Sent, Draft Saved) are functionally identical in terms of permissions. The only real gate is **Submitted** — that's when the portco loses access.

---

## Known Behavior: Status Jump on Fund Edit

When a fund admin edits a portco-upload report (Workflow 1) and clicks Save — even if they only changed metadata like the period or date — the status jumps from "Shell Created" or "Link Sent" to "Draft Saved."

This is **cosmetic only** — no permissions or behavior change. However, it can look like the portco started working when they haven't.

This is **pre-existing behavior** and was not introduced or modified by the multi-file upload feature. It is a product decision whether to change this.

---

## Multi-File Upload: What Changed and What Didn't

The multi-file upload feature added:
- Ability to upload multiple Excel files per KPI report
- File management on the Edit page (add, remove, reorder files)
- Per-file validation with coverage badges
- Aggregate coverage across all files

The multi-file upload feature **did NOT change**:
- Status transitions (Shell Created → Link Sent → Draft Saved → Submitted → Reviewed)
- When each status is set
- What permissions each status controls
- The portco lockout behavior on Submitted/Reviewed
- Reminder/notification logic based on status
