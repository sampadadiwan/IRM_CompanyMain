# Custom-field Date & Money Filters — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- A company admin can tick **Show in Filter** on a custom field (e.g. *KYC Date* on the Commitment form), and the field then appears in the **Filter** panel of that list page.
- For a **Date** custom field the Filter panel shows a plain text box. Users type dates as they see them everywhere else (`01/01/2025`), but the filter only works with `2025-01-01` — so most date filters silently return the wrong rows.
- Even when `2025-01-01` is typed, **"greater than" returns records whose date is empty**. The same flaw makes **Money** filters such as "Placement Fee less than 1,00,000" return every record with no fee.
- Dates brought in by **imports** are saved however the spreadsheet cell held them (`20/02/2025`, `1-Mar-2025`, `2025-03-01 00:00`), so those records compare wrongly in filters too.

```mermaid
flowchart LR
    A["Filter: KYC Date &gt; 01/01/2025"] --> B["Plain text box<br/>(date typed as dd/mm/yyyy)"]
    B --> C["Compared as text,<br/>not as a date"]
    C --> D["Empty dates match<br/>Imported dates mismatch"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class C,D bad
```

## What Changes

- **Date custom fields in the Filter panel get the same date box as standard date fields** — type `dd/mm/yyyy` (or the user's local format) or pick from the calendar.
- **Empty values never match a comparison.** "Greater than", "less than", "equals" etc. skip records with no value — for Date, Money, Number and every other custom field type.
- **"Is blank" / "Is null" find records with no value**, and "Is not null" leaves them out.
- **Date custom fields compare as dates**, including dates saved with a time part.
- **Money and Number custom fields get a number box** in the Filter panel, so `1,00,000` style input cannot be misread as `1`.
- **Every new Date custom-field value is saved in one standard form** (year-month-day), whether it comes from a form, an import, the API or an assistant.
- **A one-time clean-up** (in the operations docs, with a dry run) rewrites dates already saved in other forms, so old records filter correctly too. Support runs it by hand after the release.
- **Auto-assignment rules** that compare a Number/Money custom field also stop matching records where the field is empty (same cause, same fix).

### Key concepts

```mermaid
flowchart LR
    CF["Custom field<br/>(Date / Money / Number / Text)"] -->|"ticked"| SIF["Show in Filter"]
    SIF --> FP["Filter panel row"]
    FP --> CMP["Comparison<br/>(&gt;, &lt;, =, is blank…)"]
    CF --> SV["Saved value"]
    SV -->|"no value"| EV["Empty value"]
    SV -->|"date"| SDF["Standard date form<br/>2025-03-01"]
    CMP -.->|"never matches"| EV
```

| Concept | What it means for you | Example |
|---|---|---|
| Show in Filter | Setting on a custom field that adds it to the list page's Filter panel | *KYC Date* ticked on the Commitment form |
| Comparison | The middle drop-down of a filter row | "greater than" |
| Empty value | The field was never filled in, or cleared | Investor C's commitment has no KYC Date |
| Standard date form | How dates are stored behind the scenes; never shown to users | `2025-03-01` is shown as `01/03/2025` |
| One-time date clean-up | Support-run script that rewrites old non-standard dates; has a dry run | `20/02/2025` → `2025-02-20` |

**Empty value**
- What: a custom field with nothing in it — never filled, cleared, or left blank on import.
- Why it matters: comparisons must ignore it; only "is blank" / "is null" should find it.
- Does NOT cover: a Text field holding a space or the word "none" — that is a value.
- Example: "Placement Fee less than 1,00,000" must not return a commitment with no fee.

**One-time date clean-up**
- What: a script support pastes into the production console once, after this release.
- Why: dates imported before this release keep their old form until rewritten.
- Dry run first: lists every change it *would* make and every value it cannot read; changes nothing.
- Does NOT cover: values that are not dates at all (e.g. `TBD`) — listed for a person to fix.
- Example: `WOULD FIX CapitalCommitment #812 kyc_date: "20/02/2025" -> "2025-02-20"`.

### Flow Diagram

**Filtering on a Date custom field**

Before:
```mermaid
flowchart LR
    A["Pick 'KYC Date'"] --> B["Plain text box"] --> C["Type 01/01/2025"]
    C --> D["Compared as text"] --> E["Wrong rows,<br/>empty dates included"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,D,E manual
```

After:
```mermaid
flowchart LR
    A["Pick 'KYC Date'"] --> B["Date box with calendar"] --> C["Type or pick 01/01/2025"]
    C --> D["Compared as a date"] --> E["Correct rows,<br/>empty dates skipped"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,D,E new
```

**Filtering on a Money custom field**

Before:
```mermaid
flowchart LR
    A["Placement Fee &lt; 100000"] --> B["Empty fee read as 0"] --> C["Commitments with<br/>no fee included"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

After:
```mermaid
flowchart LR
    A["Placement Fee &lt; 100000<br/>(number box)"] --> B["Empty fee skipped"] --> C["Only real fees<br/>below 1,00,000"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class A,B,C new
```

**Saving a date from an import**

Before:
```mermaid
flowchart LR
    A["Spreadsheet cell<br/>20/02/2025"] --> B["Saved as typed"] --> C["Filters misread it"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

After:
```mermaid
flowchart LR
    A["Spreadsheet cell<br/>20/02/2025"] --> B["Read as 20 Feb 2025"] --> C["Saved as 2025-02-20"] --> D["Filters read it correctly"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Company admin, Alpha Capital | Marks *KYC Date* and *Placement Fee* as Show in Filter |
| Rahul | Fund operations user, Alpha Capital | Filters commitments by those fields |
| Priya | CapHive support | Runs the one-time date clean-up after the release |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Commitment form has<br/>KYC Date (Date) and<br/>Placement Fee (Money)"]
    end
    subgraph PA["Part A — once, after release (support)"]
        A1["A1 Dry run of date clean-up"] --> A2{"A2 Unreadable<br/>values listed?"}
        A2 -- "yes" --> A3["A3 Fix them on the record"] --> A1
        A2 -- "no" --> A4["A4 Apply clean-up"]
    end
    subgraph PB["Part B — once (admin setup)"]
        B1["B1 Tick Show in Filter<br/>on both fields"]
    end
    subgraph PC["Part C — every time (user)"]
        C1["C1 Open Commitments › Filter"] --> C2["C2 Pick KYC Date,<br/>'greater than', 01/01/2025"]
        C2 --> C3["C3 Add row: Placement Fee,<br/>'less than', 100000"]
        C3 --> C4["C4 Search"] --> C5["C5 Matching commitments,<br/>no empty values"]
    end
    P0 --> A1
    A4 --> B1
    B1 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4,B1 once
    class C1,C2,C3,C4,C5 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A Date or Money custom field on a form | Something to filter on | Settings › Form Types (exists today) |
| Records with values in it | Something to find | Forms or imports (exists today) |
| This release deployed | New filter behaviour | Release |

### Part A — once, after release (support)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Production console | Paste the script from the operations doc with dry run on | Reads every Date custom-field value; changes nothing | `WOULD FIX` and `SKIP` lines, then totals |
| A2 | Priya | Console output | Review `SKIP` lines | — | Values that are not dates, e.g. `TBD` |
| A3 | Priya / client | The record's Edit page | Correct the value | Saves it in the standard date form | Corrected date on the record |
| A4 | Priya | Production console | Run again with dry run off | Rewrites each `WOULD FIX` value | `FIX` lines, then totals |

### Part B — once (admin setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Settings › Form Types › CapitalCommitment › field › Show in Filter | Tick it for *KYC Date* and *Placement Fee* | Adds the fields to the Commitments Filter panel | Fields listed in the Filter field drop-down |

### Part C — every time (user)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Rahul | Commitments › Filter | Open the panel | — | Filter rows |
| C2 | Rahul | Filter row | Pick *KYC Date*, "greater than", type `01/01/2025` | Swaps the text box for a date box | Date box with calendar icon |
| C3 | Rahul | Filter › + | Pick *Placement Fee*, "less than", type `100000` | Shows a number box | Number box |
| C4 | Rahul | Filter › Search | Submit | Compares dates as dates, fees as numbers; skips empty values | Results list |
| C5 | Rahul | Results | Reload the page | Keeps the date box and the entered date | Same filter, same rows |

### What you see

Alpha Growth Fund II — commitments and their custom fields:

```
 Investor     KYC Date      Placement Fee
 ----------   -----------   -------------
 Investor A   01/03/2025        50,000
 Investor B   15/06/2024      2,00,000
 Investor C   (empty)         (empty)
 Investor D   20/02/2025*       75,000      * imported as text "20/02/2025"
```

Filter panel:

```
+-------------------------------------------------------------------+
| Filter                                                         x  |
|                                                                   |
| [ KYC Date        v ] [ greater than v ] [ 01/01/2025      [cal] ] |
| [ Placement Fee   v ] [ less than    v ] [ 100000              ]  |
|                                                                   |
|                                         [ Reset ]  [ Search ]     |
+-------------------------------------------------------------------+
```

Result, row by row:

```
 KYC Date > 01/01/2025          Placement Fee < 1,00,000     Both
 Investor A  01/03/2025  yes     50,000   yes                 YES
 Investor B  15/06/2024  no      2,00,000 no                  no
 Investor C  (empty)     skip    (empty)  skip                no
 Investor D  20/02/2025  yes     75,000   yes                 YES

 Today on production:  A, C   (C wrongly in; D wrongly out)
 After release:        A      (D still out: imported text date)
 After clean-up:       A, D
```

### What goes wrong

- **Imported dates still missing after the release.** Rahul filters *KYC Date > 01/01/2025* and Investor D (imported `20/02/2025`) is not listed.
  - Why: the clean-up has not been run yet; Investor D's date is still in its imported form.
  - Fix: Priya runs Part A. After it, the same filter lists Investor D.
- **Dry run lists `SKIP CapitalCommitment #915 kyc_date: "TBD"`.**
  - Why: "TBD" is not a date; the clean-up never guesses.
  - Fix: the client enters a real date (or clears it) on that commitment's Edit page, then the dry run is re-run.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Dry run, fix SKIPs, apply the date clean-up | Support | Once, after release |
| 2 | Tick Show in Filter | Company admin | Once per field (exists today) |
| 3 | Filter by a Date / Money custom field | Any user | Every time |

---

## User Stories

### US-1: Filter by a Date custom field in my date format

**As a** fund operations user,
**I want** to type a Date custom field's filter value in the same format as everywhere else,
**So that** I don't need to know how dates are stored.

**Acceptance criteria:**
- Choosing a Date custom field in a filter row replaces the value text box with the date box (text in the local format + calendar icon), exactly like a standard date column.
- Typing `01/01/2025` or picking 1 January 2025 from the calendar filters on 1 January 2025.
- After Search, the reloaded page still shows the date box with `01/01/2025` in it.
- Works for Date custom fields of an associated record too (e.g. an Investor Date field on the Commitments filter).
- Choosing a different field in the row clears the value and shows that field's input.

### US-2: Comparisons ignore empty values

**As a** fund operations user,
**I want** "greater than", "less than" and other comparisons to skip records where the field is empty,
**So that** results only contain records that actually meet the condition.

**Acceptance criteria:**
- *KYC Date greater than 01/01/2025* does not return records with no KYC Date.
- *Placement Fee less than 100000* does not return records with no Placement Fee.
- *Placement Fee greater than -1* does not return records with no Placement Fee.
- "Is blank" and "Is null" return the records with no value; "Is not null" excludes them.
- Applies to every custom field type in the Filter panel, not only Date and Money.

### US-3: Dates compare as dates

**As a** fund operations user,
**I want** date custom fields compared by calendar date,
**So that** "greater than 1 January" does not include 1 January itself.

**Acceptance criteria:**
- A date saved with a time part (e.g. `2025-01-01 00:00`) counts as 1 January 2025: excluded by "greater than 01/01/2025", included by "greater than or equal".
- "Equals 01/03/2025" finds records whose KYC Date is 1 March 2025.

### US-4: Money filters take plain numbers

**As a** fund operations user,
**I want** a number box for Money and Number custom fields,
**So that** I cannot accidentally filter on `1` by typing `1,00,000`.

**Acceptance criteria:**
- Choosing a Money or Number custom field shows a number input in the value position.
- *Placement Fee less than 100000* returns 50,000 and 75,000, not 2,00,000.

### US-5: New dates are saved in one standard form

**As a** support person,
**I want** every Date custom-field value saved the same way,
**So that** filters keep working for future imports.

**Acceptance criteria:**
- Importing a Date custom field from a date-formatted cell, a date-time cell, or a text cell `20/02/2025` all save 20 February 2025 in the standard form.
- A text cell that is not a date (e.g. `TBD`) is rejected by the import with the existing "must be a valid date" message, as today.
- The record page shows the same date as before the change.
- Text dates are read day-first (`03/01/2025` = 3 January 2025), the same way the import already checks them.

### US-6: Clean up old imported dates safely

**As a** support person,
**I want** a dry-run-first script that rewrites old non-standard dates,
**So that** records imported before the release filter correctly.

**Acceptance criteria:**
- The script lives in the operations docs with step-by-step instructions; it is not a scheduled or menu task.
- Dry run (the default) prints a `WOULD FIX` line per value it would change and a `SKIP` line per value it cannot read; it changes nothing.
- Apply prints a `FIX` line per value changed and totals at the end.
- Values already in the standard form, and empty values, are left alone and not listed.
- Running it a second time changes nothing.
- It can be limited to one company.

---

## UI Behavior

### Filter panel row (any list page with custom fields in the filter)

```
+-------------------------------------------------------------------------+
| [ Field            v ] [ Comparison v ] [ Value                    ]    |
|                                                                         |
|  Text / Select field:   [ contains   v ] [ Lagos                   ]    |
|  Date field:            [ greater... v ] [ 01/01/2025        [cal] ]    |
|  Money / Number field:  [ less than  v ] [ 100000                  ]    |
+-------------------------------------------------------------------------+
```

**Behavior notes:**
- The value input switches the moment a field is picked; the previous value is cleared.
- The date box placeholder and tooltip show the user's format (`dd/mm/yyyy` for most users, `mm/dd/yyyy` for US browser locale).
- Clicking the calendar icon opens the date picker; typing is the main way in.
- The number box accepts decimals and negatives; no thousands separators.
- On reload after Search, each row shows the right input with the submitted value.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Auto-assignment rule *date* conditions (they use a separate comparison) | Future change |
| Date-range quick filters outside the Filter panel (grid column filters) | Unchanged |
| Showing Money values with currency symbols in the filter box | Not planned |
| Fixing values that are not dates (e.g. `TBD`) automatically | Listed by the clean-up for a person to fix |
| Changing how dates are displayed on record pages | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Date filter value | The date box only submits a valid date; a half-typed date submits nothing (row ignored) | Empty |
| Money / Number filter value | Number (decimals, negatives allowed) | Empty |
| Date custom field on save | Must be a readable date; saved as year-month-day | As today |
| Clean-up script | Dry run unless explicitly switched to apply | Dry run |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Date field, "greater than", record date empty | Record not listed |
| Money field, "less than", record fee empty | Record not listed |
| Any field, "is blank" | Records with no value listed |
| Any field, "is not null", record value empty | Record not listed |
| Date saved as `2025-01-01 00:00`, "greater than 01/01/2025" | Record not listed |
| Date imported as text `20/02/2025`, before clean-up | Not listed by date comparisons |
| Same record after clean-up | Listed by the matching date comparisons |
| Import cell `03/01/2025` | Saved and shown as 3 January 2025 |
| Import cell `TBD` | Row fails: "KYC Date must be a valid date" (as today) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Clean up old dates automatically on deploy? | No — a documented one-time script, run by hand, dry run first |
| 2 | Where do text dates get read as day-first vs month-first? | Day-first, matching the existing import check |
| 3 | Do empty values match any comparison? | No, for every custom field type |
| 4 | Normalise dates only on import, or on every save? | Every save (forms, imports, API, assistants) |
| 5 | Is a Text field holding `""` empty? | Yes — treated the same as no value |

---

## Capabilities

### New Capabilities

- `forms/custom-field-filters`: how custom fields marked Show in Filter are offered, entered and compared in list-page filters, and how Date custom-field values are stored so they compare correctly.

### Modified Capabilities

<!-- None: no existing spec covers custom-field filtering or custom-field value storage. -->

---

## Impact

- **Filter panel** on every list page whose records have custom fields (Commitments, Investors, KYCs, Deals …).
- **Saving any record with a Date custom field** — forms, imports, API, onboarding/assistant tools.
- **Auto-assignment rules** comparing a Number/Money custom field — empty values stop matching.
- **Operations docs** — new one-time clean-up page.
- No new screens, settings, permissions or notifications.

---

## Benefits

1. Date filters accept the date format users already use, with a calendar.
2. Filter results no longer contain records with empty values.
3. Money and Number filters give the same answer as a person reading the list.
4. Imports from any spreadsheet date style filter correctly, now and in future.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who can see the list page today; Show in Filter is still set by company admins. |
| What happens to existing data? | Nothing on release. Support's one-time clean-up rewrites old non-standard dates; dates look the same on screen afterwards. |
| Will any date change meaning? | Text dates are read day-first, as the import already checked them. A US-locale user may see an ambiguous old text date (`03/01/2025`) switch from 1 March to 3 January — the clean-up dry run lists these. |
| Is the clean-up audited? | No — it writes directly. The dry-run and apply output are the record; keep them. |
| Does it affect search (the top search bar)? | No — custom fields are not part of search. |
| Do auto-assignment rules change? | Number/Money conditions stop matching records where the field is empty. Date conditions are unchanged. |
| Pricing, billing, notifications? | No change. |

---

## Design Principle for the Next Phase

- Reuse the existing date box already used for standard date columns in the Filter panel — no new widget.
- Fix empty-value handling in the **one** place every custom-field filter's comparison is built, so all types and the rule matcher benefit together.
- Normalise dates in the existing custom-field validation path, not per import.
- Risk: production runs MySQL and tests run SQLite, which treat empty JSON values differently. The design must pick one expression that behaves the same on both, and plan a manual check on MySQL.
- Keep the clean-up script self-contained in the doc, modelled on the existing dashboard-widget clean-up doc.
