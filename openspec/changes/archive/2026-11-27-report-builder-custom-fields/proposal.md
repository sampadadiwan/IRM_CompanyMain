# Report Builder: custom fields as columns — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Firms record much of what they report on in **custom fields** they define themselves (e.g. a KYC's
  *Risk rating*, *Relationship manager*, *FATCA status*), not in the fields every firm has.
- The Report Builder never offers these. A KYC report on dev (report #126) lists only the standard KYC fields —
  none of the firm's own fields appear in Guided setup or in the builder.
- Asking the AI ("Describe your report") has the same gap: it is never told the firm's custom fields exist, so a
  question like *"who is flagged for AML review, with their RM"* is drafted without them — and if it named one
  anyway, the draft would drop it.
- Looking for another way in, a user opens the report's page and clicks **Configure Grids** — and gets
  **"Access Denied"**. That page was never meant for Report Builder reports; it fails, and calls the failure a
  permissions problem.

```mermaid
flowchart LR
    CF["Firm's custom fields<br/>(Risk rating, RM, FATCA…)"] -. "never offered" .-> RB["Report Builder<br/>column lists"]
    CF -. "never told" .-> AI["AI draft"]
    U["User"] --> CG["Report page › Configure Grids"] --> AD["Access Denied"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class AD bad
```

## What Changes

- A report's **own table** offers its custom fields as columns, beside the standard ones — in Guided setup and
  in the builder.
- **Related data with one record per row** (e.g. a commitment's KYC, a commitment's investor, a call's fund) offers
  that record's custom fields too.
- The **AI draft** is told the firm's custom fields for the table and its one-per-row related data, and may use
  them; the draft keeps them.
- Custom-field columns show, sort, total-where-sensible and export like any other column, formatted by their type
  (number, date, yes/no, text).
- On a Report Builder report's page, **Configure Grids** is replaced by **Edit columns**, which opens the builder
  on its Columns tab — no more "Access Denied".
- Nothing changes for existing reports; no data moves. No **BREAKING** changes.

### Key concepts

```mermaid
flowchart TD
    R["Report"] -->|"one row per record of"| T["Row table<br/>(e.g. Capital Commitment)"]
    T -->|"has"| SC["Standard fields<br/>(Folio, Committed amount)"]
    T -->|"has"| OC["Own custom fields<br/>(Commitment: Source)"]
    T -->|"one per row"| O["One-per-row related data<br/>(the commitment's KYC)"]
    O -->|"has"| OCF["Its custom fields<br/>(KYC: Risk rating)"]
    T -.->|"many per row — not in this change"| M["Many-per-row related data<br/>(a KYC's commitments)"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#eeeeee,stroke:#9e9e9e,color:#555
    class OC,OCF new
    class M later
```

| Concept | What it means for you | Example |
|---|---|---|
| Custom field | A field your firm added to a form | KYC › *Risk rating* = Low |
| Row table | What each report row is | Capital Commitment → one row per folio |
| Related data, one per row | A single linked record per row | A commitment's KYC |
| Related data, many per row | Several linked records per row, shown as a total | A KYC's 3 commitments → ₹1.5 Cr |

**Row table decides the rows**
- What: a report has one row per record of the table it was started from.
- Why it matters: to see *one row per commitment with each KYC's Risk rating*, start from **Capital Commitment**
  and add the KYC as related data — not the other way round.
- Not covered: changing an existing report's row table (start a new report).
- Example: report on Capital Commitment, F-001 / ₹50 L / KYC Risk rating *Low*.

**Many-per-row custom fields are not in this change**
- What: a KYC report totalling its commitments' custom fields (Sum / Latest / List).
- Why: needs totalling of custom values in the database; sized as a follow-up (see [design](design.md#deferred-many-per-row-custom-fields)).
- Example not covered: KYC row with *Latest commitment's Source*.

### Flow Diagram

Picking columns — before and after:

```mermaid
flowchart LR
    subgraph Before
      A1["Open Guided setup › Columns"] --> A2["Standard KYC fields only"] --> A3["Custom field missing —<br/>export, then add it by hand in Excel"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A3 manual
```

```mermaid
flowchart LR
    subgraph After
      B1["Open Guided setup › Columns"] --> B2["Standard + custom fields<br/>(marked 'Custom')"] --> B3["Add Risk rating → column appears"]
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B2,B3 new
```

Asking the AI — before and after:

```mermaid
flowchart LR
    subgraph Before
      C1["Ask: commitments with KYC risk rating"] --> C2["AI sees standard fields only"] --> C3["Draft without Risk rating<br/>'couldn't find risk rating'"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C3 manual
```

```mermaid
flowchart LR
    subgraph After
      D1["Ask: commitments with KYC risk rating"] --> D2["AI sees standard + custom fields"] --> D3["Draft includes<br/>KYC › Risk rating"]
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class D2,D3 new
```

Report page — before and after:

```mermaid
flowchart LR
    subgraph Before
      E1["Report page"] --> E2["Configure Grids"] --> E3["Access Denied"]
    end
    subgraph After
      F1["Report page"] --> F2["Edit columns"] --> F3["Builder, Columns tab"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class E3 manual
    class F2,F3 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Company admin | Has already added custom fields to the KYC and Commitment forms |
| Rahul | Fund ops, can create reports | Builds the report, asks the AI, exports |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Custom fields on the KYC form<br/>(Risk rating, RM)"]
        Z2["KYCs and commitments with values filled in"]
    end
    subgraph PA["Part A — build by hand (Guided setup)"]
        A1["A1 Reports › New › Guided setup"] --> A2["A2 Name + pick Capital Commitment"]
        A2 --> A3["A3 Columns: add Folio, Committed amount,<br/>Source (Custom)"]
        A3 --> A4["A4 Related Data: add Investor KYC"]
        A4 --> A5["A5 Add KYC › Risk rating, KYC › RM"]
        A5 --> A6{"A6 Preview shows values?"}
        A6 -- "blank" --> A7["A7 Check values are filled on the KYC"] --> A6
    end
    subgraph PB["Part B — or ask the AI"]
        B1["B1 Reports › Describe your report"] --> B2["B2 Ask the question"] --> B3["B3 Draft includes KYC › Risk rating"] --> B4["B4 Accept draft"]
    end
    subgraph PC["Part C — every time"]
        C1["C1 Open report › sort by Risk rating"] --> C2["C2 Export to Excel"]
        C3["C3 Report page › Edit columns"] --> C4["Builder, Columns tab"]
    end
    P0 --> A1
    P0 --> B1
    A6 -- "yes" --> C1
    B4 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4,A5,A6,A7,B1,B2,B3,B4 once
    class C1,C2,C3,C4 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Custom fields on the form | They become columns | Settings › Form Types › (form) › Custom fields |
| Values on records | Columns show them | Each KYC / commitment form |
| Right to create reports | To build one | Today's report access |

### Part A — build by hand (Guided setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Rahul | Reports › New report › Guided setup | Open | Lists report tables | Table cards |
| A2 | Rahul | Guided setup | Name "Folios with KYC risk", pick Capital Commitment | Creates the report | Columns step |
| A3 | Rahul | Columns step › Available on Capital Commitment | Click **Add** on Folio, Committed amount, Source | Adds them in order | "Source" carries a *Custom* tag; right panel shows 3 columns |
| A4 | Rahul | Related Data step | Add **Investor KYC** | Links each commitment to its KYC (one per row) | Investor KYC listed |
| A5 | Rahul | Related Data › Investor KYC columns | Add Risk rating, Relationship manager | Adds `KYC › Risk rating`, `KYC › RM` | Both tagged *Custom* |
| A6 | Rahul | Review / preview | Look at the preview | Reads each row's values | Values per folio |
| A7 | Rahul | KYC form | If blank: fill the field on the KYC | — | Value appears on next preview |

### Part B — or ask the AI

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Rahul | Reports › Describe your report | Open | — | Question box |
| B2 | Rahul | Question box | "Each folio with its committed amount and the investor's KYC risk rating" | Sends the question and the **names** of fields (including custom ones) — never values | "Drafting…" |
| B3 | Rahul | Draft | Read the draft | Checks every column exists for this firm | Columns: Folio, Committed amount, KYC › Risk rating |
| B4 | Rahul | Draft › Use this | Accept | Saves the report | Report preview |

### Part C — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Rahul | Report view › column header | Sort by Risk rating | Sorts rows by the value | High → Low |
| C2 | Rahul | Report view › Export | Export | Writes the columns as shown | Excel with Risk rating column |
| C3 | Rahul | Report page (Reports › report) | Click **Edit columns** | Opens the builder on Columns | Builder, Columns tab |

### What you see

```
+--------------------------------------------------------------------------------+
| Guided setup > Columns                                                         |
+--------------------------------------+-----------------------------------------+
| Available on Capital Commitment      | Your columns so far                 (3) |
|  Commitment date            [+ Add]  |  Folio                                  |
|  Committed amount           [+ Add]  |  Committed amount                       |
|  Folio                      [ v ]    |  Source                                 |
|  Source         (Custom)    [ v ]    |                                         |
|  Feeder ref     (Custom)    [+ Add]  |                                         |
+--------------------------------------+-----------------------------------------+

Report: Folios with KYC risk                               Total (3 rows)
+--------+------------------+-----------+-------------------+----------------+
| Folio  | Committed amount | Source    | KYC > Risk rating | KYC > RM       |
+--------+------------------+-----------+-------------------+----------------+
| F-001  |       50,00,000  | Direct    | Low               | Asha Iyer      |
| F-002  |       75,00,000  | Direct    | Low               | Asha Iyer      |
| F-003  |       25,00,000  | Placement | High              | Vikram Rao     |
+--------+------------------+-----------+-------------------+----------------+
| Total  |     1,50,00,000  |           |                   |                |   50L + 75L + 25L = 1.5 Cr
+--------+------------------+-----------+-------------------+----------------+
```

### What goes wrong

- **A column shows blank for some rows** — the record has no value in that custom field (or the commitment has no
  KYC linked). The cell is blank, not an error. Fix: fill the field on the record; the next preview shows it.
- **A custom field is renamed or deleted later** — the report keeps the column but it shows blank, and the builder's
  health check lists it as "no longer available". Fix: remove the column, or add the renamed field.
- **"Configure Grids" link saved in a bookmark** — opening it for a Report Builder report now sends you to the
  builder's Columns tab instead of "Access Denied".

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add custom fields to the form (exists today) | Meera | Once |
| 2 | Pick Capital Commitment, add columns incl. custom ones | Rahul | Once per report |
| 3 | Add Investor KYC, add its custom fields | Rahul | Once per report |
| 4 | Open / export the report | Rahul | Every time |

---

## User Stories

### US-1: Own custom fields as columns

**As a** report builder user, **I want** my table's custom fields in the column list, **so that** I can report on
what my firm actually tracks.

**Acceptance criteria:**
- Guided setup › Columns and the builder's Columns tab list the table's custom fields with the standard fields,
  each marked *Custom*, labelled with the field's label.
- Adding one adds a column showing each record's value.
- Only the signed-in firm's custom fields are listed — never another firm's.
- Fields with no value of their own — layout (*GridColumns*), headings (*Header*) and file uploads (*File*) — are
  not listed; calculated fields are.

### US-2: Custom fields of one-per-row related data

**As a** user reporting on commitments, **I want** the commitment's KYC custom fields, **so that** I get one row
per commitment with KYC details.

**Acceptance criteria:**
- After adding Investor KYC as related data, its custom fields are offered with its standard fields.
- The column is headed `Investor KYC › <label>` and shows the linked KYC's value, blank when there is no KYC.
- Many-per-row related data (e.g. a KYC's commitments) does **not** offer custom fields.

### US-3: Typed and sortable

**As a** user, **I want** custom columns to behave like other columns, **so that** totals, sort and export are right.

**Acceptance criteria:**
- Number and Money fields are right-aligned and may be totalled; dates show as dates; checkboxes as Yes/No (or the
  field's own two labels, as on the record page); the rest as text.
- Sorting by a custom column orders rows by its value (numbers numerically: 9 before 10).
- Excel export carries the column with its type (numbers as numbers, dates as dates).

### US-4: The AI uses custom fields

**As a** user asking the AI for a report, **I want** it to know my custom fields, **so that** the draft includes them.

**Acceptance criteria:**
- A question naming a custom field (by label) produces a draft with that column.
- Only field names and labels are sent — never values.
- A column the AI names that the firm does not have is removed from the draft and listed under "couldn't do".

### US-6: Find a column quickly

**As a** user of a firm with many custom fields, **I want** to search Guided setup's column lists, **so that** I don't
scroll a long list after every Add.

**Acceptance criteria:**
- The Columns step and the Summarize step have a search box above their lists.
- Typing narrows the list to columns whose name contains the text; "custom" lists the firm's custom fields.
- What you typed stays after each **Add**, and the list stays narrowed.

### US-5: No dead end from the report page

**As a** user on a Report Builder report's page, **I want** a working way to change its columns.

**Acceptance criteria:**
- The page shows **Edit columns** (not Configure Grids); it opens the builder on its Columns tab.
- Only users allowed to edit the report see it.
- Opening the old Configure Grids address for a Report Builder report redirects to the same place, with no
  "Access Denied".
- Classic (non-builder) reports keep Configure Grids exactly as today.

---

## UI Behavior

### Guided setup › Columns and Builder › Columns tab

```
┌──────────────────────────────────────────────┐
│  Available on Investor KYC                    │
│  ⌕ search…                                    │
│  ▢ Full name                         [+ Add]  │
│  ▢ PAN                               [+ Add]  │
│  ▢ Risk rating            Custom     [+ Add]  │
│  # Annual income          Custom     [+ Add]  │
│  📅 KYC review date        Custom     [+ Add]  │
└──────────────────────────────────────────────┘
```

**Behavior notes:**
- Custom fields sit in the same list, sorted by label with the rest; the *Custom* tag tells them apart.
- In the builder's grouped picker they go into the group for their type (Amounts / Dates / Yes/No / Names & text).
- If a custom field has the same label as a standard field, both show with a small hint telling them apart.
- Icon follows the field's type (number, date, yes/no, text).

### Report page (Reports › a Report Builder report)

```
┌──────────────────────────────────────────────────────────────┐
│  Folios with KYC risk                                        │
│  [Open Builder]  [Edit columns]  [Delete]                    │
└──────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- *Edit columns* replaces *Configure Grids* only for Report Builder reports.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Custom fields of many-per-row related data (totals, Latest, List, pivots) | Follow-up change — sized in design |
| Filtering on custom fields in the builder's Filters step | Follow-up |
| Changing an existing report's row table | Not planned — start a new report |
| Custom fields reached two hops away (e.g. commitment › KYC › investor's fields) | Follow-up |
| Configure Grids for classic reports and form types | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Custom column | Must be a custom field of the signed-in firm on that table | — |
| Field type offered | All except *GridColumns*, *Header* and *File* | — |
| Related data | Custom fields only on one-per-row related data | — |
| AI draft column | Kept only if it passes the same rule | Removed + listed under "couldn't do" |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Record has no value for the field | Blank cell |
| Commitment has no KYC linked | Blank KYC cells |
| Field later deleted from the form | Column stays, shows blank; health check flags it |
| Two forms for the same table (e.g. *Feeder* commitments, Individual and Non-individual KYC) | Fields of all of them are offered, each once |
| A field is on only some of the table's forms | Its forms show beside it, e.g. "· Non individual" or "· Individual (SEBI)"; typing a form or tag in the search finds it |
| Forms give a field different types (Select on one, Text on another) | One column, values shown as entered; the Custom tag's tooltip lists the other labels |
| A multi-select field | "Equity, Debt" |
| Number field holds text by mistake | Shown as entered; treated as blank in totals |
| Total on a Number / Money custom column | Same total row as other number columns |
| Another firm has a field with the same name | Not shown; only your firm's fields |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which custom fields? | The row table's own + one-per-row related data |
| 2 | Many-per-row custom fields? | Deferred; sized in design |
| 3 | "One row per commitment with KYC data"? | Start from Capital Commitment; add Investor KYC as related data |
| 4 | Configure Grids on builder reports? | Replaced by *Edit columns* → builder Columns tab |
| 5 | One change or two? | One change |
| 6 | Field types | Number/Money → number, Date → date, Checkbox → yes/no, else text; *GridColumns*, *Header*, *File* excluded; calculated included |
| 7 | Sorting | Supported, by value |
| 8 | AI | Sees custom field names/labels for the table and its one-per-row related data |

---

## Capabilities

### New Capabilities

- `reports/report-builder-custom-fields`: custom fields offered, shown, sorted, exported and used by the AI in the
  Report Builder, for the row table and one-per-row related data.

### Modified Capabilities

- `ui/grid-columns-inline-settings`: *Configure Grids shows the same list* — for a Report Builder report the report
  page offers *Edit columns* (builder, Columns tab) instead, and the Configure Grids address redirects there.

---

## Impact

- Report Builder: Guided setup Columns and Related Data steps, builder Columns / Related data tabs, report view, export.
- "Describe your report" (AI draft) and its draft checks.
- Report page (Reports › a report) button bar; the Configure Grids page for Report Builder reports.
- No new settings, no data changes, no new access rules.

---

## Benefits

1. Reports carry the data the firm actually tracks — no exporting and stitching in Excel.
2. The AI drafts usable reports for questions about custom fields.
3. No "Access Denied" dead end from the report page.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who can build reports today. |
| Will existing reports change? | No — they show the same columns until someone adds a custom one. |
| Can another firm see our field names? | No. Only your firm's fields are offered, checked on every request. |
| Does the AI see our data? | No — only field names and labels, as today for standard fields. |
| Why can't my KYC report show one row per commitment? | A report has one row per record of its table. Start from Capital Commitment and add Investor KYC. |
| Can I total a custom field across a KYC's commitments? | Not yet — that is the many-per-row follow-up. |
| What happened to Configure Grids on my builder report? | It's now *Edit columns* and opens the builder, where columns are managed. |

---

## Design Principle for the Next Phase

- **Reuse, don't rebuild:** the list of a firm's custom fields already exists (used by Configure Grids); reading a
  custom value in the database already exists (used by list filters). Use both.
- **Risk — leaking between firms:** the Report Builder's column list today is the same for every firm. Custom fields
  are per firm; they must be looked up per request and never kept at a level shared by all firms.
- **Risk — one list, many readers:** the picker, the "is this column allowed?" check, the AI prompt and the draft
  checks all read the same column list. Change it in one place so they can't disagree.
- **Risk — dotted names:** a custom field's name looks like related data (`custom_fields.x`); the report reader must
  tell the two apart explicitly.
