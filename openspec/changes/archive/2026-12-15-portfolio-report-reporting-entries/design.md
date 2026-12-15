# Reporting Account Entries in Portfolio Reports — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/funds/portfolio-report-reporting-entries/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Zoom one picture.** Part 1 draws the design in plain words, Part 2 redraws the same picture with
> real names, Part 3 has one card per box, Part 4 is reference. ①②③ mean the same box everywhere.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Allocation run](#-allocation-run)
  - [② Figure reader and ③ Field builder](#-figure-reader-and--field-builder)
  - [④ Company report fund data](#-company-report-fund-data)
  - [⑤ Consolidated fund lines and ⑥ fund totals](#-consolidated-fund-lines-and--fund-totals)
  - [⑦ Template and document](#-template-and-document)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)
  - [Changed during the build](#changed-during-the-build)

---

## 1. The idea

### What this adds

- A small reader that loads, once per report, the reporting figures the allocation run stored for
  the report's end date, and turns them into template fields per fund.
- The per-company report and the consolidated report attach those fields to the per-fund data
  they already build (`<fund>_data`, fund lines, fund totals) under `reporting` and
  `reporting_fund`.
- It follows the KYC document's `add_reporting_entries` (same figures for the fund, same field
  names, same "add up the same name" rule), nested per fund instead of flat.

### The idea in one picture

```mermaid
flowchart LR
    A["① Allocation run<br/>stores the figures for a date"]
    B["② Figure reader<br/>loads the end date's figures, once"]
    C["③ Field builder<br/>adds up same names, names the fields"]
    D["④ Company report<br/>each fund's data"]
    E["⑤ Consolidated fund lines<br/>each company in each fund"]
    F["⑥ Consolidated fund totals<br/>added up over the companies"]
    G["⑦ Template and document<br/>prints the fields"]
    A -- "stored figures" --> B
    B -- "figures per<br/>fund and company" --> C
    C -- "fields" --> D
    C -- "fields" --> E
    E -- "lines" --> F
    D -- "fund data" --> G
    E -- "fund lines" --> G
    F -- "fund totals" --> G
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph STORED["What the allocation run stores"]
        RF["Reporting figure<br/>one amount, name, type, date"]
        CF["Company figure<br/>for one company in one fund"]
        FF["Fund figure<br/>everything at fund level"]
        RF --> CF
        RF --> FF
    end
    subgraph REPORT["What a report offers"]
        FD["Fund data / fund line<br/>one per fund"]
        R1["reporting<br/>the company's fields"]
        R2["reporting_fund<br/>the fund's fields"]
        FT["Fund total<br/>reporting added up over the run"]
        FD --> R1
        FD --> R2
        FD --> FT
    end
    CF --> R1
    FF --> R2
```

- The top box is data that exists today; nothing new is stored.
- A company figure is also a fund figure: fund figures are everything at fund level, as KYC reads them.
- The report side is read only; each fund in a report gets both sets, possibly empty.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Reporting figure | An amount the allocation run (or an import) stored for a fund and a date, marked for reporting | Amount Invested, 50 Cr, 30 Sep 2026 | `account_entries` with `rule_for = "Reporting"` |
| Accounting figure | The same kind of row marked for accounting; never used here | — | `account_entries.rule_for = "Accounting"` |
| Fund level | Not split per investor: no commitment on the row | Management Fee for the fund | `capital_commitment_id IS NULL` |
| Per-investor split | A figure split per commitment (folio); used by investor documents | A's Amount Invested for folio 12 | `capital_commitment_id` set |
| Company figure | A fund-level reporting figure recorded for one portfolio company | A in Inflexor: Amount Invested 50 Cr | `parent_type = "Investor"`, `parent_id` = company |
| Fund figure | Any fund-level reporting figure of the fund, company figures included | Management Fee 2 Cr; Amount Invested 90 Cr fund-wide | `account_entries`, fund level |
| End date | The report's "to" date; figures must carry exactly this date | 30 Sep 2026 | Job argument, not stored |
| Field name | A figure's name as a template field | "Amount Invested" → `amount_invested` | `AccountEntry#template_field_name` |
| Fund data | The per-fund block of a company's report, existing | `inflexor_technology_discovery_fund_1_data` | Not stored |
| Fund line | One company in one fund in the consolidated report, existing | A's Inflexor line | Not stored |
| Fund total | One fund added up over the selected companies, existing | Inflexor total | Not stored |
| `reporting` / `reporting_fund` | The two new groups of fields on a fund data, line or total | `reporting.amount_invested` | Not stored |

#### Adding figures up

- **What:** figures that land on one field are combined before the template sees them.
- **Why:** the allocation run can store several rows with one name (one per formula run or per
  company), and a template field shows one amount.

| Case | What happens | Example |
|---|---|---|
| Same name, same type | Added together | Deal Expense 0.3 Cr + 0.1 Cr → 0.4 Cr |
| Company figures read as fund figures | Added over all the fund's companies | A 50 + B 30 + C 10 → `reporting_fund.amount_invested` 90 Cr |
| Same name, different types | One field; the type recorded last wins | Other Cost: Expense 1 Cr, then Portfolio Allocation 3 Cr → 3 Cr |
| Fund total `reporting` | Added over the selected companies' lines | A 50 + B 30 → 80 Cr |

**What it does NOT cover:** converting currencies (a fund's figures are in the fund's currency;
totals are per fund), or adding figures across dates.

```mermaid
sequenceDiagram
    participant AR as Allocation run
    participant DB as account_entries
    participant FB as Field builder
    AR->>DB: Deal Expense 0.3 Cr (A, 30 Sep)
    AR->>DB: Deal Expense 0.1 Cr (A, 30 Sep)
    FB->>DB: read A's figures for 30 Sep
    DB-->>FB: two rows, same name and type
    FB-->>FB: one field deal_expense = 0.4 Cr
```

**Rules**
- Grouped by name and type, as KYC; field names come from `template_field_name`.
- Rows are read in id order, so "recorded last" is deterministic.
- A figure with no amount counts as zero (the column defaults to 0).

### Walkthrough: one example, start to finish

Setup (the shared setup in [Worked examples](#worked-examples)): fund **Inflexor Technology
Discovery Fund 1** (INR); Companies A, B and C invested in it. Meera generates reports; Ravi runs
allocations. Legend: ✓ shown, ○ blank.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 30 Sep 2026 | Ravi runs the allocation for 30 Sep | the allocation run (①) stores A 50 Cr, B 30 Cr, C 10 Cr Amount Invested; A Deal Expense 0.3 + 0.1 Cr; Management Fee 2 Cr | Figures stored for 30 Sep |
| 2 | 2 Oct | Meera generates A's report, 1 Jul – 30 Sep | the figure reader (②) loads 30 Sep's figures in two reads; the field builder (③) adds them up; the company report (④) attaches them to Inflexor's fund data | ✓ `reporting.amount_invested` 50 Cr<br>✓ `reporting.deal_expense` 0.4 Cr<br>✓ `reporting_fund.management_fee` 2 Cr<br>✓ `reporting_fund.amount_invested` 90 Cr |
| 3 | 2 Oct | Mistake: Meera runs A's report to **31 Aug** | the figure reader (②) finds no figures dated 31 Aug | ○ every `reporting` and `reporting_fund` field blank<br>Report still produced |
| 4 | 2 Oct | Meera re-runs to 30 Sep | Same as row 2 | Same as row 2 |
| 5 | 3 Oct | Meera generates the consolidated report for A and B | the figure reader (②) loads both companies' figures in two reads; fund lines (⑤) get them per company; fund totals (⑥) add the lines | ✓ A line: `reporting.amount_invested` 50 Cr<br>✓ B line: `reporting.amount_invested` 30 Cr<br>✓ **Total: `reporting.amount_invested` 80 Cr**<br>✓ Total: `reporting_fund.amount_invested` 90 Cr |

Snapshot at row 5, the consolidated fund total:

```
Inflexor Technology Discovery Fund 1
  Amount Invested, selected companies   ₹80,00,00,000.00   = A 50 Cr + B 30 Cr
  Amount Invested, whole fund           ₹90,00,00,000.00   = A 50 + B 30 + C 10 (C not selected)
  Management Fee                         ₹2,00,00,000.00   = the fund's own figure
```

**What to notice**
- Two reads per report or run, however many funds, companies and figures (②).
- The exact date matters: a run to the wrong date prints blanks, not an older figure (row 3).
- `reporting` on a total covers the selected companies only; `reporting_fund` is always fund-wide.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Company figures are fund-level rows whose parent is the company | Per-investor splits are left to investor documents | [②③](#-figure-reader-and--field-builder) |
| 2 | Fund figures are read as KYC reads them | Same query, same adding up, so KYC and portfolio agree | [②③](#-figure-reader-and--field-builder) |
| 3 | Two reads per report or run | All funds and companies at once, grouped in memory | [②③](#-figure-reader-and--field-builder) |
| 4 | Nested and always present | `reporting` / `reporting_fund` exist on every fund, so a missing figure is blank | [④](#-company-report-fund-data) |
| 5 | Totals add what the lines already hold | No extra read for fund totals | [⑤⑥](#-consolidated-fund-lines-and--fund-totals) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything change for existing templates? | No; the new fields are only added to existing per-fund data |
| Is anything written? | No; figures are only read |
| Why not show the latest figure on or before the end date? | Decided with the user: exact date, as KYC and investor statements do ([D8](#d8-exact-end-date)) |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① AccountEntryAllocation<br/>account_entries<br/><i>stores the figures for a date</i>"]:::reuse
    B["② PortfolioReportingFigures<br/>#company_rows #fund_rows<br/><i>loads the end date's figures, once</i>"]:::new
    C["③ PortfolioReportingFigures.fields<br/>AccountEntry#template_field_name<br/><i>adds up same names, names the fields</i>"]:::new
    D["④ PortfolioReportDocGenerator<br/>#add_fund_level_data<br/><i>each fund's data</i>"]:::mod
    E["⑤ PortfolioReportConsolidatedDocGenerator<br/>#fund_line, FundLine<br/><i>each company in each fund</i>"]:::mod
    F["⑥ PortfolioReportConsolidatedDocGenerator<br/>#fund_total, FundTotal<br/><i>added up over the companies</i>"]:::mod
    G["⑦ Sablon + TemplateDecorator<br/><i>prints the fields</i>"]:::reuse
    A -- "rule_for Reporting,<br/>reporting_date" --> B
    B -- "rows by<br/>fund and company" --> C
    C -- "reporting,<br/>reporting_fund" --> D
    C -- "reporting,<br/>reporting_fund" --> E
    E -- "FundLine list" --> F
    D -- "fund_data" --> G
    E -- "funds" --> G
    F -- "fund_totals" --> G
    click A "#-allocation-run" "Open card ①"
    click B "#-figure-reader-and--field-builder" "Open card ②"
    click C "#-figure-reader-and--field-builder" "Open card ③"
    click D "#-company-report-fund-data" "Open card ④"
    click E "#-consolidated-fund-lines-and--fund-totals" "Open card ⑤"
    click F "#-consolidated-fund-lines-and--fund-totals" "Open card ⑥"
    click G "#-template-and-document" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Allocation run | `AccountEntryAllocation::AllocateForPortfolioCompany`, fund formulas, `account_entries` | Stores company and fund figures | Fund › Allocations (exists) | Nothing new | [card ①](#-allocation-run) |
| ② | Figure reader | `PortfolioReportingFigures` (new) | Two reads: company rows, fund rows | Inside report generation | Which rows count | [card ②③](#-figure-reader-and--field-builder) |
| ③ | Field builder | `PortfolioReportingFigures.fields`, `.total` | Groups, adds up, names fields, decorates | Same | Same name → one field | [card ②③](#-figure-reader-and--field-builder) |
| ④ | Company report fund data | `PortfolioReportDocGenerator#add_fund_level_data` | Puts `reporting` / `reporting_fund` on `<fund>_data` | Per company, `PortfolioReportJob` | Nothing new | [card ④](#-company-report-fund-data) |
| ⑤ | Consolidated fund lines | `#company_data`, `#fund_line`, `FundLine` | Same fields on each line | Per consolidated run | Nothing new | [card ⑤⑥](#-consolidated-fund-lines-and--fund-totals) |
| ⑥ | Consolidated fund totals | `#fund_total`, `FundTotal` | `reporting` added over lines; `reporting_fund` from the line | Per consolidated run | Nothing new | [card ⑤⑥](#-consolidated-fund-lines-and--fund-totals) |
| ⑦ | Template and document | Sablon, `TemplateDecorator` (`money_` prefix) | Prints `….reporting.amount_invested.money_amount` | Existing merge | Blank when absent | [card ⑦](#-template-and-document) |

### One run, end to end

```mermaid
sequenceDiagram
    participant J as PortfolioReportJob
    participant G as PortfolioReportDocGenerator
    participant R as PortfolioReportingFigures
    participant DB as account_entries
    participant S as Sablon
    J->>G: generate(company A, 1 Jul, 30 Sep)
    G->>R: new(fund_ids, company_ids [A], 30 Sep)
    G->>R: company(fund, A)
    R->>DB: company rows (1 read)
    DB-->>R: A's rows in every fund
    R-->>G: reporting struct
    G->>R: fund(fund)
    R->>DB: fund rows (1 read)
    DB-->>R: every fund-level row of the funds
    R-->>G: reporting_fund struct
    G->>S: context with fund_data.reporting, .reporting_fund
    S-->>J: report .docx
```

### Lifecycles

N/A — nothing stored, no status.

### What users see

N/A — no screen, email or alert changes. The generated documents change only where a template
uses the new fields; the proposal's [What you see](proposal.md#what-you-see) has the mockups.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Company figures = fund-level rows whose parent is the company | They are what the allocation run makes per company |
| D2 | Fund figures read exactly as KYC reads them | One fund figure means the same in both documents |
| D3 | Nested `reporting` / `reporting_fund` per fund, both reports | One wording in either template |
| D4 | One new service; KYC left unchanged | No KYC behaviour change in this change |
| D5 | Two reads per report or run | No query per fund, company or figure |
| D6 | Fund total `reporting` adds the lines | No extra read; totals match the lines |
| D7 | Read in id order; the type recorded last wins a shared field | KYC's rule, made deterministic |
| D8 | Exact end date | Decided with the user; matches KYC and investor statements |
| D9 | Groups always present, possibly empty | A missing figure prints blank, never fails |

#### D1. Company figures are fund-level rows whose parent is the company

- **Problem:** "the company's figures" could mean rows split per investor (A's Amount Invested for
  folio 12) or the fund-level row for A.
- **Decision:** `reporting` reads rows with `parent_type = "Investor"`, `parent_id` = the company,
  `capital_commitment_id IS NULL`, `rule_for = "Reporting"`, `reporting_date` = end date.
- **Why:**
  - `AllocateForPortfolioCompany` creates exactly one such row per fund, company, date and name
    when run without folios.
  - A portfolio report is about the company, not its investors.
- **Not chosen:** per-investor rows summed per company — the same total when both exist, but
  only when the per-folio run exists, and slower.
- **Where:** `PortfolioReportingFigures#company_rows`.

#### D2. Fund figures are read exactly as KYC reads them

- **Problem:** KYC reads all fund-level rows (`fund_entries`); the investor statement reads rows
  with no folio and does not add up. Which one?
- **Decision:** KYC's: `AccountEntry.fund_entries` for the fund and end date, grouped by name and
  type and added up.
- **Why:**
  - Decided with the user; KYC's "added up" gives fund-wide figures (90 Cr Amount Invested).
  - The investor statement's "last row wins" shows one company's amount; see the proposal's
    [comparison](proposal.md#how-this-differs-from-kyc-documents-and-investor-statements).
- **Not chosen:** only rows with no parent — drops fund-wide totals of company figures.
- **Where:** `PortfolioReportingFigures#fund_rows`.

#### D3. Nested groups per fund, in both reports

- **Problem:** KYC uses flat keys (`reporting_fund_management_fee`); portfolio reports have many
  funds, and the consolidated rows are fixed-shape `Data` records.
- **Decision:** a `reporting` and a `reporting_fund` member on each fund data, `FundLine` and
  `FundTotal`, each a decorated `OpenStruct` of fields.
- **Why:**
  - `FundLine` / `FundTotal` can only take named members; one nested member each fits.
  - `FundTotal#custom_fields` already does this for company custom fields.
  - One wording works in both templates (user decision).
- **Not chosen:** flat `reporting_<name>` on the company report's `<fund>_data` — two spellings to learn.
- **Where:** `add_fund_level_data`, `FundLine`, `FundTotal`.

#### D4. One new service; KYC unchanged

- **Problem:** KYC's grouping code sits inside `KycDocGenerator`; portfolio reports need the same rule.
- **Decision:** `PortfolioReportingFigures` (funds/portfolios) holds the reads and the grouping;
  `KycDocGenerator#add_reporting_entries` is not touched.
- **Why:**
  - The two portfolio generators are its two callers.
  - Changing KYC is out of scope (proposal); a refactor there needs its own regression run.
- **Not chosen:** moving KYC's code into `DocGeneratorHelper` and calling it from all three — DRYer,
  but changes KYC in a change about portfolio reports. Listed as a follow-up.
- **Where:** `app/packs/funds/portfolios/services/portfolio_reporting_figures.rb`.

#### D5. Two reads per report or run

- **Problem:** a company in 3 funds, or a consolidated run of 40 companies, must not query per
  fund or per company.
- **Decision:** one read for company rows (`fund_id IN`, `parent_id IN`) and one for fund rows
  (`fund_id IN`), loaded on first use and grouped in memory.
- **Why:** both filter on `fund_id` and `reporting_date`, which lead existing indexes
  (`idx_fund_id_and_entry_type_and_reporting_date`, `index_account_entries_on_fund_id`); rows per
  fund and date are few (hundreds).
- **Not chosen:** a read per fund line — 40 companies × 2 funds = 160 reads.
- **Where:** `PortfolioReportingFigures` memoised readers.

#### D6. Fund totals add the lines

- **Problem:** the total's `reporting` must cover only the selected companies.
- **Decision:** `PortfolioReportingFigures.total(lines' reporting)` adds the lines' fields;
  `reporting_fund` is taken from the first line, as the fund's money already is.
- **Why:** no read; consistent with how `fund_total` takes money from the first line (E15 of the
  consolidated report).
- **Not chosen:** a second read filtered by the selected companies — same result, one more query.
- **Where:** `#fund_total`.

#### D7. Id order; the type recorded last wins

- **Problem:** two figures with one name and different types map to one field; KYC's result
  depends on row order.
- **Decision:** rows are read `order(:id)`; groups keep first-seen order, so the later group's
  field overwrites the earlier.
- **Why:** keeps KYC's rule (one shown, no adding across types) but makes it testable.
- **Not chosen:** adding across types — changes the meaning from KYC's.
- **Where:** `PortfolioReportingFigures.fields`.

#### D8. Exact end date

- **Problem:** use the end date's figures only, or the latest on or before it?
- **Decision:** `reporting_date = end_date`.
- **Why:** decided with the user; KYC and investor statements do the same.
- **Not chosen:** latest on or before — silently shows an old quarter after a missed allocation.
- **Where:** both reads.

#### D9. Groups always present

- **Problem:** a template field on a fund with no figures must not fail generation.
- **Decision:** `reporting` and `reporting_fund` are always set, empty when nothing was found.
- **Why:** Sablon prints blank when the receiver does not respond to a name; a nil group would
  also be blank, but an always-present group keeps `.money_amount` chains uniform.
- **Not chosen:** leaving them out when empty — harmless today, but surprising in a debug dump
  (`context` key).
- **Where:** `PortfolioReportingFigures#company`, `#fund`.

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse KYC's method directly? | It is private to `KycDocGenerator` and tied to a KYC; see D4 |
| Could a company figure appear in `reporting_fund` too? | Yes, by design (D2): fund figures include company figures, added over all companies |
| What if a fund total's companies have different figure names? | Each name is added over the companies that have it; others count as zero (D6) |

---

## 3. One card per box

### ① Allocation run

Existing. Fund formulas run per fund and date and store `account_entries`. `AllocateForPortfolioCompany`
stores one row per portfolio company (parent `Investor`), per commitment or, when run without folios,
with no commitment; other formulas store fund-level rows with no parent.

| Owns | Reads / receives | Produces |
|---|---|---|
| `account_entries` rows | Fund formulas, portfolio investments | Reporting figures for a date |

Nothing changes here. In dev today: 656 fund-level company rows (30 names, all type "Portfolio
Allocation"), 3,785 fund-level rows with no parent.

**Worked examples:** shared setup for all rows.

**FAQ**

| Question | Answer |
|---|---|
| What if the allocation was not run for the end date? | No rows; every field is blank (E9) |
| Imported account entries? | Count the same, if marked Reporting with the right date and parent |

### ② Figure reader and ③ Field builder

New service `PortfolioReportingFigures`. Built once per company report, or once per consolidated
run, with the fund ids, company ids and end date; reads lazily, twice at most.

| Owns | Reads / receives | Produces |
|---|---|---|
| The two reads and the adding-up rule | `account_entries`; fund ids, company ids, end date | Decorated `OpenStruct` per fund (and company) |

**Which rows count**

```mermaid
flowchart TD
    R["account_entries row"] --> Q1{"rule_for<br/>Reporting?"}
    Q1 -- "no" --> X["not used"]
    Q1 -- "yes" --> Q2{"reporting_date<br/>= end date?"}
    Q2 -- "no" --> X
    Q2 -- "yes" --> Q3{"commitment<br/>set?"}
    Q3 -- "yes" --> X
    Q3 -- "no" --> F["fund figure<br/>reporting_fund"]
    F --> Q4{"parent is a<br/>selected company?"}
    Q4 -- "yes" --> C["also a company figure<br/>reporting"]
    Q4 -- "no" --> D["fund figure only"]
```

**Responsibilities**

| Method | Does | Queries |
|---|---|---|
| `#company(fund, company)` | Fields for that fund and company | Loads company rows once |
| `#fund(fund)` | Fields for that fund | Loads fund rows once |
| `.fields(rows, fund)` | Group by name and type, add `amount_cents`, key by `template_field_name`, decorate an unsaved `AccountEntry` (fund set, so money is in the fund's currency) | None |
| `.total(structs)` | Add each field over several `reporting` structs | None |

**Worked examples:** H1, H2, E2–E8, E10, E11, E14, E15, E16.

**FAQ**

| Question | Answer |
|---|---|
| Why an unsaved `AccountEntry`, not a Money? | KYC does the same, so `money_amount`, `name`, `entry_type` work as in KYC templates |
| Soft-deleted rows? | Excluded by the model's existing scoping, as everywhere else |
| Other entities' rows? | Fund ids come from the company's own investments, so only that entity's funds are read |

### ④ Company report fund data

`add_fund_level_data` already builds one `OpenStruct` per fund the company invested in up to the
end date. It builds a `PortfolioReportingFigures` for those funds and the company and adds two
members to each struct.

| Owns | Reads / receives | Produces |
|---|---|---|
| `<fund>_data.reporting`, `.reporting_fund` | ②③'s structs | `<fund>_data` with the two groups |

- The figure reader is built after `fund_ids` is known; no new fund lookups.
- Funds with no investment by the end date are not in `<fund>_data`, so their figures are not
  offered (existing rule).

**Worked examples:** H1, H2, H3, E1, E9, E13, E14.

**FAQ**

| Question | Answer |
|---|---|
| Why not top-level keys like KYC? | D3 |
| A company in a master/feeder structure? | Only funds with the company's own investments are listed (existing rule); see Risks |

### ⑤ Consolidated fund lines and ⑥ fund totals

`call` builds one `PortfolioReportingFigures` for all selected companies and the funds they invested
in (the union of `fund_ids` the company hashes use), before the company hashes. `fund_line` adds
`reporting` and `reporting_fund` to each `FundLine`; `fund_total` adds `reporting` (the lines added
up) and `reporting_fund` (from the first line) to each `FundTotal`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Two new members on `FundLine` and `FundTotal` | ②③'s structs; the lines | Lines and totals with the groups |

```mermaid
sequenceDiagram
    participant C as Consolidated generator
    participant R as PortfolioReportingFigures
    C->>R: new(all fund ids, all company ids, 30 Sep)
    loop each company, each fund
        C->>R: company(fund, company), fund(fund)
        R-->>C: structs (reads happen on first call only)
    end
    C->>R: total(lines' reporting, fund)
    R-->>C: summed struct
```

- The figure reader needs the fund ids before the lines are built: `call` takes them from the
  selected companies' investments up to the end date in one `pluck`, the same rule `company_data` uses.

**Worked examples:** H4, H5, H6, H7, E12, E15.

**FAQ**

| Question | Answer |
|---|---|
| Does adding a member to `FundLine` break existing templates? | No; templates name the members they use |
| Why `reporting_fund` from the first line? | It is the same on every line of the fund (D6) |

### ⑦ Template and document

Existing merge. `TemplateDecorator` wraps each struct; Sablon resolves
`inflexor_technology_discovery_fund_1_data.reporting.amount_invested.money_amount` through
`respond_to?` / `public_send`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | Context | `.docx` |

- `money_amount` (existing `money_` prefix) prints "₹50,00,00,000.00"; `.amount` prints "500000000.00".
- A name the struct does not have is blank (Sablon does not call what the receiver does not respond to).

**Worked examples:** H3, H7, E9.

**FAQ**

| Question | Answer |
|---|---|
| Can a figure name reach a method? | Field names are figure names chosen by fund admins; see Security row 13 |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace funds_portfolios {
        class PortfolioReportingFigures {
            <<Service>>
            +initialize(fund_ids, company_ids, end_date)
            +company(fund, company) TemplateDecorator
            +fund(fund) TemplateDecorator
            +fields(rows, fund)$ Hash
            +total(structs)$ TemplateDecorator
        }
        class PortfolioReportDocGenerator {
            <<Service>>
            -add_fund_level_data(context, company, start_date, end_date)
        }
        class PortfolioReportConsolidatedDocGenerator {
            <<Service>>
            -fund_line(fund, investments, ratios)
            -fund_total(funds, returns, custom_fields)
        }
        class FundLine {
            <<Data>>
            +reporting
            +reporting_fund
        }
        class FundTotal {
            <<Data>>
            +reporting
            +reporting_fund
        }
    }
    namespace funds_capital_commitments {
        class AccountEntry {
            <<Model>>
            +template_field_name()
        }
    }
    PortfolioReportDocGenerator --> PortfolioReportingFigures
    PortfolioReportConsolidatedDocGenerator --> PortfolioReportingFigures
    PortfolioReportConsolidatedDocGenerator --> FundLine
    PortfolioReportConsolidatedDocGenerator --> FundTotal
    PortfolioReportingFigures --> AccountEntry
```

### Data model and schema changes

N/A — no tables or columns change; `account_entries` is only read.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `account_entries` rows: `fund_id`, `parent_type/id`, `capital_commitment_id`, `rule_for`, `reporting_date`, `name`, `entry_type`, `amount_cents`, `id` | ② reads only |
| ② → ③ | Rows grouped by `[fund_id, parent_id]` and by `fund_id` | In memory |
| ③ → ④⑤ | `TemplateDecorator(OpenStruct(field_name => TemplateDecorator(AccountEntry)))` | Always a struct, possibly empty |
| ⑤ → ⑥ | `FundLine#reporting`, `#reporting_fund` | ⑥ reads the lines only |
| ④⑤⑥ → ⑦ | `<fund>_data`, `portfolio_companies[].funds[]`, `fund_totals[]` | Existing context keys |

### Notifications

None. Investors: nothing is sent to them by portfolio report generation, before or after. Internal
users: the portfolio report run's existing summary notification (`PortfolioReportJob`) is unchanged
in trigger, recipients and text; the reads cannot fail independently of the report, so no new
message is needed.

### Cross-cutting concerns

#### Transactions and queries

- Two reads per company report or consolidated run, both bounded by `fund_id IN (...)` and
  `reporting_date = end date` (`fund_id`-leading indexes; the table's primary key includes
  `reporting_date`).
- No writes, no transactions.

#### Exception handling and monitoring

N/A — no new failure path: a database error while reading fails the report exactly as any other
read in `generate` does today (`DocGenJob` error collection → the run's summary notification).

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New service in funds/portfolios; reads `AccountEntry` (funds pack, already a dependency of the generators) | Generators already read `AccountEntry` | ② |
| 2 | Thin controllers, skinny models | No controller; a single-purpose service | `PortfolioInvestmentsAsOf` | ② |
| 3 | Single responsibility | Reader + grouping in one small service; generators only attach | — | ②③ |
| 4 | Reuse before you add | `template_field_name`, `fund_entries`, `TemplateDecorator`, the `custom_fields` nesting; no model changes | KYC `add_reporting_entries` | ②③⑥ |
| 5 | Configuration as data | Not needed — no setting | — | — |
| 6 | Explicit state machines | Not needed — no status | — | — |
| 7 | Append-only audit records | Not needed — nothing written | — | — |
| 8 | Background work | Runs inside the existing report jobs | `PortfolioReportJob` | ④⑤ |
| 9 | Notifications | Not needed — none sent | — | — |
| 10 | UI | Not needed — no screen | — | — |
| 11 | Queries and data | Two bounded reads, grouped in Ruby; money in cents | `fund_ratio_values` (one read per company) | ② |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Dormant until a template uses the fields | — | ⑦ |
| 14 | YAGNI / DRY | Two callers for the new service; KYC consolidation deferred (D4) | — | ② |

#### Performance

- Volume: a fund has tens to hundreds of reporting rows per date; a consolidated run up to ~50
  companies × a few funds.
- Inline, inside the existing jobs; no new job.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Company report data (`add_fund_level_data`) — added by this change | 2 funds, 6+ figures | ≤ 2 reads of `account_entries` | company rows `fund_id IN, parent_id IN`; fund rows `fund_id IN` | read per fund |
| Consolidated report data (`call`) — added by this change | 3 companies, 2 funds, 10+ figures | ≤ 2 reads of `account_entries` | same, all companies at once | read per line; read for totals |

- Budgets are asserted on `account_entries` reads only (E14, E15): the rest of each generator's
  queries are unchanged by this change.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | N/A — no new action; report generation keeps its existing policy checks | — | — |
| 2 | Tenant isolation | Fund ids come from the company's own portfolio investments; company ids are the run's own companies | ② | E2 |
| 3 | Mass assignment | N/A — no params | — | — |
| 4 | No code from data | Figure names become struct keys, never method calls by the server; Sablon only calls names the template author wrote | ③⑦ | — |
| 5 | Injection | Bound `where` hashes only; no interpolation | ② | — |
| 6 | Background jobs | Runs inside existing report jobs, which already reload by id; no new job | ④⑤ | — |
| 7 | Files and documents | N/A — no uploads; the template is the existing one | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting and cost | N/A — no endpoint; two bounded reads | ② | E14, E15 |
| 11 | Audit and logging | N/A — nothing changed or logged | — | — |
| 12 | Verification | Brakeman and bundler-audit clean; no new controller, so no `features/security/` scenario | — | tasks |
| 13 | Stored paths and merge fields | Keys are `template_field_name`, which drops spaces and `: , ;` only, so other punctuation stays in the key and such a field cannot be written in a template (as for KYC and SOA); a key is only data on the struct; structs are plain data wrapped in `TemplateDecorator`, whose M27 reader guard is unchanged | ③⑦ | E16 |
| 14 | File names from data | N/A — no file names | — | — |
| 15 | Hosts and URLs | N/A — none | — | — |
| 16 | Enforce at the endpoint | N/A — no new control | — | — |
| 17 | Impersonation | N/A — no credentials or privileged action | — | — |
| 18 | Second person on money | N/A — figures are only read and printed | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | N/A — none | — | — |
| 21 | PII and secrets | N/A — fund figures only, no PII | — | — |
| 22 | Emails that carry access | N/A — no email | — | — |
| 23 | Front end | N/A — no UI | — | — |
| 24 | Inbound and switch-on | N/A — nothing inbound, no flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity / user | Alpha Ventures / Meera | `company_admin` |
| Fund | Inflexor Technology Discovery Fund 1 (INR) | the "Inflexor quarter data" of the portfolio report features |
| Companies | Company A, Company B | invested in the fund (existing setup) |
| Company | Company C | invested in the fund; not selected in consolidated runs |
| Company figures, 30 Sep 2026 | Amount Invested | A 50 Cr, B 30 Cr, C 10 Cr |
| Company figures, 30 Sep 2026 | Deal Expense | A 0.3 Cr and 0.1 Cr |
| Fund figures, 30 Sep 2026 | Management Fee | 2 Cr |
| Report period | 1 Jul 2026 – 30 Sep 2026 | unless a row says otherwise |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Company figure | Shared setup | A's report data is built | `reporting.amount_invested` 50 Cr | A company figure for the end date | `portfolio_report_reporting_entries.feature` |
| H2 | Fund figure | Shared setup | A's report data is built | `reporting_fund.management_fee` 2 Cr | A fund figure for the end date | same |
| H3 | Field in the generated report | Template field `<fund>_data.reporting.amount_invested.money_amount` | A's report is run | Document shows "₹50,00,00,000.00" | A field in the generated report | same |
| H4 | Consolidated lines | Shared setup | Consolidated data for A and B | A line `reporting.amount_invested` 50 Cr, `reporting_fund.management_fee` 2 Cr; B line 30 Cr | A company's fund line | same |
| H5 | Total over selected companies | Shared setup | Consolidated data for A and B | Total `reporting.amount_invested` 80 Cr; `reporting_fund.amount_invested` 90 Cr | Total over the selected companies | same |
| H6 | Fund figures on the total | Shared setup | Consolidated data for A and B | Total `reporting_fund.management_fee` 2 Cr | Fund figures on the total | same |
| H7 | Field in the generated consolidated report | Consolidated template with `f.reporting.amount_invested.money_amount` inside the companies' fund lines | Consolidated pages built for A and B | "₹50,00,00,000.00" on A's line, "₹30,00,00,000.00" on B's | A field in the generated consolidated report | same |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Two funds | A also invested in a second fund with Amount Invested 20 Cr on 30 Sep | A's report data is built | 50 Cr under Inflexor, 20 Cr under the second fund | Each fund's own figures | `portfolio_report_reporting_entries.feature` |
| E2 | Another company's figure | Shared setup (B 30 Cr) | A's report data is built | A's `reporting.amount_invested` stays 50 Cr | Another company's figures are not shown | same |
| E3 | Per-investor split excluded | A's Amount Invested also recorded per commitment, 5 Cr | A's report data is built | `reporting.amount_invested` 50 Cr; `reporting_fund.amount_invested` 90 Cr | Figures split per investor are not company figures | same |
| E4 | Fund figures added | Fund Audit Fee 1.5 Cr and 0.5 Cr, 30 Sep | A's report data is built | `reporting_fund.audit_fee` 2 Cr | Fund figures with the same name are added together | same |
| E5 | Fund-wide figure from company figures | Shared setup | A's report data is built | `reporting_fund.amount_invested` 90 Cr | Company figures add up to a fund-wide figure | same |
| E6 | Day before end date | A's only Exit Cost, 1 Cr, dated 29 Sep | A's report data, to 30 Sep | No `reporting.exit_cost` | A figure dated the day before the end date | same |
| E7 | Day after end date | A's only Exit Cost, 1 Cr, dated 1 Oct | A's report data, to 30 Sep | No `reporting.exit_cost` | A figure dated after the end date | same |
| E8 | Accounting figure | A's Exit Cost, 1 Cr, 30 Sep, marked Accounting | A's report data is built | No `reporting.exit_cost`, no `reporting_fund.exit_cost` | An accounting figure | same |
| E9 | No allocation for the end date | Template field for `reporting.amount_invested.money_amount` | A's report run to 31 Aug | Field blank; report produced | No allocation for the end date | same |
| E10 | Same name, same type, company | Shared setup (0.3 + 0.1) | A's report data is built | `reporting.deal_expense` 0.4 Cr | Same name, same type | same |
| E11 | Same name, different types | Fund Other Cost as Expense 1 Cr, then as Portfolio Allocation 3 Cr, 30 Sep | A's report data is built | `reporting_fund.other_cost` 3 Cr | Same name, different types | same |
| E12 | Only one company has a figure | Shared setup (only A has Deal Expense) | Consolidated data for A and B | Total `reporting.deal_expense` 0.4 Cr | Only one company has the figure | same |
| E13 | Fund with no figures | Second fund with no figures on 30 Sep | A's report data is built | The second fund's `reporting` and `reporting_fund` exist and are empty | No allocation for the end date | same |
| E14 | Company report read budget | E1's two funds, shared figures | A's report data is built | `account_entries` read at most 2 times | — (query budget) | same |
| E15 | Consolidated read budget | A, B and C selected, two funds | Consolidated data is built | `account_entries` read at most 2 times | — (query budget) | same |
| E16 | Name with punctuation | Fund figure "Fees: Q3, Setup;" 1 Cr, 30 Sep | A's report data is built | `reporting_fund.fees_q3_setup` 1 Cr | A name with punctuation | same |

#### Error Cases

None — the change only reads stored figures. A missing figure, a missing fund or a missing date
prints blank (E6–E9, E13); a database error while reading fails that company's report through the
existing `DocGenJob` path, as any other read in `generate` does today, with no new message.

### Testing

- Cucumber only; one new feature `features/funds/reports/portfolio_report_reporting_entries.feature`
  with steps in `features/step_definitions/funds/portfolio_report_reporting_entries_steps.rb`.
- Reuses "the Inflexor quarter data", "the company report data is built for …", "the consolidated
  report data is built for …" (`portfolio_report_quarter_metrics_steps.rb`), and the template builder
  and report-run steps of `portfolio_report_date_formatting_steps.rb` for H3, H7 and E9.
- Every scenario carries `# ID — what it covers`; code comments name the IDs they implement.

### Risks and open questions

- Templates rely on `money_amount` → documented in the proposal's UI Behavior; QA checks the text.
- Master/feeder funds: a feeder's company figures are stored under the feeder, but the company's
  investments are in the master, so the feeder is not in the company's fund list → noted in
  Risks for the user; not covered by this change (no fund data block exists for the feeder today).
- KYC and portfolio diverge if one changes alone → D4 follow-up: move both onto the shared service.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Should KYC move onto `PortfolioReportingFigures.fields`? | Yes, in a separate change with its own KYC regression run | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| qa-checklist | staging_in | Run `openspec/changes/portfolio-report-reporting-entries/qa-checklist.md` end to end | Manual check of the generated documents | Sign-off row filled |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ②③, then D1–D3 |
| Why no business-rules.md? | 23 rows, one feature file: under the split threshold |
| Why no X rows? | Nothing can fail that does not already fail today; see Error Cases |

### Changed during the build

| # | Change | Why | Where |
|---|---|---|---|
| B1 | The shared setup's Management Fee is one 2 Cr figure; E4 adds its own pair, Audit Fee 1.5 Cr + 0.5 Cr | With Management Fee as 1.5 + 0.5 in the shared setup, H2 and E4 were the same check | Shared setup, walkthrough row 1 and snapshot, E4; spec "Fund figures with the same name"; qa-checklist H2, E4 |
| B2 | `PortfolioReportingFigures.total(structs)` takes no fund: each total entry takes its fund from the entries it adds | `fund_total` has only `FundLine`s, not a `Fund`; looking the fund up would add a read per fund, against D6 | ② `.total`, ⑥ `fund_total`; lld Method Contracts |
| B3 | Security row 13 no longer says keys are only letters, digits and underscores | `template_field_name` drops spaces and `: , ;` only: "Audit Fee (Q1)" gives `audit_fee(q1)` | Security row 13; no code change |
