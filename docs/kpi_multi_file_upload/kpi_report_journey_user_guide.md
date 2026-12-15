# KPI Report Journey — User Guide (Draft)

> **For**: Product discussion — explains the journey step bar feature for KPI reports.
> **Status**: Draft — reference for aligning on journey behavior and integration with status lifecycle.

---

## Table of Contents

1. [What Is the Journey?](#1-what-is-the-journey)
2. [Why It Was Built](#2-why-it-was-built)
3. [The 7 Steps — Explained](#3-the-7-steps--explained)
4. [What Reports Get a Journey](#4-what-reports-get-a-journey)
5. [How to Set It Up](#5-how-to-set-it-up)
6. [Who Sees It and Who Doesn't](#6-who-sees-it-and-who-doesnt)
7. [The "What's Needed Now" Panel](#7-the-whats-needed-now-panel)
8. [How Steps Move Forward](#8-how-steps-move-forward)
9. [How Steps Move Backward (Undo)](#9-how-steps-move-backward-undo)
10. [Who Gets Reminders and Notifications](#10-who-gets-reminders-and-notifications)
11. [Managed By — Assigning a Person to a Portco](#11-managed-by--assigning-a-person-to-a-portco)
12. [Close Report — The Finalizing Action](#12-close-report--the-finalizing-action)
13. [Send Completion Email — Optional Final Step](#13-send-completion-email--optional-final-step)
14. [End-to-End Walkthrough](#14-end-to-end-walkthrough)
15. [Fund Uploads vs Portco Uploads](#15-fund-uploads-vs-portco-uploads)
16. [What the Journey Doesn't Do](#16-what-the-journey-doesnt-do)
17. [Relationship to KPI Report Status](#17-relationship-to-kpi-report-status)
18. [FAQ](#18-faq)

---

## 1. What Is the Journey?

The KPI Report Journey is a **visual step bar** that appears at the top of a KPI report's show page. It shows the fund manager exactly where the report stands — which tasks are done, which one is current, and what's coming next.

It looks like this:

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ Acme Pvt Ltd - 30/09/2026                     [Edit] [Close report] [Delete]│
│                                                                              │
│  ✓ Set up KPI mappings  ✓ Send upload request  ✓ Submit KPIs                │
│  ✓ Import workbook  ● Approve or reject KPIs  ○ Close report                │
│                                                                              │
│  What's needed now — Approve or reject KPIs                 Owner: Priya S. │
│  214 KPIs across 31 periods await a decision                                │
│  [Review pending KPIs]                                                       │
└──────────────────────────────────────────────────────────────────────────────┘
```

Think of it like a shipping tracker for a package: "Order placed ✓ → Shipped ✓ → Out for delivery ● → Delivered ○". Except here, it tracks a KPI report from creation through submission, import, review, and closure.

The journey is part of a broader pattern in CapHive — capital calls, distributions, and investor KYC already have journeys. KPI reports are the fourth kind.

---

## 2. Why It Was Built

### The problem before

Before the journey (implemented October 2026), tracking where a KPI report stood required checking multiple places:

- **Status badge** on the report page — is it Shell Created, Link Sent, Submitted...?
- **Import badge** — did the workbook import succeed or fail?
- **Pending KPIs grid** — are there still unapproved values? How many?
- **Email inbox** — did the portco submit? Was the import notification received?
- **Mental tracking** — has someone started reviewing? Who's responsible?

For a fund managing 30+ portfolio companies, each with quarterly KPI submissions, this was a lot of mental overhead. There was no single place that answered: "What do I need to do next for this report?"

### What the journey solves

The journey consolidates all of this into **one glance**:

- Which steps are complete (✓)
- What's needed right now (● with a description and action button)
- Who is responsible (the owner shown in the panel)
- What's left to do (○)
- If anything went backward (↺)

It also powers **automated reminders** — when a step stalls for too long, the responsible person gets an email nudge.

### How it's built

The journey is built on top of CapHive's existing **Workflow** system (the same infrastructure that powers capital call and KYC journeys):

- A **workflow template** defines the steps (a "KPI Report Review" template with 6 or 7 steps)
- An **auto-assignment rule** attaches the template to every new requested KPI report
- A **WorkflowEvaluator** checks each step against the report's data to determine if it's done
- **WorkflowChecks** are small Ruby classes — one per step — that ask a single yes/no question ("Does this portco have KPI mappings?", "Has the report been submitted?", etc.)
- The result is rendered as a step bar on the report page

The journey is **advisory only** — it never blocks any action. Every KPI button works exactly the same whether the journey is configured or not. The journey just shows you where things stand.

---

## 3. The 7 Steps — Explained

### Step 1: Set up KPI mappings

**What it checks**: Does the portfolio company have at least one KPI mapping configured? (Computed/formula mappings don't count — they derive from real mappings.)

**Why this step exists**: Without KPI mappings, the import job can't match workbook columns to KPI names. If a portco submits a workbook but has no mappings, the import finds nothing to extract. This step ensures the prerequisites are in place before any data arrives.

**Done when**: The portco has at least one non-computed KPI mapping.

**Goes back when**: The last mapping is deleted. (If someone deletes all mappings after KPIs have been imported, the step reverts to current.)

**What the panel shows when current**: "No KPI mappings — imports will find nothing" with a button **[Open KPI mappings]** that takes the FM to the stakeholder's KPI Mapping tab.

---

### Step 2: Send upload request

**What it checks**: Has the portco been sent the magic link email for this report?

**Why this step exists**: The fund needs to formally request KPIs from the portfolio company. This step tracks whether that request has been made — the portco can't upload if they haven't received the link.

**Done when**: The upload link was sent (the `link_sent_at` field is set on the report).

**Not applicable when**: The fund uploads the KPIs directly (FM flow, `enable_portco_upload = false`). In that case, the step shows "n/a — Uploaded by the fund" because there's no portco to notify.

**What the panel shows when current**: A prompt to send the upload request, with the **[Send upload request]** button (which clicks the actual "Send upload request" button on the report page).

---

### Step 3: Submit KPIs

**What it checks**: Has the portco submitted their workbook?

**Why this step exists**: After the portco receives the magic link, we need to track whether they've actually completed and submitted their KPI data. This is the main "waiting on the portco" step.

**Done when**: The portco clicked "Submit Report" on the magic link page.

**Not applicable when**: The fund uploads directly (same as step 2).

**Goes back when**:
- The FM clicks "Reopen & ask to re-upload" (sending the report back to the portco)
- A portco submission's workbook import fails (the system reopens the report for the portco to try again)

**What the panel shows when current**: "Waiting for the portfolio company to submit" — there's no button for the FM here because this step is on the portco.

---

### Step 4: Import workbook

**What it checks**: Did the workbook import without blocking errors, and does the report have KPIs?

**Why this step exists**: After submission, a background job (`ImportKpiWorkbookJob`) processes the workbook. This can take a few seconds to a minute. This step tracks whether that processing completed successfully.

**Done when**: The workbook was imported without blocking errors AND the report has at least one KPI row.

**Goes back when**:
- The report's KPIs are all deleted (by rejection or manual deletion)
- Every KPI on the report was rejected

**What the panel shows when in progress**: "Import running" (the background job is processing). Once done, the step passes automatically and the page updates live without a reload.

---

### Step 5: Approve or reject KPIs

**What it checks**: Are there any unapproved KPIs remaining for this portfolio company?

**Why this step exists**: After import, the KPIs are staged as unapproved. The FM needs to review each one (or bulk-approve) to make the data official. This step tracks whether that review is complete.

**Important detail**: This step checks **all periods** for the portfolio company, not just the current report's period. A single workbook upload can stage KPIs across many reports (one per period found in the file — e.g., Jan, Feb, Mar, YTD, Year). The "Approve or reject KPIs" step on any one of those reports counts the **total** pending KPIs across all of them.

**Done when**: No unapproved KPIs remain for this portco in this fund (across all periods).

**Goes back when**: A KPI is unapproved (the "Unapprove" action on an individual KPI reverses a previous approval).

**What the panel shows when current**: "214 KPIs across 31 periods await a decision" with a button **[Review pending KPIs]** that opens the KPI grid view filtered to this portco with pending values highlighted.

---

### Step 6: Close report

**What it checks**: Has someone clicked "Close Report" on this report?

**Why this step exists**: There's a deliberate separation between "all KPIs reviewed" (step 5) and "report finalized" (step 6). The FM might want to approve all KPIs, verify the numbers in dashboards, and only then officially close. This step is the final sign-off.

**Done when**: Someone clicked "Close Report" (which also approves any remaining KPIs and sets status to Reviewed).

**Goes back when**: The report is reopened ("Reopen & ask to re-upload").

**What the panel shows when current**: A prompt to close the report, with the **[Close report]** button that clicks the actual "Close report" button on the page.

---

### Step 7: Send completion email (optional)

**What it checks**: Has someone clicked "Send completion email" on this report?

**Why this step exists**: Some funds have a workflow where specific people (a senior partner, a compliance team, an operations head) need to be formally notified when a portco's KPIs are fully reviewed and closed. This step allows that notification to be part of the tracked journey.

**This step is NOT included by default.** A company admin must add it to the KPI Report Review workflow template under Company → Workflows → open the template → Add Step → Kind: "System", Check: "Send completion email", and pick the Actors who should receive it.

**Done when**: Someone clicked "Send completion email" on the report page.

**Goes back when**: Any earlier step is undone (e.g., the report is reopened). When this happens, the completion email record is cleared and the button comes back — so after the report is re-completed, the email can be sent again.

**What the panel shows when current**: The **[Send completion email]** button, which sends a "KPIs for [Company] — [Period] are complete" email to the designated recipients.

---

## 4. What Reports Get a Journey

### Reports that DO get a journey

A journey is started when a KPI report is **explicitly requested** through one of these entry points:

1. **New KPI Report screen** — FM creates a report manually
2. **Send Portco Notification** — FM sends a request to a portco (including for a period that an earlier upload already created a report for)
3. **Scheduled request** — an automated periodic request
4. **First workbook upload on a report** — when the FM uploads directly on a report that doesn't have a journey yet

### Reports that do NOT get a journey

Reports created as a **by-product of an import** do NOT get a journey. When a portco uploads a workbook with 3 years of history, the import job may create 30+ reports (one per period found in the file — Jan 2024, Feb 2024, ... plus YTD, Year, Budget variants). Only the **original requested report** (the one the workbook was uploaded on) gets a journey. The others are created silently.

This is by design — if every by-product report got a journey, a first upload could flood the FM with 30 step bars and 30 sets of reminders. Only the report they explicitly asked for is tracked.

### Reports that existed before setup

Reports that existed before KPI report journeys were enabled for the fund entity get **no journey retroactively**. Only reports requested after setup are tracked.

### Company's own reports

KPI reports for a company's own KPIs (where `portfolio_company_id` is nil — the company is tracking its own metrics, not collecting from a portco) do not get a journey.

---

## 5. How to Set It Up

### Initial setup (one-time, by a company admin)

1. Click the **company menu** (house icon in the top-left)
2. Navigate to **Workflows**
3. Click **Set up journeys**
4. Click **Set up KPI report journeys**

This creates:
- A **KPI Report Review** workflow template with the 6 standard steps
- An **auto-assignment rule** that gives every new requested KPI report this template

No existing reports are affected. Nobody is emailed. Only reports requested from this point forward get the step bar.

### Adding the completion email step (optional)

The "Send completion email" step is not included by default. To add it:

1. Go to Company → Workflows
2. Open the **KPI Report Review** template
3. Click **Add Step**
4. Set **Kind** to "System"
5. Set **Check** to "Send completion email"
6. Pick the **Actors** (employees who should receive the completion email)
7. Save

### Configuring reminder intervals

Each step in the template has a reminder interval. When a step stalls longer than this interval (e.g., 3 days), the system sends a reminder email to the step's owner. Configure these intervals by editing each step in the template.

---

## 6. Who Sees It and Who Doesn't

### Fund users see the journey

The step bar and "What's needed now" panel appear on the KPI report show page for fund users who have access to the report. They see:
- The step bar with marks (✓, ●, ○, ↺, n/a)
- The "What's needed now" panel with the current step description, owner, and action button
- Real-time updates — when the portco submits or the import finishes, the panel refreshes without a page reload

### Portco users do NOT see the journey

The portfolio company user sees nothing related to the journey. They only see:
- The status badge (Link Sent, Draft Saved, Submitted)
- Their edit/submit interface via the magic link
- "This report can no longer be changed" after submission

The journey is an internal tool for the fund team. The portco is unaware of it.

---

## 7. The "What's Needed Now" Panel

Below the step bar, a panel explains what the current step needs and provides a direct action button:

| Current step | Panel text | Action button |
|-------------|-----------|---------------|
| Set up KPI mappings | "No KPI mappings — imports will find nothing" | **Open KPI mappings** (goes to stakeholder's mapping tab) |
| Send upload request | "Send the upload request to [Company]" | **Send upload request** (clicks the button on the page) |
| Submit KPIs | "Waiting for [Company] to submit" | None (this is on the portco) |
| Import workbook | "Import running" or details about the import | None (automatic) |
| Approve or reject KPIs | "N KPIs across M periods await a decision" | **Review pending KPIs** (opens the grid in a new tab) |
| Close report | "All KPIs reviewed — close the report" | **Close report** (clicks the button on the page) |
| Send completion email | "Report closed — send the completion email" | **Send completion email** (clicks the button on the page) |

The panel also shows the **owner** — the person responsible for this step. See section 10 for how the owner is determined.

The "What's needed now" text is specific, not generic. For example, it says "214 KPIs across 31 periods await a decision" rather than just "Review KPIs."

---

## 8. How Steps Move Forward

Steps advance automatically when their condition is met. No one needs to manually check off a step — the system evaluates each step's condition against the report's current data.

| Trigger | Steps that advance |
|---------|-------------------|
| FM sends portco notification | Step 2 (Send upload request) |
| Portco clicks Submit Report | Step 3 (Submit KPIs) |
| Background import job completes successfully | Step 4 (Import workbook) |
| Last unapproved KPI for the portco is approved or rejected | Step 5 (Approve or reject KPIs) |
| FM clicks Close Report | Step 6 (Close report) |
| FM clicks Send completion email | Step 7 (Send completion email) |

**Live updates**: When a portco submits (step 3) or the import finishes (step 4), an FM who has the report page open sees the step bar update in real time — no page reload needed. This is powered by Turbo Streams (ActionCable).

**Cross-report awareness**: Step 5 (Approve or reject KPIs) checks pending KPIs across ALL reports of the portfolio company, not just the current one. A workbook can stage data on many reports (one per period). When the FM approves KPIs on any of those reports, step 5 on the journey-tracked report updates accordingly.

---

## 9. How Steps Move Backward (Undo)

Unlike the KPI report status (which is strictly forward-only except for explicit Reopen), journey steps CAN move backward when something is undone. This ensures the step bar never shows a step as complete when the work has actually been reversed.

| Undo action | Step that moves back | What happens |
|------------|---------------------|--------------|
| Last KPI mapping deleted | Step 1 (Set up KPI mappings) | "No mappings" — the portco can't submit useful data |
| FM clicks "Reopen & ask to re-upload" | Step 3 (Submit KPIs) | The portco needs to re-submit |
| Workbook import fails | Step 3 (Submit KPIs) | The report is reopened for the portco to try again |
| All KPIs on the report are deleted or rejected | Step 4 (Import workbook) | "No KPIs" — there's nothing to review |
| A KPI is unapproved | Step 5 (Approve or reject KPIs) | There are pending KPIs again |
| Report is reopened | Step 6 (Close report) | The report is no longer finalized |
| Any earlier step undone | Step 7 (Send completion email) | The completion email record is cleared; it can be sent again once complete |

When a step moves back:
- All **later** steps that were marked as done are reset (they need to be re-done)
- The step mark changes from ✓ to ↺ (the "undone" mark — was done before but needs to be done again)
- The completion email record (`completion_notified_at`) is cleared, so the email can be sent again after the report is re-completed

---

## 10. Who Gets Reminders and Notifications

### Reminder emails

When a step stalls longer than the template's configured reminder interval, the system sends a reminder email. The recipient is determined by this priority:

1. **Managed by** — The portfolio company's designated manager (see section 11). If set, this person gets all reminders for this portco's reports, regardless of what the template says.

2. **Template step owner** — The person named as the step's Owner in the workflow template. This is the fallback if no Managed by is set.

3. **Employees tagged "Kpi"** — Every employee whose user record has the "Kpi" tag. This is the last resort — if neither a manager nor a step owner is configured.

4. **Nobody** — If none of the above resolves, nobody is emailed. The panel shows "Owner unavailable."

### Completion email recipients

The completion email (step 7) follows a similar priority but uses the step's **Actors** instead of Owner:

1. **Managed by** — The portco's manager
2. **Template step actors** — The employees named as Actors on the "Send completion email" step
3. **Employees tagged "Kpi"**

### Key principle

The Managed by field always wins. If a portco has a manager assigned, that person gets all reminders and completion emails, even if the template names someone else. This allows funds to assign different people to different portfolio companies without creating separate templates.

---

## 11. Managed By — Assigning a Person to a Portco

### What it is

"Managed by" is an optional field on a portfolio company's stakeholder record. It names the fund employee who is responsible for that portco's KPI process — the person who follows up, reviews submissions, and closes reports.

### Why it exists

A fund with 30 portfolio companies might have 5 different people managing them. Without Managed by, reminders would go to whoever the template names (the same person for all portcos) or to everyone tagged "Kpi" (everyone gets reminded about everything). Managed by allows targeted, per-portco assignment.

### How to set it

1. Go to Stakeholders → View Stakeholders
2. Open the portfolio company
3. Click Edit
4. Set the **Managed by** dropdown to the desired employee
5. Save

The dropdown shows all employees of the fund entity.

### What it affects

- **Journey reminders**: When a step stalls, the Managed by person is reminded (not the template owner)
- **Completion email**: The Managed by person receives it (not the template actors)
- **Journey panel**: The panel shows "Owner: [Managed by person]" for the current step

If Managed by is not set, the system falls back to the template's configured owner/actors, then to employees tagged "Kpi."

---

## 12. Close Report — The Finalizing Action

### What it does

"Close Report" is a button on the KPI report show page that performs two actions in one click:

1. **Approves ALL remaining unapproved KPIs** for the portfolio company — not just the KPIs on this report, but across ALL reports for this portco in this fund. A single workbook upload can stage data on many reports (one per period found in the file), and Close Report covers them all.

2. **Sets the report status to Reviewed** — the final status in the lifecycle.

### Why it's a separate step

The journey deliberately separates "all KPIs reviewed" (step 5) from "report closed" (step 6). The FM might want to:
- Approve all KPIs
- Check the dashboard to verify the numbers make sense
- Verify that growth calculations and percentage changes look correct
- Then officially close the report

This gap between approval and closure gives the FM a moment to verify before finalizing. Close Report is the official sign-off.

### The confirmation popup

When the FM clicks Close Report, a popup shows exactly what will happen:

```
┌──────────────────────────────────────────────────────────────┐
│ Close report                                              ✕  │
│ Immediate Actions                                            │
│ The following will happen when you click Close report        │
│  ✔ Approve pending KPIs  214 KPIs across 31 periods for Acme │
│  ✔ Mark reviewed         Sep 2026 is closed                  │
│                                     [Cancel] [Close report]  │
└──────────────────────────────────────────────────────────────┘
```

The FM sees the exact count of KPIs and periods that will be approved, so there are no surprises.

### When is it visible?

The Close Report button appears when:
- The report has at least one KPI (there's something to close)
- The report is NOT already at Reviewed status
- The user has the `mark_reviewed?` permission

It works for both FM-uploaded and portco-uploaded reports.

---

## 13. Send Completion Email — Optional Final Step

### What it is

An optional step that, when configured, adds a "Send completion email" button to the report page after it's been closed (Reviewed status). Clicking it sends an email to the designated recipients saying "KPIs for [Company] — [Period] are complete."

### Why it's optional

Not every fund needs a formal completion notification. Some teams just close reports and move on. Others have a process where a senior partner or compliance person needs to be formally told "this portco's KPIs are done for this period." The step is opt-in because it only adds value for teams with that workflow.

### Setting it up

1. Go to Company menu → Workflows
2. Open the **KPI Report Review** template
3. Click **Add Step**
4. Set Kind to "System", Check to "Send completion email"
5. Pick the **Actors** — the employees who should receive the email
6. Save

### How it works

1. The FM closes a report (step 6 completes)
2. The journey shows step 7 as current: "● Send completion email"
3. The report page shows a **Send completion email** button
4. The FM clicks it → the email is sent to the actors (or Managed by person)
5. Step 7 completes → all steps done, journey complete

### Re-sending after a reopen

If the report is reopened and then re-completed, the completion email record (`completion_notified_at`) is automatically cleared. The button comes back, and the email can be sent again. This ensures the recipient is always told about the **latest** completion, not a stale one.

### Who receives the email?

Same priority as reminders:
1. Managed by person
2. Step actors (configured when adding the step)
3. Employees tagged "Kpi"

The portco is never emailed by the completion email — it's internal to the fund team.

---

## 14. End-to-End Walkthrough

This walkthrough follows one real scenario from start to finish, showing how the journey tracks each phase.

### Setup

- **Fund**: Growth Fund
- **Portco**: Acme Pvt Ltd
- **Managed by**: Priya (a Growth Fund employee assigned to Acme)
- **Portco user**: Meera (Acme employee with magic link access)
- **Period**: Sep 2026 (Quarter)
- Acme has 40 KPI mappings configured
- KPI report journeys are set up with the completion email step (Actors: Rahul)

### Phase 1 — Requesting and submitting

**Day 1: FM sends the request**

The FM sends a KPI request for Acme, Sep 2026. The system creates a report shell and emails Meera the magic link.

```
Step bar:
  ✓ Set up KPI mappings    (Acme has 40 mappings)
  ✓ Send upload request    (link just sent)
  ● Submit KPIs            ← CURRENT: waiting for Meera
  ○ Import workbook
  ○ Approve or reject KPIs
  ○ Close report
  ○ Send completion email

Panel: "Waiting for Acme Pvt Ltd to submit"
Owner: Priya S.
```

**Day 3, 10:00 AM: Meera submits**

Meera opens the magic link, uploads a workbook with 31 periods (3 years of history), and clicks Submit Report. The import job starts.

```
Step bar:
  ✓ Set up KPI mappings
  ✓ Send upload request
  ✓ Submit KPIs            (just submitted)
  ● Import workbook        ← CURRENT: "Import running"
  ○ Approve or reject KPIs
  ○ Close report
  ○ Send completion email
```

**Day 3, 10:02 AM: Import finishes**

The import job creates 30 additional reports (one per period found in the workbook) and stages 214 KPIs. Only the Sep 2026 report (the requested one) has a journey — the other 30 do not.

Priya, who has the report page open, sees the step bar update live:

```
Step bar:
  ✓ Set up KPI mappings
  ✓ Send upload request
  ✓ Submit KPIs
  ✓ Import workbook        (imported, 0 errors)
  ● Approve or reject KPIs ← CURRENT
  ○ Close report
  ○ Send completion email

Panel: "214 KPIs across 31 periods await a decision"
       [Review pending KPIs]
Owner: Priya S.
```

### Phase 2 — Reviewing and closing

**Day 6: Reminder sent**

Nobody has reviewed the KPIs for 3 days (the template has a 2-day reminder interval). The system sends a reminder email to Priya (not Rahul, even though Rahul is the template owner — Managed by wins).

**Day 7: Priya reviews and closes**

Priya opens the grid view, rejects 4 incorrect KPIs, then goes to the report page and clicks Close Report. The popup says "Approve 210 KPIs across 31 periods for Acme."

```
Step bar:
  ✓ Set up KPI mappings
  ✓ Send upload request
  ✓ Submit KPIs
  ✓ Import workbook
  ✓ Approve or reject KPIs (all reviewed)
  ✓ Close report           (just closed)
  ● Send completion email  ← CURRENT

Panel: "Report closed — send the completion email"
       [Send completion email]
Owner: Priya S.
```

### Phase 3 — A correction, then completion

**Day 8: Meera reports a wrong figure**

Meera notices an error and contacts the fund. The FM clicks "Reopen & ask to re-upload." The journey moves **backward**:

```
Step bar:
  ✓ Set up KPI mappings
  ✓ Send upload request
  ↺ ● Submit KPIs           ← MOVED BACK (was ✓, now needs to be done again)
  ○ Import workbook
  ○ Approve or reject KPIs
  ○ Close report
  ○ Send completion email

Panel: "Reopened — waiting for Acme Pvt Ltd to re-submit"
Owner: Priya S.
```

Notice the ↺ mark on Submit KPIs — it was done before but was undone by the reopen. All later steps reset too.

**Day 9: Meera resubmits, Priya closes again**

Meera uploads a corrected workbook and submits. The import stages 12 changed values. Priya reviews, closes the report again, then clicks Send completion email.

```
Step bar:
  ✓ Set up KPI mappings
  ✓ Send upload request
  ✓ Submit KPIs
  ✓ Import workbook
  ✓ Approve or reject KPIs
  ✓ Close report
  ✓ Send completion email  ← ALL DONE

Journey complete.
```

The completion email goes to Priya (Managed by wins over Rahul, the step actor).

---

## 15. Fund Uploads vs Portco Uploads

When the FM uploads the KPIs directly (instead of requesting from the portco), the journey adapts:

```
Step bar (FM upload):
  ✓ Set up KPI mappings
  n/a Send upload request    (Uploaded by the fund)
  n/a Submit KPIs            (Uploaded by the fund)
  ✓ Import workbook
  ● Approve or reject KPIs  ← CURRENT
  ○ Close report
```

Steps 2 and 3 show as "n/a — Uploaded by the fund" because there's no portco to notify or wait on. The journey still tracks the import, review, and close steps.

---

## 16. What the Journey Doesn't Do

The journey is **advisory** — it shows progress but doesn't enforce rules. Specifically:

| What it doesn't do | Why |
|--------------------|-----|
| Block any action because a step isn't done | Journeys are informational. The FM can close a report without approving KPIs, skip steps, etc. |
| Show anything to portco users | The journey is for fund teams only. Portco users see the status badge and their upload interface. |
| Track by-product reports from imports | Only the requested report gets a journey. A workbook with 30 periods creates 30 reports silently. |
| Auto-send the completion email | The email is sent by clicking a button. The journey never sends mail automatically. |
| Choose different templates per portco | All portcos use the same "KPI Report Review" template. (Planned: add portco tags as a rule field.) |
| Retroactively add journeys to old reports | Only reports requested after setup get a journey. |
| Track company's own KPI reports | Only portfolio company KPI reports (where the fund collects from a portco) get journeys. |

---

## 17. Relationship to KPI Report Status

The KPI report **status** (Shell Created → Link Sent → Draft Saved → Submitted → Reviewed) and the **journey step bar** are separate systems that track the same lifecycle from different angles.

### Key differences

| | Status | Journey |
|---|--------|---------|
| **What it is** | A single field on the report (5 values) | A multi-step tracker (7 tasks) |
| **Who sees it** | Everyone (FM and portco) | Fund users only |
| **Is it required?** | Always present on every report | Optional — requires workflow setup |
| **Can it go backward?** | Only via explicit "Reopen" action | Yes — undo actions move steps back |
| **Granularity** | 5 states | 7 steps, with more detail within each |
| **Drives behavior?** | Yes — reminders, button visibility, portco access | Yes — reminders, panel content |

### How they map

| Status | Journey steps typically at |
|--------|--------------------------|
| Shell Created | Steps 1-2 in progress |
| Link Sent | Step 2 done, step 3 current |
| Draft Saved | Step 3 current (portco working) |
| Submitted | Steps 3-4 done, step 5 current |
| Reviewed | Steps 1-6 done, step 7 optional |

### Why both exist

The status is simple and universal — every report has one, it drives system behavior, and even the portco can see it. The journey provides more granularity for the fund team — within "Submitted" status, the journey can distinguish "import running" (step 4) from "214 KPIs awaiting review" (step 5) from "all reviewed, just need to click Close" (step 6).

---

## 18. FAQ

### General

**Q: Does the journey block any actions?**
No. Journeys are advisory only. Every KPI button and action works exactly the same whether the journey is configured or not. The journey just shows you where things stand.

**Q: What do portco users see?**
Nothing related to the journey. They see the status badge, their upload/submit interface, and "This report can no longer be changed" after submission. The step bar is for fund users only.

**Q: Can I have different journey templates for different portcos?**
Not currently. All portcos use the same "KPI Report Review" template. However, you can assign different people via the "Managed by" field on each portco, so reminders go to the right person.

### Setup

**Q: How do I add journeys to existing reports?**
You can't — only reports requested after setup get a journey. This was a deliberate choice because, at the time of implementation, KPIs in production held only trial data.

**Q: What happens if I delete the workflow template?**
Existing journeys on reports are archived but no new ones are created. It's recommended not to delete the template.

**Q: Do I need to tag employees with "Kpi"?**
Not if you use "Managed by" on each portco. The "Kpi" tag is the last-resort fallback for reminders. If every portco has a Managed by person, that person gets all reminders regardless of tags.

### Behavior

**Q: Why does "Approve or reject KPIs" count KPIs from other periods too?**
Because a single workbook upload stages KPIs across many reports (one per period in the file). The step considers the whole portco's pending queue, matching what "Approve All" and "Close Report" do.

**Q: What happens if I unapprove a KPI after closing the report?**
The journey moves backward — step 5 (Approve or reject KPIs) becomes current again. Step 6 (Close report) is still marked as done because the report status is still Reviewed. But if you then reopen the report, everything resets.

**Q: Can the completion email be sent more than once?**
Not in one cycle. After the first send, the button disappears. But if the report is reopened and re-completed, the record is cleared and the button comes back — so the email can be sent again for the new completion.

**Q: What happens if nobody resolves as the owner?**
If Managed by is empty, the template owner is empty, and nobody is tagged "Kpi" — nobody is emailed. The panel shows "Owner unavailable." Configure at least one of these to ensure reminders work.
