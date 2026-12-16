# Support Assistant: what each area adds, done and planned

The Support Assistant is the read-only chat a fund (GP) user opens from any page. This page lists, area by area, what it
can now explain and what the next four plans add. Each area gives the questions it answers, the lookups behind them,
one worked example, what CapHive does not store (so the assistant cannot explain it yet), and the engine problems found
along the way.

- **Done:** troubleshooting guides, allocation runs, capital calls, fund performance.
- **Planned, waiting for approval:** distributions, evergreen funds, portfolio.
- **Left out on purpose:** small pieces (journey steps, notes, tasks, events), fees and side letters, and an automated
  real-model test harness.

---

## 1. Key concepts

| Term | Meaning |
|---|---|
| **Lookup** | A tool the model calls to read CapHive data, for example `diagnose_capital_call`. Each one runs as the asking user, inside that user's permissions. |
| **Guide** | A markdown page the model loads before answering a kind of question (`skills/capital_calls.md`). It says which lookup answers which question, and how to word the answer. |
| **Read-only** | No lookup creates, approves, sends or changes anything. Asked to act, the assistant names the button and the page. |
| **Stored working** | What CapHive saved when it worked a figure out, for example how a remittance's amount was split (`allocation_breakdown`). The assistant explains from it, rather than working the figure out again. |
| **Gap** | Something not stored, so the assistant cannot prove how a figure was reached. Each gap is proposed as its own engine change, never folded into an assistant build. |
| **H / E / X** | Worked examples: H = happy path, E = edge case, X = not allowed. Each one is a test scenario, and the code names its ID. |
| **Dry run** | Running the screen's own checks (a journey, a preview) with nothing saved and nobody emailed. |

---

## 2. Where each area stands

```mermaid
flowchart LR
  subgraph Done
    T["Troubleshooting guides<br/>notices, documents, e-sign,<br/>imports, KYC, payments"]
    A["Allocation runs<br/>5 lookups"]
    C["Capital calls<br/>5 lookups · 67 examples"]
    F["Fund performance<br/>5 lookups · 70 examples built"]
  end
  subgraph Planned["Planned (waiting for approval)"]
    D["Distributions<br/>4 + 1 lookups · 62 examples"]
    E["Evergreen funds<br/>5 lookups · 54 examples"]
    P["Portfolio<br/>5 lookups · 56 examples"]
  end
  T --> A --> C --> D
  C --> E
  C --> P
  A --> F
```

| # | Area | Status | Lookups | Worked examples | Where |
|---|---|---|---|---|---|
| 1 | Troubleshooting guides | **Done** (`5d6d83deed`, 14/12/2026) | Existing list lookups + 7 guides | — | `support_assistant.md` |
| 2 | Allocation runs | **Done** (`5d6d83deed`, `2d4c5df736`, `ebb528d637`) | 5 | in the features | `support_assistant.md` §18 |
| 3 | Capital calls | **Done** (`7217b9b1fc`, 15/12/2026) | 5 | 67 | `support_assistant.md` §20 |
| 4 | Distributions | Planned | 4 now, 1 after an engine change | 62 | [plans/distributions.md](support_assistant_plans/distributions.md) |
| 5 | Evergreen funds | Planned | 5 | 54 | [plans/evergreen.md](support_assistant_plans/evergreen.md) |
| 6 | Portfolio | Planned | 5 | 56 | [plans/portfolio.md](support_assistant_plans/portfolio.md) |
| 7 | Fund performance | **Built** (tests 75/75; not yet committed) | 5 | 71 planned, 70 built (E32 skipped: an employee's scope is per fund, so one folio cannot be hidden from them) | `support_assistant.md` §22; [plans/fund_performance.md](support_assistant_plans/fund_performance.md) |

The recipe every area follows is in [support_assistant_new_area_playbook.md](support_assistant_new_area_playbook.md)
(`7998b5d32b`).

---

## 3. Done

### 3.1 Troubleshooting guides (the foundation)

**What changed**

- **Lookups load by topic.** Only the lookups that fit the page and the question are sent to the model. Sending all of
  them would be about 200 KB per request.
- **Seven guides** for the most common "why didn't this happen" questions:

| Guide | The user asks |
|---|---|
| `notices_not_sent` | "Why didn't Ravi get the capital call notice?" |
| `document_not_generated` | "Why is there no drawdown notice for this folio?" |
| `esign_stuck` | "Why is this document still waiting for signature?" |
| `import_failed` | "Why did my upload fail?" |
| `kyc_not_verified` | "Why is this KYC not verified?" |
| `payments_and_collected` | "Why does collected not match what was paid?" |
| `allocation_runs` | "Why is this figure wrong?" (§3.2) |

**Worked example**

- *Question:* "Why didn't Ravi Shah get the Drawdown 3 notice?"
- The model loads `notices_not_sent`, then calls `explain_notice_status` for Ravi's remittance.
- *Answer:* no contact at Ravi's investor is subscribed to call notifications. Give a Stakeholder User of the
  investor access, with the notification topic for calls. A CC address on the commitment does not count.

### 3.2 Allocation runs

**What the user can ask:** "Is this run right?", "Why is the management fee ₹2.4 crore?", "What changed since last
quarter?", "Why has this folio no carry entry?", "Why doesn't the feeder match the master?"

| Lookup | What it answers |
|---|---|
| `diagnose_allocation_run` | What is wrong or worth checking in a run, most important first. Used first for any run question. |
| `trace_allocation_figure` | One figure: in which period it jumped, the trail of inputs down to the one that moved, and the records behind it. With a folio, that folio's working. |
| `compare_allocation_runs` | This period against the one before, figure by figure, or by folio for one figure. |
| `why_no_allocation_entry` | The first reason a folio or the fund has no entry of a name, in the order the engine works. |
| `compare_feeder_with_master` | A feeder fund's figure against its folios in the master fund, and what makes the difference. |

**Worked example** (from §18 of `support_assistant.md`)

- *Question:* Golden Angels Fund I, December 2026: "My NAV estimate is ₹1 crore higher than CapHive's."
- The model calls `trace_allocation_figure` for NAV. The lookup:
  1. finds the period where NAV jumped;
  2. follows the trail to the input that brought most of the jump in;
  3. lists the records behind that input.
- *Answer:* the record, its amount, what is odd about it, and what to check.
- When the user gives their own figure, the lookup returns a verdict (same figure / check the record / a different
  basis / cannot tell), and the model uses that verdict rather than choosing its own.

**Fixed along the way** (`2d4c5df736`): wrong reasons and amounts in the first version, including 360/365 day counts
the wrong way round. Checked once against Gemini 3.8 Flash.

### 3.3 Capital calls

**What the user can ask, across the call's whole life**

| Stage | The user asks | Lookup |
|---|---|---|
| Before the call | "If we call 10% from First Close, who pays what?" | `preview_capital_call` |
| During | "What's left on Drawdown 3?", "Why can't I approve it?" | `diagnose_capital_call` |
| An amount | "Why is Ravi called ₹4,20,000?" | `explain_remittance_amount` |
| Someone missing | "Why isn't Priya in this call?" | `why_no_remittance` |
| Units | "Why has Ravi no units for this call?" | `why_no_units` |

**How each lookup works**

- **`preview_capital_call`:** builds the call without saving it and runs the New Capital Call form's own allocation on
  it. It returns who pays what, and warnings: investors with unverified KYC, investors nobody receives emails for, and
  no call template.
  - It asks the user's own permission to create a call.
  - It refuses an Upload basis, a percentage outside 0–100, and an amount of 0.
- **`diagnose_capital_call`:** a dry run of the call's step bar (or of the seeded steps, when the call has no journey),
  plus the warnings and the approval rules.
  - Findings come sorted: problems, then checks, then notes.
  - Each finding names who the step is waiting on (at most 5 names, then "N more").
- **`explain_remittance_amount`:** explains the amount from what was stored when the remittance was made, in one of four
  modes:

  | Mode | When |
  |---|---|
  | Breakdown | The full stored working exists |
  | Not adjusted | Nothing needed adjusting |
  | Uploaded | The amount came from an upload |
  | Stored only | An older call with no stored working: the remittance's own figures, and the answer says so |

  It also says what changed since (for example a commitment edited later) and how currency was converted.
- **`why_no_remittance`:** gives the first reason only, in this order:
  1. has a remittance after all
  2. excluded
  3. their close is not in the call
  4. zero commitment
  5. no remittances created yet
  6. not generated

  For an upload call: which upload rows failed, with their error text.
- **`why_no_units`:** lists the units that exist; otherwise the engine's own reasons (for example "No unit prices in
  call"), each with what to do.

**Worked example**

- *Given:* Drawdown 3 calls 10% from First Close, with "cover shortfall" on.
- *Question:* "Why is Ravi called ₹4,20,000 in Drawdown 3?"
- *Lookup:* `explain_remittance_amount` returns his share by commitment, then a line "Cut to what is left uncalled:
  −₹80,000".
- *Answer:* "Ravi Shah is called ₹4,20,000: his share was cut to what he had left uncalled."

**Tests:** 67 H/E/X examples, each a Cucumber scenario with a scripted model, in 3 feature files. All pass.

**Fixed along the way**

- Negative money printed as `₹-80,000.00`; it now reads `-₹80,000.00`.
- The preview counted investors whose share was 0.

**Engine gap found, not fixed:** an investable-capital call in a fund with a USD folio needs an INR→USD rate, even when
that folio is excluded.

---

## 4. Planned

Each plan follows the capital call shape:

- a "what's left / what's blocking" diagnosis;
- an "explain this amount" lookup;
- a "why is this investor or record missing" lookup;
- a preview where CapHive has one.

Each plan ends with 12 tasks sized for Sonnet agents, run one at a time in this checkout.

### 4.1 Distributions

**What the user will be able to ask:** "What's left on Distribution 2?", "Why does Ravi get ₹52,00,000?", "Why is
gross more than net?", "Why isn't Priya in it?", "How many units did Ravi redeem?"

| Lookup | What it answers |
|---|---|
| `diagnose_capital_distribution` | Where the distribution is, what is left, what blocks approval or payment |
| `explain_distribution_payment` | One investor's amount: share, income, FVR, each fee line (tax, expense…), net and gross, currency |
| `why_no_distribution_payment` | The first of eight reasons an investor has no payment (for example: joined after the distribution) |
| `why_no_units_redeemed` | Units redeemed by a payment, or why none. Its reasons need engine change G3 first. |
| `preview_capital_distribution` | *After engine change G2:* who would get what, before the distribution is made |

**Worked example**

- *Given:* "Distribution 2 — Nilgiri exit", Golden Angels Fund I: Income ₹1 crore and FVR ₹40 lakh, shared by
  commitment percentage. One fee line, "TDS" (Tax).
- *Question:* "Why does Ravi get ₹52,00,000?"
- *Answer:*

  | Line | Amount |
  |---|---|
  | Share | 40.00% |
  | Income | ₹40,00,000 |
  | FVR | ₹16,00,000 |
  | TDS | −₹4,00,000 |
  | **Net** | **₹52,00,000** |

  Gross is ₹56,00,000, because tax lowers net but not gross. Priya joined afterwards, so Ravi's share today would be
  30.77%; his payment does not change.

**Not stored**

| # | What | Why it matters |
|---|---|---|
| **G1** | How the share was worked out. Only the percentage is kept, rounded to 2 decimals. Not kept: the basis actually used (it silently falls back from investable capital to commitment percentage), or the totals it came from. | The assistant can show "40.00% of ₹1 crore" but cannot prove the exact share. |
| G2 | The share sum is written inside the job, so there is nothing to preview with | No preview until it is pulled out into a method |
| G3 | The reasons units were not redeemed can only be found by saving a unit | `why_no_units_redeemed` can show units, but not the engine's reasons |
| G4 | Errors while creating payments are emailed, not stored | "Not generated" cannot say why |

**Engine problems found**

- Editing a distribution's Income later does not re-share its payments. In the dev data, 31 of 265 generated
  distributions no longer match their payments.
- A missing unit price for one unit type saves a redemption of 0 units.
- Recompute Fees overwrites the fee history.

**Notes**

- "Waterfall" in CapHive means gross → net through the fee lines. Carry and hurdle questions go to the allocation-run
  guide.
- Notice questions go to the existing `explain_notice_status`.

### 4.2 Evergreen funds

**What the user will be able to ask:** "Why wasn't Sunita's redemption fully dealt?", "Why can't I confirm the 1 Jan
dealing day?", "How did Ravi get 8,000 units?", "Why did NAV per unit go up?", "If Anita subscribes ₹20 lakh today,
which day and price?"

| Lookup | What it answers |
|---|---|
| `diagnose_dealing_day` | The dealing day's steps, the dealing-day page's own pricing, and why Confirm is blocked (deadline or NAV) |
| `explain_dealing_order` | Why an order is not dealt, accepted or ready, or why it was rolled, cancelled or rejected |
| `explain_order_units` | The price and units, from what Confirm stored; or why there are no units yet |
| `explain_fund_nav` | The stored NAV lines, what moved since the previous NAV, and why it can't be approved or reopened |
| `preview_evergreen_order` | The order wizard's own preview, for an order not yet placed (needs create permission) |

**Worked example**

- *Given:* Golden Angels Evergreen Fund. On 1 Oct, Sunita asked to redeem 30,000 units at ₹1,200. The quarterly gate
  (5% of NAV) left ₹2.4 crore against ₹4.8 crore asked.
- *Question:* "Why did Sunita only get 15,000 units redeemed?"
- *Answer:* the gate filled every redemption 50%. She got 15,000 units (₹1,80,00,000), and the other 15,000 were carried
  to 1 Jan, keeping her place in the queue.

**Not stored**

| # | What | Why it matters |
|---|---|---|
| **G1** | How each order's gate was worked out (only the day's totals are kept) | With an investor-level gate on, the assistant cannot say which gate cut an order. |
| G2 | The exit load per lot (only the total is kept) | "100 units at 3%, 100 at 2%" cannot be shown afterwards |
| G3 | Why an order was rolled | The move is known; the reason is not |
| G5 | The inputs behind a NAV line | "Why is fair value ₹38.4 crore" stops at the line |

**Engine problems found**

- The order wizard's preview can name a dealing day that is already confirmed, while placing the order moves it to the
  next open day.
- With order journeys off, a KYC unverified after the order was placed does not hold the order back.

**Wiring fix included (task T7):** on evergreen order and NAV pages the assistant is not told which record the user is
looking at, and opens the funds topic instead of the evergreen one.

### 4.3 Portfolio

**What the user will be able to ask:** "Why is Acme valued at ₹2.63 crore?", "Why didn't the new valuation change it?",
"How many shares do we still hold?", "How was the gain on that sale worked out?", "Why is Acme's Q3 KPI report
missing?"

| Lookup | What it answers |
|---|---|
| `explain_holding_value` | A holding's value and unrealised gain: which price, which rate, on what date. Also a company across its instruments. |
| `why_valuation_not_used` | The first reason a valuation is not the price the fund uses (future-dated, a source the fund doesn't accept, an older date…) |
| `trace_holding_quantity` | How buys, sales and conversions add up to the shares held |
| `explain_sale_gain` | A sale's lots under FIFO or weighted average, and the realised gain |
| `check_kpi_reporting` | The Portfolio Company Agent's KPI, document and valuation checks, run again without saving |

Cap tables and company documents get no new lookup; the guide sends those questions to `get_cap_table` and
`list_documents`.

**Worked example**

- *Given:* Acme Robotics in Golden Angels Fund I. On 1 Dec a CCPS valuation of ₹2,000 was entered, dated 31/12/2026.
- *Question:* "Why didn't the new ₹2,000 valuation change Acme's value?"
- *Answer:* the valuation is dated 31/12/2026, after today, so the fund still uses the 30/09/2026 price of ₹1,800.
  Nothing will recompute the holding when 31 December arrives: open the investment and press Save on that day.

**Not stored**

| # | What | Why it matters |
|---|---|---|
| **G1** | The rate used for a holding's value, and the date the value was worked out for (the stored rate is the purchase-date one, used for cost) | The rate can only be shown as "implied" |
| G2 | A purchase's `valuation_id` is not reliably the valuation used | In the dev data, 19 of 464 held purchases point at a different valuation |
| G3 | Nothing recomputes when a future-dated price or a new rate becomes due | 35 future-dated valuations in the dev data; 4 holdings out of date |

**Engine problems found**

- `get_portfolio_company_snapshot` labels fund-currency values with the instrument's currency, and the
  `portfolio_investment` ontology says the same wrong thing.
- 3 holdings in the dev data have a stored quantity that doesn't match their transactions.
- The rate resolver can write a derived rate row while looking a rate up. The plan wraps those calls in a transaction
  that is always rolled back, so the lookups stay read-only. **Review this point closely.**

### 4.4 Fund performance

**What the user will be able to ask:** "Why is our IRR 25.6%?", "Which cash flows went into it?", "Why did TVPI drop
this quarter?", "Why is Ravi's IRR different from the fund's?", "Why is there no DPI?"

| Lookup | What it answers |
|---|---|
| `explain_fund_ratio` | Why IRR, TVPI, DPI, RVPI, MOIC or paid-in-to-committed is what it is: its parts and formula |
| `list_ratio_inputs` | The records behind **any** figure: an IRR's cash flows (and a table that proves the rate), the remittances in paid in, each holding's quantity × valuation × rate, an entry, a formula, an effect. They add back to the figure (`ties`), and what the rule left out is shown with the reason |
| `explain_ratio_change` | What moved a ratio between two dates. A multiple's change is split into one effect per input; an IRR's into time, new flows and end value. |
| `compare_folio_with_fund` | Why an LP's ratio differs from the fund's |
| `why_no_fund_ratio` | Why a ratio is missing or 0: the first reason only |

**Every number can be checked.** Each figure carries its arithmetic with the real numbers, the rule for which records count, and a reference that opens those records.

There is no lookup for NAV per unit. For a closed-ended fund it is an allocation figure (routed to
`trace_allocation_figure`); for an evergreen fund it is routed to `list_fund_navs`.

**Worked example**

- *Given:* Golden Angels Fund I at 31/12/2025:
  - calls of ₹1 crore on 15/01/2024 and ₹1 crore on 15/07/2024;
  - a distribution of ₹50 lakh on 30/06/2025;
  - holdings worth ₹2.2 crore and cash of ₹20 lakh.
- *Question:* "Why is our TVPI 1.45x and IRR 25.6%?"
- *Answer:*
  - DPI = ₹50L ÷ ₹2 Cr = 0.25x.
  - RVPI = ₹2.4 Cr ÷ ₹2 Cr = 1.2x.
  - TVPI = 0.25 + 1.2 = 1.45x.
  - IRR is the rate at which those four dated flows, plus the ₹2.4 crore end value, net to zero: 25.63%. The lookup
    lists each flow with its date.

**Not stored**

| # | What | Why it matters |
|---|---|---|
| **G1** | How a stored ratio was worked out: the job saves name and value only. The `fund_ratios.cash_flows` column has been unused since May 2024. | The lookups run the engine's own calculators again, and only explain a ratio when the result matches the stored value. Otherwise they say records changed since it was computed. |
| G2 | A failed ratio run leaves no trace | "Why no ratio" cannot name the failure |
| G3 | An IRR that cannot be worked out is stored as 0.0% | It reads the same as a real 0% |

**Engine problems found** (questions for you; see §5)

- IRR counts unverified payments, while TVPI counts only verified, collected money.
- An LP's DPI uses net payable, while the fund's DPI and every IRR use gross.
- Multiples in the tracking currency are not converted: Demo Fund's TVPI (EUR) equals its TVPI.
- An LP's value is read by fixed entry names: a fund that names its value entry "FMV" gets an LP RVPI of 0.
- Dev check: Growth Fund's stored TVPI of 6.63x now works out at 1.73x. Records were added after it was computed, so
  most of the "drop" is that, not the quarter.

---

## 5. Decisions waiting on you

### 5.1 Approve each plan

| Area | Can start without an engine change? | First tasks |
|---|---|---|
| Distributions | Yes, for 4 lookups. Units reasons need G3; the preview needs G2. | Autoload exclusion, investor finder, diagnosis |
| Evergreen | Yes (all 5) | Order finder, dealing-day diagnosis |
| Portfolio | Yes (all 5), with the always-rolled-back transaction around the rate resolver | Finder, holding value |
| Fund performance | Yes, using the "run again and match" approach until G1 | Ratio explainer, cash flows |

### 5.2 Engine changes proposed (each separate, each needs your approval)

| Area | Change | Size |
|---|---|---|
| Distributions | **G1** store the share working on each payment (like `allocation_breakdown`) | Medium; model change |
| Distributions | G2 pull the share sum into a method, for a preview | Small |
| Distributions | G3 pull the unit-skip reasons into a method that saves nothing | Small |
| Evergreen | **G1** store each order's gate working at Confirm | Small–medium |
| Evergreen | G2 / G3 store the exit load per lot, and why an order was rolled | Small |
| Portfolio | **G1** store the value's rate and date; G2 set `valuation_id` correctly | Medium; model change |
| Portfolio | G3 recompute holdings when a price or rate becomes due (job or button) | Medium |
| Fund performance | **G1** store each ratio's working (its flows and parts) | Medium |
| Fund performance | G3 store "not defined" instead of 0% for an IRR | Small |

### 5.3 Product questions the planners raised

- **Distributions:**
  - Should editing Income after payments exist re-share them, or be blocked?
  - Should a missing unit price skip the redemption, rather than save 0 units?
- **Evergreen:** should an order hold when its investor's KYC becomes unverified, with journeys off?
- **Portfolio:** which action should the assistant name for an out-of-date value? Should the agent's valuation check
  count a purchase's cost price?
- **Fund performance:**
  - Are the paid-in and gross/net differences between IRR, TVPI and LP DPI intended?
  - Should tracking-currency multiples be converted?

---

## 6. Suggested order

```mermaid
flowchart LR
  D["1 · Distributions<br/>mirror of calls,<br/>most code to reuse"] --> F["2 · Fund performance<br/>most-asked LP question"]
  F --> P["3 · Portfolio"]
  P --> E["4 · Evergreen<br/>only evergreen firms"]
```

- **Distributions first:**
  - it is the capital call build's mirror, so the finder, the formatting and the diagnosis shape carry straight over;
  - it closes the money loop (call → collect → distribute).
- **Fund performance next:** "why is our IRR X" is the question LPs and GPs ask most. Its engine questions (§5.3) are
  worth settling before the lookups word an answer.
- **Portfolio third:** it has the most engine gaps, so the "implied" and "out of date" wording carries more of the
  answers.
- **Evergreen last:** only firms with evergreen funds see it.

Each area: plan approved → Sonnet builds task by task → H/E/X scenarios pass → an Opus review → asked of a real model on
the dev server → docs and release note.
