# Dashboard Insight Widgets — Business Guide

> **What this is:** a plain-language guide to the 17 "insight" widgets added in PR #1908, and to the new
> in-place settings panel that came with them. Each widget section covers what it answers, what it shows,
> how the numbers are worked out, every setting, and a worked example.
>
> **Audience:** product, customer success, implementation and QA.
>
> **Source of truth:** `DashboardWidget` (catalogue + setting labels), the `*InsightWidgetsHelper` modules
> (the logic), and the archived OpenSpec change
> [`dashboard-insight-widgets`](../../../openspec/changes/archive/2026-11-07-dashboard-insight-widgets/business-rules.md)
> (98 worked examples, one Cucumber scenario each).

---

## Contents

- [1. At a glance](#1-at-a-glance)
- [2. Key concepts](#2-key-concepts)
- [3. Rules every insight widget follows](#3-rules-every-insight-widget-follows)
- [4. Changing a widget's settings in place](#4-changing-a-widgets-settings-in-place)
- [5. Portfolio Company Dashboard widgets](#5-portfolio-company-dashboard-widgets)
  - [5.1 KPI Movers](#51-kpi-movers) · [5.2 KPI Threshold Watch](#52-kpi-threshold-watch) ·
    [5.3 Monitoring Status](#53-monitoring-status) · [5.4 Investment Timeline](#54-investment-timeline) ·
    [5.5 Ownership Trend](#55-ownership-trend)
- [6. Portfolio and Aggregated Portfolio Dashboard widgets](#6-portfolio-and-aggregated-portfolio-dashboard-widgets)
  - [6.1 Valuation Freshness](#61-valuation-freshness) · [6.2 Winners & Losers](#62-winners--losers) ·
    [6.3 Sector Exposure](#63-sector-exposure) · [6.4 Peer KPI Comparison](#64-peer-kpi-comparison)
- [7. Fund Dashboard widgets](#7-fund-dashboard-widgets)
  - [7.1 Remittance Ageing](#71-remittance-ageing) · [7.2 NAV per Unit Trend](#72-nav-per-unit-trend) ·
    [7.3 Hedge Expiries](#73-hedge-expiries)
- [8. Investor Dashboard widgets](#8-investor-dashboard-widgets)
  - [8.1 Investor Pending Actions](#81-investor-pending-actions) ·
    [8.2 Side-letter Obligations](#82-side-letter-obligations)
- [9. Ops Dashboard and FM Landing Page widgets](#9-ops-dashboard-and-fm-landing-page-widgets)
  - [9.1 Needs Attention](#91-needs-attention) · [9.2 Overdue Tasks by Assignee](#92-overdue-tasks-by-assignee) ·
    [9.3 Stuck Workflows](#93-stuck-workflows)
- [10. FAQ](#10-faq)

---

## 1. At a glance

### Which widget lives on which dashboard

```mermaid
flowchart LR
    subgraph PCD["Portfolio Company Dashboard<br/>(one company)"]
        A1[KPI Movers]
        A2[KPI Threshold Watch]
        A3[Monitoring Status]
        A4[Investment Timeline]
        A5[Ownership Trend]
    end
    subgraph PD["Portfolio Dashboard<br/>(one fund's holdings)"]
        B1[Valuation Freshness]
        B2[Winners & Losers]
        B3[Sector Exposure]
    end
    subgraph APD["Aggregated Portfolio Dashboard<br/>(all companies)"]
        B1b[Valuation Freshness]
        B4[Peer KPI Comparison]
    end
    subgraph FD["Fund Dashboard"]
        C1[Remittance Ageing]
        C2[NAV per Unit Trend]
        C3[Hedge Expiries]
    end
    subgraph ID["Investor Dashboard<br/>(one LP)"]
        D1[Investor Pending Actions]
        D2[Side-letter Obligations]
    end
    subgraph OD["Ops Dashboard"]
        E1[Needs Attention]
        E2[Overdue Tasks by Assignee]
        E3[Stuck Workflows]
        D2b[Side-letter Obligations]
    end
    subgraph FM["FM Landing Page"]
        E1b[Needs Attention]
    end
```

- 17 distinct widgets, placed on 20 dashboard slots (Valuation Freshness, Side-letter Obligations and Needs
  Attention each appear on two dashboards).

### The question each widget answers

| Widget | Dashboard | The question it answers | Settings |
|---|---|---|---|
| KPI Movers | Portfolio Company | Which KPIs moved most on the latest report? | Report tag, Report period, Rows to show |
| KPI Threshold Watch | Portfolio Company | Which KPIs are red/amber or outside their limits? | Report tag, Report period |
| Monitoring Status | Portfolio Company | Did the agent find this company's KPIs, documents and valuation in order? | none |
| Investment Timeline | Portfolio Company | How much did our funds buy and sell in this company, and when? | Group by |
| Ownership Trend | Portfolio Company | How has ownership by holder group changed over time? | none |
| Valuation Freshness | Portfolio, Aggregated | Whose valuation is out of date? | Current up to, Due up to, Rows to show |
| Winners & Losers | Portfolio | Which holdings have the biggest unrealised gains and losses? | Rows per list |
| Sector Exposure | Portfolio | How is the fund spread across sectors? | Measure |
| Peer KPI Comparison | Aggregated | How does one KPI compare across companies? | KPI name, Report tag, Report period |
| Remittance Ageing | Fund | How much call money is unpaid, and how late is it? | none |
| NAV per Unit Trend | Fund | How has NAV per unit moved, per unit class? | Months |
| Hedge Expiries | Fund | Which open derivative contracts are about to expire? | Expiring within (days) |
| Investor Pending Actions | Investor | What is still open with this LP? | KYC expiry warning (days) |
| Side-letter Obligations | Investor, Ops | Which side-letter promises are due soon or overdue? | Due within (days) |
| Needs Attention | Ops, FM Landing | What work is stuck right now? | none |
| Overdue Tasks by Assignee | Ops | Who is behind on their tasks? | People to show |
| Stuck Workflows | Ops | Which journeys have sat on one step too long? | Waiting at least (days), Rows to show |

- Every widget also has a **Size** (XL, Large, Medium, Small, XS) — see [section 4](#4-changing-a-widgets-settings-in-place).

---

## 2. Key concepts

| Term | Meaning |
|---|---|
| **Dashboard** | A page made of widgets: Fund Dashboard, Portfolio Company Dashboard, Ops Dashboard, etc. |
| **Widget** | One card on a dashboard (a chart, a table, or count cards). |
| **Layout** | A firm's saved arrangement of widgets for one dashboard (e.g. "Default", or a named layout like "LP"). Layouts belong to the firm, not to one person. |
| **Default widgets** | When a firm has never saved a layout for a dashboard, the dashboard shows every widget in its catalogue (landing pages show only the first 4). |
| **Settings** | Per-widget options (e.g. "Rows to show"). Stored on the widget as a small `{key: value}` list. Leave a setting blank to use its default. |
| **Insight widget** | One of the 17 widgets in this guide. All are **read-only** and **internal** (fund-manager side only). |
| **Investor-role user** | A user logged in as an LP. Never sees any insight widget. |
| **LP layout** | A Portfolio Company Dashboard layout whose name contains "LP"; shown to LPs. Only LP-safe widgets can go in it — none of the insight widgets qualify. |
| **Policy scope** | The access rules that decide which records a user may see (e.g. an employee with access to one fund only). Every insight widget counts through these rules. |
| **KPI report** | A company's KPI submission for a date, tagged (Actual, Budget, …) and with a period (Month, Quarter, Year, YTD). |
| **Change %** | The stored change of a KPI against the same KPI on the previous report of the same period (a year earlier for YTD). |
| **KPI mapping thresholds** | Lower and upper % limits set per KPI in KPI Mappings; also used to colour the KPI grid. |
| **RAG status** | Red / Amber / Green rating stored on a KPI. |
| **Portfolio Company Agent** | The scheduled agent that checks each company's KPI submissions, documents and valuation, and writes a report. |
| **Remittance** | One LP's share of a capital call. **Open** = status Pending or Overdue. |
| **Journey** | A data-driven workflow on a record (e.g. a capital call journey), made of steps. |
| **Empty state** | The one sentence a widget shows when it has nothing to list, saying *why*. |

---

## 3. Rules every insight widget follows

### 3.1 Internal only — never shown to LPs

```mermaid
flowchart TD
    U[User opens a dashboard] --> R{Acting as an investor / LP?}
    R -- Yes --> H[Insight widget body is not rendered]
    R -- No --> M{Needs a module?<br/>KPI / Cap Table / Portco agent}
    M -- Module missing --> H2[Widget not rendered; page still loads]
    M -- OK --> S[Data read through the viewer's access rules]
    S --> W[Widget renders]
```

- An investor-role user never sees an insight widget, whatever dashboard URL they open.
- None of the 17 can be added to an LP layout. Trying to save one there is refused with:
  *"This widget can't be added to an LP layout: it isn't safe to show LPs."*

**Worked example — LP opens a fund portfolio page**
- Lena is an LP user of Asha Family Office.
- Growth Fund I's Portfolio tab has Valuation Freshness on it.
- Lena opens the Portfolio tab → the page loads, but the Valuation Freshness body is not there.
- Meera (fund manager) opens the same tab → she sees it.

### 3.2 Counts respect the viewer's access

- Every count and list goes through the same access rules as the record's own list page.
- So an employee with access to one fund only sees that fund's data in every widget.

**Worked example — employee with limited fund access**
- Ravi is an employee with access to Growth Fund I only.
- Asha has an overdue remittance in a *different* fund.
- Ravi opens Asha's Investor Dashboard → Investor Pending Actions does **not** list that remittance.
- Another firm's data never appears at all (each firm's widgets read only its own records).

### 3.3 Every widget explains itself

- **Help line:** one muted sentence under the title saying what is listed and how to read it.
- **ⓘ tooltips:** on any column whose meaning or source is not obvious.
- **Empty state:** when there is nothing to list, a sentence saying why (e.g. *"No unpaid remittances in this fund."*), never a blank card.
- **Counts match links:** where a widget links to a list ("View open remittances"), the list shows the same records the widget counted.

### 3.4 Bad settings fall back to the default

- A whole-number setting that is missing, zero, negative, or not a number uses its default.
- A choice setting (e.g. Measure) that is not one of the allowed values uses its default.

**Worked example**
- KPI Movers saved with `{top_n: 0}` → shows up to 5 rows (the default), no error.
- Valuation Freshness saved with `{current_days: 'abc'}` → uses 90 days, no error.

### 3.5 How a firm gets the new widgets

| Firm's situation | What happens |
|---|---|
| Never saved a layout for that dashboard | The dashboard shows its whole catalogue, so the new widgets appear automatically. |
| Has a saved layout | The new widgets do **not** appear until added: **New Widget** → pick the dashboard → pick the widget. |
| FM Landing Page | Shows only the first 4 catalogue widgets by default. Needs Attention is 5th, so it must be added. |

---

## 4. Changing a widget's settings in place

Before this PR, changing a widget meant leaving the dashboard for the widget's edit page. Now every
fund-manager dashboard widget has a **settings icon** (sliders) in its header.

### 4.1 The flow

```mermaid
sequenceDiagram
    actor M as Fund manager
    participant D as Dashboard
    participant P as Settings panel
    M->>D: Click the sliders icon on a widget
    D->>P: Side panel opens: widget's settings + Size
    M->>P: Change settings, click Save
    P->>P: Validate (plain values only, valid size)
    alt Saved
        P->>D: Reload only that widget,<br/>keeping the page's fund / company / filters
    else Refused
        P->>M: Reason shown in the panel, nothing saved
    end
```

### 4.2 What the panel shows

- **Header:** "\<Widget\> settings", and a line: *"Shared with everyone in your firm on the \<layout\> layout"* —
  settings belong to the firm's layout, not to one person.
- **Settings:** the same labelled fields, with ⓘ help, as the full edit page. Leave a field empty to use the default.
- **Size:** how much of the row the widget takes.

| Size | Width of the row |
|---|---|
| XL | Full row |
| Large | Two thirds |
| Medium | Half |
| Small | A third |
| XS | A quarter |

- **Footer:** a link to the full edit page (type, tags, menu, display options), Cancel, and Save.
- A widget with nothing to set says *"This widget has no settings of its own."* — only Size can change.

### 4.3 First save on a dashboard still showing its defaults

- A dashboard that has never been customised is showing the catalogue defaults, which are not saved records.
- The first Save first saves **all** the defaults shown, in the order shown, then applies the change.
- So the dashboard keeps all its other widgets. The panel warns: *"This dashboard shows its default widgets. Saving keeps all of them, as they are now."*
- Two people saving at the same moment cannot create duplicates (the save is locked per firm, all-or-nothing).
- After this first save the whole page refreshes (positions were just assigned); later saves reload only the one widget.

**Worked example**
- Demo Capital has never customised its Fund Dashboard → it shows the full catalogue.
- Meera clicks the sliders icon on Hedge Expiries, sets "Expiring within (days)" to 30, clicks Save.
- Every catalogue widget is saved into the Default layout; Hedge Expiries gets `{days: 30}`.
- The page refreshes; all widgets are still there; Hedge Expiries now lists 30 days ahead.
- Next week Meera changes it to 60 → only the Hedge Expiries card reloads.

---

## 5. Portfolio Company Dashboard widgets

These sit on one portfolio company's dashboard. "The company" below = the company being viewed.

Shared KPI report settings (KPI Movers, KPI Threshold Watch, Peer KPI Comparison):

| Label | Key | Default | What it does |
|---|---|---|---|
| Report tag | `tag_list` | Actual | Which KPI reports to read, e.g. Actual or Budget. Case does not matter. |
| Report period | `period` | Quarter | Month, Quarter, Year or YTD. The latest report with this period is used. |

### 5.1 KPI Movers

**Answers:** which KPIs changed most on the company's latest report?

**Shows:** a table — KPI · Value · Change — biggest move first.

**How it is worked out**
1. Find the company's latest KPI report with the configured tag and period.
2. Take that report's KPIs that have a stored change % (KPIs with no change are left out).
3. Sort by the **size** of the change — a fall of 30 % ranks above a rise of 12.5 %.
4. Equal sizes sort by KPI name.
5. Show the first *Rows to show*.

- **Value:** as reported, in the KPI's own unit.
- **Change:** against the same KPI on the previous report of the same period (a year earlier for YTD), coloured by the KPI mapping thresholds — same format as the KPI grid ("-30.0 %").
- Needs the KPI module; without it the widget is not shown.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Report tag | `tag_list` | Actual | Which reports to read |
| Report period | `period` | Quarter | Which period's latest report |
| Rows to show | `top_n` | 5 | How many KPIs to list |

**Worked example**
- Zeta Foods, Actual Quarter report 30/06/2026: Revenue +12.5 %, EBITDA −30 %, Headcount +2 %, Churn +8 %.
- Widget shows: EBITDA -30.0 % · Revenue 12.5 % · Churn 8.0 % · Headcount 2.0 %.
- With Rows to show = 2 → only EBITDA and Revenue.
- An older 31/03/2026 report with Revenue +50 % is ignored — only the latest report counts.
- With Report tag = Budget → the latest Budget Quarter report is read instead.

**Empty states**
- No matching report → *"No Actual Quarter KPI report for this company yet."*
- Report exists, no KPI has a change → *"No KPI on the 30/06/2026 report has a change against an earlier report yet."*

### 5.2 KPI Threshold Watch

**Answers:** which KPIs on the latest report need a look — rated red/amber, or changed beyond their limits?

**How a KPI gets flagged**

| Flag | When | Colour |
|---|---|---|
| Red | KPI's RAG status is red | red |
| Amber | KPI's RAG status is amber | amber |
| Below *n* % threshold | Change is **strictly below** the mapping's lower threshold | red |
| Above *n* % threshold | Change is **strictly above** the mapping's upper threshold | green (an upside surprise) |

- Green RAG is never a flag.
- A threshold of zero or blank is ignored.
- A change exactly equal to the threshold is not a breach.
- Order: Red, then Amber, then Below, then Above; ties by KPI name.
- Uses the same threshold rule as the KPI grid's colouring, so the two always agree.
- Needs the KPI module.

**Settings:** Report tag (`tag_list`, Actual), Report period (`period`, Quarter).

**Worked example**
- Revenue mapping: lower 10 %, upper 25 %. Churn mapping upper 25 %.
- Latest report: Revenue change 5 %, EBITDA RAG red, Churn change 30 %.
- Widget lists: **EBITDA — Red** · **Revenue — Below 10 % threshold** · **Churn — Above 25 % threshold**.
- If Revenue's change were exactly 10 % → Revenue not listed.

**Empty states**
- No matching report → *"No Actual Quarter KPI report for this company yet."*
- Nothing flagged → *"No KPI is outside its limits on the 30/06/2026 report."*

### 5.3 Monitoring Status

**Answers:** what did the Portfolio Company Agent find on its latest check of this company?

**Shows (compact layout)**
1. **Status badge:** Blocked (red), Ready (green), or the report's own status.
2. **Three area tiles:**

| Tile | Question | Tile reads |
|---|---|---|
| KPI submissions | Were the expected KPI reports submitted? | "*n* issues" (red) · "All clear" (green) · "No data" (grey) |
| Documents | Were the required documents received? | same |
| Valuations | Is the valuation up to date? | same |

3. **"Checked on"** date.
4. **"Needs attention" list:** up to 6 problems, blocking ones first, each with its area, a badge (Blocking / Missing / Warning) and the message; then a link to the full agent report.

- A **problem** = a blocking item, or a missing document/report that is not marked as passed.
- "All clear" = the agent checked the area and found only passing items. "No data" = it recorded nothing for that area.
- Only the agent's latest report for this company is used.
- Hidden when the firm has no Portfolio Company Agent (the page still loads).

**Settings:** none (Size only).

**Worked example**
- Agent report for Zeta Foods: KPI "Q2 2026 KPIs not submitted" (blocking); valuation check passed; no document checks.
- Widget: badge **Blocked** · KPI submissions **1 issue** · Documents **No data** · Valuations **All clear** · the KPI problem under "Needs attention".

**Empty state**
- Agent set up, company not checked yet → *"Not checked yet. The portfolio company agent checks each company once a period."*

### 5.4 Investment Timeline

**Answers:** how much did our funds buy and sell in this company, and when?

**Shows:** a bar chart per period — **Bought** (up) and **Sold** (down, as a negative amount) — in the firm's currency.

**How it is worked out**
1. Take the company's portfolio investments in funds the viewer can access.
2. Use each row's firm-currency amount. If not yet converted: use the fund amount when the fund is already in the firm's currency; otherwise skip the row and add a footnote ("N transaction(s) in another currency without a INR amount yet").
3. Group by quarter ("Q1 2025") or year ("2025").
4. Negative quantity = a sale. Zero-amount rows (e.g. a bonus issue) add no bar.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Group by | `period` | quarter | `quarter` or `year`; anything else uses quarter |

**Worked example**
- Zeta Foods: bought ₹1,00,00,000 on 15 Feb 2025, ₹50,00,000 on 10 Aug 2025; sold ₹30,00,000 on 5 Sep 2026.
- By quarter: Q1 2025 Bought 1,00,00,000 · Q3 2025 Bought 50,00,000 · Q3 2026 Sold −30,00,000.
- By year: 2025 Bought 1,50,00,000 · 2026 Sold −30,00,000.
- Two funds, one INR and one USD, both bought in → amounts totalled in INR (the firm's currency).

**Empty state:** *"No investments recorded for this company yet."*

### 5.5 Ownership Trend

**Answers:** how has fully diluted ownership by holder group changed over time?

**Shows:** a line chart — one line per holder group (e.g. Self, Founder), one point per cap-table date.

**How it is worked out**
- Approved cap-table positions only (pending updates are not final).
- Positions without a date or without a fully diluted % are skipped.
- Fully diluted % is summed per holder group per date. A blank group shows as "Unspecified".
- Needs the Cap Table module.

**Settings:** none (Size only).

**Worked example**
- 31/03/2025: Self 12.00 %, Founder 60.00 %. 30/09/2025: Self 10.50 %, Founder 55.00 %.
- Two lines: Self 12.00 → 10.50; Founder 60.00 → 55.00.

**Empty state:** *"No dated cap-table positions with a fully diluted % yet."*

---

## 6. Portfolio and Aggregated Portfolio Dashboard widgets

- **Portfolio Dashboard** = one fund's holdings (the fund's Portfolio tab). Amounts in the fund's currency.
- **Aggregated Portfolio Dashboard** = Portfolio Companies › Portfolio Dashboard, across all funds, with its own filters.

### 6.1 Valuation Freshness

**Answers:** whose valuation is out of date?

**Where:** both dashboards.
- Portfolio Dashboard: companies the fund still holds (quantity above zero). Fully exited holdings are left out.
- Aggregated: the companies the page lists, after its filters.

**How a company is rated**

```mermaid
flowchart LR
    V{Latest valuation<br/>by your firm?} -- none --> N[Never]
    V -- yes --> A[Age in days<br/>future date = 0]
    A --> C{"≤ Current up to?"}
    C -- yes --> CU[Current]
    C -- no --> D{"≤ Due up to?"}
    D -- yes --> DU[Due]
    D -- no --> ST[Stale]
```

- Only your firm's own valuations count.
- If "Due up to" is set lower than "Current up to", it is raised to match, so the bands stay in order.

**Shows**
- Four count cards: Current · Due · Stale · Never.
- A table — Company (opens its dashboard) · Last valuation · Age · Status — stalest first (Never, then oldest).
- **Age** reads like a person would say it: up to 30 days in days, then months, then years and months. Hover for exact days.
- When rows are capped: "Showing 2 of 4".

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Current up to (days) | `current_days` | 90 | A valuation this old or newer is Current |
| Due up to (days) | `due_days` | 180 | Older than Current, up to this, is Due; older is Stale |
| Rows to show | `limit` | 15 | How many companies to list, oldest first |

**Worked example (today 30/09/2026, defaults)**

| Company | Last valuation | Age (days) | Age shown | Status |
|---|---|---|---|---|
| Kite Robotics | — | — | — | Never |
| Orbit Pay | 31/12/2025 | 273 | 9 months | Stale |
| Zeta Foods | 30/06/2026 | 92 | 3 months | Due |

- Cards: Current 0 · Due 1 · Stale 1 · Never 1.
- Boundaries: exactly 90 days → Current; 91 and 180 → Due; 181 → Stale.
- Set Current 30 / Due 60 → Zeta at 45 days is Due.

**Empty states**
- Portfolio Dashboard: *"This fund holds no portfolio companies."*
- Aggregated: *"No portfolio companies match the filters."*

### 6.2 Winners & Losers

**Answers:** which holdings have the biggest unrealised gains, and the biggest unrealised losses?

**Where:** Portfolio Dashboard.

**How it is worked out**
- Unrealised gain is **summed per company** across all the fund's instruments in it (equity + CCPS, etc.).
- Two lists: top gains (largest first), top losses (largest loss first).
- A company with exactly zero is in neither list.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Rows per list | `top_n` | 5 | How many gains and how many losses to list |

**Worked example**
- Zeta: equity +₹30,00,000, CCPS +₹10,00,000 → +₹40,00,000. Orbit −₹15,00,000. Kite +₹5,00,000.
- Gains: Zeta ₹40,00,000 · Kite ₹5,00,000. Losses: Orbit −₹15,00,000.

**Empty states:** *"No holding is above cost."* / *"No holding is below cost."* (per list).

### 6.3 Sector Exposure

**Answers:** how is the fund spread across sectors?

**Where:** Portfolio Dashboard.

**How it is worked out**
- Sum fair value (or remaining cost) per portfolio company **sector**. A blank sector = "Unassigned".
- Each sector's share of the total, to 2 decimals. Largest first.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Measure | `measure` | fmv | `fmv` = current fair value; `cost` = cost of the holdings still held |

**Worked example**
- FMV: Zeta ₹6 Cr (Consumer), Orbit ₹3 Cr (Fintech), Kite ₹1 Cr (no sector).
- Consumer 60.00 % · Fintech 30.00 % · Unassigned 10.00 %.

**Empty states:** *"No holding has a fair value yet."* / with cost: *"No holding has a remaining cost yet."*

### 6.4 Peer KPI Comparison

**Answers:** how does one KPI compare across the companies on the page?

**Where:** Aggregated Portfolio Dashboard. Needs the KPI module.

**How it is worked out**
1. For each company on the page, take its latest KPI report with the configured tag and period.
2. Find the named KPI on it, matching either the reported name or the KPI mapping's standard name (case does not matter).
3. Companies without that KPI are left out.
4. Bar chart of change % plus a table of values; biggest change first, no-change last.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| KPI name | `kpi_name` | *(none — required)* | The KPI to compare, e.g. Revenue |
| Report tag | `tag_list` | Actual | Which reports |
| Report period | `period` | Quarter | Which period |

**Worked example**
- KPI name = Revenue. Zeta latest change +12.5 %; Orbit reports "Net Revenue", mapped to standard name "Revenue", −4.0 %; Kite has no Revenue.
- Bars: Zeta 12.50 % · Orbit −4.00 %. Kite absent.

**Empty states**
- KPI name blank → *"Set the KPI name in this widget's settings."*
- No match → *"No company here has Revenue on its latest Actual Quarter KPI report."*

---

## 7. Fund Dashboard widgets

### 7.1 Remittance Ageing

**Answers:** how much capital-call money is still unpaid, and how late is it?

**How it is worked out**
- Open remittances only: status **Pending** or **Overdue** (Paid and Overpaid are left out).
- **Due** = call amount + other fees − amount already collected (same as the remittances grid's Due Amount).
- Bucket by days from the **capital call's due date** to today:

```mermaid
flowchart LR
    F["Due date in the future<br/>(or no due date)"] --> NY[Not yet due]
    T["0–30 days ago<br/>(today = 0)"] --> B1[0–30 days]
    T2[31–60] --> B2[31–60 days]
    T3[61–90] --> B3[61–90 days]
    T4[91+] --> B4[Over 90 days]
```

**Shows:** a table — Days past due date · Remittances (count) · Due (fund currency) — and a **View open remittances** button that opens the remittances grid filtered to exactly those rows.

**Settings:** none (Size only).

**Worked example (today 30/09/2026)**

| Call due | Remittance due | Bucket |
|---|---|---|
| 15/10/2026 | ₹10,00,000 | Not yet due |
| 15/09/2026 | ₹20,00,000 | 0–30 days |
| 01/08/2026 | ₹5,00,000 | 31–60 days |
| 15/06/2026 | ₹2,00,000 | Over 90 days |

- Widget: Not yet due ₹10,00,000 (1) · 0–30 ₹20,00,000 (1) · 31–60 ₹5,00,000 (1) · 61–90 0 · Over 90 ₹2,00,000 (1).
- Fees: call ₹10 L + other fee ₹50,000, collected ₹4 L → due ₹6,50,000.
- Boundaries: 30 days → 0–30; 31 and 60 → 31–60; 61 and 90 → 61–90; 91 → Over 90.

**Empty state:** *"No unpaid remittances in this fund."*

### 7.2 NAV per Unit Trend

**Answers:** how has NAV per unit moved, per unit class?

**How it is worked out**
- **Approved** fund NAVs only (drafts are left out).
- One line per unit class ("Class A", "Class B").
- Window: the last *Months* whole months, ending at the latest approved NAV.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Months | `months` | 12 | How many months to plot, up to the latest approved NAV |

**Worked example**
- Evergreen Income Fund, approved NAVs Jul–Sep 2026: A 101.20, 102.10, 103.00; B 100.50, 101.00, 101.60.
- Two lines, A and B, with those points. An October draft NAV is not plotted.
- 18 months of NAVs, Months = 6, latest 30/09 → Apr–Sep plotted.

**Empty state (e.g. closed-end funds):** *"This fund has no approved NAVs. NAV per unit is kept for evergreen funds."*

### 7.3 Hedge Expiries

**Answers:** which open derivative contracts expire soon — or have expired but are still open?

**Shows:** a table — Contract (opens it) · Type · Underlying · Notional (contract's own currency) · Expiry · Days left — soonest first, so expired-but-open contracts come first.

- **Days left** reads "15 days", "Expires today", or "Expired 10 days ago" (in red — close or roll it).
- Closed contracts are never listed.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Expiring within (days) | `days` | 90 | List open contracts expiring within this many days, plus any already expired |

**Worked example (today 30/09/2026)**
- Open "USD/INR Fwd Dec", expiry 15/10/2026 → listed, "15 days".
- Open contract expired 20/09/2026 → listed first, "Expired 10 days ago".
- Open contract expiring 31/03/2027 (182 days) → not listed at default 90.
- Closed contract expiring 10/10/2026 → not listed.

**Empty state:** *"No open contracts expire in the next 90 days."*

---

## 8. Investor Dashboard widgets

The Investor Dashboard is the fund manager's view of **one LP**. (LP users never see these widgets.)

### 8.1 Investor Pending Actions

**Answers:** what is still open with this LP?

**Shows:** four sections. Each has a count covering **every** matching record, the first 5 rows, and a link to the full list.

| Section | What it counts | Columns | Link |
|---|---|---|---|
| Unpaid calls | The LP's Pending or Overdue remittances, oldest due date first | Call (fund below) · Due date · Status · Due | Remittances list for this LP, open statuses |
| KYC | KYCs not verified, or verified but expired / expiring within the warning window | KYC · Outstanding ("Not verified", "Expired …", "Expires …") | The LP's KYCs |
| Approvals awaiting reply | Published approvals the LP has not answered, whose reply date has not passed | Approval · Reply by | Approvals |
| Awaiting e-signature | Commitment and KYC documents sent for e-signature, not fully signed | Document · E-sign status | The LP's page |

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| KYC expiry warning (days) | `kyc_expiry_days` | 60 | List a verified KYC that expires within this many days |

**Worked example (today 30/09/2026)**
- Asha Family Office has: one Overdue remittance (Call 3, due 15/09/2026, ₹20 L); a KYC not verified; one approval awaiting reply by 10/10/2026; one commitment agreement awaiting e-sign.
- Widget: four sections, counts 1 · 1 · 1 · 1, each with its row.
- A verified KYC expiring 20/11/2026 (51 days) → listed "Expires 20/11/2026". One expiring 31/12/2026 (92 days) → not listed.
- An approval whose reply date has passed, or one not yet published → not listed.
- Another LP's overdue remittance → never listed here.

**Empty state:** *"Nothing outstanding with Asha Family Office."*

### 8.2 Side-letter Obligations

**Answers:** which side-letter promises are due soon, or overdue?

**Where**
- **Investor Dashboard:** only obligations on side letters of this LP's commitments.
- **Ops Dashboard:** every obligation the viewer may see, with an extra Investor column.

**How it is worked out**
- Active obligations whose review is **approved** (fulfilled, waived and unreviewed are left out).
- Next due date within *Due within* days, or already past (overdue).
- Earliest first, so overdue ones lead. Up to 10 rows, "Showing 10 of *n*" when there are more, and a **View obligations** button.
- Columns: Obligation (opens it) · Investor (Ops only) · Fund · Owner (who must meet it) · Due ("Overdue" when past).
- Obligations exist only when the firm uses side-letter obligation tracking.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Due within (days) | `days` | 30 | List active obligations due within this many days, plus any overdue |

**Worked example (today 30/09/2026)**
- Asha: "Quarterly ESG report", due 15/10/2026 → listed. Another due 01/09/2026 → listed first, "Overdue".
- With 30 days: an obligation due in 30 days is listed; one due in 31 days is not.

**Empty state:** *"No side-letter obligation falls due in the next 30 days."*

---

## 9. Ops Dashboard and FM Landing Page widgets

### 9.1 Needs Attention

**Answers:** what work is stuck right now, across the firm?

**Where:** Ops Dashboard, and FM Landing Page (add it there — it is not one of the landing page's 4 defaults).

**Shows:** four count cards. Each card's tooltip says what it counts and what to do; clicking opens the list it counted, with the same number of rows.

| Card | Counts | Click opens |
|---|---|---|
| Overdue tasks | Open tasks whose due date is **before** today (due today is not overdue) | Tasks list, due before today |
| KYCs to verify | KYCs the investor has submitted that nobody has verified (not-sent / link-sent are not counted) | KYC list, submitted and unverified |
| Overdue remittances | Remittances with status Overdue | Remittances list, Overdue |
| Open e-sign requests | Documents requested, sent or in progress for e-sign (failed / cancelled are not open). Non-admins: only documents they uploaded, as the list shows them | E-signatures page |

- A card is hidden when the viewer cannot open its list at all.
- All four show 0 when nothing is stuck (no empty sentence — zero is the answer).

**Settings:** none (Size only).

**Worked example**
- 3 overdue open tasks, 2 submitted unverified KYCs, 4 Overdue remittances, 1 open e-sign request.
- Cards: 3 · 2 · 4 · 1. Click "Overdue remittances" → the remittances list shows those 4.

### 9.2 Overdue Tasks by Assignee

**Answers:** who is behind on their tasks?

**Shows:** a bar per person with their count of open tasks past due; tasks with no assignee are one "Unassigned" bar. Largest first, ties by name. Links to the overdue tasks list.

- A non-admin employee counts only the tasks they may see.

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| People to show | `top_n` | 10 | The rest are grouped into one "Others" bar |

**Worked example**
- Meera 3 overdue, Ravi 1, unassigned 2 → bars Meera 3 · Unassigned 2 · Ravi 1.
- 12 assignees with People to show = 10 → 10 bars plus "Others".

**Empty state:** *"No overdue tasks."*

### 9.3 Stuck Workflows

**Answers:** which journeys have been waiting on the same step for too long?

**Shows:** a table — Record (opens the journey) · Journey (template) · Step · Days on step — longest wait first, with "Showing *n* of *m*".

- Active journeys only (complete and archived are left out).
- A journey whose step start date was never recorded is not listed (its wait is unknown).

**Settings**

| Label | Key | Default | What it does |
|---|---|---|---|
| Waiting at least (days) | `days` | 7 | List journeys on their current step this many days or more |
| Rows to show | `limit` | 10 | How many journeys to list |

**Worked example (today 30/09/2026)**
- Capital call journey on "Call 3", at step "Approve notice" since 15/09/2026 → row: Call 3 · Approve notice · 15 days.
- With 7 days: on the step since 23/09 (7 days) → listed; since 24/09 (6 days) → not.

**Empty state:** *"No journey has waited 7 days or more on a step."*

---

## 10. FAQ

**Why can't I see the new widgets on my dashboard?**
Your firm has a saved layout for that dashboard, and saved layouts show only the widgets they hold. Add the widget via **New Widget** (pick the dashboard, then the widget). On the FM Landing Page, Needs Attention always has to be added. Also check the module: KPI widgets need the KPI module, Ownership Trend the Cap Table module, Monitoring Status the Portfolio Company Agent.

**Why can't I add an insight widget to the "LP" layout?**
Insight widgets show internal fund-manager data (unpaid calls, stale valuations, overdue tasks). The LP layout is shown to LPs, so the save is refused with *"This widget can't be added to an LP layout: it isn't safe to show LPs."*

**What happens if an LP opens a page that has one of these widgets?**
The page loads but the widget's body is not drawn. This holds whatever URL the LP opens.

**Why does my colleague see a different number than I do?**
Every count goes through each viewer's own access. An employee with access to one fund sees only that fund's remittances, tasks and so on. The numbers are right for each viewer.

**If I change a widget's settings, does it change for everyone?**
Yes. Settings belong to the firm's layout, not to you. The settings panel says so in its header.

**I saved a setting on a dashboard that had never been customised. Did I lose the other widgets?**
No. The first save stores every default widget the page was showing, in the same order, and then applies your change. The page then refreshes once.

**I typed `0` or text into a number setting. What happens?**
The widget uses that setting's default (shown in the setting's help). Nothing errors.

**Why does a KPI with a 10 % change not show in KPI Threshold Watch when the lower threshold is 10 %?**
A breach must be strictly beyond the limit. Exactly equal is within limits — the same rule the KPI grid uses for its colours.

**Why is "Above threshold" green in KPI Threshold Watch?**
It means the KPI beat its upper limit — worth a look, but good news. Below-threshold and red RAG are shown in red.

**Why is a company missing from Valuation Freshness?**
On the Portfolio Dashboard, only companies the fund still holds are listed — a fully exited company drops out. On the Aggregated dashboard, the page's filters decide which companies are included.

**Does the Remittance Ageing total match the remittances grid?**
Yes. "View open remittances" opens the grid filtered to the same Pending/Overdue rows, and Due uses the same call + fees − collected formula as the grid.

**Why are some transactions missing from Investment Timeline?**
A transaction in a foreign-currency fund that has not yet been converted to the firm's currency cannot be added in. The widget footnotes how many were skipped; they appear once the conversion job has run.

**Why does Stuck Workflows show fewer journeys than I expect?**
Only active journeys with a recorded step start date are listed. Complete, archived and journeys with no recorded step start are left out.

**Related:** PR #1914 later turned the Units setting of the amount-scaling widgets (Kpis, Kpis Budget vs Actual, Portfolio Stats, Fund Portfolio Stats, Stats) into a Crores / Lakhs / Million pick-list. Those are existing widgets, not insight widgets.
