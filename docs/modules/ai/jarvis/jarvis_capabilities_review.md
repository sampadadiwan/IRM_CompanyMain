# Jarvis capabilities review: FM, CFO and Ops (Dec 20, 2026)

Written in reply to `jarvis_capabilities_note.md` §4. I read the code only; I ran no tests and made no lookups. The test for each item
is the note's question: **would this person act on the answer without checking it, and come back tomorrow?**

Marks: ✅ answered well · ⚠️ answered, but there is a risk · ❌ not possible today.

---

## 0. Headline

- The Dec 19 "totals in cents" problem **is fixed**: sums now come back in major units with a formatted figure
  (`FundAssistantDataManager#money_total`, commit `d060a25549`). The note's "not re-checked" line can go.
- I found one **new wrong-answer risk that matters more than any missing feature**: list lookups stop at **500 rows without
  saying so**, and Jarvis then counts and totals *the rows it got* and reads that out as the answer (§2.1).
- Jarvis is strong on single records, portfolio positions, KPIs with units and allocation-run diagnosis. It is weakest for **Ops**,
  because the tools an Ops head lives in (approvals, side letter obligations, documents, notices, bounced emails, KPI report
  submissions) are deliberately not in Jarvis's tool list (`app/packs/ai/jarvis/config/jarvis_tools.yml`).

---

## 1. Ten questions each

### Fund manager (FM)

| # | Question | Mark | Why, from the code |
|---|---|---|---|
| 1 | "What do we hold in Fund I, at cost and FMV, and the MOIC per company?" | ✅ | `list_portfolio_holdings` (positions table). Note: holdings rows carry money as plain numbers, so Jarvis gets no `_spoken` words for them and must say "on screen" unless it asks for an aggregate (`jarvis_tool_runner.rb#with_spoken_fields` only voices strings with a currency sign) |
| 2 | "Which companies are written off / exited?" | ✅ | `written_off`, `exited`, `converted`, `held` scopes on holdings |
| 3 | "Revenue of our portfolio, this quarter against last" | ✅ | KPI rows carry unit, denomination, currency and standard name; compare review kind `kpi_comparison` |
| 4 | "Which companies are red on their KPIs?" | ⚠️ | `rag_status` is returned but not filterable (JSON column); Jarvis must read all rows, and past 500 rows the list is cut silently (§2.1) |
| 5 | "Which companies have not sent this quarter's KPIs?" | ❌ | KPI report status / `submitted_at` is in no Jarvis tool; the Portfolio Company Agent has it |
| 6 | "What is the latest valuation of X and who did it?" | ✅ | `list_valuations`, currency from the instrument |
| 7 | "How is Fund I doing / prepare me for the IC" | ✅ | `start_review kind: fund` and `build_deck`; figures are checked (`jarvis_review_verifier.rb`) |
| 8 | "Where are we on the pipeline?" | ⚠️ | `list_deals` is there; deal activities and deal investors are not in `jarvis_tools.yml` |
| 9 | "How much dry powder do we have, and what is reserved for follow-ons?" | ⚠️ | `uncalled` is exact on `list_funds`; there is no reserves concept anywhere |
| 10 | "What happens to returns if company X exits at 3x?" | ❌ | Portfolio scenarios are not exposed (CFO review §2, still open) |

### CFO

| # | Question | Mark | Why |
|---|---|---|---|
| 1 | Committed, called, collected, distributed, uncalled for Fund I | ✅ | `get_fund_details`, `list_funds` (sums split by fund currency, `CURRENCY_GROUPING`) |
| 2 | TVPI / DPI / IRR, latest | ✅ | `list_fund_ratios` |
| 3 | "How much is outstanding on Call 4, and from whom?" | ⚠️ | No `outstanding` aggregate: the ontology tells the model to "fetch rows and sum, or subtract total_collected from total_called" (`capital_remittance.yml` measures) — which breaks Jarvis's own rule "never compute an amount", and the row route is cut at 500 rows (§2.1). Also `status` reads Pending until verified (caveat exists; easy to miss) |
| 4 | "Total called across all funds" | ⚠️ | Commitment and remittance sums are `currency_unresolved` (not in `CURRENCY_GROUPING`); a total across an INR fund and the USD feeder is one meaningless number unless the model obeys the caveat |
| 5 | Fees charged this year | ⚠️ | Only fees billed on calls (`fees_billed`); the ledger is not on Jarvis; Jarvis must say which source |
| 6 | NAV now and the bridge from last quarter | ⚠️ / ❌ | NAV list yes; bridge no |
| 7 | Carry accrued, hurdle position | ❌ | Not stored |
| 8 | Cash and liquidity | ❌ | No cash entity |
| 9 | FX exposure of the feeder | ⚠️ | Rates are there; the arithmetic is the model's, which it is told not to do |
| 10 | "LPs above 10% of the fund" | ⚠️ | Works if the model sorts by `percentage`; better now that `fund_id` filters exist on investors |

### Operations head (Ops)

| # | Question | Mark | Why |
|---|---|---|---|
| 1 | "What is waiting for my approval?" | ❌ on Jarvis | `approval.yml` exists for MCP, but `list_approvals` is **not in `jarvis_tools.yml`**. The CFO review marked this ✅, which is true for `/mcp`, not for Jarvis |
| 2 | "Which side letter obligations are due this month?" | ❌ on Jarvis | `side_letter_obligation.yml` exists; not in the Jarvis list. Only side letters themselves are |
| 3 | "Deadlines this month" | ✅ | `list_fund_deadlines` (and the Dec 20 fund filter) |
| 4 | "Who hasn't paid Call 7? Remind them" | ✅ / ⚠️ | Remittances plus `draft_capital_call_reminders`, approved by passkey. Risk: `unpaid` vs `unverified` (§2.4) |
| 5 | "Whose KYC is expired / missing CKYC or KRA?" | ✅ | `list_investor_kycs` with the new status filters; `draft_kyc_reminders` |
| 6 | "Why did investor X not get the notice?" | ✅ | Deep checklist `notice_not_received` (`jarvis_playbooks.yml`) |
| 7 | "Which notices bounced this week?" | ⚠️ | Only inside the deep checklist; `email_bounce_event` is not a quick lookup |
| 8 | "Which imports failed today?" | ❌ | `import_upload.yml` exists; not in the Jarvis list |
| 9 | "What documents are still to be signed / generated for Call 7?" | ❌ | Documents and notifications left out on purpose (`jarvis_tools.yml` header) |
| 10 | "Brief me" | ✅ | `read_briefing`; four event kinds (`JarvisBriefingKinds::ALL`: call overdue, KYC expired, large payment, documents added) |

---

## 2. Where a confident answer could be wrong

### 2.1 The silent 500-row cut (confirmed, high)

`McpListToolSupport#list_response` returns `results.limit(limit || 500)` and nothing that says more rows exist. Jarvis then builds
`summary.row_count` and `summary.totals` from the rows it received (`JarvisToolRunner#for_model_of`, `#spoken_totals`), and the
instruction tells the model to read amounts "from the summary totals". So "how many remittances are unpaid across all funds" with
612 matches is answered as **500**, and their amount as the total of 500 rows — said with full confidence and drawn on a table that
looks complete. The same happens, smaller, whenever the model passes its own `limit` (say 10) and then quotes the total.
Only tools with `require_one_of` refuse unfiltered calls; that guards the table size, not the answer.

**Fix (1 day):** fetch `limit + 1`; when there are more, return `truncated: true` and the true `count` (one `COUNT(*)`), make
`spoken_totals` refuse to total a truncated list, and tell the model to use `aggregate` for totals and counts.

### 2.2 Totals across currencies (open, medium)

Commitments, remittances, distribution payments and fund units sum with `currency_unresolved: true`. The guard is a caveat the model
must read. Since `fund_id` is joinable, the server could group these by `funds.currency` exactly like `CapitalCall`
(`CURRENCY_GROUPING`). The open product question (folio vs fund currency) does not stop splitting by fund currency, which is never
worse than one mixed number.

### 2.3 "Outstanding" told to be computed (confirmed, medium)

`capital_remittance.yml` tells the model to subtract or sum rows itself, against Jarvis's "never compute" rule. Add an
`outstanding` derived money field (`DERIVED_MONEY_FIELDS`, as `uncalled` was done) for one server-side figure.

### 2.4 Paid vs verified (open, medium)

A remittance reads Pending until verified, so "who hasn't paid" via `unpaid` can name investors whose money arrived. The reminder
draft path should exclude rows with `collected_amount >= call_amount` whatever the status, or say "money received, not verified".

### 2.5 New Dec 20 filters (reviewed, low)

`McpModelFilters` is careful: belongs_to links only (no row doubling in totals), enum-as-number refused, `_cents` hidden, what a
target's ontology hides stays hidden, custom-field registration under a lock. Remaining risks:
- **Personal data by name only.** `BLOCKED` is a name pattern; a custom field called `res_addr` or `guardian_name` passes. Make
  custom fields opt-in for AI, or check the field type (e.g. no free-text custom fields), rather than name-match.
- **Filter-only.** A user can filter by `investor_category` but not total by it (except the one hand-mapped `investor_category`
  group_by). The model may try and get an "Unknown group_by" refusal — acceptable, it fails loudly.
- The validation error now lists every model filter; on wide models that is a long message the model must read on every retry.

### 2.6 Spoken against screen (mostly closed)

Rules "the table must be the answer" and "say done only when the tool said so" exist, and screen tools are recorded. Holdings
money has no `_spoken` form (plain numbers), so Jarvis can only say "on screen" for cost/FMV per row — safe, but feels evasive to an FM.
Return holdings money as currency strings like the other tools.

### 2.7 "This page" through the fund

Rule 6 (`jarvis_page_scope.rb`) limits investors / KYCs / companies by **name list** (`investor_name_in`). Now that these lists
filter by `fund_id` (Dec 20), the scope should use that instead: shorter queries and no reliance on names being unique.

---

## 3. What is missing that would matter most

- **Ops tools on Jarvis:** approvals waiting on me, side letter obligations due, imports failed, bounced emails, KPI reports not
  submitted. All exist as MCP ontologies already; adding them is mostly a line in `jarvis_tools.yml` plus page-scope checks.
- **Proactive:** the brief has four kinds. Add: deadlines in the next 7 days, obligations due, approvals pending on me, KPI reports
  overdue, RAG turned red.
- **Cross-record checks:** "calls where collected ≠ sum of payments", "commitments with no KYC verified", "distributions to
  investors with expired KYC". These are the checks an Ops head runs before a close or a distribution.
- **Follow-ups:** "remind me on Friday if Call 7 is still unpaid" — a stored question re-run by the briefing sweep.
- **Exports:** "send me this table as Excel" — the table rows are already stored per call_ref (`store_rows`).
- **Actions with approval (Outbox pattern):** KPI-submission reminders to portfolio companies, side-letter-obligation reminders,
  marking a remittance verified is *not* a good candidate (money control; keep it on screen).

---

## 4. Top 10 improvements, ranked

### A. Today's data supports these

| # | Improvement | Helps | They would say / see | Days | Data | Risk |
|---|---|---|---|---|---|---|
| 1 | Truncation flag and true counts; no totals on cut lists (§2.1) | All | "612 unpaid — showing the first 500; total from the server: ₹42 crore" | 1 | none new | Low; fixes a wrong-number risk |
| 2 | Split commitment/remittance/payment sums by fund currency (§2.2) | CFO | "₹310 crore in INR funds and $12 million in the feeder" | 1–2 | `funds.currency` | Low |
| 3 | `outstanding` server figure; paid-but-unverified shown apart (§2.3, 2.4) | CFO, Ops | "₹4.2 crore outstanding; 3 paid but not yet verified" | 1–2 | existing columns | Low |
| 4 | Ops tools on Jarvis: approvals, side-letter obligations, import uploads, bounces | Ops | "Two approvals wait on you; one obligation is due Friday" | 2–3 | existing ontologies | Medium: each needs page-scope and a business test |
| 5 | KPI submission status on Jarvis (portco agent data) | FM | "Four companies have not sent Q3 numbers" | 2 | `kpi_reports.status` | Low |
| 6 | Brief me: deadlines, obligations, approvals, KPI overdue, red RAG | FM, Ops | the morning card covers the week ahead | 3 | existing | Medium: noise; keep per-firm switches |
| 7 | Cross-record checks as one "pre-close check" review | Ops | "Before Call 7: 2 investors with expired KYC, 1 bounced email" | 4–5 | existing | Medium: false alarms must be explained |
| 8 | Export a shown table to Excel | All | "Download" on the table | 1 | stored rows | Low |
| 9 | Holdings money as currency strings with spoken words; scope-through by `fund_id` | FM | Jarvis says the FMV instead of "on screen" | 1 | existing | Low |

### B. Needs new data or product decisions

| # | Improvement | Helps | Days | Data needed | Risk |
|---|---|---|---|---|---|
| 10 | NAV bridge, then carry/waterfall state, then cash | CFO, FM | 10+ each | period statement; waterfall state; a bank/cash entity | High: a wrong carry figure is worse than none; build as reviews with checked figures, not free answers |

Also worth noting (not ranked): reserves for follow-ons and exit scenarios (FM) both need new data.

---

## 5. Dec 19 CFO review: fixed or open

| Item | Status |
|---|---|
| Totals in cents | **Fixed** (`money_total`, major units + display) |
| Spoken money (B2) | Fixed: `_spoken` fields and house-rule styles (`JarvisSpokenMoney`) |
| Positions, cashflows, conversions, FX, KPI units | Fixed (built Dec 19) |
| Page scope through the fund (B6) | Fixed (rule 6); improve per §2.7 |
| Claims without doing (B4), refusal text (B5), wrong keys (B7), table ≠ speech (B8) | Addressed in the instruction and runner (`jarvis_instruction.md.erb`, `refuse_arguments`, screen actions recorded) |
| Approvals waiting on me | Marked ✅ there; **not on Jarvis** |
| Currency-unresolved sums on commitments / remittances | **Open** (§2.2) |
| Cash, carry, NAV bridge, single fees figure | Open, need data |
| Voice tail (B1), resolver (B3) | Not checked in this review |
