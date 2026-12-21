# 100 analyst questions: can Jarvis's tools answer them?

**Checked:** 21 December 2026, on the local development copy, against the code as it stands today (today's changes are not committed or deployed).

**Answer:** 76 of 100 are fully answered by a lookup Jarvis has. 10 are partly answered, 2 are gaps in the tools, and 12 ask for something the firm has not recorded.

Before the four additions of 21 December (company returns, totals, KPI reports, filters) it was 51 answered, 23 partly, 16 gaps and 10 not recorded. After them it was 69, 10, 9 and 12. The last seven gaps to close came from the lookups for investments, for value against trading, and for what changed.

This checks the **tools**. Whether Jarvis picks the right tool and says the answer well is a separate question, covered by the [spoken test](jarvis_portfolio_analyst_test.md).

## 1. Key concepts

| Term | Meaning here |
|---|---|
| KPI | A figure a portfolio company reports for a period, such as revenue or store count |
| Lookup | A tool Jarvis can use to read CapHive's records while it is talking |
| Dig deeper | A slower written answer, started only after the user agrees. It can use more tools than Jarvis has while talking |
| Answered | One lookup returns the answer, with any arithmetic done |
| Partly | The facts come back, but a step or part of the record is missing, or it takes a deep dive |
| Gap | CapHive holds the information, or could work it out, and no lookup gives it to Jarvis (or the lookup gives it wrongly) |
| Not recorded | The information is not in this firm's records |

## 2. Result

```mermaid
pie showData
    title 100 questions
    "Answered" : 79
    "Partly" : 7
    "Gap" : 2
    "Not recorded" : 12
```

| Area | Questions | Answered | Partly | Gap | Not recorded |
|---|---|---|---|---|---|
| Performance of one company | 15 | 13 | 2 | 0 | 0 |
| Cash and balance sheet | 13 | 8 | 0 | 1 | 4 |
| Operations and unit economics | 11 | 8 | 0 | 0 | 3 |
| Budget and forecast | 10 | 7 | 1 | 0 | 2 |
| Across the portfolio | 16 | 15 | 0 | 1 | 0 |
| Reporting and data quality | 10 | 8 | 1 | 0 | 1 |
| Valuation and returns | 16 | 15 | 0 | 0 | 1 |
| Documents, people and follow-up | 9 | 5 | 3 | 0 | 1 |

**How it was checked:** wherever a lookup exists, it was run as a Demo Capital 1 admin, using only the tools Jarvis has while talking. The exceptions are question 99, which would have started a review, and the deep-dive route, which was read in the code and not run. Gaps were confirmed against the tool definitions and the database. Money is in crore rupees unless stated.

## 3. The questions

### 3.1 Performance of one company

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 1 | How did Kirana do this quarter against a year ago? | Answered | `compare_portfolio_kpis` | Revenue 96.63 against 78.52, EBITDA 5.42 against 2.57, PAT 2.62 against 0.75 |
| 2 | Show me Kirana's revenue for the last eight quarters. | Answered | `compare_portfolio_kpis` | Eight quarters, 78.08 to 96.63 |
| 3 | What's the quarter-on-quarter growth been? | Answered | `compare_portfolio_kpis` | 4.3, 4.3, 18.0, -5.5, -2.3, 13.0% |
| 4 | Is CareFirst's growth speeding up or slowing down? | Answered | `compare_portfolio_kpis` | Slowing: 26.0% in June, 19.2% in September |
| 5 | Is Kirana's EBITDA growing faster than its revenue? | Answered | `compare_portfolio_kpis` | Yes: 110.6% against 23.1% |
| 6 | How much has Kirana's EBITDA margin improved in a year? | Answered | `compare_portfolio_kpis` | 3.28% to 5.61%, 2.3 points |
| 7 | What are the PAT and contribution margins for the last four quarters? | Answered | `compare_portfolio_kpis` | Both margins, four quarters |
| 8 | What's Kirana's best quarter ever? | Answered | `list_portfolio_kpis` | September 2026, 96.63 |
| 9 | Which of Kirana's numbers moved the most this quarter? | Answered | `list_portfolio_kpis` | PAT, up 80.12%, then EBITDA, up 48.63% |
| 10 | What's Kirana's gross margin? | Answered | `compare_portfolio_kpis` | 24.0%: revenue less COGS, over revenue |
| 11 | What's the trailing twelve-month revenue? | Answered | `compare_portfolio_kpis` | 362.37, against 304.05 for the twelve months before |
| 12 | How does FY26 revenue compare with FY25? | Answered | `compare_portfolio_kpis` | 334.02 against 277.64, up 20.3% |
| 13 | What's the three-year revenue CAGR? | Partly | `compare_portfolio_kpis` | Growth a year is now worked out: 21.1% since September 2024. Three years are not recorded, and it says from when it counts |
| 14 | What's the annualised run rate? | Answered | `compare_portfolio_kpis` | 386.51, marked as a yearly rate and not a forecast |
| 15 | Why did Tandoor's EBITDA turn negative? | Partly | `compare_portfolio_kpis` | The lines that moved come back; there is no step-by-step bridge, and no reason is recorded |

### 3.2 Cash and balance sheet

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 16 | How much cash does Meridian have against last quarter? | Answered | `compare_portfolio_kpis` | 5.28 against 6.10, down 13.4% |
| 17 | What's Meridian's monthly burn? | Answered | `compare_portfolio_kpis` | Cash fell 0.82 in the quarter, 0.27 a month |
| 18 | How many months of runway does it have? | Gap | – | Cash and its fall are both held; nothing works out runway |
| 19 | How leveraged is Sahaay? | Answered | `compare_portfolio_kpis` | Liabilities to equity 2.64 in June, down from 3.97 last September |
| 20 | What's Sahaay's return on equity? | Answered | `compare_portfolio_kpis` | 10.84% a year, from 2.71% in the June quarter |
| 21 | Which company turns its assets over fastest? | Answered | `compare_portfolio_kpis` | Kirana, 0.47 for the quarter |
| 22 | Is Urban Loom's equity shrinking? | Answered | `compare_portfolio_kpis` | 35.61, 33.69, 31.60, 29.76 |
| 23 | Does Kirana's balance sheet balance? | Answered | `compare_portfolio_kpis` | Yes: assets less liabilities less equity is 0.0 |
| 24 | Whose liabilities are growing fastest? | Answered | `compare_portfolio_kpis` | Kirana, 12.6% on a year ago. Aster also grew 12.6%, in another unit |
| 25 | What's net debt to EBITDA? | Not recorded | – | Only total liabilities are reported, not borrowings |
| 26 | Can they cover their interest? | Not recorded | – | Interest is not reported |
| 27 | How many days of receivables and stock are they carrying? | Not recorded | – | Neither is reported |
| 28 | How much are they spending on capex? | Not recorded | – | Not reported |

### 3.3 Operations and unit economics

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 29 | What's Kirana's revenue per store? | Answered | `compare_portfolio_kpis` | 0.47 crore a quarter, from 0.52 in December |
| 30 | What's the average order value? | Answered | `compare_portfolio_kpis` | 409.01, from 411.78 the quarter before. **Fixed today:** it used to show 0.0 crores |
| 31 | Revenue per employee, by company? | Answered | `compare_portfolio_kpis` | Urban Loom 0.13 crore; Aster in millions, kept apart |
| 32 | How many stores did Kirana add this quarter? | Answered | `compare_portfolio_kpis` | 10: from 195 to 205 |
| 33 | Are orders growing in line with revenue? | Answered | `compare_portfolio_kpis` | Yes: 23.6% and 23.1% |
| 34 | What does Aster earn per paying customer? | Answered | `compare_portfolio_kpis` | 4,322.93, from 4,366.98. **Fixed today:** it used to show 0.0043 million both times |
| 35 | Are CareFirst's clinics getting busier? | Answered | `compare_portfolio_kpis` | No: 3,762 visits a clinic in December, 3,712 in September |
| 36 | What are Sahaay's assets per borrower? | Answered | `compare_portfolio_kpis` | 0.0123 crore, June |
| 37 | What's same-store sales growth? | Not recorded | – | Not reported |
| 38 | What's Aster's churn or net revenue retention? | Not recorded | – | Not reported |
| 39 | What are CAC and LTV? | Not recorded | – | Not reported |

### 3.4 Budget and forecast

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 40 | Is Tandoor hitting its revenue budget? | Answered | `compare_portfolio_kpis` | No: 28.64 against 34.94, 18% below |
| 41 | How many quarters in a row has it missed? | Answered | `compare_portfolio_kpis` | All four that have a budget |
| 42 | Who missed their EBITDA budget? | Answered | `compare_portfolio_kpis` | Tandoor: -0.13 against 0.03 |
| 43 | Who's furthest below budget? | Answered | `compare_portfolio_kpis` | Tandoor, 18% below |
| 44 | Show every Kirana KPI against budget. | Answered | `compare_portfolio_kpis` | All ten in one table; the ones with no budget say so |
| 45 | What's the year-to-date shortfall in rupees? | Answered | `compare_portfolio_kpis` | Tandoor: 57.95 against 70.70, 12.75 behind for April to September |
| 46 | How are we doing against the investment case? | Not recorded | `compare_portfolio_kpis` | The comparison now takes the investment case; none is recorded here |
| 47 | What's next quarter's budget? | Not recorded | `list_portfolio_kpis` | The lookup works; no future budget is recorded |
| 48 | How reliable have Sahaay's budgets been? | Answered | `compare_portfolio_kpis` | 9.1% below in every quarter compared |
| 49 | At this rate, will Tandoor make its full-year budget? | Partly | `compare_portfolio_kpis` | History comes back; nothing projects forward |

### 3.5 Across the portfolio

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 50 | Compare revenue across all my companies. | Answered | `compare_portfolio_kpis` | One row each, in rank order, with who is missing |
| 51 | Who's growing fastest? | Answered | `compare_portfolio_kpis` | Kirana 23.1%, CareFirst 19.2%; Aster 29.0%, kept apart because of its unit |
| 52 | Who has the best EBITDA margin? | Answered | `compare_portfolio_kpis` | CareFirst 24.4%, Aster 11.8%, Kirana 5.6% |
| 53 | Who's losing money? | Answered | `compare_portfolio_kpis` | Urban Loom -1.84, Tandoor -1.28 |
| 54 | Whose sales fell this quarter? | Answered | `compare_portfolio_kpis` | Only Tandoor, 2.3% |
| 55 | Who turned profitable this year? | Answered | `compare_portfolio_kpis` | Aster |
| 56 | Compare Kirana, Sahaay and CareFirst over four quarters. | Answered | `compare_portfolio_kpis` | All three, with Sahaay's September marked not approved |
| 57 | How are the Fund II companies trading? | Answered | `compare_portfolio_kpis` | Kirana and Meridian only |
| 58 | Whose margins improved the most? | Answered | `compare_portfolio_kpis` | Aster, up 10.8 points |
| 59 | Compare only the retail companies. | Answered | `compare_portfolio_kpis` | Only Kirana is in Retail: 96.63. An unknown sector is refused, with the list of sectors |
| 60 | Which companies make more than 50 crore a quarter? | Answered | `list_portfolio_kpis` | Kirana |
| 61 | What's total revenue across the portfolio? | Answered | `compare_portfolio_kpis` | 173.11 for five companies, naming who is left out: Aster (in millions) and those with no approved figure |
| 62 | What's the average margin across the portfolio? | Answered | `compare_portfolio_kpis` | EBITDA margin: average 6.81%, median 5.61%, five companies |
| 63 | What's our share of portfolio revenue, by ownership? | Gap | – | Nothing links ownership to KPIs |
| 64 | Who passes the Rule of 40? | Answered | `compare_portfolio_kpis` | CareFirst 43.65 and Aster 40.8. Kirana 28.68, Tandoor -0.28 |
| 65 | Is what we pay for growth reasonable? Growth against valuation multiple. | Answered | `compare_value_with_trading` | Valuation over revenue and yearly growth, side by side: Kirana 2.84 times at 19.2% growth, CareFirst 4.5 at 23.5% |

### 3.6 Reporting and data quality

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 66 | Who hasn't sent September numbers? | Answered | `compare_portfolio_kpis` | SkillSprout and the four that have never reported; SwiftRoute is sold |
| 67 | Which numbers are waiting for approval? | Answered | `list_portfolio_kpis` | All ten of Sahaay's September figures |
| 68 | When did each company submit, and who was late? | Answered | `list_kpi_reports` | Sahaay submitted on 18 December, 79 days after the quarter ended. **Due dates are now built**, and Jarvis can draft the reminders. Demo Capital 1 has not set its number of days yet, so nobody is called late there |
| 69 | Have we chased SkillSprout? | Answered | `list_kpi_reports` | Asked on 15 October for September and 15 July for June; nothing back |
| 70 | Which KPIs are red? | Answered | `list_portfolio_kpis` | Tandoor's revenue and contribution for September |
| 71 | What are the red and amber limits? | Answered | `list_portfolio_kpis` | Kirana revenue: red and amber limits of 0.85 and 0.95 of budget. **Fixed today:** they were cut before Jarvis saw them |
| 72 | How is this KPI worked out? | Not recorded | `list_portfolio_kpis` | The formula is now returned; none is recorded here |
| 73 | Did Urban Loom skip a quarter? | Answered | `compare_portfolio_kpis` | Yes, September 2025 |
| 74 | Were any numbers restated? | Partly | `list_kpi_reports` | Only where someone wrote it down: CareFirst's March EBITDA, "Restated after audit". CapHive does not keep a KPI's earlier value |
| 75 | What did the company say about its numbers? | Answered | `list_kpi_reports` | Notes on the report and beside each figure. One is recorded: CareFirst, March |

### 3.7 Valuation and returns

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 76 | What's our IRR on Kirana? | Answered | `list_portfolio_holdings` | 45.51% in Fund I and 60.13% in Fund II, to 30 September 2026 |
| 77 | What multiple are we at on Kirana? | Answered | `list_portfolio_holdings` | 2.48 times in Fund I, 1.19 in Fund II |
| 78 | Rank all holdings by multiple. | Answered | `list_portfolio_holdings` | All 13 held positions in order |
| 79 | Which companies drive our gains? | Answered | `list_portfolio_holdings` | Kirana 52.48, Aster 17.14, CareFirst 13.78 |
| 80 | What happened to SkillSprout's valuation? | Answered | `list_valuations` | 153.52 per share down to 0 |
| 81 | Which valuations are more than six months old? | Answered | `compare_portfolio_holdings`, `companies_needing_attention` | Urban Loom (447 days) and Meridian (200 days, still at the price paid) |
| 82 | What revenue multiple is Kirana valued at? | Answered | `compare_value_with_trading` | 2.84 times the last twelve months' revenue, 2.38 a year before. It says that the revenue has no currency recorded |
| 83 | What percentage of Kirana do we own? | Not recorded | `get_cap_table` | The lookup exists; no cap table is recorded here |
| 84 | How did we do on SwiftRoute? | Answered | `list_portfolio_holdings` | 1.51 times, 23.79% IRR, 22.06 received |
| 85 | What dividends have we received? | Answered | `list_portfolio_cashflows` | None recorded |
| 86 | When did we buy into Kirana, and at what cost? | Answered | `list_portfolio_investments` | Three purchases, February 2024 to May 2026 |
| 87 | What's our exposure by sector? | Answered | `list_portfolio_holdings` | Retail 94.72, Healthcare 32.64, SaaS 31.47 |
| 88 | What have we invested in this year? | Answered | `list_portfolio_investments` | Eight purchases |
| 89 | What was the portfolio worth on 31 March? | Answered | `compare_portfolio_holdings` | Any past date, worked out from the purchases and sales |
| 90 | Did the value rise because of price or currency? | Answered | `compare_portfolio_holdings` | Price and currency shown apart, for each holding |
| 91 | What if Kirana exits at three times? | Answered | `compare_portfolio_holdings` | A what-if on the multiple. The stored scenarios are still not read |

### 3.8 Documents, people and follow-up

| No. | Question | Verdict | Lookup | What came back, or what is missing |
|---|---|---|---|---|
| 92 | What was our original thesis on Kirana? | Answered | `find_in_company_documents` | From the IC note: dense store network with delivery in under 30 minutes, private label from 8% to 15% of sales, stores paying back in under 24 months |
| 93 | Has it delivered against that thesis? | Answered | `find_in_company_documents`, then `compare_portfolio_kpis` | The thesis as above, set against the KPIs reported. A point with no KPI behind it, such as payback, can only be quoted |
| 94 | When did we last speak to them? | Partly | `get_portfolio_company_details` | Gives 21 December 2016 for every company, which looks like a default date |
| 95 | Any open tasks on Tandoor? | Answered | `list_tasks` | None; the open tasks are on other records |
| 96 | What came up at the last meeting? | Partly | Dig deeper only | Notes cannot be read while talking |
| 97 | I'm meeting Sahaay's founder. What should I ask? | Partly | `compare_portfolio_kpis` and others | The facts come back; how good the questions are is what the spoken test checks |
| 98 | How do they compare with listed peers? | Not recorded | – | No peer data is held |
| 99 | Give me a one-page KPI review. | Answered | `start_review` | Available as a review card; not started in this check |
| 100 | What changed in the portfolio this week? | Answered | `what_changed` | Now also investments, valuations and the KPI reports sent in |

## 4. What the gaps had in common, and what is left

| No. | Cause | Questions | What would fix it | Size |
|---|---|---|---|---|
| 1 | **Mistakes in the new comparison lookup** (written today) | 12, 30, 34, 71 | **Fixed.** Small money ratios are shown in full, and Jarvis is given the red and amber limits | Done |
| 2 | **Arithmetic not offered** | 10, 11, 12, 13, 14, 17, 20, 23, 32, 45, 61, 62, 64 | **Built.** The comparison lookup gives the change in amount, twelve-month, financial-year and year-to-date totals, yearly rates, growth a year, gross margin, and a portfolio total, average or median. 13 is limited by the history recorded | Done |
| 3 | **A company's returns are hidden** | 76, 84 | **Built.** Each holding carries its stored IRR and the IRR's date | Done |
| 4 | **KPI reports have no lookup** | 68, 69, 72, 74, 75 | **Built.** A new lookup of KPI reports: asked, submitted, reviewed, and the notes. Due dates and reminder drafts were added after (68). Still open: earlier values are not kept (74) | Done |
| 5 | **Filters missing** | 44, 46, 59, 70 | **Built.** Filter by sector and by red, amber or green; compare with the investment case; up to 25 KPIs for one company | Done |
| 6 | **Valuations were one company at a time, per share only** | 65, 81, 82, 90 | **Built.** `compare_portfolio_holdings` gives age, source and the price and currency split; `compare_value_with_trading` gives the revenue multiple and price against revenue | Done |
| 7 | **Documents cannot be read while talking** | 92, 93, 96 | **Built and switched on.** `find_in_company_documents` returns up to six short passages from one company's papers, for Jarvis, the assistants and MCP clients alike. Notes (96) are not covered | Done |
| 8 | **No past or what-if position** | 89, 91 | **Built** in `compare_portfolio_holdings`. Stored scenarios are still not read | Done |
| 9 | **No runway, ownership share or projection** | 18, 49, 63 | Needs agreed definitions first | Decision needed |
| 10 | **Weekly changes left out the portfolio** | 100 | **Built.** Investments, valuations and KPI reports sent in | Done |

Questions 15 (why a figure moved), 94 (a 2016 contact date that looks like demo data) and 97 (judgement) are not fixed by a tool alone.

**What is left:** agreed definitions for 9, and asking companies for reasons (15). Both were left out by decision. The design for 15 is [kept here](kpi_reasons_and_due_dates_design.md), with the due dates (68) that were built from it.

## 5. Security

| Point | How it should be handled |
|---|---|
| Access | Every new or changed lookup uses the same permission rules as its screen |
| Changing data | All of them only read |
| Documents (cause 7) | The most sensitive addition: the passages go to Gemini. Switched on by decision, Dec 21, 2026. Only one named company's papers, only documents the user may open, up to six passages of 600 characters, never a whole file. Investors are refused |

## FAQ

**Is this the same as the spoken test?** No. This asks "does the tool exist and return the right thing?" The spoken test asks "does Jarvis use it properly?"

**Do these results hold for other firms?** The tool gaps do. "Not recorded" depends on the firm: one that reports borrowings or churn as KPIs could ask questions 25 and 38.

**Does the Support Assistant have the same gaps?** Mostly, since it uses the same lookups. It gets the same document lookup, and could already read documents and notes.
