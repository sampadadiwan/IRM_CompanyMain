# KYC email link: finish the CKYC/KRA lookup without logging in — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The fund sends investors a KYC email ("Request updates", "Request to add KYC", the reminder). Its
  **Update Your KYC** / **Fill in KYC** button opens the KYC without a password, for 30 days.
- When the fund has CKYC or KRA switched on, that page starts with **Look up CKYC/KRA**. The investor
  types their PAN (and date of birth or mobile) and clicks **Next** — and the journey breaks:
  - not logged in (the normal case for an email link) → they land on the **login page**;
  - logged in as someone else in the same browser → they are sent to the **home page**.
- Seen on staging on 12 Dec 2026: Awesome Fund's investor "SRK" (KYC 2027) opened the update link, typed
  PAN and mobile, clicked Next, and was bounced home (the browser was logged in as another investor).
- Today only the first page and the full KYC form accept the email link. Every step of the registry
  lookup after it — fetch, OTP, review, "Select CKYC Data" — needs a real login.
- Also fixed here: on a **new** KYC, **Continue without CKYC/KRA** with no investor chosen gives an
  error page instead of a message (the browser check that stops **Next** is skipped by that button).

```mermaid
flowchart LR
    E["Email: Update Your KYC"] --> L["Look up CKYC/KRA form (opens fine)"]
    L --> N["Next"]
    N --> X1["Not logged in → login page"]
    N --> X2["Logged in as someone else → home page"]
    classDef broken fill:#fdecea,stroke:#c62828,color:#000
    class X1,X2 broken
```

## What Changes

- An investor who opens the KYC email link can do the **whole** CKYC/KRA lookup from that link, with no
  password, exactly as a logged-in investor can:
  - submit the lookup form (Next, Continue without CKYC/KRA);
  - see the KRA step, fix and retry, Back to the lookup form;
  - receive the CKYC OTP, enter it, resend it, choose between several CKYC records;
  - review the registry data and use **Use selected**, **Select CKYC Data** / **Select KRA Data**,
    **Continue without Selecting**, **Re-fetch**;
  - land on the KYC form or the document upload page afterwards, still on the link.
- The email link keeps its limits: the same 30 days, the same person, only **that** KYC, and nothing once
  the KYC is submitted or verified.
- When a browser is logged in as someone else, a step opened from the email link acts as the **link's**
  person for that KYC (as the first page already does today), not as the logged-in user.
- A new KYC's lookup form refuses **Continue without CKYC/KRA** (and **Next**) without an investor and says
  **"Investor must be chosen"** on the form, instead of an error page. This holds for screen and API calls.
- Nothing changes for logged-in users or for the fund's own screens.

### Key concepts

```mermaid
flowchart LR
    EM["KYC email"] -->|carries| LK["Email link (30 days)"]
    LK -->|opens| KY["One KYC"]
    LK -->|names| PR["The link's person"]
    KY --> LU["Registry lookup steps"]
    LU --> CK["CKYC: OTP to mobile"]
    LU --> KR["KRA: PAN + date of birth"]
    LU --> RV["Review: pick fields"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Email link | The button in the KYC email; opens the KYC without a password | "Update Your KYC", valid until 11 Jan 2027 |
| The link's person | Who the email was sent to; the link acts as them | Rahul, contact of investor "SRK" |
| Registry lookup | Looking the investor up in CKYC and/or KRA to pre-fill name and addresses | PAN ABCDE1234F, mobile 98200 12345 |
| CKYC OTP | One-time code CKYC sends to the investor's mobile before releasing the record | 6 digits, typed on the OTP screen |
| Review | The screen comparing the KYC with what CKYC/KRA returned | "Use selected", "Select CKYC Data" |

**Email link — its rules**
- What: a 30-day pass to one KYC for one person, sent by the fund.
- Why: investors fill their KYC from the email without setting up a password.
- Does NOT: open any other KYC, any other page of the app, or a submitted/verified KYC.
- Example: Rahul's link for KYC 2027 cannot open KYC 2028, even if he edits the address bar.

### Flow Diagram

Before — the lookup breaks at the first click:

```mermaid
flowchart LR
    A["Investor opens email link"] --> B["Look up CKYC/KRA form"]
    B --> C["Next"]
    C --> D["Login page / home page"]
    classDef broken fill:#fdecea,stroke:#c62828,color:#000
    class D broken
```

After — every step stays on the link:

```mermaid
flowchart LR
    A["Investor opens email link"] --> B["Look up CKYC/KRA form"]
    B --> C["Next"]
    C --> D{"Which registry?"}
    D -- KRA --> E["KRA step: review / retry"]
    D -- CKYC --> F["OTP screen"]
    F --> G["Review: pick fields"]
    E --> G
    G --> H["KYC form / document upload"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D,E,F,G,H new
```

New KYC without an investor:

```mermaid
flowchart LR
    A["New KYC lookup form, no investor"] --> B["Continue without CKYC/KRA"]
    B --> C1["Before: error page"]
    B --> C2["After: form again, 'Investor must be chosen'"]
    classDef broken fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C1 broken
    class C2 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund operations, Awesome Fund | Asks the investor for KYC updates |
| Rahul | Contact of investor "SRK" (no password set) | Opens the email and fills the KYC from CKYC |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Awesome Fund has CKYC 1.0 on"]
        Z2["KYC 2027 for SRK exists, not submitted"]
    end
    subgraph PA["Part A — the fund asks"]
        A1["A1 Meera: KYC page › Request updates"] --> A2["A2 Email to Rahul with Update Your KYC"]
    end
    subgraph PB["Part B — the investor, from the email"]
        B1["B1 Rahul clicks Update Your KYC"] --> B2["B2 Look up CKYC form"]
        B2 --> B3["B3 PAN + mobile › Next"]
        B3 --> B4{"B4 CKYC found?"}
        B4 -- "several records" --> B4a["B4a Choose one"] --> B5
        B4 -- "yes" --> B5["B5 OTP screen › enter OTP"]
        B5 --> B6{"B6 OTP right?"}
        B6 -- "no" --> B5
        B6 -- "yes" --> B7["B7 Review › Use selected"]
        B4 -- "no" --> B8["B8 Continue without › KYC form"]
        B7 --> B9["B9 KYC form, pre-filled › Submit"]
        B8 --> B9
    end
    P0 --> A1
    A2 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2 once
    class B1,B2,B3,B4,B4a,B5,B6,B7,B8,B9 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| CKYC and/or KRA switched on for the fund | Shows the lookup step | Entity permissions (today) |
| A KYC not yet submitted or verified | The link edits it | Fund creates it / requests updates |
| Rahul is an approved contact of the investor | The link is sent to and works for him | Investor's contacts (today) |

### Part A — the fund asks (unchanged)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | KYC page › Request updates | Sends the request | Marks the KYC "link sent", emails the investor's contacts | "Update request sent to investor with a fresh link." |
| A2 | — | Email | — | Email holds a 30-day link to KYC 2027 for Rahul | "Update Your KYC" button |

### Part B — the investor, from the email

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Rahul | Email › Update Your KYC | Clicks | Checks the link (date, person, KYC) | Look up CKYC form |
| B2–B3 | Rahul | Look up CKYC › Next | PAN ABCDE1234F, mobile 98200 12345 | Saves them on KYC 2027, searches CKYC, sends OTP | OTP screen ("sent to ******2345") |
| B4a | Rahul | Choose CKYC record | Picks record 2 of 2 | Sends OTP for that record | OTP screen |
| B5–B6 | Rahul | OTP screen › Submit | Types the OTP | Downloads the CKYC record | Review screen |
| B6 (wrong) | Rahul | OTP screen | Wrong OTP | Keeps the OTP open | "Invalid OTP", can retry or Resend OTP |
| B7 | Rahul | Review › Use selected | Keeps name, takes addresses | Copies chosen fields into KYC 2027 | KYC form, pre-filled |
| B8 | Rahul | Look up form › Continue without CKYC | Skips | Remembers the skip for this browser | KYC form (or document upload) |
| B9 | Rahul | KYC form › Submit | Submits | Existing behaviour | "Thank you" page |

### What you see

```
┌ Review what the registries returned ─────────────────────────────────┐
│ Field              Current KYC        CKYC                           │
│ Name             ( ) SRK            (•) Mr Aseem Karmali   ⚠ No Match │
│ Permanent addr.  ( ) empty          (•) XYXBHSPEDO, MUMBAI - 400078   │
│ Corresp. addr.   ( ) empty          (•) XYXBHSPEDO, MUMBAI - 400078   │
│ [ Use selected ]                                                     │
│ CKYC Data: Mr Aseem Karmali  ▾        [ Select CKYC Data ]           │
│ [ Continue without Selecting ]                                       │
└──────────────────────────────────────────────────────────────────────┘
  (URL keeps the email link; no login page at any step)
```

### What goes wrong

- **Link opened in a browser logged in as another investor (the staging case):** every step from the
  link acts as Rahul for KYC 2027, so Next continues to the OTP screen. The other login is untouched.
- **Link older than 30 days, or the KYC already submitted:** the link page says "This link has expired or
  is invalid" / "This KYC has already been submitted and cannot be edited." Rahul asks the fund for a
  fresh link (Meera › Request updates again).
- **Rahul edits the address bar to another KYC's step:** refused with the same "expired or invalid" page;
  nothing is fetched or changed.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Request updates (or Request to add KYC) | Meera | Each time the fund needs the KYC |
| 2 | Open the email link | Rahul | Each time |
| 3 | PAN (+ mobile / date of birth) › Next | Rahul | Each time |
| 4 | Enter OTP (CKYC only) | Rahul | Each time |
| 5 | Use selected / Select data / Continue without | Rahul | Each time |
| 6 | Submit the KYC | Rahul | Each time |

---

## User Stories

### US-1: Finish the CKYC lookup from the email

**As an** investor contact without a password,
**I want** to complete the CKYC lookup from the KYC email link,
**So that** my name and addresses are pre-filled without creating a login.

**Acceptance criteria:**
- From the link, Next on the lookup form leads to the OTP screen (or the choose-record screen), never to
  the login or home page.
- Submit OTP, Resend OTP, choosing a record, the review buttons and Back all work on the link.
- After Use selected / Select CKYC Data / Continue without Selecting, the KYC form (or document upload)
  opens on the link and can be submitted.

### US-2: Finish the KRA lookup from the email

**As an** investor contact without a password,
**I want** the KRA step, fix-and-retry and field review to work from the email link,
**So that** I can use my KRA record the same way.

**Acceptance criteria:**
- Next with PAN and date of birth shows the KRA step on the link.
- Try again with a corrected date of birth, Back, Use selected and Continue without KRA data work on the link.

### US-3: A logged-in browser does not hijack the link

**As an** investor who opens the link in a browser where someone else is logged in,
**I want** the link's steps to act as me for my KYC,
**So that** I am not bounced to someone else's home page.

**Acceptance criteria:**
- Every lookup step opened from the link acts as the link's person for that KYC.
- Pages opened without the link still act as the logged-in user.

### US-4: The link opens only its own KYC

**As** the fund,
**I want** an email link to reach only the KYC it was sent for,
**So that** a forwarded or edited link cannot read or change another KYC.

**Acceptance criteria:**
- A lookup step for another KYC (or another KYC's CKYC/KRA record) with this link is refused with the
  "expired or invalid" page; nothing is fetched or saved.
- An expired link, a link of a contact whose access was removed, or a submitted/verified KYC is refused as
  today.

### US-5: New KYC without an investor

**As a** fund user creating a KYC,
**I want** "Continue without CKYC/KRA" without an investor to tell me what is missing,
**So that** I don't hit an error page.

**Acceptance criteria:**
- The lookup form is shown again with "Investor must be chosen"; no KYC is created.
- The same answer (an error naming the investor) for an API call.

---

## UI Behavior

### Look up CKYC/KRA (opened from the email link)

```
┌ Look up CKYC ─────────────────────────────────────────────┐
│ Fill this KYC from CKYC                                    │
│ PAN            [ ABCDE1234F            ]                   │
│ Mobile number  [+91][ 98200 12345      ]                   │
│ [ Next → ]  [ Continue without CKYC ]                      │
└────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Same screen as today; no Investor picker (the investor is the link's).
- Every button and link on this and the following screens keeps the email link.

### New KYC lookup form (fund user), no investor chosen

```
┌ Look up KRA ──────────────────────────────────────────────┐
│ ⚠ Please fix these before we look up the registries:      │
│   • Investor must be chosen                               │
│ Investor  [ Select an investor          ▾ ]  (red)        │
│ [ Next → ]  [ Continue without KRA ]                      │
└────────────────────────────────────────────────────────────┘
```

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| CKYC 2.0 consent form and face check on the link | CKYC 2.0 is switched off; later if it goes live |
| The fund-only CKYC/KRA data pages (KRA data page, Edit, Delete, Force re-fetch) | Fund screens, unchanged |
| Pages outside the KYC (dashboard, documents, funds) from the link | Not offered to link visitors |
| Changing the link's 30-day life or who receives it | Existing KYC emails |
| Investor picker hidden for logged-in investors | PR #2031 |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Email link | Valid signature, not older than 30 days, person still entitled, KYC not submitted/verified | — |
| Link vs page | The KYC (or CKYC/KRA record) of the step must be the link's KYC | — |
| Investor (new KYC lookup form) | Required for Next and for Continue without CKYC/KRA | — |
| PAN, date of birth, mobile | Unchanged lookup rules | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Link, not logged in, Next (CKYC) | OTP screen |
| Link, logged in as another investor, Next | OTP screen (acts as the link's person) |
| Link, wrong OTP | "Invalid OTP" on the OTP screen |
| Link, step for another KYC | "This link has expired or is invalid" |
| Link expired / KYC submitted | Same messages as the link page today |
| Logged-in investor, no link | Unchanged |
| New KYC, no investor, Continue without | Lookup form, "Investor must be chosen" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | How does each step know it is the link? | The email link travels with every step, as the KYC form and document upload already do |
| 2 | Logged in as someone else? | A step carrying the link acts as the link's person, as the link page already does |
| 3 | Which KYC may a link touch? | Only its own KYC and that KYC's CKYC/KRA records |
| 4 | CKYC 2.0 consent/face steps? | Out of scope (switched off) |
| 5 | No mobile on file (CKYC 1.0) from the link? | Back to the lookup form with the message, not the fund-only edit page |
| 6 | Missing investor check: browser or server? | Server, so API calls and the skip button are covered |

---

## Capabilities

### New Capabilities

- `kyc/signed-link-registry-lookup`: an investor who opens a KYC email link can complete the CKYC/KRA
  lookup and review on that link, limited to the link's KYC, person and lifetime.

### Modified Capabilities

- `kyc/kra-lookup`: the lookup form of a new KYC requires an investor for Next and Continue without
  CKYC/KRA, answered on the form (and for API callers) instead of an error.

---

## Impact

- The KYC lookup steps: lookup form submit, KRA step, CKYC fetch, OTP, choose record, review, apply data.
- The screens of those steps (buttons and links keep the email link).
- The KYC emails are unchanged; their links simply work further.
- No database change; no new setting.

---

## Benefits

1. Investors without a password can finish the CKYC/KRA lookup from the email — no "please log in first".
2. Fewer support calls and fewer KYCs typed by hand when the registry already has the data.
3. Shared computers / office browsers no longer send the investor to someone else's home page.
4. No error page when a fund user skips the lookup without choosing an investor.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Whoever the KYC email was sent to, for that KYC, within 30 days |
| Can a forwarded link be misused? | It works only for that KYC, until it is submitted or 30 days pass — the same as the link page today |
| Does it cost more registry calls? | No new calls: the same OTP and reuse limits apply as for a logged-in investor |
| Does a logged-in fund user see anything different? | No |
| Do existing emails' links start working? | Yes, links already sent work through the lookup once released |
| Any data migration? | No |

---

## Design Principle for the Next Phase

- Reuse what the KYC form and document upload already do with the email link; no new kind of login.
- Risk to keep simple: many buttons across 8–10 screens must keep the link — the design should give
  one helper for "this page's link" and one check for "this step belongs to the link's KYC", not
  per-screen code.
- Risk: a browser logged in as someone else — one clear rule (a step with the link acts as the link's
  person) instead of special cases.
