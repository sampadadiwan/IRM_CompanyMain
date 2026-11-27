# Portfolio Income Column on the Holdings Table — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The fund's **Portfolio** tab shows a holdings table (one row per company + instrument) whose columns a firm admin can choose.
- **Portfolio Income** (dividends, interest and other cash the fund has actually received from a holding) is already worked out and stored for every holding, but it is **not in the list of columns you can add**.
- Today the only places to see it are the "Portfolio Income" bar chart on the dashboard and a holding's own page — so you cannot read income next to cost, FMV and gains in one table, or sort holdings by it.
- The fix is small and low-risk: the figure already exists; it only has to be offered as a column.

```mermaid
flowchart LR
    R["Cash received from a company<br/>(Actual portfolio cashflows)"] --> I["Portfolio Income<br/>stored per holding"]
    I --> C["Dashboard chart: shown"]
    I --> H["Holding page: shown"]
    I -. "not offered" .-> T["Holdings table columns"]
    classDef gap fill:#fdecea,stroke:#c62828,color:#000
    class T gap
```

## What Changes

- **Portfolio Income** becomes a column a firm admin can add to the holdings table from the table's columns panel (and from Configure Grids).
- Once added, each row shows the holding's income in the fund's currency, formatted like the other amount columns.
- The column heading can be clicked to **sort** holdings by income, like FMV or Realized Gain.
- **Nothing changes for anyone who does not add it**: the default columns stay exactly as they are today.
- The per-transaction (AG) grid on the dashboard is **unchanged** — see [What This Feature Does NOT Cover](#what-this-feature-does-not-cover).
- No breaking changes.

### Key concepts

```mermaid
flowchart TD
    F["Fund"] --> H["Holding<br/>(one company + one instrument)"]
    H --> T["Transactions<br/>(each buy / sell)"]
    H --> CF["Portfolio cashflows<br/>(cash received)"]
    CF -- "only Actual ones count" --> PI["Portfolio Income<br/>(total per holding)"]
    H --> HT["Holdings table<br/>(one row per holding)"]
    PI --> HT
```

| Concept | What it means for you | Example |
|---|---|---|
| Holding | The fund's position in one company through one instrument | Growth Fund I › Acme Robotics › Equity |
| Holdings table | The table on the fund's Portfolio tab, one row per holding | 12 rows for 12 holdings |
| Portfolio cashflow | A cash receipt recorded against a holding | Dividend ₹12,50,000 on 15 Mar 2026 |
| Portfolio Income | Total of a holding's **Actual** cashflows | ₹12,50,000 + ₹2,50,000 = ₹15,00,000 |
| Columns panel | The side panel behind the columns button, where an admin adds / orders columns | "Add a column" › Portfolio Income |
| Transactions (AG) grid | The other dashboard grid, one row per buy/sell | 3 buy rows for Acme Robotics |

**Portfolio Income — the rules**
- What: the sum of every **Actual** cashflow recorded against the holding.
- Why: it is the cash the fund has already received, the "income" side of the holding's return.
- Does NOT include: projected / non-Actual cashflows, or sale proceeds (those are Sold Amount / Realized Gain).
- Example: Acme Robotics has a ₹12,50,000 dividend (Actual), ₹2,50,000 interest (Actual) and a ₹5,00,000 projected dividend → Portfolio Income = **₹15,00,000**.

### Flow Diagram

Adding an income column — before and after:

```mermaid
flowchart LR
    subgraph Before
        A1["Admin opens the columns panel"] --> A2{"Portfolio Income<br/>in the list?"}
        A2 -- "no" --> A3["Opens each holding page<br/>or reads the chart"]
        A3 --> A4["Copies figures into a spreadsheet<br/>beside cost and FMV"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A3,A4 manual
```

```mermaid
flowchart LR
    subgraph After
        B1["Admin opens the columns panel"] --> B2["Adds Portfolio Income"]
        B2 --> B3["Saves"]
        B3 --> B4["Table shows income per holding,<br/>sortable"]
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B2,B4 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Asha | Company admin at the fund manager | Adds the column once for the firm |
| Ravi | Fund operations user (same firm) | Reads and sorts the table every quarter |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Holdings exist for the fund"] --> Z2["Actual cashflows recorded<br/>(dividends, interest)"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Open fund › Portfolio tab"] --> A2["A2 Click the columns button"]
        A2 --> A3["A3 Add a column › Portfolio Income"]
        A3 --> A4["A4 Optionally drag it beside FMV"]
        A4 --> A5["A5 Save"]
        A5 --> A6{"A6 Column shows?"}
        A6 -- "no columns button" --> A7["Ask a company admin"] --> A2
    end
    subgraph PB["Part B — every time"]
        B1["B1 Open fund › Portfolio tab"] --> B2["B2 Read income per holding"]
        B2 --> B3["B3 Click the heading to sort"]
        B3 --> B4["B4 Export visible, if needed"]
    end
    P0 --> A1
    A6 -- "yes" --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4,A5,A6,A7 once
    class B1,B2,B3,B4 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Fund with portfolio enabled | The Portfolio tab only shows then | Firm setup (exists today) |
| At least one holding | Rows to show | Portfolio investments added or imported |
| Actual portfolio cashflows | Otherwise income is ₹0 for every row | Holding page › Portfolio Income, or the cashflow import |
| Company admin access | Only admins see the columns button | User roles |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Asha | Funds › Growth Fund I › Portfolio tab | Opens the tab | Loads the holdings table | Today's columns |
| A2 | Asha | Holdings table › columns button | Clicks it | Opens the columns panel | Current columns listed |
| A3 | Asha | Columns panel › Add a column | Picks **Portfolio Income** (under the holdings group) | Adds it to the list | New row "Portfolio Income" |
| A4 | Asha | Columns panel | Drags it below FMV | Reorders the list | New order |
| A5 | Asha | Columns panel › Save | Saves | Stores the columns for the firm; reloads only the table | Confirmation; new column in the table |
| A6 | Asha | Holdings table | Checks the figures | — | Income per holding |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Ravi | Funds › Growth Fund I › Portfolio tab | Opens the tab | Uses the firm's saved columns | Portfolio Income column |
| B2 | Ravi | Holdings table | Reads the column | — | ₹15,00,000 for Acme Robotics |
| B3 | Ravi | Holdings table › "Portfolio Income" heading | Clicks it (twice for highest first) | Sorts by income | Highest earner on top |
| B4 | Ravi | Upload / Download › Export visible | Exports | Exports the visible table | Spreadsheet with the income column |

### What you see

```
Growth Fund I  ›  Portfolio                                              [columns]
+------------------+------------+-----------+-------------+--------------+-------------------+
| Portfolio Co.    | Instrument | Net Bought|  FMV        | Unreal. Gain | Portfolio Income v|
+------------------+------------+-----------+-------------+--------------+-------------------+
| Acme Robotics    | Equity     | 2,00,00,000| 3,10,00,000 | 1,10,00,000 |       15,00,000   |
| Beta Foods       | CCPS       |   75,00,000|   80,00,000 |    5,00,000 |        4,20,000   |
| Gamma Health     | Equity     | 1,20,00,000|   95,00,000 |  -25,00,000 |                0  |
+------------------+------------+-----------+-------------+--------------+-------------------+

Acme Robotics income:  dividend  12,50,000  (Actual)
                     + interest   2,50,000  (Actual)
                     + dividend   5,00,000  (projected -> not counted)
                     = 15,00,000
```

### What goes wrong

- **Ravi does not see a columns button.** Only company admins can change columns. Ravi asks Asha, who adds the column for the whole firm; Ravi then sees it on the next load.
- **Every row shows 0.** No **Actual** cashflows have been recorded (only projected ones, or none). Record the received dividend/interest on the holding's page as Actual; the table then shows it.
- **Looking at the transactions (AG) grid instead.** Portfolio Income is not offered there by design (it would repeat per transaction). Switch the widget to the holdings table, or open the Portfolio tab.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add Portfolio Income in the columns panel and save | Asha (admin) | Once per firm |
| 2 | Open the Portfolio tab and read / sort | Anyone with access | Every time |

---

## User Stories

### US-1: Add Portfolio Income to the holdings table

**As a** company admin,
**I want** to add Portfolio Income as a column on the holdings table,
**So that** income sits next to cost, FMV and gains for every holding.

**Acceptance criteria:**
- The columns panel's "Add a column" list offers **Portfolio Income** among the holding's own columns.
- After Save, the table shows a "Portfolio Income" column.
- Each cell shows the holding's total Actual cashflows in the fund's currency, formatted like FMV.
- A holding with no Actual cashflows shows 0.
- Configure Grids for the holding record type offers the same column.

### US-2: Sort by Portfolio Income

**As a** fund operations user,
**I want** to sort the holdings table by Portfolio Income,
**So that** I can see the biggest income earners first.

**Acceptance criteria:**
- The "Portfolio Income" heading is a sort link, like FMV.
- One click sorts lowest first; a second click sorts highest first.
- Sorting keeps the page's search and filters.

### US-3: Defaults unchanged

**As a** firm that has not touched its columns,
**I want** the holdings table to look exactly as it does today,
**So that** nothing moves for users who did not ask for it.

**Acceptance criteria:**
- With no saved columns, the table's headings are unchanged (no Portfolio Income column).
- The transactions (AG) grid's column list is unchanged.

---

## UI Behavior

### Columns panel — Add a column

```
+--------------------------------------------------+
|  Columns                                      x  |
|                                                  |
|  :: Portfolio Company      portfolio_company_name|
|  :: Instrument             investment_instrument |
|  :: FMV                    fmv                   |
|  :: Portfolio Income       portfolio_income   [x]|  <- just added
|                                                  |
|  Add a column  [ Search...                  v ]  |
|     Aggregate portfolio investment               |
|        Tracking Bought Amount                    |
|        Tracking FMV                              |
|        Tracking Sold Amount                      |
|        Portfolio Income                          |
|     Portfolio company                            |
|        ...                                       |
|                                                  |
|                         [ Cancel ]  [ Save ]     |
+--------------------------------------------------+
```

**Behavior notes:**
- Portfolio Income is listed in the holding's own group (the first group), not under a related record.
- Once listed, it is no longer offered in "Add a column" (existing rule).
- Save reloads only the table, keeping search, filters and sort (existing rule).

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Portfolio Income in the transactions (AG) grid | Not planned — figure is per holding, would repeat per transaction and over-count in group totals |
| Adding the column to the default columns | Not planned — defaults stay as they are |
| Portfolio Income in "Export all investments" (fixed-column export) | Not planned — "Export visible" includes it once added |
| Changing how Portfolio Income is calculated | Existing behavior |
| Income in the tracking currency | Not planned |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Portfolio Income cell | Read-only; sum of the holding's Actual cashflows | 0 when none |
| Column availability | Offered only on the holdings (per-holding) table | Not shown until added |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Admin adds the column and saves | Column appears on every holdings table of the firm |
| Holding has only projected cashflows | 0 |
| Holding has Actual cashflows of ₹12,50,000 and ₹2,50,000 | 15,00,000 |
| User clicks the heading | Rows sorted by income |
| Firm never changed its columns | Table looks as today, no income column |
| User opens the transactions (AG) grid's column list | Portfolio Income not offered |
| Non-admin user | No columns button (existing rule); sees the column if the firm added it |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which grid gets the column? | The holdings (per-holding) table only |
| 2 | Default or optional column? | Optional — defaults unchanged |
| 3 | Sortable? | Yes, like the other amount columns |
| 4 | Currency? | The fund's currency, as stored |

---

## Capabilities

### New Capabilities

- `funds/portfolio-holdings-income-column`: Portfolio Income can be chosen, shown and sorted as a column of a fund's holdings table, without changing the default columns or the transactions grid.

### Modified Capabilities

<!-- None: the columns panel's rules (ui/grid-columns-inline-settings) are unchanged; this only adds one more column it can offer. -->

---

## Impact

- The fund's Portfolio tab holdings table and its columns panel.
- Configure Grids for the holding record type.
- The custom report builder will also see the new column for holdings (it reads the same column list).
- "Export visible" picks it up automatically once the column is shown.
- No data change, no migration, no new background work.

---

## Benefits

1. Income, cost, FMV and gains for every holding in one table.
2. Sort holdings by income to spot top earners or holdings with no income yet.
3. No more copying figures from holding pages or the chart into a spreadsheet.

---

## FAQ

| Question | Answer |
|---|---|
| Who can add the column? | Company admins, through the columns button (as for any column). |
| Will my table change without me doing anything? | No. The column only appears once an admin adds it. |
| Who sees it once added? | Everyone viewing that firm's holdings tables, as with any column the firm adds. |
| Does it include projected income? | No. Only cashflows marked Actual. |
| Is any data migrated? | No. The figure is already stored for every holding. |
| Why not in the transactions grid? | It is one figure per holding; showing it per transaction would repeat it and inflate totals. |
| Any pricing, billing or notification change? | No. |

---

## Design Principle for the Next Phase

- Keep it to the existing column machinery: one more entry in the holding's optional column list, plus the same sort support the other amount columns have.
- No new components, services or settings.
- Risk to address explicitly: make sure the per-lot transactions grid does **not** start offering the column through its "related holding" group.
- Confirm which tables of the holding record type an investor (LP) user can see, so the FAQ answer on "who sees it" holds.
