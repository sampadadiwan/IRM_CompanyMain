# Use Registered KRA records to fill a KYC — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change.

---

## Why

- A fund that looks investors up at CVL gets the investor's full record back, whether KRA calls it **Validated** or only **Registered**.
- Today only a Validated record is shown. A Registered one looks empty on screen and can't be copied.
- So the fund retypes a name and two addresses that CapHive has already fetched and saved.
- Seen on the first day on production: of two investors looked up, one was Validated and one was Registered at NDML.

## What Changes

- A Registered record from CVL is shown with a **Registered, not validated** badge.
- Its name and addresses can be copied into the KYC, on the same screens as a Validated record.
- Records fetched before this release get the badge too. Nobody has to fetch again.
- It still does not count as validated anywhere else (see [Behavior Rules](#behavior-rules)).
- Support logs name the record's status instead of saying "Unknown error".

### Key concepts

```mermaid
flowchart TD
    A["KRA lookup<br/>PAN + date of birth"] --> B{"What does KRA<br/>say about<br/>the record?"}
    B -- "Validated" --> C["Shown<br/>can fill the KYC"]
    B -- "Registered" --> D["Shown with a badge<br/>can fill the KYC"]
    B -- "On Hold, Rejected,<br/>Under Process,<br/>Deactivated" --> E["Not shown<br/>fill by hand"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class D new
```

| Concept | What it means for you | Example |
|---|---|---|
| Validated | KRA has checked the investor's KYC; portable to a new fund | `Validated (held by NDML)` |
| Registered | KRA holds the KYC but hasn't validated it | `Registered (held by NDML)` |
| Held by | Which of the KRAs has the record; CVL fetches it for us | `NDML` |
| Prefill | Copying name and addresses from the record into the KYC | **Use selected** |

- **Registered, in detail**
  - What: a complete record (name, date of birth, addresses, mobile, email) that KRA has not validated.
  - Why show it: the details are usually right and save retyping.
  - What it does NOT mean: that the investor's KYC is valid for this fund. They may have to do KYC again.
  - Example: an investor who did KYC with a broker in 2016 and never re-validated it.

### Flow Diagram

Before: a Registered record is a dead end.

```mermaid
flowchart LR
    A["Look up KRA"] --> B["Record found,<br/>Registered"] --> C["'Record not<br/>available'"] --> D["Type name and<br/>addresses by hand"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,D manual
```

After: it is shown, marked, and can be copied.

```mermaid
flowchart LR
    A["Look up KRA"] --> B["Record found,<br/>Registered"] --> C["Shown with<br/>'Registered,<br/>not validated'"] --> D{"Use it?"}
    D -- "yes" --> E["Use selected"]
    D -- "no" --> F["Keep the KYC<br/>as it is"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,E new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund's compliance user | Looks the investor up, decides whether to use the record |
| Rahul | Investor | May do the same from his own KYC link |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["KRA is on and the fund's<br/>CVL login is connected"]
    end
    subgraph PB["Every time"]
        B1["B1 Enter PAN and<br/>date of birth, click Next"] --> B2{"B2 KRA status?"}
        B2 -- "Validated" --> B5["B5 Use selected"]
        B2 -- "Registered" --> B3["B3 See the badge<br/>check the details"]
        B3 --> B4{"B4 Right?"}
        B4 -- "yes" --> B5
        B4 -- "no" --> B6["B6 Continue without<br/>KRA data"]
        B2 -- "anything else" --> B6
        B5 --> B7["B7 Review and save<br/>the KYC"]
        B6 --> B7
    end
    Z1 --> B1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class B1,B2,B3,B4,B5,B6,B7 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| KRA switched on for the fund | The lookup | Entity settings, by CapHive |
| A connected CVL login | Only CVL records are covered | Admin › KRA connections, by CapHive |
| Nothing else | No new setting, no new permission | — |

### Part B — every time (there is no setup part)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | New KYC › lookup form | Enter PAN, date of birth, **Next** | Asks CVL | The KRA step |
| B2 | — | — | — | Reads the record's status | Validated, Registered or a refusal |
| B3 | Meera | KRA step | Read the record | Nothing is copied yet | Badge, warning, KRA's values |
| B4 | Meera | KRA step | Compare with what she knows | — | Differences highlighted |
| B5 | Meera | KRA step › **Use selected** | Pick each field, click | Copies the picked fields, saves KRA email and phone | The KYC edit form |
| B6 | Meera | KRA step › **Continue without KRA data** | Click | Copies nothing | The KYC edit form |
| B7 | Meera | KYC form | Review, save | Saves as today | The KYC, still not verified |

### What you see

```
KRA lookup
┌──────────────────────────────────────────────────────────────┐
│ ⚠  KRA record found, not validated                           │
│    KRA has a record for PAN ABCDE1234F, but it is Registered │
│    (held by NDML), not Validated. You can use its details to │
│    fill the KYC. Check them with the investor, who may have  │
│    to complete their KYC again for this fund.                │
└──────────────────────────────────────────────────────────────┘
 Field              Current KYC    KRA [Registered, not validated]
 Name               ● Rahul Mehta  ○ Rahul K Mehta
 Permanent address  ○ empty        ● 12 Lake View, Mumbai - 400053
 Corr. address      ○ empty        ● 12 Lake View, Mumbai - 400053

              [Continue without KRA data]   [✓ Use selected]
```

### What goes wrong

- Meera opens the KYC next week and clicks **Re-fetch**, but CVL is down.
- She sees "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."
- The Registered record saved earlier is untouched and can still be used from **Select CKYC/KRA Data**.
- Fix: nothing. Try **Re-fetch** again later.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Enter PAN and date of birth | Fund user or investor | Every KYC |
| 2 | Check the record and click **Use selected** | Fund user or investor | Every KYC |

---

## User Stories

### US-1: Fill a KYC from a Registered record

**As a** fund user, **I want** to copy a Registered KRA record into the KYC, **so that** I don't retype it.

**Acceptance criteria:**
- With KRA on and CKYC off, the KRA step shows the field review with the badge and **Use selected**.
- With CKYC on too, the review screen shows the KRA column with the badge next to CKYC's.
- Only the fields picked are copied.

### US-2: Know that it isn't validated

**As a** compliance user, **I want** a Registered record to be marked wherever its values are offered, **so that** I don't take it for a validated one.

**Acceptance criteria:**
- The badge reads **Registered, not validated** on the KRA step, the KRA data page and the review table's KRA column.
- A Validated record shows no such badge.

### US-3: Use what was already fetched

**As a** fund user, **I want** records fetched before this release to work, **so that** I don't pay for another lookup.

**Acceptance criteria:**
- Opening such a KYC's **Select CKYC/KRA Data** shows the record with the badge, with no call to KRA.

---

## UI Behavior

### KRA step, KRA data page, review table

See the mockup in [What you see](#what-you-see).

**Behavior notes:**
- Badge tooltip: "KRA holds this record but hasn't validated it. Check the details with the investor before using them."
- **Try again** is not shown on the KRA step for a Registered record; **Re-fetch** stays on the KRA data page.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Removing KRA lookups through Digio | [remove-kra-digio](../remove-kra-digio/proposal.md), same PR |
| Records that are On Hold, Rejected, Under Process or Deactivated | Stay hidden |
| A per-fund switch for "Validated only" | Not asked for; a later change if a fund wants it |
| Re-validating the investor's KYC at KRA | Outside CapHive |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Field review, filled KYC field | Unchanged | Keeps the KYC's value |
| Field review, empty KYC field | Unchanged | CKYC's value, else KRA's |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Registered, just fetched | "KRA has a record for PAN ABCDE1234F, but it is Registered (held by NDML), not Validated. You can use its details to fill the KYC. Check them with the investor, who may have to complete their KYC again for this fund." |
| Registered, fetched earlier | The same message and values |
| On Hold | "KRA has a record for PAN ABCDE1234F, but its status is On Hold (held by NDML), code 103…" as today |
| Investor whose name and addresses are already filled | Can see the record, can't copy it, as today |
| Verified KYC | Can see the record, can't copy it, as today |
| CKYC registration details | Nothing is taken from a Registered record |
| API lookup that finds a Registered record | Still answers "not validated" (failed), with the new message |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Show Registered records? | Yes, with a badge, prefill allowed |
| 2 | Which records count as Registered? | CVL's state 02, whichever KRA holds it |
| 3 | Per-fund switch? | No |
| 4 | Is it "validated" for anything else? | No |

---

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `kyc/kra-lookup`: Registered records from CVL become usable for prefill, marked as not validated; a non-Validated answer is logged with its status.

---

## Impact

- The KRA step, the KRA data page and the CKYC/KRA review screen.
- The "CKYC and KRA" user guide.
- Support logs.
- No new settings, permissions, emails or data migration.

---

## Benefits

1. Less retyping for every investor whose KYC was never re-validated.
2. No second lookup for records already fetched.
3. Support can tell a Registered answer from a real error in the logs.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Whoever can copy a Validated record today |
| What happens to records already fetched? | They show with the badge straight after the release |
| Does using it verify the KYC? | No. Verifying stays a separate step by the fund |
| Does it send anything to anyone? | No |
| Can a fund switch it off? | Not in this change |

---

## Design Principle for the Next Phase

- One check decides today both "show it" and "trust it". Loosening it would also feed Registered data into CKYC registration details.
- The design must split the two, and reuse the existing review screens as they are.
