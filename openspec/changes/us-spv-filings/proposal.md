# US SPV Filings (Form D and state notices) — Proposal

> **Audience:** Business team, product, QA, support.
> **Companions:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey).**
> **Planning only — no code changes.**

---

## Why

- A US SPV that sells under Regulation D owes a **Form D** to the SEC within 15 days of its first sale, and notices to investors' states.
- CapHive records no first sale date and has no filing tracker (gaps G15, G16 in `docs/gtm/us_spv.md`).
- "Filed" is taken on trust; a wrong filed figure stays public (gap G17).
- Missing a filing costs penalties, and at worst the exemption.

## What Changes

- CapHive **proposes** the first sale date from the first signed subscription; **a person confirms** it before it counts. Deadlines show at once as "provisional" and the confirmation is chased daily.
- State rules start from research and show **"Pending legal review"** until lawyers check them.
- The system creates every filing and its deadline. **No due date is typed by hand.**
- State rules (needed or not, days, fee, renewal) are **data** that can be corrected without a release.
- A filing is closed with proof (**Evidenced**) and a Form D is checked against the SEC's public record (**Verified**).
- One **Filings** screen across all SPVs, and a Filings tab on each SPV.
- CapHive does **not** submit anything to the SEC or a state (later phase).

### Key concepts

```mermaid
flowchart LR
    S["First sale date"] --> D["Form D<br/>(SEC)"]
    I["Investors' states"] --> N["State notices"]
    R["State rules"] --> N
    D --> E["Evidenced<br/>proof uploaded"]
    N --> E
    D --> V["Verified<br/>found on SEC record"]
    D --> A["Yearly amendment"]
```

| Concept | What it means for you | Example |
|---|---|---|
| First sale | The day the first investor is irrevocably committed | Mon, Mar 1, 2027 |
| Proposed date | What CapHive read from the signature; not yet confirmed | "Mar 1, please confirm" |
| Pending legal review | No lawyer has checked the rule yet | Badge on California notice |
| Filing | One thing owed to one authority by one date | California notice for Northstar SPV I |
| Form D | The SEC notice | Due Tue, Mar 16, 2027 |
| State notice | The state copy, with a fee | CA, NY, TX |
| State rule | What one state asks for | "Florida: no notice" |
| Evidenced | A person uploaded the receipt or filed copy | NY receipt attached |
| Verified | CapHive found the Form D on the SEC's public record and it matches | Accession number confirmed |
| Differs | Found, but a figure that matters does not match | Exemption 506(c) filed, 506(b) in CapHive |
| Assumed date | No rule held for the state, so CapHive shows the usual 15 days and says so | Badge "Assumed — check rule" |

- **Evidenced vs Verified** are never mixed. States can only be Evidenced: there is no state system to check.
- **Verification does not give advice.** It says what differs; counsel decides.

### Flow Diagram

Before — tracking filings:

```mermaid
flowchart LR
    A["Note the first sale<br/>outside CapHive"] --> B["Work out each date<br/>by hand"] --> C["Keep receipts<br/>in folders"] --> D["Trust that<br/>it was filed"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A,B,C,D manual
```

After:

```mermaid
flowchart LR
    A["Subscription signed"] --> B["CapHive sets first sale<br/>and creates filings"] --> C["Upload proof"] --> E{"Form D?"}
    E -- "yes" --> F["CapHive checks<br/>the SEC record"]
    E -- "no" --> G["Evidenced"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,F,G new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Priya | GP, can edit the SPV | Confirms first sale, uploads proof |
| Sam | GP compliance employee | Watches the Filings screen |
| Counsel | Outside CapHive | Files with the SEC and states |
| CapHive support | Support | Maintains the default state rules |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z["US SPV exists,<br/>investors have states"]
    end
    subgraph PA["Part A — once per SPV"]
        A1["A1 Fill SPV filing details<br/>CIK, offering amount"]
        A2["A2 First signature arrives"]
        A3["A3 Confirm first sale date"]
    end
    subgraph PB["Part B — every filing"]
        B1["B1 Counsel files"] --> B2["B2 Upload proof"] --> B3{"Form D?"}
        B3 -- "yes" --> B4["B4 CapHive checks SEC"]
        B4 --> B5{"Matches?"}
        B5 -- "no" --> B6["B6 Fix record or<br/>file amendment"] --> B2
    end
    subgraph PC["Part C — later"]
        C1["C1 Investor from a new state"]
        C2["C2 One year passes"]
        C3["C3 Offering closed"]
    end
    Z --> A1 --> A2 --> A3 --> B1
    C1 --> B1
    C2 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3 once
    class B1,B2,B3,B4,B5,B6 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A US SPV with its exemptions | Only these get filings | SPV creation (separate change) |
| Investor country and US state | Decides state notices | Investor onboarding (separate change) |
| SPV's SEC number (CIK) | Needed to verify | Priya gets it from the SEC |

### Part A — once per SPV

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | SPV › Filings › Filing details | Enter CIK and offering amount (exemptions come from the SPV setup) | Saves | "Filing details saved" |
| A2 | — | — | Investor signs | Proposes a date (next run, or **Refresh filings**); adds provisional rows; alerts daily | Red "Confirm first sale: Mar 1, 2027, from Meera's signed subscription. Form D due Mar 16" |
| A3 | Priya | SPV › Filings › Confirm | Confirm, enter another date with a reason, or "Not a sale" | Records the date; rows stop being provisional | "First sale confirmed" |

### Part B — every filing

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Counsel | SEC / state site | Files | Nothing | — |
| B2 | Priya | Filings row › Upload proof | File, filed date, filed by, accession number (Form D) | Stores proof | Badge **Evidenced** |
| B4 | — | Row › Check again (also automatic) | — | Reads the SEC public record | **Verified** or **Differs** |
| B6 | Priya | Verification page | Read the differences | — | "Ask counsel whether an amendment is needed" |

### Part C — later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | — | — | New investor in Florida or Washington commits | Adds a state filing if the rule needs one | New row |
| C2 | — | — | Form D filed, offering still open | Creates the yearly amendment | Row due on the first anniversary of the filing |
| C3 | Priya | SPV › Filings › Mark offering closed | Confirm | Open amendments and renewals become **Not required** | Rows greyed |

### What you see

```
Filings                                              [Filter]
 [9 Due in 30 days] [1 Overdue] [14 Verified] [6 Evidenced]
 SPV              Filing             Triggered by     Due           Filed by  Status     Actions
 Northstar SPV I  Form D             First sale Mar 1 Mar 16, 2027  Counsel   Verified   View
 Northstar SPV I  California notice  9 investors      Mar 16, 2027  Counsel   Due        Upload proof
 Northstar SPV I  New York notice    5 investors      Mar 16, 2027  Counsel   Evidenced  View
```

Arithmetic:

- First sale Mon, Mar 1, 2027 + 15 days = **Tue, Mar 16, 2027**.
- First sale Fri, Mar 5, 2027 + 15 days = Sat, Mar 20 → next business day **Mon, Mar 22, 2027**.

### What goes wrong

- Priya uploads proof but types the wrong accession number.
- The check says "No Form D with this accession number on the SEC record for CIK 0000000000".
- The row stays **Evidenced**, never Verified. She corrects the number and clicks **Check again**.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Enter filing details | Priya | Once per SPV |
| 2 | Confirm first sale date (chased daily until done) | Priya | Once per SPV |
| 3 | Upload proof | Priya / Sam | Once per filing |
| 4 | Look at differences | Priya | Only when flagged |

---

## User Stories

### US-1: Deadlines appear by themselves
**As a** GP, **I want** filings created from the first sale and investor states, **so that** none is forgotten.
- Form D, one notice per state that needs it, yearly amendment.
- A non-US investor creates no state filing.
- A US investor with no state is listed in a warning on the SPV's Filings tab.

### US-2: Prove it was filed
**As a** GP, **I want** to attach proof, **so that** auditors see what was filed and when.

### US-3: Check the public record
**As a** GP, **I want** CapHive to compare the filed Form D with my books, **so that** errors are caught, even when counsel filed.

### US-4: Keep state rules current
**As** CapHive support or a firm admin, **I want** to edit state rules, **so that** a law change needs no release.

---

## UI Behavior

- **Filings** (company menu, shown when the firm has a US SPV): cards, filter, list, one row per filing.
- **SPV › Filings tab:** first sale line, filing details, warnings, the SPV's rows.
- **Filing page:** dates, proof, history of SEC checks, comparison table.
- **State rules:** list and edit form (support: defaults; firm admin: firm overrides).

## What This Feature Does NOT Cover

| Excluded | Covered in |
|---|---|
| Submitting Form D to EDGAR, storing filer tokens | Later phase |
| Drafting Form D or state packages | Later phase |
| Delaware annual tax, K-1, tax returns (G24) | Later phase |
| Checking state filings at a state system | No public API found |
| Computing state fees | Fee is shown as text/amount from the rule |
| Creating SPVs, collecting investor state | Sibling changes |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| First sale date | Not in the future; confirmed by a person; reason needed to differ, reject or change | Proposed from first signed subscription |
| CIK | 1–10 digits | blank |
| Accession number | `0000000000-00-000000` | blank |
| Filed date | Not in the future | today |
| Proof | Required to mark Evidenced; PDF or image | — |
| State rule days | 0–365 | 15 |

## Behavior Rules

| Scenario | What user sees |
|---|---|
| First sale not confirmed | Red alert, "Provisional" rows, daily reminder |
| Upload before confirming | "Confirm the first sale date first" |
| Rule not reviewed by a lawyer | "Pending legal review" |
| State has no rule | Row "Assumed — check rule" with 15-day date |
| State needs no notice | Row "Not required", with the rule's source |
| Upload without file | "Upload the proof" |
| Future date | "The date can't be in the future" |
| SEC not reachable | "Could not reach the SEC. Nothing changed. Try again later." |
| No CIK | "Add the SPV's CIK to verify" |
| Change first sale without reason | "Say why the date is changing" |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Use Compliance duties? | No — separate filing records (design D1) |
| 2 | Yearly amendment counted from? | First anniversary of the **filing**, per Rule 503, not of first sale |
| 3 | Does a new investor alone need a Form D amendment? | No (Rule 503(a)(3)(ii)); shown as information |
| 4 | Who sets "Verified"? | Only the system |

---

## Capabilities

### New Capabilities
- `funds/spv-filings`: first sale date, filing creation and deadlines, state rules, proof, reminders.
- `funds/spv-filing-verification`: Form D check against public SEC data.

### Modified Capabilities
- None.

## Impact

- Funds gain one date field (approval needed, design "Changes to existing models").
- Fund page, company menu, calendar/weekly digest (filing deadlines appear there).
- Outbound read-only calls to sec.gov.

## Benefits

1. No filing date is typed or forgotten.
2. Proof in one place.
3. Filed errors found early.

## FAQ

| Question | Answer |
|---|---|
| Does CapHive file for me? | No, not in this phase. |
| Are Indian funds affected? | No. Only US SPVs. |
| Do investors see filings? | No. |
| Are emails sent? | Internal only: confirm first sale (daily), new, due in 7 days, overdue, differs. |
| Are the state rules legal advice? | No. Each shows its source and confidence, and "Pending legal review" until lawyers check it. |

## Design Principle for the Next Phase

- Keep one filing table and one sync service; no new rule engine.
