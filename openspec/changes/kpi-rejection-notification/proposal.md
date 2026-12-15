# KPI Rejection Notification — Proposal

> **Audience:** Business team, product, QA — non-technical.
> **Companion document:** Design: [design.md](design.md)

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- When an FM rejects KPIs (individually or in bulk), the portco has **no way to know** which KPIs were rejected or why
- The rejected KPI rows are permanently destroyed — there's no record of what was rejected
- The FM has to communicate rejection details outside the platform (email, WhatsApp, phone call)
- Product has decided that the platform should handle this communication: the FM should be able to notify the portco with a list of rejected KPIs, a reason, and a link to re-upload

---

## What Changes

Three new capabilities, in order of priority:

### Capability 1: Rejection tracker (client-side)

As the FM reviews KPIs on the grid view and rejects some, the system **tracks the rejected KPIs in the browser** (using `sessionStorage`). A small panel or badge shows the running count: "3 KPIs rejected this session."

This tracking is:
- **Client-side only** — no new database tables, no backend storage
- **Per browser tab** — `sessionStorage` is scoped to the tab, so each tab has its own list
- **Cleared automatically** — when the FM sends the notification, or closes the tab
- **Survives page navigation** — `sessionStorage` persists across Turbo navigations and hard reloads within the same tab

### Capability 2: Rejection summary + notify (partial reject)

After the FM is done reviewing (some rejected, some approved), they see a **summary panel** showing:

```
┌──────────────────────────────────────────────────────────────┐
│ Rejected KPIs (3)                                         ✕  │
│                                                              │
│  • Revenue — Sep 2026 (Quarter) — ₹12,50,000                │
│  • EBITDA — Sep 2026 (Quarter) — ₹3,20,000                  │
│  • Net Income — YTD 2026 — ₹8,00,000                        │
│                                                              │
│  Reason for rejection:                                       │
│  ┌────────────────────────────────────────────────────────┐  │
│  │ Revenue figure does not match audited financials.      │  │
│  │ Please re-check Q3 numbers against the P&L statement.  │  │
│  └────────────────────────────────────────────────────────┘  │
│                                                              │
│  ℹ The portco will receive an email with this list and a     │
│    link to re-upload. They can upload the entire excel —     │
│    unchanged values will be preserved.                       │
│                                                              │
│                            [Cancel]  [Notify portco]         │
└──────────────────────────────────────────────────────────────┘
```

Key points:
- **One reason for the whole batch** — not per-KPI. The FM types a single explanation.
- **FM triggers the notification manually** — the email is NOT sent automatically on reject. The FM reviews the list, writes the reason, and clicks "Notify portco."
- **The notification clears the tracker** — after sending, the rejection list is cleared from `sessionStorage`.

### Capability 3: Reject All with reason + auto-reopen (portco flow)

When `enable_portco_upload` = true and the FM clicks "Reject All Staged":

1. A modal appears asking for a **mandatory rejection reason**
2. On confirm: all pending KPIs are destroyed (same as today)
3. The report is **automatically reopened** (same as clicking "Reopen & ask to re-upload" — status → Link Sent, magic link re-sent)
4. The portco receives an email with:
   - The rejection reason
   - A magic link to re-upload
   - Text: "You can re-upload the entire excel — the platform will identify new/changed values, and same values will remain unchanged"

This combines what today requires two separate actions (Reject All + Reopen) into one.

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|--------|------|-------------|
| FM | Fund manager | Reviews KPIs, rejects bad ones, writes reason, triggers notification |
| Portco user | Portfolio company employee | Receives notification email with rejected KPIs list and re-upload link |

### The journey — Partial reject with notification

```
┌─────────────────────────────────────────────────────────────────┐
│ FM reviews KPIs on grid view                                    │
│                                                                 │
│  ✓ Approve Revenue Q3        (approved)                         │
│  ✗ Reject EBITDA Q3          → added to rejection tracker       │
│  ✓ Approve OpEx Q3           (approved)                         │
│  ✗ Reject Net Income YTD     → added to rejection tracker       │
│                                                                 │
│  Tracker badge: "2 KPIs rejected"                               │
│                                                                 │
│  FM clicks tracker → sees summary panel                         │
│  FM types reason: "Numbers don't match audited P&L"             │
│  FM clicks [Notify portco]                                      │
│                                                                 │
│  → Email sent to portco with:                                   │
│    - List: EBITDA Q3 (₹3,20,000), Net Income YTD (₹8,00,000)   │
│    - Reason: "Numbers don't match audited P&L"                  │
│    - Magic link to re-upload                                    │
│    - "Upload the entire excel — unchanged values preserved"     │
│                                                                 │
│  Tracker cleared. Report reopened (status → Link Sent) so       │
│  portco can re-upload.                                          │
└─────────────────────────────────────────────────────────────────┘
```

### The journey — Reject All with reason

```
┌─────────────────────────────────────────────────────────────────┐
│ FM clicks "Reject All Staged" on grid view (portco flow)        │
│                                                                 │
│  Modal: "Reject all 15 pending KPIs for Acme Pvt Ltd?"          │
│         Reason (required): [________________________]           │
│                             [Cancel] [Reject & notify portco]   │
│                                                                 │
│  → All 15 KPIs destroyed                                       │
│  → Report reopened (status → Link Sent)                         │
│  → Email sent to portco with:                                   │
│    - "All submitted KPIs were rejected"                         │
│    - Reason from the modal                                      │
│    - Fresh magic link to re-upload                              │
│    - "Upload the entire excel — unchanged values preserved"     │
│                                                                 │
│  Status: Link Sent. Portco re-uploads.                          │
└─────────────────────────────────────────────────────────────────┘
```

---

## User Stories

### US-1: Track rejected KPIs during review

**As a** fund manager reviewing KPIs on the grid view,
**I want** the system to keep track of which KPIs I reject during this session,
**So that** I can see a summary of all rejections before notifying the portco.

**Acceptance criteria:**
- Each time I reject a KPI (individual X button on grid), the KPI name, period, and value are saved to `sessionStorage`
- A badge or counter shows how many KPIs I've rejected this session (e.g., "3 rejected")
- The tracker is scoped to one portfolio company — rejecting KPIs for a different portco starts a separate list
- Closing the browser tab clears the tracker
- Sending the notification clears the tracker

### US-2: Review and notify portco of rejected KPIs

**As a** fund manager who has rejected some KPIs,
**I want** to see a summary of all rejected KPIs and send one notification to the portco,
**So that** the portco knows exactly what was rejected and why, and can re-upload.

**Acceptance criteria:**
- Clicking the rejection tracker opens a summary panel showing each rejected KPI (name, period, value)
- A single text box allows me to enter a reason for the batch (not per-KPI)
- The reason is required — cannot send without it
- Clicking "Notify portco" sends one email to the portco with:
  - List of rejected KPIs (name, period, value)
  - The reason text
  - A magic link to re-upload
  - Text explaining they can upload the entire excel and unchanged values will be preserved
- After sending, the tracker is cleared
- After sending, the report is reopened (status → Link Sent) so the portco can edit and re-submit

### US-3: Reject All with mandatory reason and auto-reopen

**As a** fund manager reviewing a portco-submitted report,
**I want** to reject all pending KPIs with a reason and automatically reopen the report,
**So that** the portco receives one email with the reason and a fresh upload link.

**Acceptance criteria:**
- Only available when `enable_portco_upload` = true
- Clicking "Reject All Staged" shows a modal with a mandatory reason text box
- On confirm: all pending KPIs for the portco are destroyed
- The report is reopened (status → Link Sent, submitted_at/import_status/fund_notified_at cleared)
- The portco receives an email with the reason and a magic link
- The email says: "You can re-upload the entire excel — the platform will identify new/changed values, and same values will remain unchanged"

---

## UI Behavior

### Rejection tracker badge

| Where | What it shows | When visible |
|-------|-------------|-------------|
| Grid view page (below the header area, above the stat cards) | "N KPIs rejected" with a clickable warning button | When `sessionStorage` has at least one rejected KPI for the current portco |

### Summary panel

| Element | Description |
|---------|------------|
| Rejected KPI list | Table or list: KPI name, period (from the report), value |
| Reason text box | Single text area, required, placeholder: "Why were these KPIs rejected?" |
| Cancel button | Closes the panel, keeps the tracker data |
| Notify portco button | Sends the email, clears the tracker |

### Reject All modal (portco flow only)

| Element | Description |
|---------|------------|
| Count | "Reject all N pending KPIs for [Company]?" |
| Reason text box | Single text area, required |
| Cancel button | Closes modal, no action |
| Reject & notify portco button | Destroys KPIs, reopens report, sends email |

---

## What This Feature Does NOT Cover

| Excluded | Why |
|----------|-----|
| Per-KPI rejection reasons | Product decided: one reason for the whole batch |
| Persistent rejection history | Rejections are tracked client-side only; no long-term history stored |
| Automatic notification on reject | Product decided: FM manually triggers the notification |
| Soft-delete / undo rejection | KPIs are still permanently destroyed on reject |

---

## Behavior Rules

| Scenario | What happens |
|----------|-------------|
| FM rejects 3 KPIs individually on grid view | 3 KPIs destroyed, tracker shows "3 KPIs rejected" |
| FM clicks tracker badge → sees summary | Panel shows the 3 KPIs with name, period, value |
| FM types reason, clicks Notify portco | Email sent to portco, tracker cleared |
| FM rejects KPIs but closes tab without notifying | KPIs are still destroyed (same as today), no email sent, tracker lost |
| FM rejects KPIs for Portco A, then switches to Portco B grid | Tracker for Portco A remains in `sessionStorage`, Portco B gets its own tracker |
| FM rejects KPIs on KPI show page (not grid) | Same behavior — tracked in `sessionStorage` |
| FM clicks Reject All (portco flow) | Modal with reason → all KPIs destroyed, report reopened, email sent |
| FM clicks Reject All (FM flow) | Same as today — no reason required, no reopen, no email (FM flow has no portco to notify) |

---

## Email Template

### Partial reject notification

**Subject:** KPIs rejected for [Company] — [Period]

**Body:**
```
Hi,

The fund has reviewed the KPIs submitted for [Company] for [Period] and
rejected the following values:

  • Revenue — Sep 2026 (Quarter) — ₹12,50,000
  • EBITDA — Sep 2026 (Quarter) — ₹3,20,000

Reason: Revenue figure does not match audited financials. Please
re-check Q3 numbers against the P&L statement.

You can re-upload the entire excel file using the link below. The
platform will identify new and changed values — values that have not
changed will remain as they are.

[Upload KPIs →]

If you have questions, please contact the fund team directly.
```

### Reject All notification

**Subject:** KPIs rejected for [Company] — [Period] — please re-upload

**Body:**
```
Hi,

The fund has reviewed and rejected all submitted KPIs for [Company]
for [Period].

Reason: [reason from the modal]

Please re-upload your KPI data using the link below. You can upload
the entire excel file — the platform will identify new and changed
values, and values that have not changed will remain as they are.

[Upload KPIs →]

If you have questions, please contact the fund team directly.
```

---

## Impact

| Area | Change |
|------|--------|
| **Stimulus controller** | New controller: tracks rejected KPIs in `sessionStorage`, renders badge + summary panel |
| **Grid view partial** | Add rejection tracker badge, summary panel UI |
| **KPI show page** | Add rejection tracking on individual reject |
| **KpisController#reject** | Flash notice removed — the rejection badge is the feedback now |
| **KpisController#approve_all** | When `reject: true` and `enable_portco_upload`: require reason, auto-reopen, send email |
| **New endpoint** | `POST /kpi_reports/:id/notify_rejection` — receives KPI list + reason, sends email |
| **New mailer** | `KpiReportsMailer#rejection_notification` — the email template above |
| **KPI report show page** | No changes — the tracker lives on the grid view |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|----------|-----------|
| 1 | Where to store rejected KPI data during review? | `sessionStorage` — client-side, per-tab, no backend table needed |
| 2 | Per-KPI reason or batch reason? | One reason for the whole batch — simpler for the FM |
| 3 | Auto-notify on reject or manual? | Manual — FM triggers after reviewing the full list |
| 4 | Should Reject All (portco flow) auto-reopen? | Yes — combines two steps into one |
| 5 | Should Reject All (FM flow) require a reason? | No — FM flow has no portco to notify |
| 6 | Should rejected KPIs be soft-deleted? | No — still permanently destroyed (same as today) |

---

## FAQ

| Question | Answer |
|----------|--------|
| What if the FM rejects KPIs but doesn't send the notification? | The KPIs are still destroyed (same as today). The tracker data is lost when the tab closes. No email is sent. |
| What if the FM reloads the page? | `sessionStorage` survives reloads within the same tab. The tracker persists. |
| Can the FM undo a rejection? | No — same as today. KPIs are permanently destroyed. |
| Does this change the report status? | Yes — both partial reject notification AND Reject All reopen the portco report (status → Link Sent). FM-flow reports are unaffected. |
| Who receives the rejection email? | Same recipients as the portco notification — portco users with "Kpi" tag, falling back to all portco users. |
