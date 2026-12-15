# Reporting Account Entries in Portfolio Reports — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Contents

- [Why](#why)
- [What Changes](#what-changes)
- [Workflow Journey](#workflow-journey)
- [User Stories](#user-stories)
- [UI Behavior](#ui-behavior)
- [How this differs from KYC documents and investor statements](#how-this-differs-from-kyc-documents-and-investor-statements)
- [What This Feature Does NOT Cover](#what-this-feature-does-not-cover)
- [Validation Rules](#validation-rules)
- [Behavior Rules](#behavior-rules)
- [Resolved Design Decisions](#resolved-design-decisions)
- [Capabilities](#capabilities)
- [Impact](#impact)
- [Benefits](#benefits)
- [FAQ](#faq)
- [Design Principle for the Next Phase](#design-principle-for-the-next-phase)

---

## Why

- The fund's allocation run already works out, for each portfolio company, figures such as
  **Amount Invested**, **Deal Expense** and **Exit Cost**, and the fund's own figures such as
  **Management Fee**.
- KYC documents and investor statements can already print these "reporting" figures. Portfolio
  reports, per-company and consolidated, cannot.
- Today an analyst copies them by hand from the fund's account entries into the report, every
  quarter and for every company. That is slow and error-prone.

## What Changes

- Portfolio report templates (per-company and consolidated) can print the allocation run's
  reporting figures, **per fund**:
  - the **company's own** figures in that fund (Amount Invested, Deal Expense, …), and
  - the **fund's** figures (Management Fee, …), as KYC documents already offer them.
- The consolidated report also offers a **total per fund** over the companies in the run.
- Only figures dated **exactly the report's end date** are used. If the allocation run was not
  done for that date, the fields print blank.
- Nothing changes for existing templates: a template that does not use the new fields renders as
  before.

### Key concepts

```mermaid
flowchart LR
    AR["Allocation run<br/>for 30 Sep 2026"] --> CF["Company figures<br/>(Ace Limited in Alpha Fund I)"]
    AR --> FF["Fund figures<br/>(Alpha Fund I)"]
    CF --> PR["Per-company report<br/>reporting.*"]
    FF --> PR2["Per-company report<br/>reporting_fund.*"]
    CF --> CT["Consolidated report<br/>total per fund over the run's companies"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Reporting figure | A figure the fund's allocation run produced for a date, marked "for reporting" | Amount Invested on 30 Sep 2026 |
| Company figure | A reporting figure for one portfolio company in one fund | Ace Limited in Alpha Fund I: Amount Invested ₹12.50 Cr |
| Fund figure | A reporting figure for the fund as a whole | Alpha Fund I: Management Fee ₹45.00 L |
| Report end date | The "to" date the report is run for | 30 Sep 2026 |
| Fund total (consolidated) | A company figure added up over the companies in this run, for one fund | Ace ₹12.50 Cr + Beta ₹7.50 Cr = ₹20.00 Cr |

**Company figure**
- What: one figure per company, per fund, per date, by name.
- Why: a portfolio report is about one company; these are the figures about it.
- Not covered: a company's figures split per investor (investor documents show those).
- Example: `alpha_fund_i_data.reporting.amount_invested` → ₹12.50 Cr.

**Fund figure**
- What: the fund-level figures for the date, figures with the same name added together,
  as KYC documents do.
- Why: templates often show fees and expenses next to the company's figures.
- Not covered: investor-level (folio) figures.
- Example: `alpha_fund_i_data.reporting_fund.management_fee` → ₹45.00 L.

### Flow Diagram

Producing a quarterly portfolio report that shows allocation figures — before:

```mermaid
flowchart LR
    A["Allocation run for the quarter"] --> B["Analyst opens the fund's account entries"]
    B --> C["Copies each company's figures into the report by hand"]
    C --> D["Report sent"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

After:

```mermaid
flowchart LR
    A["Allocation run for the quarter"] --> B["Template prints the figures"]
    B --> D["Report sent"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Ravi | Fund accountant | Runs the fund's allocation for the quarter end |
| Meera | Portfolio analyst (can generate portfolio reports) | Adds the fields to the template; generates the reports |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund formulas set up for portfolio companies"]
        Z2["Portfolio report with a Word template"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Meera adds the fields to a copy of the template"] --> A2["A2 Uploads the copy as the report's template"]
    end
    subgraph PB["Part B — every quarter"]
        B1["B1 Ravi runs the allocation for the quarter end"] --> B2["B2 Meera generates the report for that quarter"]
        B2 --> B3{"B3 Figures shown?"}
        B3 -- "blank" --> B4["B4 Check the end date matches the allocation date"]
        B4 --> B1
    end
    P0 --> A1
    A2 --> B1
    B3 -- "yes" --> B5["B5 Report ready"]
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2 once
    class B1,B2,B3,B4,B5 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Fund formulas that produce company and fund figures | They create the figures | Fund › Formulas (exists today) |
| A portfolio report with a Word template | The fields go in the template | Portfolio Reports (exists today) |
| The exact field names | Each figure's name becomes its field | Fund › Account Entries, the entry's name |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Word | Adds `=alpha_fund_i_data.reporting.amount_invested.money_amount` and `=alpha_fund_i_data.reporting_fund.management_fee.money_amount` to a copy of the template | — | Field codes in the template |
| A2 | Meera | Portfolio Reports › report › Templates | Uploads the copy | Stores it as the report's template | The template listed |

### Part B — every quarter

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Ravi | Fund › Allocations | Runs the allocation for 30 Sep 2026 | Creates the reporting figures dated 30 Sep 2026 | The run completes |
| B2 | Meera | Portfolio Reports › "Bulk Generate (Legacy)" | Picks Ace Limited and Beta Corp, 1 Jul 2026 to 30 Sep 2026, the template; "Generate Report" | Fills each fund's figures for 30 Sep 2026 | The run's summary notification |
| B3 | Meera | Ace Limited › Documents › Portfolio Reports | Opens the report | — | The figures, as below |

### What you see

Per-company report for Ace Limited, 1 Jul – 30 Sep 2026:

```
Alpha Fund I
  Amount Invested (Ace Limited)      ₹12,50,00,000
  Deal Expense (Ace Limited)            ₹3,40,000
  Management Fee (fund)                ₹45,00,000
```

Consolidated report for Ace Limited and Beta Corp, fund totals:

```
Alpha Fund I
  Amount Invested, these companies   ₹20,00,00,000   = Ace ₹12,50,00,000 + Beta ₹7,50,00,000
  Amount Invested, whole fund        ₹25,00,00,000   = Ace + Beta + Gamma ₹5,00,00,000 (not in this run)
  Management Fee (fund)                ₹45,00,000
```

- "These companies" adds up only the companies selected for the run.
- "Whole fund" is the fund figure, as a KYC document would show it.

### What goes wrong

- Meera runs the report to **29 Sep 2026**; the allocation was run for **30 Sep 2026**.
- The report is still produced, but the allocation fields are **blank**: figures are taken only
  for the exact end date.
- Fix: run the report to 30 Sep 2026 (or ask Ravi to run the allocation for 29 Sep 2026), then
  generate again.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add the fields to the template | Meera | Once |
| 2 | Run the allocation for the quarter end | Ravi | Every quarter (already done today) |
| 3 | Generate the report to that same date | Meera | Every quarter |

---

## User Stories

### US-1: Company figures in the per-company report

**As a** portfolio analyst,
**I want** the report to print the company's own allocation figures in each fund,
**So that** I stop copying them by hand.

**Acceptance criteria:**
- `<fund>_data.reporting.<name>` prints the company's figure with that name in that fund, dated the
  report's end date.
- A company in two funds has each fund's own figures under that fund.
- A figure not present for the end date prints blank; the report is still produced.

### US-2: Fund figures in the per-company report

**As a** portfolio analyst,
**I want** the fund's own figures (fees, expenses) next to the company's,
**So that** the report shows both without a second document.

**Acceptance criteria:**
- `<fund>_data.reporting_fund.<name>` prints the fund figure with that name for the end date.
- Fund figures with the same name are added together, as in KYC documents.

### US-3: The same fields in the consolidated report

**As a** portfolio analyst,
**I want** the consolidated report's per-company fund rows and fund totals to offer the same fields,
**So that** one template wording works in both reports.

**Acceptance criteria:**
- In the company list, each fund row offers `reporting.<name>` and `reporting_fund.<name>`.
- Each fund total offers `reporting.<name>` (sum over the run's companies in that fund) and
  `reporting_fund.<name>` (the fund's figure).

---

## UI Behavior

### Screens

N/A — no screen changes. The new fields are used in the Word template, and appear in the generated
document (see [What you see](#what-you-see)).

**Behavior notes:**
- The field names are the figure's name in lower case with underscores: "Amount Invested" →
  `amount_invested`, "Management Fee" → `management_fee` (the same rule KYC documents use).
- Each field is a figure: `.money_amount` prints its amount with the currency and the existing money formatting ("₹50,00,00,000.00"); `.amount` prints the bare number.

---

## How this differs from KYC documents and investor statements

| | KYC document | Investor statement | Portfolio reports (this change) |
|---|---|---|---|
| Field form | `reporting_<name>`, `reporting_fund_<name>` | same | per fund: `<fund>_data.reporting.<name>`, `.reporting_fund.<name>` |
| Which fund | one, only when chosen | the commitment's fund | each fund the company is invested in |
| `reporting` | the investor's own figures | the commitment's own figures | the **company's** own figures |
| `reporting_fund` | all fund-level figures | all figures with no investor | same as KYC |
| Same name twice | added together | **last one shown, not added** | added together |
| Date | exactly the end date | same | same |
| Totals across companies | — | — | consolidated fund totals |

- **Nested names:** portfolio reports cover several funds, so the figures sit under each fund;
  the same wording works in the per-company and the consolidated report.
- **Investor statement does not add up:** for a figure that exists once per company (e.g. Amount
  Invested), the investor statement's `reporting_fund_amount_invested` shows one company's amount,
  while the KYC document shows the fund-wide total. Noted here; not changed by this proposal.
- **Entry type:** in all three, two figures with the same name but different types share one
  field and one overwrites the other. Portfolio reports keep that rule for consistency.
- **Possible double count (KYC and portfolio `reporting_fund`):** a name used both by a fund figure
  and by company figures on the same date would be added together. It does not occur in current
  data (checked for "Portfolio FMV", the only shared name).

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Company figures split per investor | Investor documents (KYC, investor statement) |
| Figures for dates other than the exact end date | Not planned |
| Changing how KYC documents or investor statements read their figures | Separate change, if wanted |
| Checking these fields in Template Check | Portfolio reports are not in Template Check's record check today |
| Other document types | Not planned |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Report end date | Figures are matched to it exactly | — |
| Field name | The figure's name, lower case, spaces and `:,;` removed between words | — |
| Missing figure | Prints blank | Blank |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Allocation run for the report's end date | Figures printed |
| No allocation run for the end date | Fields blank; report still produced |
| Company in two funds | Each fund's figures under that fund |
| Fund has a figure the company does not | `reporting_fund` shows it; `reporting` for that name is blank |
| Same name, several fund figures on the date | Added together |
| Consolidated, fund total | `reporting`: sum over the selected companies in that fund; `reporting_fund`: the fund's figure |
| Template without the new fields | Unchanged |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which figures? | Both: the company's own (`reporting`) and the fund's (`reporting_fund`) |
| 2 | Which date? | Exactly the report's end date, as KYC and investor statements |
| 3 | How are fund figures read? | As KYC documents read them: all fund-level figures, same name added together |
| 4 | Field names | Nested under each fund in both reports, for one wording everywhere |
| 5 | Consolidated fund total | `reporting` summed over the run's companies; `reporting_fund` the fund's figure |
| 6 | Same company, fund, date and name twice | Added together (does not occur in current data) |

---

## Capabilities

### New Capabilities

- `funds/portfolio-report-reporting-entries`: the allocation run's reporting figures — the
  company's and the fund's — in per-company and consolidated portfolio reports.

### Modified Capabilities

None. The existing portfolio report and consolidated report requirements are unchanged; the new
fields are added alongside them.

---

## Impact

- Portfolio report generation (per-company report): each fund's data gains the two sets of figures.
- Consolidated portfolio report generation: each company's fund rows and each fund total gain them.
- Reads the fund's account entries already created by the allocation run; nothing is written.
- No new screens, settings, notifications or data changes.

---

## Benefits

1. Allocation figures reach portfolio reports without copying by hand.
2. Figures match the allocation run exactly, for the same date.
3. One template wording works in the per-company and the consolidated report.
4. Consolidated reports total the figures per fund automatically.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who can generate portfolio reports today |
| Do existing reports change? | No — only templates that add the new fields show them |
| Why are my figures blank? | The allocation was not run for the report's exact end date |
| Why does the whole-fund total differ from the fund total in the consolidated report? | The fund total adds only the companies in this run; the whole-fund figure covers every company |
| Is any data changed? | No — figures are only read |
| Does it change KYC documents or investor statements? | No — differences are listed [above](#how-this-differs-from-kyc-documents-and-investor-statements) |

---

## Design Principle for the Next Phase

- Reuse the KYC document's grouping and summing for fund figures, not a third variant; the design
  should say whether it shares that code or mirrors it.
- The consolidated report builds rows from fixed-shape records; the nested figures should be one
  added member each, not a reshaping of those records.
- Read the figures for all selected companies and funds in one pass per run, not one query per
  company and fund.
- Keep the fund-total rule simple: add the companies' figures already built for the run.
