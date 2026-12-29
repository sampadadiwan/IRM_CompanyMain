# KYC registry "last updated" dates — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- When a fund pulls an investor's record from CKYC or KRA, nobody can tell **how fresh that record is at the registry**: when the investor last changed it there.
- A record last changed in 2017 may hold an old address or phone. Compliance wants to see that at a glance and decide whether to ask the investor for an update.
- Both registries already send these dates with every lookup, and CapHive already keeps them in its call log. They are just not shown anywhere.
- The KYC list's Excel download is what the team works from for hundreds of KYCs at a time. It has no registry dates either.

```mermaid
flowchart LR
    R["CKYC / KRA<br/>send 'last updated' and 'created' dates"] --> L["CapHive call log<br/>(kept, never shown)"]
    L -. "not on any screen" .-> U["Fund user"]
    L -. "not in the Excel" .-> X["KYC list download"]
```

## What Changes

- The **CKYC Data** and **KRA Data** pages show two new rows:
  - **Record last updated at CKYC / KRA**: when the investor's record was last changed at the registry.
  - **Record created at CKYC / KRA**: when the record was first made there.
- Each row shows its own date or **Not available**. A missing "last updated" is **never** filled with the "created" date.
  - Example: a KRA record that was never changed since 2008 shows *last updated: Not available* and *created: 14 Feb 2008*.
- The KYC list's **Excel download** gets two new columns, **CKYC Last Updated** then **KRA Last Updated**:
  - Each column appears only when that registry is turned on for the fund.
  - They are the last columns of the sheet, to the right of everything else, including the fund's own custom-field columns.
  - A KYC with no lookup, or whose registry sent no date, has an empty cell.
- The dates are **as the registry reported them when the record was fetched**. A re-fetch refreshes them.
- KYCs fetched before this change get their dates from a one-off script that reads the call log already kept. It is a separate file that the team runs, not the app.

### Key concepts

```mermaid
flowchart LR
    F["Fetch<br/>(a CKYC or KRA lookup)"] --> RU["Last updated date<br/>record last changed at the registry"]
    F --> RC["Created date<br/>record first made at the registry"]
    RU --> S["KYC Data page"]
    RC --> S
    RU --> X["Excel: CKYC / KRA Last Updated"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Registry | CKYC (central KYC) or KRA (KYC registration agency) | KRA held by NDML |
| Fetch | A lookup that brought the investor's record into CapHive | KRA lookup on 24 Dec 2026 |
| Last updated date | When the record last changed **at the registry** | 01 Nov 2025 |
| Created date | When the record was first made **at the registry** | 14 Feb 2008 |
| Not available | The registry sent no date for this record | a KRA record never modified |
| As of fetch | The dates are what the registry said on the fetch day | re-fetch to refresh |

- **Last updated vs. KRA status date**
  - KRA also sends a "status date": when the record's *status* last changed (for example, re-validated).
  - That is not a change to the investor's data, and this change does not show it.
  - Example (a real record): data last changed 01 Nov 2025, status changed 16 Oct 2026.
- **Last updated vs. the date CapHive fetched it**
  - The fetch date is when *we* asked. It is already on the page's call log and is not this.

### Flow Diagram

Looking at a fetched record: before, the freshness is hidden; after, it is on the page.

```mermaid
flowchart LR
    A["Open KYC Data page"] --> B["See name, PAN, address"] --> C{"How old is this record?"}
    C --> D["Ask support to dig in the call log"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class D manual
```

```mermaid
flowchart LR
    A["Open KYC Data page"] --> B["See name, PAN, address"] --> C["See 'Record last updated'<br/>and 'Record created'"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C new
```

Reviewing many KYCs: before, one page per KYC; after, one Excel.

```mermaid
flowchart LR
    A["Download KYC list Excel"] --> B["Open each KYC's CKYC and KRA pages<br/>one by one"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

```mermaid
flowchart LR
    A["Download KYC list Excel"] --> B["Sort or filter on<br/>CKYC / KRA Last Updated"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund operations (company admin) | Fetches CKYC and KRA for an investor's KYC |
| Ravi | Compliance | Reads the dates, downloads the KYC list Excel |
| Support | CapHive support | Runs the one-off script once after release |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["CKYC and / or KRA turned on for the fund"]
        Z2["KYC with PAN (and date of birth for KRA)"]
    end
    subgraph PA["Part A - once, after release"]
        A1["A1 Support runs the one-off script"] --> A2["A2 Older fetched records get their dates"]
    end
    subgraph PB["Part B - every time a record is fetched"]
        B1["B1 Meera fetches KRA / CKYC"] --> B2{"B2 Fetch succeeded?"}
        B2 -- "no" --> B3["B3 Fix PAN / DOB, try again"] --> B1
        B2 -- "yes" --> B4["B4 Dates saved with the record"]
        B4 --> B5["B5 Ravi opens the KYC Data page"]
        B4 --> B6["B6 Ravi downloads the KYC list Excel"]
    end
    subgraph PC["Part C - if something changes later"]
        C1["C1 PAN or DOB corrected"] --> C2["C2 Old record and its dates cleared"] --> B1
        C3["C3 Investor updates their record at the registry"] --> C4["C4 Re-fetch shows the new date"]
    end
    P0 --> PA --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2 once
    class B1,B2,B3,B4,B5,B6 every
    class C1,C2,C3,C4 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| CKYC and / or KRA on for the fund | The rows and columns follow these switches | Admin › Entity › permissions (exists today) |
| A working CKYC / KRA connection | To fetch at all | Admin › CKYC / KRA connections (exists today) |
| KYC with PAN, date of birth | KRA needs both, CKYC needs PAN | The KYC form (exists today) |

### Part A — once, after release

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Support | Server console | Run the one-off script | Reads each fetched record's call log | A count of records updated |
| A2 | — | — | — | Saves the two dates on each older record | Older KYC Data pages show dates |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | KYC › Next (KRA step) or Fetch CKYC | Fetch the record | Asks the registry, as today | The KRA / CKYC step |
| B2 | — | — | — | Fetch fails (wrong DOB, not found) | Today's error message; no dates saved |
| B3 | Meera | Same screen | Fix PAN / DOB, Try again | As today | — |
| B4 | — | — | — | Saves "last updated" and "created" from the same fetch | — |
| B5 | Ravi | KYC › CKYC Data / KRA Data | Open the page | — | The two date rows, or Not available |
| B6 | Ravi | KYC list › Download › Excel | Download | One quick read of the saved dates | CKYC / KRA Last Updated columns |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | KYC Data › Edit | Correct PAN or DOB | Drops the fetched record, as today | — |
| C2 | — | — | — | Drops its two dates with it | Not available until re-fetched |
| C3 | Investor | At the registry | Updates their record | — | Nothing in CapHive yet |
| C4 | Meera | KYC Data › Re-fetch | Re-fetch | Saves the new dates | The new last-updated date |

### What you see

KRA Data page (dates from a real record; the person is made up):

```
+--------------------------------------------------------------+
| KRA Data: Rahul K Mehta                                      |
+--------------------------------------------------------------+
| PAN                               | ABCDE1234F                |
| KRA status                        | Validated (held by NDML)  |
| Record last updated at KRA  (i)   | 01/11/2025                |
| Record created at KRA       (i)   | 14/02/2008                |
| Email                             | ...                       |
+--------------------------------------------------------------+
(i) "As KRA reported it when this record was fetched"
```

A KRA record never changed since it was made:

```
| Record last updated at KRA  (i)   | Not available             |
| Record created at KRA       (i)   | 21/03/2016                |
```

KYC list Excel, both registries on, AML off:

```
| Investor   | ... | Form Tag | Notes (custom field) | CKYC Last Updated | KRA Last Updated |
| Investor 1 | ... | Default  | Screened             | 07-Jun-2022       | 01-Nov-2025      |
| Investor 2 | ... | Default  |                      |                   | 18-Sep-2024      |   <- no CKYC fetch yet
| Investor 3 | ... | Default  |                      |                   |                  |   <- never fetched
```

### What goes wrong

- **The date shows Not available, but the record was fetched.**
  - Why: the registry sent no date. KRA leaves "last updated" blank for a record never changed.
  - Fix: nothing to fix. The created date is shown on its own row.
- **The Excel has no CKYC column.**
  - Why: CKYC is off for the fund. The column follows the switch.
  - Fix: turn CKYC on (if the fund uses it).
- **An old KYC shows Not available after release.**
  - Why: the one-off script (A1) has not been run yet.
  - Fix: support runs it once.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Run the one-off script | Support | Once, after release |
| 2 | Fetch CKYC / KRA | Meera | Every KYC, as today |
| 3 | Read the page or download the Excel | Ravi | Whenever needed |

---

## User Stories

### US-1: See how fresh a fetched KRA record is

**As a** compliance user,
**I want** the KRA Data page to show when the record was last updated and created at KRA,
**So that** I can tell whether the investor's details may be out of date.

**Acceptance criteria:**
- The page shows **Record last updated at KRA** with KRA's "last modified" date.
- The page shows **Record created at KRA** with KRA's "created" date, on its own row.
- When KRA sent no "last modified" date, the row shows **Not available**, never the created date.
- Each row has an (i) tooltip: "As KRA reported it when this record was fetched".

### US-2: See how fresh a fetched CKYC record is

**As a** compliance user,
**I want** the CKYC Data page to show when the record was last updated and created at CKYC,
**So that** I can judge its freshness the same way as KRA.

**Acceptance criteria:**
- **Record last updated at CKYC** shows CKYC's "Last Updated on" date.
- **Record created at CKYC** shows CKYC's "KYC date".
- Where several CKYC records were found, the dates are those of the record the user picked.

### US-3: Registry dates in the KYC list Excel

**As a** compliance user,
**I want** CKYC and KRA last-updated dates in the KYC list Excel,
**So that** I can sort and filter hundreds of KYCs without opening each one.

**Acceptance criteria:**
- With both registries on: **CKYC Last Updated** then **KRA Last Updated**, as the last two columns (after the custom-field columns).
- With only one registry on: only that one's column.
- With neither on: no new columns.
- Empty cell when the KYC has no fetched record, or the registry gave no date.
- Cells are real Excel dates, shown like `01-Nov-2025`.
- The download takes no noticeably longer for 500 KYCs.

### US-4: Corrected details drop the old dates

**As a** fund user,
**I want** the dates to go when I correct the PAN or date of birth,
**So that** I never see another person's record dates.

**Acceptance criteria:**
- After a PAN or DOB correction, both rows show **Not available** until the record is fetched again.

---

## UI Behavior

### KYC Data page (CKYC or KRA)

```
+--------------------------------------------------------------+
| CKYC Data: Ravi Kumar                                        |
+--------------------------------------------------------------+
| CKYC Number                        | XXXXXXXXXX5555          |
| Record last updated at CKYC  (i)   | 07/06/2022              |
| Record created at CKYC       (i)   | 19/01/2017              |
| Email                              | ...                     |
+--------------------------------------------------------------+
```

**Behavior notes:**
- The two rows sit right after **CKYC Number** (CKYC) or **KRA status** (KRA).
- The dates use the app's usual date format.
- A lookup that failed, is waiting for an OTP, or was cleared shows **Not available** in both rows.

### KYC list › Download › Excel

**Behavior notes:**
- Same download button and sheets (IndividualKyc, NonIndividualKyc) as today.
- New columns only, added at the end: no existing column moves.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| KRA's "status date" (when the status last changed) | Not planned; kept in the stored answer |
| CKYC 2.0 records | CKYC 2.0 is not live; later, with that switch-on |
| Filtering the KYC list screen by these dates | Not planned |
| Alerts when a record is old | Not planned |
| Checking the registry daily for changes | Not planned; dates refresh on re-fetch |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Last updated / Created | Only a fetch sets them; no one can type them | Not available |
| Registry placeholder dates (`01/01/1900`, `00-00-0000`) | Treated as no date | Not available |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| KRA record modified on 01 Nov 2025, created 14 Feb 2008 | Last updated 01/11/2025, Created 14/02/2008 |
| KRA record never modified | Last updated: Not available; Created: its date |
| CKYC record, one found | Its Last Updated on and KYC date |
| CKYC record, several found, user picked one | The picked record's dates |
| Fetch failed / OTP pending, nothing fetched before | Not available, both rows |
| KRA record found but not Validated | Not available, both rows (only a Validated record is used) |
| KRA re-fetch fails or is refused | Not available: the old record is replaced by the failure, as today |
| CKYC re-download fails | The earlier record and its dates stay, as the record does today |
| PAN or DOB corrected | Not available until re-fetched |
| KRA answer re-used inside its 10-minute window | Same dates as before |
| Excel, KYC never fetched | Empty cells |
| Excel, KYC has an older fetch for a previous PAN | That fetch is ignored: empty cell |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | KRA "last updated": which date? | KRA's "last modified" (`APP_MODDT`), not its status date |
| 2 | No "last updated" date: fall back to "created"? | No. Each date stands alone; Not available |
| 3 | CKYC "last updated": which date? | CKYC search's "Last Updated on"; the download hides its own date |
| 4 | Read dates from the stored answers at download time? | No. Save them as two small fields at fetch time (see FAQ) |
| 5 | Excel column order | CKYC first, then KRA |
| 6 | Excel position | At the far right, after every other column including custom fields (decided 24 Dec 2026) |
| 7 | Show CKYC's created date too? | Yes, both registries get both rows (decided 24 Dec 2026) |
| 8 | Where the one-off script lives | `docs/operations/`, like the registry status backfill (decided 24 Dec 2026) |

---

## Capabilities

### New Capabilities

- `kyc/registry-last-updated`: the registry's last-updated and created dates of a fetched CKYC / KRA record, kept with the record, shown on the KYC Data page and in the KYC list Excel.

### Modified Capabilities

<!-- None: the KRA lookup's own rules (kyc/kra-lookup) do not change. -->

---

## Impact

- The **KYC Data page** (CKYC and KRA): two new rows.
- The **KYC list Excel download**: up to two new columns.
- **Fetched KYC records**: two new date fields, filled at each fetch.
- **One-off script**: fills the dates for records fetched before release (27 on production on 24 Dec 2026).
- No change to the lookups themselves, the registries, billing, notifications or access.

---

## Benefits

1. Compliance sees at a glance whether an investor's registry record may be stale.
2. The Excel answers "which KYCs have records older than X?" for the whole fund in one sort.
3. No extra registry calls and no extra cost: the dates already arrive with every fetch.

---

## FAQ

| Question | Answer |
|---|---|
| Who sees the dates? | Anyone who can open the KYC Data page or download the KYC list today |
| Are the dates live? | No. They are what the registry said at the fetch. Re-fetch to refresh |
| Why might "last updated" be blank? | KRA sends none for a record never changed since it was created |
| Why not show the created date there instead? | It would wrongly say the record was updated on that day |
| Does this cost more registry calls? | No. The dates come with the fetch that already happens |
| Will the Excel be slower for hundreds of KYCs? | No. The dates are saved as two small fields, read in one go; the stored answers (up to 0.5 MB each for CKYC) are not read. See [design](design.md) |
| What about KYCs fetched before release? | A one-off script fills them from what was already kept |
| Does this change the KYC form or its custom fields? | No |

---

## Design Principle for the Next Phase

- Keep it small: two date fields on the fetched record, filled in one place when a fetch saves its answer.
- Reuse what exists: the call log already holds both registries' answers. Reuse the code that already reads CKYC's search results, and follow the Excel's existing "Last AML Report Generated" pattern (one grouped read per sheet).
- Risk to address head-on: which logged answer the dates come from. It must be the **same** fetch that produced the shown record, never a later failed one.
- Risk: date formats differ by registry and even by reply (`01-11-2025 08:10:00`, `16/10/2026`), and KRA uses placeholder dates. One small reader must handle all of them.
