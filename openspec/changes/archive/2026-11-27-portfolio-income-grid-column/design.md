# Portfolio Income Column on the Holdings Table — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/funds/portfolio-holdings-income-column/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Scale to the change.** This is a two-line model change on top of existing column machinery. Boxes
> that already work unchanged get short cards; CONDITIONAL sections say `N/A — <reason>`.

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
  - [① Cash received and ② Stored income](#-cash-received-and--stored-income)
  - [③ Holding column list](#-holding-column-list)
  - [④ Columns panel](#-columns-panel)
  - [⑤ Sort rule](#-sort-rule)
  - [⑥ Holdings table](#-holdings-table)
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

---

## 1. The idea

### What this adds

- Offers the already-stored per-holding Portfolio Income as an **optional** column of the fund's holdings table, and makes it sortable.
- Follows the existing pattern for optional grid columns: an entry in the model's `ADDITIONAL_COLUMNS` (like Tracking FMV) plus a money ransacker (like FMV).
- Nothing new is computed, stored or rendered by new code.

### The idea in one picture

```mermaid
flowchart LR
    C["① Cash received<br/>Actual cashflows of a holding"]
    S["② Stored income<br/>one total per holding"]
    L["③ Holding column list<br/>columns a firm may add"]
    P["④ Columns panel<br/>admin picks and saves"]
    R["⑤ Sort rule<br/>how a heading sorts"]
    T["⑥ Holdings table<br/>one row per holding"]
    C -- "adds to total" --> S
    L -- "offers<br/>Portfolio Income" --> P
    P -- "saved columns" --> T
    S -- "cell value" --> T
    R -- "order by income" --> T
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph DATA["The data (exists today)"]
        H["Holding"] --> CF["Portfolio cashflow"]
        CF -- "Actual only" --> PI["Portfolio Income"]
    end
    subgraph COLS["Choosing columns (exists today)"]
        STD["Standard columns<br/>the default set"]
        OPT["Optional columns<br/>offered, not default"]
        SAVED["Firm's saved columns"]
        STD --> SAVED
        OPT --> SAVED
    end
    PI -- "becomes an<br/>optional column" --> OPT
    SAVED --> TBL["Holdings table"]
    LOT["Transaction (lot)"] --> AG["Transactions grid"]
    H --> LOT
```

- The top box is data the app already keeps: each holding's income is a running total.
- The middle box is the existing column machinery: standard columns are the default, optional ones are only offered.
- This change only draws the one arrow from Portfolio Income into the optional columns.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Holding | A fund's position in one company through one instrument | Growth Fund I › Acme Robotics › Equity | `aggregate_portfolio_investments` |
| Transaction (lot) | One buy or sell inside a holding | Buy of 10,000 shares on 1 Apr 2025 | `portfolio_investments` |
| Portfolio cashflow | Cash recorded against a holding, tagged Actual or not | Dividend ₹12,50,000, Actual | `portfolio_cashflows` |
| Portfolio Income | Sum of a holding's Actual cashflows | ₹15,00,000 | `aggregate_portfolio_investments.portfolio_income_cents` |
| Standard columns | A record type's default columns | Portfolio Company, Instrument, FMV… | `STANDARD_COLUMNS` constant |
| Optional columns | Offered in the columns panel, never shown by default | Tracking FMV | `ADDITIONAL_COLUMNS` constant |
| Firm's saved columns | The columns a firm chose for a record type | …, FMV, Portfolio Income | `grid_view_preferences` of the firm's form type |
| Columns panel | Side panel behind the columns button; also Configure Grids | "Add a column" select | Not stored |
| Holdings table | The per-holding table on the Portfolio tab / dashboard widget | 3 rows | Not stored |
| Transactions grid | The per-lot AG grid on the dashboard widget | 7 lot rows | Not stored |

#### Optional vs standard column

- **What:** two lists per record type. Standard = the default set and always offered; optional = offered only.
- **Why:** lets a firm add a column without changing anyone else's default view.

| Kind | Shown by default? | Offered in panel? | Offered under a related record? | Example |
|---|---|---|---|---|
| Standard | Yes | Yes | Yes | FMV |
| Optional | No | Yes | **No** | Tracking FMV, Portfolio Income (new) |

**What it does NOT cover:** grids of a *different* record type that reach the holding through a relation (the transactions grid offers only the holding's **standard** columns).

```mermaid
sequenceDiagram
    actor A as Asha (admin)
    participant Panel as Columns panel
    participant Table as Holdings table
    A->>Panel: Add a column › Portfolio Income
    A->>Panel: Save
    Panel->>Table: reload with saved columns
    Table-->>A: Portfolio Income column shown
```

**Rules**
- Only a company admin of the firm can open the panel (existing policy).
- Saved columns apply firm-wide to that record type.
- Removing the column (or "reset to standard") returns to the default view.

### Walkthrough: one example, start to finish

Setup: firm "Asha Capital" (INR), fund **Growth Fund I**, three holdings. Asha is company admin, Ravi a plain employee.

| Holding | Actual cashflows | Non-Actual | Portfolio Income |
|---|---|---|---|
| Acme Robotics / Equity | 12,50,000 + 2,50,000 | 5,00,000 projected | **15,00,000** |
| Beta Foods / CCPS | 4,20,000 | — | **4,20,000** |
| Gamma Health / Equity | — | — | **0** |

Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not started.

**Phase 1 — add the column**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Day 1 | Asha opens the Portfolio tab | the holdings table (⑥) shows the standard columns | ✓&nbsp;Open&nbsp;table<br>**●&nbsp;Add&nbsp;column**<br>○&nbsp;Sort |
| 2 | Day 1 | Asha opens the columns panel | the columns panel (④) lists offers from the holding column list (③), incl. Portfolio Income | Same as row 1 |
| 3 | Day 1 | Asha adds Portfolio Income by mistake twice | the columns panel (④) stops offering it once listed | Same as row 1 |
| 4 | Day 1 | Asha removes the duplicate attempt, saves | the panel (④) saves the firm's columns; the table (⑥) reloads and reads the stored income (②) | ✓&nbsp;Open&nbsp;table<br>✓&nbsp;Add&nbsp;column<br>**●&nbsp;Sort** |

**Phase 2 — read and sort**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 5 | Day 2 | Ravi opens the Portfolio tab | the table (⑥) uses the firm's saved columns | Same as row 4 |
| 6 | Day 2 | Ravi clicks the heading twice | the sort rule (⑤) orders by income, highest first | ✓&nbsp;Open&nbsp;table<br>✓&nbsp;Add&nbsp;column<br>✓&nbsp;Sort |
| 7 | Day 2 | Ravi looks for the column on the transactions grid | the transactions grid only offers the holding's standard columns (③) | Not offered — by design |
| 8 | Day 3 | A ₹1,00,000 Actual dividend is recorded for Gamma Health | the cashflow (①) adds to the stored income (②) | Gamma shows 1,00,000 |

Snapshot after row 6:

```
Portfolio Income v
  Acme Robotics   15,00,000   = 12,50,000 + 2,50,000 (5,00,000 projected not counted)
  Beta Foods       4,20,000
  Gamma Health            0
```

**What to notice**
- No new calculation: the cell is the stored total kept current by each Actual cashflow.
- "Optional" means existing firms see nothing new until an admin adds it.
- The transactions grid is protected by the existing rule that related groups use standard columns only.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Reuse the stored total | Income is already a counter-cached column | [① ②](#-cash-received-and--stored-income) |
| 2 | Optional, not standard | `ADDITIONAL_COLUMNS` keeps defaults and related groups unchanged | [③](#-holding-column-list) |
| 3 | Sort like FMV | Money ransacker + allowlisted attribute | [⑤](#-sort-rule) |
| 4 | No rendering code | The row component already formats `Money` | [⑥](#-holdings-table) |

**FAQ**

| Question | Answer |
|---|---|
| Is anything recalculated on page load? | No. The cell reads a stored column. |
| Does any existing view change by itself? | No. Optional columns are never default. |
| Why not the transactions grid? | One figure per holding would repeat per lot and inflate group sums ([D2](#d2-holdings-table-only)). |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    C["① PortfolioCashflow<br/>counter_culture, tag Actual<br/><i>adds each Actual amount</i>"]:::reuse
    S["② AggregatePortfolioInvestment<br/>portfolio_income_cents, monetize<br/><i>holds the total</i>"]:::reuse
    L["③ AggregatePortfolioInvestment<br/>ADDITIONAL_COLUMNS<br/><i>lists optional columns</i>"]:::mod
    P["④ GridColumnOptions + GridColumnsSave<br/><i>offers and allowlists keys</i>"]:::reuse
    R["⑤ RansackerAmounts +<br/>ransackable_attributes<br/><i>sorts by amount</i>"]:::mod
    T["⑥ RansackTable / Header / Row<br/>+ AggregatePortfolioInvestmentList<br/><i>renders and sorts rows</i>"]:::reuse
    C -- "amount_cents delta" --> S
    L -- "label to key" --> P
    P -- "form type<br/>selected_columns" --> T
    S -- "portfolio_income<br/>Money" --> T
    R -- "q[s]=portfolio_income" --> T
    click C "#-cash-received-and--stored-income" "Open card 1-2"
    click S "#-cash-received-and--stored-income" "Open card 1-2"
    click L "#-holding-column-list" "Open card 3"
    click P "#-columns-panel" "Open card 4"
    click R "#-sort-rule" "Open card 5"
    click T "#-holdings-table" "Open card 6"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Cash received | `PortfolioCashflow` `counter_culture` | Adds Actual amounts to the holding | On cashflow save/destroy | Which cashflows count (Actual) | [card ①②](#-cash-received-and--stored-income) |
| ② | Stored income | `AggregatePortfolioInvestment#portfolio_income` (monetize) | Holds the total as `Money` | Read on render | — | [card ①②](#-cash-received-and--stored-income) |
| ③ | Holding column list | `AggregatePortfolioInvestment::ADDITIONAL_COLUMNS` | Adds "Portfolio Income; num-col" | Load time | That it is offered, not default | [card ③](#-holding-column-list) |
| ④ | Columns panel | `GridColumnOptions`, `GridColumnsSave`, Configure Grids | Offers it; accepts its key on save | Panel open / save | Allowed keys | [card ④](#-columns-panel) |
| ⑤ | Sort rule | `RansackerAmounts` (2nd include), `ransackable_attributes` | Sorts by `portfolio_income_cents / 100.0` | Per request with `q[s]` | Order | [card ⑤](#-sort-rule) |
| ⑥ | Holdings table | `RansackTable`, `RansackTableHeader`, `RansackTableRow`, `AggregatePortfolioInvestmentList` | Renders heading, sort link, `Money` cell | Per request | — | [card ⑥](#-holdings-table) |

### One run, end to end

```mermaid
sequenceDiagram
    actor A as Asha
    participant Panel as GridColumnOptions/GridColumnsSave
    participant Ctl as AggregatePortfolioInvestmentsController index
    participant List as AggregatePortfolioInvestmentList
    participant Hdr as RansackTableHeader
    participant Row as RansackTableRow
    A->>Panel: open panel (record type AggregatePortfolioInvestment)
    Panel-->>A: offers include "Portfolio Income" (ADDITIONAL_COLUMNS)
    A->>Panel: save columns incl. portfolio_income (num-col)
    Panel->>Panel: allowed_key? portfolio_income is true
    Panel-->>A: saved, reload table frame
    A->>Ctl: GET ?fund_id=..&q[s]=portfolio_income desc
    Ctl->>List: call(params)
    List->>List: ransack sorts via ransacker portfolio_income
    Ctl->>Hdr: columns from firm's form type
    Hdr-->>A: heading "Portfolio Income" with sort link
    Ctl->>Row: each holding
    Row-->>A: money_to_currency(portfolio_income)
```

### Lifecycles

N/A — no stored or derived status is added or changed.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Fund › Portfolio tab › holdings table › columns panel | No Portfolio Income offer | Offered under the holding's own group | Company admins |
| Fund › Portfolio tab › holdings table | No income column | Column shown once the firm adds it; sortable | Everyone who can see that table |
| Configure Grids › AggregatePortfolioInvestment | Not listed | Listed | Company admins |
| Dashboard › transactions (AG) grid | Not offered | Not offered | — |

The everyday journey and mockups are in the [proposal's Workflow Journey](proposal.md#workflow-journey).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Holdings table | index (existing) | aggregate_portfolio_investments/_index (unchanged) | unchanged | funds/_owner_fund_details pane (unchanged) | `aggregate_portfolio_investments_frame` reload on save (existing) | unchanged | unchanged | unchanged | optional `COLUMN_HELP` heading tooltip | unchanged |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Optional column, not standard | Keeps every firm's default view as it is |
| D2 | Holdings table only | Per-holding figure would repeat per lot |
| D3 | Sort via the existing money ransacker | Same as FMV; no new sort code |
| D4 | No decorator method | Row component already formats `Money` |
| D5 | Add a heading tooltip | Says "Actual cashflows only" where users read it |

#### D1. Optional column, not standard

- **Problem:** where to list it. Example: a firm with no saved columns must not suddenly see a 10th column.
- **Decision:** add `"Portfolio Income; num-col" => "portfolio_income; num-col"` to `AggregatePortfolioInvestment::ADDITIONAL_COLUMNS`.
- **Why:**
  - `STANDARD_COLUMNS` is the default set (`RansackTableHeader#base_columns`, `ag_grids_default_columns`).
  - `GridColumnOptions` already merges `ADDITIONAL_COLUMNS` into the offers.
  - The report builder catalog reads both lists, so it gets a nice label too.
- **Not chosen:** `STANDARD_COLUMNS` — changes every unconfigured firm's table and the default of `STANDARD_COLUMNS_WITH_FUND` / `INVESTOR_TAB_STANDARD_COLUMNS`.
- **Where:** `AggregatePortfolioInvestment`.

#### D2. Holdings table only

- **Problem:** the dashboard widget can show the transactions grid (`PortfolioInvestment`), whose related "Aggregate portfolio investment" group offers the holding's columns. Example: Acme has 3 lots; showing 15,00,000 on each and summing by company gives 45,00,000.
- **Decision:** do nothing for the transactions grid; rely on `GridColumnOptions` offering only `add_class::STANDARD_COLUMNS` for related groups.
- **Why:**
  - D1 already keeps it out, with no extra code.
  - Avoids a wrong total.
- **Not chosen:** offer it with a non-summing aggregate — needs AG grid changes for a case nobody asked for.
- **Where:** `GridColumnOptions#build_groups` (unchanged).

#### D3. Sort via the existing money ransacker

- **Problem:** the header renders a sort link for every non-custom-field column; without a ransacker and allowlist the sort is silently ignored.
- **Decision:** add `portfolio_income` to the second `RansackerAmounts.new(fields: ...)` include and to `ransackable_attributes`.
- **Why:**
  - Same as `fmv`, `unrealized_gain`.
  - Sorts by amount in currency units.
- **Not chosen:** `sortable: false` for this column — inconsistent with the other amounts.
- **Where:** `AggregatePortfolioInvestment`.

#### D4. No decorator method

- **Problem:** `AggregatePortfolioInvestmentDecorator` formats `fmv`, `bought_amount` explicitly.
- **Decision:** no new decorator method; `RansackTableRow` renders `Money` with `money_to_currency`.
- **Why:** `unrealized_gain` and `gain` already rely on this; less code.
- **Not chosen:** a decorator `portfolio_income` — duplicate of the generic path.
- **Where:** `RansackTableRow` (unchanged).

#### D5. Add a heading tooltip

- **Problem:** users may expect projected income to be included.
- **Decision:** add `"portfolio_income" => "Cash received from this holding (dividends, interest…): Actual cashflows only"` to `COLUMN_HELP`.
- **Why:** existing heading-help mechanism; one line.
- **Not chosen:** a note under the table — help text is a tooltip by the screen standard.
- **Where:** `AggregatePortfolioInvestment::COLUMN_HELP`.

**FAQ**

| Question | Answer |
|---|---|
| Does making it ransackable widen filters? | It adds `portfolio_income_*` predicates on the already policy-scoped relation; no new rows become visible. |
| Why not add it to the "Export all" xlsx? | Out of scope; "Export visible" exports the shown table. |
| What about snapshots? | Snapshots live in the same table, so the column shows for them too. |

---

## 3. One card per box

### ① Cash received and ② Stored income

Existing, unchanged. Each Actual `PortfolioCashflow` adjusts `portfolio_income_cents` on its holding via `counter_culture`; `monetize` exposes it as `Money` in the fund's currency.

| Owns | Reads / receives | Produces |
|---|---|---|
| `portfolio_income_cents` | Cashflow `amount_cents`, `tag` | `#portfolio_income` (`Money`) |

- Non-Actual cashflows never adjust the total.
- `ChangeFundCurrencyJob` already reconciles it on a currency change.

**Worked examples:** H1, E1.

**FAQ**

| Question | Answer |
|---|---|
| Can the stored total drift? | It is counter-cached on every change, as used today by the chart. |

### ③ Holding column list

The only data change: one entry in `ADDITIONAL_COLUMNS`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Label "Portfolio Income; num-col", key "portfolio_income; num-col" | — | Offer for ④, label for the report builder |

**Worked examples:** H3, E3, E4.

**FAQ**

| Question | Answer |
|---|---|
| Why `num-col`? | Right-aligns like the other amounts. |

### ④ Columns panel

Unchanged. Offers come from `GridColumnOptions#call`; `GridColumnsSave` refuses keys not offered ("… cannot be added").

| Owns | Reads / receives | Produces |
|---|---|---|
| Offer list, allowlist | ③ | Firm's `grid_view_preferences` |

| Role | Open panel / save | Sees saved column |
|---|---|---|
| Company admin of the firm | Yes | Yes |
| Plain employee of the firm | No (no button) | Yes |
| Other firm's user | Refused (existing policy, entity-scoped) | No |

**Worked examples:** H1, E2, E4, E5, X1.

**FAQ**

| Question | Answer |
|---|---|
| Already listed — offered again? | No; existing "exclude listed" rule. |

### ⑤ Sort rule

| Owns | Reads / receives | Produces |
|---|---|---|
| `ransacker :portfolio_income` (`portfolio_income_cents / 100.0`) | `q[s]` | ORDER BY |

- Two `RansackerAmounts` includes exist; add to the second (the superset, which wins).

**Worked examples:** H2, E2.

**FAQ**

| Question | Answer |
|---|---|
| Ties? | Ransack's order only; ties keep DB order, as for FMV. |

### ⑥ Holdings table

Unchanged. `RansackTableHeader` resolves the firm's form type columns, renders `sortable_header`; `RansackTableRow` reads via `SafeAttributePath.read` and renders `Money`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Heading, cell | ②, ④, ⑤ | HTML table in `aggregate_portfolio_investments_frame` |

**Worked examples:** H1, H2, E1, E3, E5.

**FAQ**

| Question | Answer |
|---|---|
| Does `SafeAttributePath` accept `portfolio_income`? | Yes: a plain reader name, not refused. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace funds_portfolios {
        class AggregatePortfolioInvestment {
            <<Model>>
            +ADDITIONAL_COLUMNS
            +COLUMN_HELP
            +portfolio_income() Money
            +ransackable_attributes()$
        }
        class PortfolioCashflow {
            <<Model>>
        }
    }
    namespace misc_grid_view_preferences {
        class GridColumnOptions {
            <<Service>>
            +call()
            +allowed_key?(key)
        }
    }
    namespace core_components {
        class RansackTableRow {
            <<Component>>
        }
    }
    PortfolioCashflow --> AggregatePortfolioInvestment : counter_culture
    GridColumnOptions --> AggregatePortfolioInvestment : reads ADDITIONAL_COLUMNS
    RansackTableRow --> AggregatePortfolioInvestment : reads portfolio_income
```

### Data model and schema changes

N/A — `aggregate_portfolio_investments.portfolio_income_cents` already exists; no tables or columns change.

**Changes to existing models:** `AggregatePortfolioInvestment` — `ADDITIONAL_COLUMNS`, `COLUMN_HELP`, second `RansackerAmounts` field list, `ransackable_attributes` (flagged for approval as an existing-model change).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `amount_cents` delta on Actual cashflows | Cashflow writes; holding never reads back |
| ③ → ④ | `{ "Portfolio Income; num-col" => "portfolio_income; num-col" }` | Constant, read-only |
| ④ → ⑥ | Form type `selected_columns` | Saved by panel, read by header |
| ② → ⑥ | `#portfolio_income` → `Money` | Read-only |
| ⑤ → ⑥ | `q[s]=portfolio_income asc|desc` | Ransack sort on scoped relation |

### Notifications

None. Both audiences considered: no email, in-app alert or WhatsApp is sent to investors or internal users; saving columns and sorting send nothing today and this change adds nothing.

### Cross-cutting concerns

#### Transactions and queries

N/A — no writes beyond the existing columns save; the read is a stored column on rows already loaded.

#### Exception handling and monitoring

N/A — no new failure modes; an unknown key on save is refused by the existing allowlist.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Change stays in funds/portfolios | — | ③ ⑤ |
| 2 | Thin controllers | No controller change | — | — |
| 3 | Single responsibility | Each box unchanged in role | — | — |
| 4 | Reuse before you add | Optional columns, RansackerAmounts, RansackTableRow Money | Tracking FMV column, fmv ransacker | ③ ⑤ ⑥ |
| 5 | Configuration as data | Firm picks columns (existing grid prefs) | grid_view_preferences | ④ |
| 6 | Explicit state machines | Not needed — no status | — | — |
| 7 | Append-only audit | Not needed — no results stored | — | — |
| 8 | Background work | Not needed — nothing slow | — | — |
| 9 | Notifications | Not needed — none sent | — | — |
| 10 | UI | Existing component, existing tooltip help | RansackTableHeader COLUMN_HELP | ⑥ |
| 11 | Queries and data | Money ransacker, allowlisted attribute | RansackerAmounts | ⑤ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Opt-in per firm by adding the column | — | ④ |
| 14 | YAGNI / DRY | No decorator, no AG change | — | D2, D4 |

#### Performance

- Reads a column on rows already loaded; sort is an ORDER BY on an expression over a column of a per-fund relation (tens to hundreds of rows).

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Holdings table frame with Portfolio Income | 3–200 holdings | Unchanged from today (no added queries) | Existing | Cell reads a stored column, no cashflow query per row |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new action; existing index and columns-save policies | ④ ⑥ | existing features/security/grid_columns_inline_settings_isolation.feature |
| 2 | Tenant isolation | Rows via existing `policy_scope`; columns per firm form type | ⑥ | existing isolation feature |
| 3 | Mass assignment | N/A — no new params permitted | — | — |
| 4 | No code from data | Key read by `SafeAttributePath`; added to allowlist only | ④ ⑥ | X1 |
| 5 | Injection | Ransacker is a fixed Arel string; attribute explicitly allowlisted | ⑤ | H2 |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting and cost | N/A — no expensive endpoint | — | — |
| 11 | Audit and logging | Existing grid preference audit unchanged | ④ | — |
| 12 | Verification | Brakeman clean; no new controller so no new security scenario | — | tasks |
| 13 | Stored paths and merge fields | Saved key "portfolio_income" read with `SafeAttributePath.read` | ⑥ | H1 |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | N/A — none | — | — |
| 16 | Enforce at the endpoint | Unoffered keys refused by `GridColumnsSave`, not just hidden | ④ | X1 |
| 17 | Impersonation | N/A — no credentials | — | — |
| 18 | Second person on money | N/A — read-only figure | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | N/A — no security-relevant action | — | — |
| 21 | PII and secrets | N/A — no PII column | — | — |
| 22 | Emails that carry access | N/A — no email | — | — |
| 23 | Front end | Server-rendered, escaped money string | ⑥ | — |
| 24 | Inbound and switch-on | N/A — no flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Firm | Investment Fund entity, INR | company admin signed in |
| Fund | Growth Fund I | portfolios enabled |
| Holding | Acme Robotics / Equity | Actual 12,50,000 + 2,50,000; non-Actual 5,00,000 → 15,00,000 |
| Holding | Beta Foods / CCPS | Actual 4,20,000 → 4,20,000 |
| Holding | Gamma Health / Equity | none → 0 |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Add from the panel | no saved columns | admin adds "Portfolio Income" and saves | headings include it; Acme 15,00,000, Beta 4,20,000 | Offered in the columns panel; Added from the panel; Actual cashflows summed | features/fund/portfolio_income_column.feature |
| H2 | Sort highest first | columns include portfolio_income | sort by it descending | rows Acme, Beta, Gamma | Sort highest first | same |
| H3 | Configure Grids | — | open Configure Grids for AggregatePortfolioInvestment | "Portfolio Income" offered | Offered in Configure Grids | same |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | No Actual cashflows | columns include portfolio_income | open the table | Gamma shows 0 | No Actual cashflows | same |
| E2 | Sort lowest first | columns include portfolio_income | sort ascending | first row Gamma | Sort lowest first | same |
| E3 | Defaults unchanged | no saved columns | open the table | headings = today's standard columns | Default columns unchanged | same |
| E4 | Not offered twice | columns include portfolio_income | open the panel | "Add a column" does not offer it | Not offered again once listed | same |
| E5 | Transactions grid | — | open Configure Grids for PortfolioInvestment | "Aggregate portfolio investment.Portfolio Income" not offered | Not offered on the per-transaction grid | same |
| E6 | Non-admin sees saved column | columns include portfolio_income; plain employee with read access to the fund | open the table | heading "Portfolio Income", Acme 15,00,000 | Added from the panel | same |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Direct save on transactions grid | — | save PortfolioInvestment columns "aggregate_portfolio_investment.portfolio_income" directly | refused 422 "aggregate_portfolio_investment.portfolio_income cannot be added"; no one alerted | Not offered on the per-transaction grid | same |

### Testing

- Cucumber only; one new feature `features/fund/portfolio_income_column.feature`.
- Reuse `grid_columns_inline_settings_steps.rb` (columns panel, save, headings, direct save, refusal) and existing portfolio setup steps; new steps only for cashflow setup, cell values, row order and "offered / not offered" in one new step file.
- Every scenario carries a comment with its ID; code comments name the IDs they implement.

### Risks and open questions

- Columns header cache (5 days, keyed without form type version) shows stale columns → existing behaviour; panel save already refreshes. Verified by H1 reload.
- `compute`'s as-of path sums all cashflows (not only Actual) for dated views → out of scope; noted for a follow-up, the live table reads the counter-cached Actual total.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Should as-of (dated) holdings views count only Actual cashflows? | Separate change | Deferred |

### Post-deploy steps

None — no flags, data fixes or messages; firms opt in by adding the column.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [D1](#d1-optional-column-not-standard), then card ⑤. |
| Is it safe to ship without a flag? | Yes; nothing changes until an admin adds the column. |
