# Workflow Templates & Workflows User Guide

The **Workflow** feature lets you define reusable multi-step review and approval processes ("templates") and run them against any supported object in the platform — folders, stakeholders (investors and portfolio companies), investor KYC records, capital commitments, capital calls, capital distributions, KPI reports, and approvals. Actors assigned to each step respond via an email magic link or directly in the app, and the system advances through the steps automatically based on the quorum rule you configured. Every action is captured in an immutable audit trail.

> **Where to find it:** Company menu (the house icon at the top right) → [**Workflows**](/workflow_templates), with **New Template** at the top. Workflows are launched from the **Workflow** tab of a folder, KYC, commitment, capital call, capital distribution or approval; on a stakeholder's page use **Misc → Launch Workflow**. Needs the *Workflow Templates* feature (`enable_workflow_templates`) on your company and the company admin role.

---

## Table of Contents

1. [Key Concepts](#key-concepts)
2. [Roles & Permissions](#roles--permissions)
3. [Creating a Workflow Template](#creating-a-workflow-template)
4. [Configuring Steps](#configuring-steps)
5. [Managing Templates](#managing-templates)
6. [Supported Object Types](#supported-object-types)
7. [Assigning a Template to an Object](#assigning-a-template-to-an-object)
8. [Launching a Workflow](#launching-a-workflow)
9. [Tracking Progress — the Timeline View](#tracking-progress--the-timeline-view)
10. [How Actors Respond](#how-actors-respond)
11. [Quorum Rules & Step Resolution](#quorum-rules--step-resolution)
12. [Rejection Handling](#rejection-handling)
13. [Manual Controls — Reset, Archive, Remind](#manual-controls--reset-archive-remind)
14. [Auto-Reminders](#auto-reminders)
15. [Auto-Assignment Rules](#auto-assignment-rules)
16. [Locking Buttons Until a Workflow Resolves](#locking-buttons-until-a-workflow-resolves)
17. [Breadcrumb Workflow Indicator](#breadcrumb-workflow-indicator)
18. [Audit Trail & CSV Export](#audit-trail--csv-export)
19. [Worked Example](#worked-example)
20. [Frequently Asked Questions](#frequently-asked-questions)

---

## Key Concepts

| Term | Meaning |
|------|---------|
| **Workflow Template** | A named, reusable definition of steps, actors, and rules — the "blueprint." |
| **Step** | A single gate in the template. Has its own actors, quorum rule, allowed states, and rejection rule. |
| **Actor** | An internal user (employee of your organisation) assigned to respond to a step. |
| **State** | The label an actor submits (e.g., "Approved", "Rejected"). The first state in the list is the *passing* state; all others trigger the rejection rule. |
| **Quorum rule** | How many actors must respond before the step resolves: Any One, All, or Majority. |
| **Workflow Instance** | A single run of a template on a specific object. The template is snapshotted at launch so future edits do not affect the running workflow. |
| **Magic link** | A personalised, signed URL emailed to each actor so they can respond without logging in. It never expires by time; it stops accepting responses once the step is no longer current. |
| **Object type** | The kind of record a template applies to — Folder, Stakeholder (Investor), Investor KYC, Capital Commitment, Capital Call, Capital Distribution, KPI Report, or Approval. |
| **Auto-assignment rule** | A rule that automatically assigns a template (and optionally launches it) when a matching object is created or updated. |
| **Locked button** | A button on an object's page (identified by its label, e.g. "Approve") that a template disables while the object's workflow is incomplete or has failed. |

---

## Roles & Permissions

| Role | What they can do |
|------|-----------------|
| **Company Admin** | Create, edit, and delete workflow templates; configure auto-assignment rules; launch workflows (which assigns the template); reset and archive workflows and set a tiebreaker state; send manual reminders; export audit trails. |
| **Other employees** | View templates and timelines, export audit trails, and respond to steps they are an actor on — both in-app and via magic link in email. |

---

## Creating a Workflow Template

1. Open Company menu → [**Workflows**](/workflow_templates); you can also reach it from an object's **Workflow** tab → **Launch Workflow** → **Manage templates**.
2. Click **New Template**.
3. Fill in the template fields:

| Field | Description |
|-------|-------------|
| **Name** | Required. Must be unique within your organisation. |
| **Applies to** | Restricts this template to a specific object type (Folder, Investor, Investor KYC, Capital Commitment, Capital Call, Capital Distribution, KPI Report, or Approval; companies with open-ended funds also see Dealing order and Dealing date). Leave blank to allow it on any type. **Cannot be changed once it has been set.** |
| **Description** | Optional free text describing when to use this template. |
| **Auto-reminder interval (days)** | If set, actors who haven't responded will receive an automatic reminder email every N days. Leave blank to disable auto-reminders (individual steps can override this). |
| **Send email** | On by default. Emails approvers and step owners when a step needs them, sends reminders, and sends a note when a journey completes. Turning it off also silences workflows already running. |
| **Send WhatsApp** | Sends the same messages on WhatsApp, to your organisation's employees only and never to investors. Needs WhatsApp switched on for your organisation and on the employee's profile, with a phone number. |
| **Attach document to notification emails** | When enabled, the object's files are attached to step-activation emails (for folders and KYCs). |
| **Locked buttons** | Optional. A comma-separated list of button labels (e.g. `Approve, Edit`) to disable on the object's page while its workflow is incomplete or has failed. See [Locking Buttons Until a Workflow Resolves](#locking-buttons-until-a-workflow-resolves). |

4. Add at least one step (see [Configuring Steps](#configuring-steps)).
5. Click **Save**.

> **Tip:** Setting the "Applies to" type is strongly recommended. It prevents a KYC workflow from accidentally being launched on a folder, and enables auto-assignment rules to target the right objects.

---

## Configuring Steps

Each step in the template represents a sequential gate. Steps run in position order (1, 2, 3, …). You can add, edit, reorder, and delete steps from the template form. To reorder, change a step's number and save.

### Step fields

| Field | Description |
|-------|-------------|
| **Name** | Short label for this gate (e.g., "Legal Review", "CFO Sign-off"). |
| **Description** | Optional detail shown to actors when they respond. |
| **Allowable states (comma-separated)** | Response options (e.g., `Approved, Rejected, Needs More Info`). **The first state is always the passing state** — resolving to it advances the workflow to the next step. All other states trigger the rejection rule. |
| **Quorum rule** | See [Quorum Rules](#quorum-rules--step-resolution). |
| **On reject** | What happens when the step resolves to a non-passing state. See [Rejection Handling](#rejection-handling). |
| **Go to step #** | Only used when *On reject* is "Go to step N". Enter the target step position. |
| **Reminder interval override (days)** | Overrides the template-level default for this step. Set to 0 to disable reminders on this step. Leave blank to inherit the template default. |
| **Email actors when this step becomes active** | Untick to skip the "Action Required" email when the step starts. |
| **Actors** | Internal users assigned to this step: your organisation's employees and its Fund Advisors (marked **(Fund Advisor)**). Advisors get the step's emails and reminders wherever they are working; to respond in the app they switch into your organisation. Anyone else is refused with "All actors must be staff of this organisation (employees or Fund Advisors)". The **Owner** list follows the same rule. |

### Step kinds (journeys)

A step can be completed in one of three ways, chosen with **Kind** at the top of the step form:

| Kind | Completed when | Fields used |
|---|---|---|
| **Human** | the actors vote, as described above (the default; every existing step is human) | allowable states, quorum, on reject, actors |
| **System** | its **Check** finds the data in place, e.g. "every call notice is approved". Nobody votes | Check, Skip when, Owner (and **Actors** for the KPI report's *Send completion email* check — they are who it emails) |
| **Acknowledge** | one person with edit rights on the record clicks **Mark reviewed** | Check, Skip when, Owner |

A template that contains a system or acknowledge step is a **journey**: CapHive works out which step it is on from the record's data every time the record is opened, every 15 minutes, and when someone undoes earlier work, so it can move forwards and backwards on its own. Journeys exist for capital calls, capital distributions, investor KYCs and KPI reports, and are added from **Set up journeys** on the Workflow Templates page; see the [Capital Calls guide](capital_calls_user_guide). The KPI report journey (**KPI Report Review**) is seeded from **Set up journeys** for funds that use KPIs; see [KPI Management & Workbook Upload](kpi_upload_user_guide#-tracking-a-report-the-journey-step-bar).

| Field | Description |
|---|---|
| **Check** | The question that decides a system or acknowledge step. Only checks for the template's record type are offered. |
| **Skip when** | A check that makes the step "not applicable" for a particular record, e.g. notices on an imported call. |
| **Owner** | Who is reminded when a system or acknowledge step has waited longer than its reminder interval. Blank means the person who created the record — except on KPI reports, which have no recorded creator: there, blank means every employee tagged **Kpi**. On a KPI report journey the portfolio company's **Managed by** employee, when set, is reminded instead of this owner. |
| **Unlocks buttons** | Button labels this step unlocks once done. In this release that only adds a warning to those buttons' confirmations. |
| **Keep sign-off when moved back** | When earlier work is undone, votes and confirmations on later steps are reset unless this is ticked. |

In a journey, rejecting a human step does not end the workflow: the step stays current with the rejection note and the actors can vote again.

---

## Managing Templates

### Template list

The **Workflow Templates** list shows each template's name, its status (**Enabled** or **Disabled**), the object type it applies to, a numbered list of its steps, how many auto-assignment rules it has, and whether it attaches documents to emails. Each row has an edit (pencil), enable/disable (pause or play) and delete (bin) button. A disabled template's name is greyed out.

### Editing a template

Open [**Workflow Templates**](/workflow_templates), click the template name, then **Edit Template**. Changes to steps, actors and rules do **not** affect any workflow instances that are already running — those are locked to the snapshot taken at launch. The **Locked buttons** list is the exception: it is read from the live template, so a change applies to running workflows immediately.

Note that the **Applies to** type cannot be changed once the template has been saved.

### Enabling and disabling a template

Disabling retires a template without losing it or its history. Use the **Disable** button on the template's page, or the pause button on its row in the list; both ask you to confirm first, and the page then shows a **Disabled** banner.

While a template is disabled:

- **No new object is assigned to it, but its rules step aside rather than block.** Its auto-assignment rules stay exactly as they are and go **dormant**: a record they would have matched is passed down the chain, so the next matching rule for that record type applies instead. A record gets no template only when no enabled template's rule matches it. The rules resume their place the moment you enable the template again — nothing is edited or deleted.
- **For a journey template (capital calls, capital distributions, investor KYC) that means new records get no journey at all** — no step bar, no "What's needed now" panel and no task reminders.
- **It is not offered in the Launch Workflow dialog**, and a workflow cannot be launched on it even if an object was assigned to it earlier.
- **Workflows already running carry on unchanged.** A running workflow follows the snapshot taken when it launched, so its steps, actors, reminders and timeline are unaffected, and it can still be completed, reset or archived.
- **Nothing is deleted.** The template, its steps, its rules and every past run stay on the page, and **Enable** puts it straight back into use.

Enabling again applies to records created from then on; records created while the template was disabled are not given a workflow retrospectively.

```mermaid
flowchart TD
  A[New object created] --> B[Walk the rules for this type<br/>priority order, then oldest first]
  B --> C{Next rule in the chain}
  C -- Template disabled --> B2[Skip it — the rule is dormant<br/>carry on down the chain]
  B2 --> C
  C -- Template enabled, conditions match --> D[Template assigned]
  C -- No rules left --> Z[No template assigned<br/>no journey]
  D --> E{Rule set to auto-launch?}
  E -- Yes --> F[Workflow launched]
  E -- No --> G[Waits for Launch Workflow]
  H[Workflow already running] --> I[Unaffected by disabling<br/>runs from its launch snapshot]
```

On [**Workflow Templates**](/workflow_templates), the **Set up journeys** menu shows a journey kind as *disabled* rather than *set up* when its seeded templates have been disabled, because new records are getting no journey. Running the setup again never re-enables them — that stays your decision.

### Deleting a template

A template can only be deleted if:
- It is not currently assigned to any object.
- It has no workflow runs at all (active, complete, rejected, or archived).

If either condition is not met, you will see an error telling you to disable it instead. Archiving runs does not remove them, and there is no button to remove a template assignment from an object, so in practice a template that has ever been assigned or launched cannot be deleted from the UI — **disable** it, which stops it being used while keeping its history.

---

## Supported Object Types

Workflows can be run on any of the following record types:

| Object type | Where to find it |
|-------------|-----------------|
| **Folder** | Data room folders in the Documents section. |
| **Stakeholder (Investor)** | Stakeholder pages, including portfolio companies. |
| **Investor KYC** | KYC records under the Investors section. |
| **Capital Commitment** | Commitment records under a fund's investor list. |
| **Capital Call** | Capital call records under a fund's Capital Calls tab. |
| **Capital Distribution** | Capital distribution records of a fund. |
| **Approval** | Approval items in the Approvals section. |
| **KPI Report** | KPI reports of portfolio companies. Only requested reports get one (the reports an upload creates for other periods never do) — see [KPI Management & Workbook Upload](kpi_upload_user_guide#-tracking-a-report-the-journey-step-bar). |

When creating a template you can leave "Applies to" blank to allow the template on any type, or restrict it to one type for stricter governance. A type-restricted template cannot be assigned to the wrong kind of object.

---

## Assigning a Template to an Object

An object gets a workflow template assigned when a workflow is launched on it or when an auto-assignment rule matches it. Assignment can happen in these ways:

### 1. Manually at launch time

Open the object, go to its **Workflow** tab, and click **Launch Workflow** (on a stakeholder's page, **Misc → Launch Workflow**). The launch dialog's **Select Review Template** dropdown lists templates that apply to this object's type (or to any type); a template that has auto-assignment rules for the type is listed only if at least one rule matches this record. Selecting a template here both assigns it and immediately launches the workflow.

### 2. No separate assign screen

There is no edit or settings page for pre-assigning a template without launching, and no button to remove an assignment. Launching a different template on the object replaces the assignment.

### 3. Automatically via auto-assignment rules

Admins can configure rules on a template that automatically assign it (and optionally launch a workflow instance) when a matching object is created or updated. See [Auto-Assignment Rules](#auto-assignment-rules).

---

## Launching a Workflow

1. Open the object (folder, stakeholder, KYC, commitment, capital call, capital distribution, or approval).
2. Go to the **Workflow** tab (company admins only). On a stakeholder's page there is no tab: use **Misc → Launch Workflow**.
3. Click **Launch Workflow** (visible only when no workflow is currently active on this object and at least one template fits it).
4. Select the template in **Select Review Template**.
5. Click **Launch Workflow**.

**What happens immediately on launch:**
- The template is snapshotted — future edits to the template will not affect this run.
- The workflow instance is created and set to **Active**, at Step 1.
- Every actor assigned to Step 1 receives a step-activation email with a personalised magic link (if **Email actors when this step becomes active** is on for that step).

Only one workflow can be active on an object at a time.

```mermaid
sequenceDiagram
  participant Admin
  participant System
  participant Step1Actors

  Admin->>System: Launch Workflow (select template)
  System->>System: Snapshot template + steps + actors
  System->>System: Create Workflow Instance (Active, Step 1)
  System->>Step1Actors: Step-activation email with magic link
  Note over Step1Actors: Actors respond (in-app or via magic link)
  Step1Actors->>System: Submit state (e.g. Approved)
  System->>System: Evaluate quorum rule
  alt Quorum met — passing state
    System->>System: Advance to next step
    System->>Step2Actors: Step-activation email
  else Quorum met — non-passing state
    System->>System: Apply rejection rule (stop / previous step / restart / go to step N)
  end
```

---

## Tracking Progress — the Timeline View

Click the workflow link in the object's Workflow tab (or use the [breadcrumb indicator](#breadcrumb-workflow-indicator)) to open the full timeline page.

The header card shows:
- A button linking to the **workflow template** used, so you can quickly review the template definition.
- The date the workflow was launched.
- The current status badge (Active, Complete, Rejected, Archived).
- The name of the object the workflow is running on, linked back to that object's page.
- Admin action buttons (**Remind**, **Reset**, **Archive**) when the workflow is active.

### Step pipeline

The pipeline shows every step with a visual indicator:

- **Blue filled circle** — current active step.
- **Green check** — step has been resolved (passed).
- **Grey outline** — step not yet reached.

Completed steps show the resolved state badge plus the individual actor responses beneath them.

### Actor responses panel

Below the pipeline, a table lists every actor assigned to the current step:

| Column | Meaning |
|--------|---------|
| Actor | The assigned user's name. |
| Response | Their current state badge or "Pending" if they haven't responded. |
| When | How long ago they responded. |
| Note | Any free-text note they attached. |

### Tiebreaker panel

If every actor has responded and the quorum rule cannot resolve the step (no agreed state for **All**, no majority for **Majority**), a **Tiebreaker needed** alert appears. Company admins use the form in that alert to set the final state manually.

---

## How Actors Respond

### In-app response

Actors who are logged in will see a **Your Response** card on the workflow timeline view. They select a state and optionally add a note, then submit.

### Magic link (email)

Every step-activation email contains a personalised magic link. Actors click it and land on a lightweight page — no login required — where they:

1. See the object's name with a **View** button to open the full record in a new tab (so they can review it in context before responding).
2. Read the step description (if any).
3. Select a state using visual card buttons.
4. Optionally add a note.
5. Click **Submit Response**.

Magic links never expire by time; once the step is no longer current (or the workflow is no longer active) the link shows a "moved on" page with the actor's earlier response. Each actor can respond **once** per step — a second submission is refused with "has already responded to this step". Actors can respond again only if the step is reset, restarted or sent back.

```mermaid
sequenceDiagram
  participant R as Reviewer
  participant Email
  participant MagicLinkPage
  participant System

  System->>Email: Step-activation email with magic link
  Email->>R: Delivered
  R->>MagicLinkPage: Click magic link
  MagicLinkPage->>R: Show object name + View button + step description + state options
  R->>MagicLinkPage: Optionally click View to open the object in a new tab
  R->>MagicLinkPage: Select state + optional note → Submit
  MagicLinkPage->>System: Record response
  System->>System: Evaluate quorum, then advance if met
```

---

## Quorum Rules & Step Resolution

| Rule | Behaviour |
|------|-----------|
| **Any one** | The first actor to respond resolves the step immediately. |
| **All** | Every actor must respond before the step can resolve; it resolves if they all agree, otherwise a tiebreaker is needed. |
| **Majority** | More than half of the actors must respond with the same state. Ties require an admin tiebreaker. |

**Resolution logic:** The step resolves to the passing state (first in the states list) if the quorum condition is met with that state. If a non-passing state meets the quorum, the rejection rule fires.

---

## Rejection Handling

| Rule | What happens |
|------|-------------|
| **Stop** | The workflow ends immediately with status **Rejected**. |
| **Previous step** | The workflow reverts to the immediately preceding step. Current responses are archived so actors can re-vote. At step 1, the workflow stops. |
| **Restart** | All responses across all steps are archived and the workflow resets to step 1. Step 1 actors are notified again. |
| **Go to step N** | The workflow jumps to the specified step (or ends as **Rejected** if step N does not exist). Current responses are archived. |

In every case, the actors of the step the workflow moves to are emailed.

---

## Manual Controls — Reset, Archive, Remind

These appear on the timeline view for company admins when a workflow is active (**Reset to Step 1** and **Archive** are also on the object's **Workflow** tab):

### Reset to Step 1

Resets the workflow to step 1, archives all current actor responses, and adds a "reset" entry to the audit trail. Step 1 actors **are** emailed again (if that step emails on activation).

### Archive

Ends the workflow immediately with status **Archived**. The full history is preserved.

### Remind (Send Reminder)

Immediately emails every actor on the current step who has not yet responded, with a fresh link. A reminder entry is written to the audit trail per actor; if everyone has responded, nothing is sent.

---

## Auto-Reminders

If `Reminder interval (days)` is set on the template (or overridden on individual steps), the system automatically sends reminder emails to pending actors on a daily background job.

**Logic:**
1. The job runs daily at 06:00.
2. For each active workflow, it checks the current step's effective reminder interval (the step override, or the template default).
3. If the interval has elapsed since the last automatic reminder (or the run's last change), it sends reminder emails to every actor who has not yet responded, and adds an audit-trail entry.

Setting the step's reminder interval to **0** disables auto-reminders for that step even if the template has a non-zero default.

**Limits that keep the volume down:**

- One person gets at most **3 reminders** about one step of one record. The count starts again if the step becomes current again.
- A step owner waiting on several records gets **one combined email** per company, not one per record. Approver reminders stay separate, because each carries its own sign-off link.
- The Investor KYC tasks **Set up KYC email** and **Preview the email** never send reminders.
- **Submit KYC** sends no reminder while the form is with the investor (sent or saved as a draft).

---

## Auto-Assignment Rules

Auto-assignment rules let you automatically assign a workflow template to an object the moment it is created or reaches a certain state — without any manual action from an admin.

### Where to configure rules

1. Go to **Workflow Templates** and open the template you want to auto-assign.
2. Scroll to the **Auto-assignment Rules** panel at the bottom of the template page.
3. Click **Add Rule**.

### Rule fields

| Field | Description |
|-------|-------------|
| **Applies to** | Inherited from the template's type. Read-only. |
| **Priority (lower number runs first)** | When multiple rules match, the one with the lowest priority number wins. |
| **Conditions** | Rows of **field / operator / value**, all of which must match. Add one with **Add condition**; remove one with its **✕**. With no rows the rule matches every object of the correct type (catch-all). See [How conditions work](#how-conditions-work). |
| **Automatically launch a workflow instance after assigning the template** | When ticked, a workflow instance is launched immediately after the template is assigned — no admin action required. |

A template with rules for a type also appears in the **Launch Workflow** dialog only for records that match at least one of its rules.

### Rule status — can this rule ever win?

Rules for one record type form a single chain across **every** template: they are walked in priority order (lowest number first, and oldest first where two share a priority), and the first rule that applies assigns its template. Nothing else is tried after that. Because the rules live on separate template pages, a rule that can never be reached looks exactly like one that fires every day — so each row in the **Auto-assignment Rules** table carries a **Status**:

| Status | Meaning | What to do |
|--------|---------|-----------|
| **Active** | The rule can win for some record. | Nothing. |
| **Dormant** | Its template is disabled, so the rule is skipped and the next matching rule for the type applies. | Nothing, unless you want the template back — **Enable** restores the rule's place in the chain untouched. |
| **Shadowed** | An earlier rule always matches first, so no record ever reaches this one. The badge names and links the rule that blocks it. | Open the blocking rule and either give it conditions, raise its priority number, or delete it. You cannot out-prioritise it from this side: the lowest priority number allowed is 0. |
| **No template** | The rule points at a template that no longer exists. | Delete the rule. |

A rule is called **Shadowed** only when an earlier rule is a catch-all (no conditions), or asks for exactly the same conditions. Two rules with different conditions both stay **Active**, even if one is in practice narrower than the other.

On [**Workflow Templates**](/workflow_templates), a warning appears above the list for any record type where **every** rule is dormant: *"New folders get no workflow"*. That is the one case where records match a rule and still end up with nothing, and it cannot be seen from any single template's page.

### How conditions work

Each condition is one row: pick a **field**, an **operator** and a **value**. Every row must match (AND); to match one thing *or* another, add two rules. A rule with no rows matches every new object of its type.

**Which fields you can pick.** The field list depends on the record type and your company:

- the fields you can search on for that record type, for example **Verified** and **Expiry date** on a KYC, **Imported** and **Percentage called** on a capital call, **Name** on a folder;
- **Form type** on KYCs and capital commitments, and **Fund** where the record has one, picked from your own company's form types and funds;
- every **custom field** on your company's forms for that record type, listed under **Custom fields** by its label. File, Header, Grid columns, Calculation and Check box custom fields are not offered.

Totals that CapHive adds up from other records after the record is created are not offered, because they are always 0 when the rule is checked: a capital call's call amount, fees and collected amount; a KYC's committed, called, collected and distributed amounts; a commitment's called, collected and distributed amounts; a distribution's distribution and gross amounts. A commitment's **Committed amount** is entered when it is created, so it is offered.

**Operators and values.** The value box matches the field: a dropdown for form types, funds, yes/no fields and custom fields with fixed options; a number box for numbers and amounts; the date picker for dates; a text box otherwise.

| Operator | Matches when… | Offered for |
|----------|--------------|-------------|
| **is** / **is not** | The field equals / does not equal the value. | All fields (yes/no fields offer **is** only) |
| **is one of** / **is not one of** | The field is / isn't one of several values. | Text, dropdowns |
| **contains** | The text contains the value. | Text; multi-select custom fields |
| **greater than** / **at least** / **less than** / **at most** | The number, amount or date compares as stated. | Numbers, amounts, dates |
| **is blank** / **is present** | The field is empty / has any value. No value is needed. | Text and custom dropdowns |

Amounts are in the fund's currency units, not cents: **at least 5000000** means five million. A record with no value for a field never matches **is**, **is not** or a comparison on that field; use **is blank** to catch it.

**View as JSON.** The **View as JSON** link under the rows shows the same conditions as text, for copying or bulk edits; **View as rows** goes back. The JSON is checked exactly like the rows.

**Checked on save.** **Save** refuses a condition that could never match, and says which row and why, for example *Condition 1: Unknown field "nationalty".*, *Condition 1: "greater than" can't be used with Form type.*, *Condition 1: Form type 999 is not one of this company's form types.*, *Condition 1: Ticket size needs a number.* or *The JSON is not a valid list of conditions.*

### When rules are evaluated

Rules are evaluated in two situations:

1. **When a new object is created** — immediately after it is saved for the first time.
2. **When an existing object is updated** — while rules exist for its type and the object does not already have a template assigned.

This means you can configure a rule like "assign the AML Remediation Review to any Investor KYC where **Verified** is **Yes**" and it will trigger both when a KYC is created already-verified and when an existing KYC is later marked as verified.

Once a template is assigned, the rule will not re-trigger on further updates — the object already has an assignment.

```mermaid
sequenceDiagram
  participant Object as Object (KYC / Folder / etc.)
  participant System
  participant Admin

  Object->>System: Created or updated
  System->>System: Check — already has a template assigned?
  alt Already assigned
    System->>System: Skip (no-op)
  else No template yet
    System->>System: Load rules for this entity + object type, ordered by priority
    System->>System: Evaluate each rule's conditions against the object
    alt A rule matches
      System->>System: Assign template to object
      alt auto_launch = true
        System->>System: Launch workflow instance
        System->>Admin: Step 1 actor emails sent
      else auto_launch = false
        System->>Admin: Template silently assigned (no instance yet)
      end
    else No rule matches
      System->>System: Skip (no-op)
    end
  end
```

### Example rules

| Use case | Type | Condition | Auto-launch |
|----------|------|-----------|-------------|
| Assign AML review to all verified KYCs | Investor KYC | **Verified** is **Yes** | No |
| Auto-launch IC vote on every new Approval | Approval | *(none — catch-all)* | Yes |
| Assign LP data room review to folders named "Q3 2026" | Folder | **Name** is **Q3 2026** | No |
| Give Fund IV KYCs of Indian nationals their own journey | Investor KYC | **Form type** is **Individual — Fund IV** and **Nationality** (custom field) is **India** | Yes |

---

## Locking Buttons Until a Workflow Resolves

Some templates need to prevent certain actions on an object until its review process finishes successfully — for example, blocking the **Approve** button on a capital call until its approval workflow completes, or blocking the **Edit** button on an investor KYC record while a review is in progress.

### How it works

When creating or editing a template, use the **Locked buttons** field to list one or more button labels — typed exactly as they appear on the object's page (e.g. `Approve`, `Edit`, `Delete`). Separate multiple labels with commas.

While an object's current workflow instance is:

- **Incomplete** — still in progress, or
- **Failed** — rejected,

every listed button appears greyed out and cannot be clicked. Hovering over a locked button shows a short message explaining that it is blocked by an unresolved workflow.

Once the workflow **completes successfully**, the buttons return to normal automatically — no admin action needed.

### Important notes

- **Opt-in per object.** An object that has never had a workflow launched against it is never locked, regardless of what a template's Locked buttons field says — the lock only takes effect once a workflow instance actually exists for that object.
- **Type the label exactly.** Match the button's on-screen text precisely, including capitalisation and spacing.
- **Currently available on:** Capital Call and Investor KYC pages, and only for buttons the page has marked as lockable (see the FAQ for the list). Other labels are ignored, and other object types (Folder, Stakeholder, Capital Commitment, Approval) do not yet support locking buttons this way.
- **Read from the live template.** Unlike steps and actors, the Locked buttons list is not snapshotted at launch, so editing it changes running workflows immediately.
- **This is a safeguard, not access control.** Locking a button changes what you see and can click on the page. It is meant to prevent accidental clicks during an in-progress review, not to serve as a security restriction.

---

## Breadcrumb Workflow Indicator

When you are viewing an object (folder, stakeholder, KYC, commitment, capital call, or approval) that has an **active workflow instance**, a small kanban icon appears in the breadcrumb bar at the top of the page. Clicking it takes you directly to the workflow timeline for that object, without having to navigate to the Workflow tab first.

The icon is not shown when there is no active instance.

---

## Audit Trail & CSV Export

Every actor vote and every system event (step advancement, rejection, reset, reminder) is recorded in an immutable audit trail at the bottom of the timeline view.

| Column | Meaning |
|--------|---------|
| When | Timestamp of the event (UTC). |
| Step | The step position this event belongs to. |
| Actor | Who submitted the vote (or "System" for automatic events). |
| State | The state submitted or resolved to. |
| Channel | How the response was submitted: Dashboard (in-app), Email magic link, or Auto reminder. |
| Note | Free-text note attached to the response. |

Archived responses (from resets or reverts) are shown with reduced opacity and an "archived" badge — preserved for audit but not counted toward the active quorum.

### Export to CSV

Click **Export CSV** in the audit trail card header to download the full history as a CSV file named `workflow_audit_<id>_<date>.csv`.

---

## Worked Example

**Scenario:** All newly verified investor KYC records should automatically go through an AML remediation review.

**Setup:**
1. Create a template "AML Remediation Review" with `Applies to = Investor KYC` and two steps: "AML Report Review" (states `Cleared, Escalate`, any one actor) and "Compliance Head Sign-off" (states `Approved, Rejected`, any one actor).
2. On the template's show page, add an auto-assignment rule with the condition **Verified** is **Yes**, auto-launch off, priority 0.

**What happens when a KYC is marked verified:**

```mermaid
sequenceDiagram
  participant Admin
  participant System
  participant ComplianceOfficer

  Admin->>System: Mark KYC "Jane Smith" as verified
  System->>System: after_update fires — check auto-assignment rules
  System->>System: Rule matches (verified = true, no template yet)
  System->>System: Assign "AML Remediation Review" to Jane Smith's KYC
  Note over System: auto_launch = false — no instance created yet
  Admin->>System: Opens Jane Smith's KYC → Workflow tab → Launch Workflow
  System->>System: Create Workflow Instance (Active, Step 1)
  System->>ComplianceOfficer: Step-activation email — "AML Report Review"
  ComplianceOfficer->>System: Submits "Cleared" via magic link
  System->>System: Any one quorum met → advance to Step 2
  System->>ComplianceOfficer: Step-activation email — "Compliance Head Sign-off"
  ComplianceOfficer->>System: Submits "Approved"
  System->>System: Workflow complete ✓
```

---

## Frequently Asked Questions

**What is the difference between a human, system and acknowledge step?**
A human step is completed by its actors voting. A system step completes on its own when its check finds the data in place, and an acknowledge step when one person clicks **Mark reviewed**. A template with system or acknowledge steps is a journey that CapHive keeps up to date from the record's data. See [Step kinds (journeys)](#step-kinds-journeys).

**Why did a journey step's votes disappear?**
Someone undid earlier work on the record, so sign-offs on later steps given before the change were reset, and their approvers were emailed. Tick **Keep sign-off when moved back** on a step to keep its votes in that case.

### Navigation and getting there

**Where do I find Workflow Templates in CapHive?**
Company menu (the house icon at the top right) → [**Workflows**](/workflow_templates). You can also open any supported object's **Workflow** tab and click **Launch Workflow** → **Manage templates** (or **Create a template** when none exist yet). See [Creating a Workflow Template](#creating-a-workflow-template).

**Where is the Workflow tab on an object?**
It is a tab on the page of a folder, an investor KYC, a capital commitment, a capital call, a capital distribution or an approval. A stakeholder's page has no tab: its running workflow shows at the top of the page, and **Misc** has **Launch Workflow** and **Workflow History**. Only company admins see it, and only when workflow templates are enabled for your company.

**Where do I see a running workflow's progress?**
On the object's **Workflow** tab click **View Full Workflow Timeline**, or the workflow icon in the breadcrumb bar; the workflow's timeline opens. Past runs are listed on the same tab with a **View** link. All runs of your company, each with its current task, are listed on [**Workflow Instances**](/workflow_instances) (no menu link). See [Tracking Progress — the Timeline View](#tracking-progress--the-timeline-view).

**How does an actor find the step they need to respond to?**
From the "Action Required: <template> – <step>" email, whose link opens a response page without login. Logged-in actors also get a highlighted step button in the breadcrumb bar of the object's page, and a **Your Response** card on the timeline page.

**Who can manage workflows?**
Company admins of a company with *Workflow Templates* enabled create, edit and delete templates and auto-assignment rules, launch workflows, and use **Remind**, **Reset**, **Archive** and the tiebreaker. Other employees of the company can view templates and timelines, and respond when they are an actor on the current step. See [Roles & Permissions](#roles--permissions).

**The Workflow tab or Launch Workflow button is missing. Why?**
The tab needs the company admin role and the *Workflow Templates* feature (ask CapHive support). **Launch Workflow** also hides while a workflow is active on the object, and when no template fits: templates must apply to this object type (or to any type) and, if they have auto-assignment rules for the type, at least one rule must match this record.

**Where do I see everything that happened on a journey?**
Open the record, click **View** on its journey card, and read **Journey History** on the workflow page. Each event shows what happened, who did it and when. Repeated reminders about the same step are folded into one row; click **show each one** to open it.

**My journey card has disappeared from the record. Where is it?**
A journey that has been complete for a day or more folds itself away. Click the journey icon in the breadcrumb bar at the top of the page to show it again.

### Creating, updating and managing workflows

**How do I create a workflow template?**
On [**Workflow Templates**](/workflow_templates) click [**New Template**](/workflow_templates/new), enter **Name**, **Applies to**, **Description**, **Auto-reminder interval (days)**, **Attach document to notification emails** and **Locked buttons**, choose **Send email** and **Send WhatsApp**, add one or more steps, and save. See [Creating a Workflow Template](#creating-a-workflow-template).

**How do I add or change steps?**
Steps can be added on the template form, or from the template page with **Add Step**. Each step has a **Name**, **Description**, **Allowable states (comma-separated)** (the first is the passing state), **Quorum rule**, **On reject** (with **Go to step #**), **Reminder interval override (days)**, **Email actors when this step becomes active** and **Actors**. To reorder steps, change their numbers on the template form and save. See [Configuring Steps](#configuring-steps).

**How do I edit a template?**
Open it from [**Workflow Templates**](/workflow_templates) and click **Edit Template**. Everything can change except **Applies to** once it has been set. Running workflows keep the steps, actors and rules they were launched with. See [Editing a template](#editing-a-template).

**How do I stop a template being used without deleting it?**
Disable it: open it from [**Workflow Templates**](/workflow_templates) and click **Disable**, or press the pause button on its row in the list, then confirm. It keeps its steps, rules and history, stops being assigned or launched on anything new, and **Enable** brings it back. See [Enabling and disabling a template](#enabling-and-disabling-a-template).

**How do I delete a template?**
Open it and click **Delete**. It is refused while the template is assigned to any object or has any workflow run (active, complete, rejected or archived) — disable it instead. See [Deleting a template](#deleting-a-template).

**Why disable a template rather than delete it or empty its steps?**
Deleting is refused once a template has ever been assigned or launched, because its runs are part of the audit trail. Disabling is the supported way to retire one: nothing new starts on it, everything it has already done stays readable, and you can reverse it with one click. Deleting its rules instead would lose how it was targeted, and emptying its steps would leave live workflows pointing at a template that no longer makes sense.

**How do I set up the standard journeys for calls, distributions, KYCs and KPI reports?**
On [**Workflow Templates**](/workflow_templates) open **Set up journeys**, choose the kind and confirm. This adds the ready-made template and the rule that gives it to new records; existing records are not changed. Then open the template and pick an approver on its sign-off step, because until someone is picked that step is skipped.

**How do I copy a workflow template?**
Open the template and click **Duplicate**. You get a copy with all its steps, which you can rename and change, for example to give one KYC form type its own journey.

**How do I resend a sign-off email to an approver?**
Open the record. When its journey is waiting on a sign-off, the journey card shows **Resend email**. Check the popup and proceed: each approver on that step who has not answered is emailed a fresh link, and it is recorded in the history. **Remind** on the workflow page does the same.

**How do I launch a workflow on an object?**
Open the object → **Workflow** tab → **Launch Workflow**, choose a template in **Select Review Template** and click **Launch Workflow**. The chosen template becomes the object's assigned template. See [Launching a Workflow](#launching-a-workflow).

**How do I respond to a workflow step?**
Click the link in the step email, pick a state on the card buttons, optionally add a note and click **Submit Response**; or, logged in, use **Your Response** on the timeline or the step button in the object's breadcrumb bar. See [How Actors Respond](#how-actors-respond).

**How do I set up auto-assignment rules?**
Open the template and, in **Auto-assignment Rules**, click **Add Rule**. Set **Priority (lower number runs first)**, add conditions with **Add condition** (field, operator, value), and tick **Automatically launch a workflow instance after assigning the template** if it should start on its own. With no conditions the rule applies to every new record of the type. See [Auto-Assignment Rules](#auto-assignment-rules).

**How do I add a condition to an auto-assignment rule?**
On the rule form click **Add condition**, then pick the **field**, the **operator** (for example **is**, **at least**, **is one of**) and the **value**; the value box becomes a dropdown, number box or date picker to suit the field. Add more rows for more conditions: all of them must match. Remove a row with its **✕**, then **Save**.

**Which fields can an auto-assignment rule's conditions use?**
The fields you can search on for that record type, **Form type** (KYCs and commitments) and **Fund**, plus every custom field on your company's forms for that type, listed under **Custom fields**. File, Header, Grid columns, Calculation and Check box custom fields, and totals that are added up after the record is created, are not offered. See [How conditions work](#how-conditions-work).

**Can a workflow rule use a custom field, like Nationality on a KYC?**
Yes. Custom fields from your company's forms for the record type appear under **Custom fields** in the field list, by their label. Fields with fixed options offer those options as values, and number fields compare as numbers. A record whose form has no such field, or which left it empty, matches only **is blank**.

**How do I edit a rule's conditions as JSON?**
Click **View as JSON** under the condition rows to see and edit the same conditions as text; **View as rows** switches back and redraws the rows from your edits. **Save** checks the JSON the same way as rows, and refuses text that is not a list of conditions.

**How do I remind, reset or archive a running workflow?**
Open the timeline page and click **Remind**, **Reset** or **Archive** in the header; **Reset to Step 1** and **Archive** are also on the object's **Workflow** tab. They appear only while the workflow is active and only for company admins. See [Manual Controls — Reset, Archive, Remind](#manual-controls--reset-archive-remind).

**How do I export a workflow's history?**
On the timeline page click **Export CSV** in the **Audit Trail** card. It downloads `workflow_audit_<id>_<date>.csv`; any employee of the company who can open the timeline can export it.

### Why use workflows

**Why should I use Workflow Templates?**
They turn an internal review (legal, compliance, IC sign-off) into a defined sequence of steps with named reviewers and quorum rules, instead of chasing approvals by email. Every response and system action is logged, reminders are automatic, and key buttons can stay locked until the review passes.

**What can I do with a workflow that I cannot do otherwise?**
Require several reviewers in order before a capital call is approved or a KYC is edited, let reviewers answer from an email link without logging in, send a rejected item back one step or to a chosen step, auto-start reviews on new or updated records, and export a per-response audit trail.

**What is the difference between a journey and a workflow I launch?**
A workflow you launch moves forward when its reviewers respond. A journey also reads the record itself: approving notices, sending emails or receiving money completes a step without anyone ticking it, and undoing that work moves the journey back. Journeys start on new records by themselves. See [Step kinds (journeys)](#step-kinds-journeys).

**Who typically uses workflows?**
Company admins design templates and launch or supervise runs; compliance officers, legal counsel, CFOs and investment-committee members act as step reviewers. Auditors use the timeline and the CSV export as evidence of who approved what and when.

**What happens if I don't use a workflow?**
Nothing is blocked: objects work as normal, locked buttons never apply to an object that has never had a workflow launched, and reviews happen outside CapHive with no recorded trail.

### What happens when I …

**What happens when I save a template?**
The template and its steps are stored for your company and appear on [**Workflow Templates**](/workflow_templates) and in the Launch dialog of matching objects. Nothing is launched and no one is notified. Its auto-assignment rules start applying to objects created or updated afterwards.

**What happens when I disable a template?**
Nothing new is assigned to it or launched on it, and its auto-assignment rules go dormant: a record they would have matched falls through to the next matching rule for that type instead, and gets nothing only when no enabled template's rule matches it. The confirmation dialog names the template that will take over before you confirm. Where no rule takes over on a journey type, new capital calls, distributions or KYCs get no journey, step bar or task reminders. It disappears from the **Launch Workflow** dialog, and a workflow cannot be launched on it even where an object was assigned to it earlier. Workflows already running are untouched and can still be completed, reset or archived, and nothing is deleted. See [Enabling and disabling a template](#enabling-and-disabling-a-template).

**What happens when I enable a template again?**
It is available immediately: its rules start assigning it to records created or updated from then on, and it is offered in the **Launch Workflow** dialog again. Records created while it was disabled are not given a workflow retrospectively — launch one on them from their **Workflow** tab if you want one.

**What happens when I launch a workflow?**
The template is assigned to the object, a copy of its steps, actors and rules is stored with the run, and the run starts as **Active** at the first step. Each actor on that step gets an "Action Required" email with a personal response link (if **Email actors when this step becomes active** is on), with the object's files attached for folders and KYCs when the template says so.

**What happens when an actor responds?**
The response is saved and the step is re-evaluated. **Any one** resolves on the first response; **All** waits for every actor and resolves if they agree; **Majority** resolves once one state has more than half of the actors. If the resolved state is the first allowed state the workflow moves to the next step (or completes); otherwise the step's **On reject** rule runs.

**What happens when a step passes?**
The run moves to the next step and that step's actors get the "Action Required" email, or, after the last step, the run is marked **Complete** and locked buttons on the object are released. When a journey completes, the owners of its last step get a "Complete" email; other workflows send no email at the end.

**What happens when a step is rejected?**
**Stop** marks the run **Rejected** (locked buttons stay locked). **Previous step** archives that step's responses and goes back one step (or rejects at step 1). **Restart** archives all responses and returns to step 1. **Go to step N** archives the step's responses and jumps to step N (or rejects if N does not exist). Actors of the step it moves to are emailed.

**What happens when I click Remind?**
Every actor on the current step who has not responded gets a "Reminder: <template> – <step>" email with a fresh link, and a reminder entry is added to the audit trail per actor. If everyone has responded, nothing is sent.

**What happens when I click Reset?**
All active responses are archived, the run returns to step 1 with a "reset" entry in the audit trail, and the step 1 actors are emailed again (if that step emails on activation). See [Reset to Step 1](#reset-to-step-1).

**What happens when I archive a workflow?**
The run is marked **Archived** and stops; its history stays on the timeline and in the export, and its email links show that the workflow has moved on. It cannot be reactivated, but you can launch a new run. Locked buttons are released unless an earlier, non-archived run on the object was rejected or is still incomplete.

**What happens when auto-reminders are due?**
A job at 06:00 each day checks every active run. When the current step's interval (the step override, or the template default) has passed since the last automatic reminder or the run's last change, each actor who has not responded gets a reminder email and an audit-trail entry. An interval of 0 or blank sends none.

**How many reminders will one person get about a step?**
At most 3 for the same step of the same record. The count starts again if the step becomes current again, for example after an undo. A step owner with several records waiting gets one "Needs attention" email listing them all. See [Auto-Reminders](#auto-reminders).

**What happens when I click a step in the journey bar?**
A popup explains that step: what to do, what happens when it completes, including whether investors are emailed, why it matters and who gets reminders. It changes nothing.

**What happens when I turn off Send email on a template?**
No one is emailed about its steps, reminders or completion, including on workflows already running. Approvers can still respond on the workflow page. If **Send WhatsApp** is on, those messages still go out.

**What happens when an auto-assignment rule matches?**
When an object without an assigned template is created, or updated while rules exist for its type, the lowest-priority-number matching rule assigns its template. With auto-launch on, the workflow launches immediately and step 1 actors are emailed; otherwise the template just becomes the default choice in **Launch Workflow**.

**What happens when I save an auto-assignment rule with a condition that can't work?**
**Save** refuses it and the form stays open with what you entered, naming the row and the problem, for example *Condition 2: Unknown field "nationalty".* or *Condition 1: Ticket size needs a number.* This covers a misspelt field, an operator the field doesn't support, another company's form type or fund, a missing value and JSON that isn't a list of conditions. Nothing is saved until every row is valid.

**What happens to a workflow rule when a custom field it uses is deleted?**
The rule stops matching: new records skip it and the next matching rule applies, so it never assigns its template to more records than before. When you edit the rule, that row shows in red as **Unknown field: <name>**, and **Save** is refused until you remove or change it.

### Troubleshooting and edge cases

**Can I edit a template while a workflow is running?**
Yes. Edits to steps and actors do not affect running instances — those are locked to the snapshot taken at launch. The **Locked buttons** list is the exception: it is read from the live template, so a change applies to running workflows immediately.

**Can an actor change their response?**
No. Each actor can respond once per step; a second submission is refused with "has already responded to this step". If the step is reset, restarted or sent back, earlier responses are archived and the actor can respond again. Once the step advances, the link shows that the workflow has moved on.

**Do magic links expire?**
Not by time. A link stops accepting responses when its step is no longer the current step or the workflow is no longer active, and then shows a "moved on" page with the actor's earlier response.

**Can I see the object while responding via email?**
Yes. The magic link page includes a **View** button next to the object's name. Clicking it opens the full record in a new tab so you can review the details before submitting your response.

**Can I use the same template for different object types?**
Only if the template's "Applies to" field is left blank (untyped). Once a type is set on a template, it can only be assigned to objects of that type.

**Can I remove a template assignment from an object?**
There is no remove button. Launching a different template on the object replaces the assignment. Because assignments stay in place, a template that has ever been assigned cannot be deleted from the UI; disable it instead.

**A new capital call, distribution or KYC got no journey. Why?**
One of three things. The company's journeys were never set up — use **Set up journeys** on [**Workflow Templates**](/workflow_templates). Or every auto-assignment rule for that record type belongs to a **disabled** template, in which case each rule is skipped and nothing is left to assign; the template list shows a warning saying exactly that, the **Status** column shows which templates are off, and the **Set up journeys** menu shows the kind as *disabled*. Or the journey template has no rule of its own, so nothing points at it — check its **Auto-assignment Rules** tab, and whether the rule you added shows as **Shadowed**. Enabling a template, or fixing a rule, gives journeys to records created from then on; a record created while nothing matched picks one up the next time it is saved.

**A template is disabled but its workflows are still running and sending reminders. Is that expected?**
Yes. Disabling only stops new work: a run already under way follows the snapshot taken when it launched, so it keeps advancing, reminding and completing. Archive the run if you want it to stop.

**My new rule shows as Shadowed. Why, and how do I fix it?**
Because an earlier rule in the chain always matches first, so no record ever reaches yours. Rules for a record type are walked across all templates in priority order, lowest number first, and where two rules share a priority the older one wins — so a catch-all rule created before yours at the same priority takes every record. The badge names the blocking rule and links its template. Fix it from that side: give the blocking rule conditions so it stops matching everything, raise its priority number so it runs later, or delete it. Lowering your own rule's priority cannot help, because 0 is the lowest number allowed. Nothing is assigned differently until you change one of the two rules.

**Will auto-assignment trigger again on an object that already has a template?**
No. Rules only run for objects with no assigned template, so once a template is assigned (manually or by a rule) further updates never re-assign or re-launch.

**What happens if no auto-assignment rule matches?**
Nothing — the object simply has no template assigned. An admin can still launch any template whose rules (if any) match the object.

**Can I run multiple workflows on the same object simultaneously?**
No. Only one active workflow instance per object at a time. Archive or complete the current one before launching another.

**Can I assign actors from a different organisation?**
Only your Fund Advisors: people from another firm to whom you gave a staff role under Company menu → **Advisors**. They are listed with **(Fund Advisor)** after their name. Anyone else must first be added as a user of your organisation.

**How do I know if a step needs a tiebreaker?**
A yellow "Tiebreaker needed" alert appears on the timeline view once every actor has responded without a single agreed (All) or majority (Majority) state. Company admins use the form in that alert to set the final state, which then passes or rejects the step as usual.

**Is the audit trail tamper-proof?**
The audit trail is append-only. Resets and archives preserve all history — responses are archived rather than deleted.

**Can capital calls use workflows?**
Yes. Capital Call is a supported object type — you can assign a template to a capital call and run a review before it is approved and notices are sent to investors, the same way you would for a folder or KYC record.

**Why is a button on an object's page greyed out and won't respond to clicks?**
It is most likely a locked button — the object has a workflow assigned that lists this button in its Locked buttons field, and that workflow hasn't completed successfully yet. Hover over the button to see the explanation, or check the object's Workflow tab to see the instance's current status. See [Locking Buttons Until a Workflow Resolves](#locking-buttons-until-a-workflow-resolves).

**Which button labels can be locked?**
Only buttons the page has marked as lockable. On a capital call: **Edit**, **Delete**, **Generate Documents**, **Generate Remittances**, **Approve**, **Unapprove**, **Send Notification**, **Allocate Units** and **Recompute Call**. On an investor KYC: **Edit**, **Delete**, **Verify**, **UnVerify**, **Updates Required**, **Request Updates**, **Re-open KYC**, **Generate Docs**, **Check documents**, **Re-extract Documents** and **Generate AML Report**. Other labels are ignored.

**The actors of a step were not emailed. Why?**
Either **Email actors when this step becomes active** is unticked on that step, or the actor list was empty or changed after launch (runs use the actors captured at launch). Use **Remind** to email pending actors, or share the timeline link with them.

**The journey card says "Owner unavailable". What does that mean?**
Nobody is being reminded about the current task, because the step has no owner who is still active. Edit the step in the workflow template and choose an **Owner**. Records already on the journey use the new owner too.

**Can a loan or a fund's period close use a workflow?**
No. Loan terms, credit decisions and period closes have their own approval, given by a user with the **Approver** role on the loan screens. See [Managing Loans](managing_loans_user_guide).

**Why can't I pick Call amount, or a KYC's Committed amount, in a rule's conditions?**
Those totals are added up from remittances, commitments or payments after the record is created, so they are always 0 at the moment the rule is checked and a rule on them would never fire. The same applies to a call's fees and collected amount and a distribution's distribution and gross amounts. A commitment's **Committed amount** is entered when it is created, so commitment rules offer it.

**Is an amount in a workflow rule condition in cents?**
No. Amounts are compared in the fund's currency units, the same as search: **Committed amount** **at least** **5000000** means five million.

**My rule uses "is not", but a record with no value didn't match. Why?**
A record with no value for a field never matches **is**, **is not** or a comparison on that field, because there is nothing to compare. Add a separate rule using **is blank** for records that left the field empty.

**Can a rule match one condition or another (OR)?**
No. All conditions in one rule must match. To route records that meet either of two conditions to the same template, add two rules to that template, one per condition.

## Related Guides

- [Approvals](approvals_user_guide) — an approval's Workflow tab adds an internal review before it is sent.
- [Capital Calls](capital_calls_user_guide) — locking Approve and Send Notification until a call review passes.
- [Investor KYC](investor_kyc_user_guide) — running AML or compliance reviews on KYC records.
- [Capital Commitments](capital_commitments_user_guide) — reviewing commitments through the Workflow tab.
- [Data Rooms (GP)](data_rooms_gp_user_guide) — reviewing a data room folder before sharing it.
- [User Roles](user_role_management_user_guide) — the company admin role needed to manage workflows.
- [Audit Trail](audit_trail_user_guide) — the company-wide change log, separate from a workflow's own audit trail.
