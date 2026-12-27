# Debt fund gap analysis

**Date:** 26/12/2026 · **Status:** review only, nothing built · **Starting point:** no debt funds in prod or dev
**Scope:** closed-ended debt funds only (decided 26/12/2026). Open-ended credit funds are out of scope.

**How it was checked:** by reading the code. No debt fund was run through the app, so confirm each finding with a
test before fixing it. The regulatory points come from a short web search and need a compliance adviser's check.

---

## 1. The answer

**New to debt funds?** Read section 2 first, then the example in section 3.

**CapHive can't run a debt fund properly today.**

| Side of the fund | Verdict |
|---|---|
| Investor side: commitments, calls, distributions, LP allocation, units | Mostly carries over |
| Asset side: loans, interest, repayments, credit risk | Mostly missing |

- Every holding is valued as **quantity × price**. That suits shares, whose value changes when someone enters a price.
- A loan earns interest **every day with no event**. CapHive has no rate, maturity, schedule or accrual to work it out from.
- With no debt funds live, there is no data to migrate. Five existing problems (section 5) also affect equity funds
  that receive dividends.

```mermaid
flowchart LR
    subgraph works["Mostly works"]
        LP[LP commitments] --> Calls[Capital calls]
        Dist[Distributions] --> LPs[LP statements]
    end
    subgraph partial["Works, but not for loans"]
        Hold[Holdings: quantity x price] --> NAV[Fund value and LP statements]
        Hold --> Ledger[Fund ledger]
        Hold --> Ratios[IRR and MOIC]
    end
    subgraph missing["Missing"]
        Terms[Loan terms] --> Sched[Payment schedule]
        Sched --> Accr[Daily accrual]
        Sched --> Rec[Receipts vs dues]
        Rec --> Status[Overdue and credit status]
    end
    Calls --> Hold
    Accr -.no link.-> NAV
    Accr -.no link.-> Ledger
    Rec -.no link.-> Dist
```

---

## 2. Debt funds explained

New to debt funds? Read this section first. It assumes you know equity funds, and nothing about lending.

### 2.1 The basic idea

**An equity fund buys part of a company. A debt fund lends money to it.**

| | Equity fund | Debt fund |
|---|---|---|
| What it holds | Shares | Loans, often issued as NCDs (debentures) |
| How it earns | Sells the shares for more, usually years later | Interest along the way, then the loan is repaid |
| Best case | No limit: 10x is possible | Capped: all interest and principal, on time |
| Worst case | Loses everything | Loses some or all of the loan |
| Paid when a company fails | Last | Before shareholders |
| Main question | "How big can this get?" | "Will they pay us back?" |
| Daily work | Few events | Constant: dues, receipts, overdue loans, borrower checks |

### 2.2 How a debt fund makes money

```mermaid
flowchart LR
    LP[Investors] -->|1. capital| F[Debt fund]
    F -->|2. loan| B[Borrower]
    B -->|3. interest, every quarter| F
    B -->|4. principal, at the end| F
    F -->|5. income and capital, less fees| LP
```

A ₹100 cr fund, fully lent at 14%, in one year:

| | ₹ cr |
|---|---|
| Interest earned | 14.0 |
| Management fee and costs (2% assumed) | −2.0 |
| **Left for investors** | **12.0** |

**Now one ₹10 cr loan fails and only ₹4 cr comes back.** The ₹6 cr loss wipes out half of that year's income. It takes a
full year of interest on ₹43 cr of good loans to earn it back.

That is the heart of lending: **the gain on a good loan is small and capped, while the loss on a bad one is large.** So a
debt fund watches missed payments closely, and the software must too.

### 2.3 The life of a loan

| Step | What happens | What the fund must track |
|---|---|---|
| 1. Agree terms | Amount, rate, dates, security, promises | The terms |
| 2. Pay out (draw) | Money goes to the borrower, at once or in stages (tranches) | Principal; any amount promised but undrawn |
| 3. Earn | Interest builds up every day | Accrued interest |
| 4. Collect | Borrower pays on set dates | Due, received, late |
| 5. Check | Borrower sends accounts; promises are tested | Covenants |
| 6. Value | Fund estimates what the loan is worth today | Fair value |
| 7. End | Repaid, repaid early, renegotiated or defaulted | Principal returned, or loss |

### 2.4 Interest

**Earned, due and received are three different things.** This is the most important idea in the document.

| Word | Meaning | ₹10 cr at 14%, paid quarterly |
|---|---|---|
| **Accrued** | Earned so far, not yet payable | Halfway through the quarter: about ₹17.5 lakh |
| **Due** | Payable now, on the coupon date | Quarter end: ₹35 lakh |
| **Received** | Money in the bank | Perhaps ₹35 lakh on time, ₹20 lakh, or nothing |

*Like rent: by the 15th you owe half a month, on the 1st it falls due, and it's received when the tenant actually pays.*

**Why accrue at all?** If interest counted only when cash arrived, the fund would seem to earn nothing for most of the
quarter, then a full quarter's income in one day.

**Cash or PIK.** PIK ("payment in kind") interest is added to the loan instead of being paid. The borrower keeps its cash
now and owes more later. On ₹10 cr at 14% for three years, compounded yearly:

| | Year 1 | Year 2 | Year 3 | Total received |
|---|---|---|---|---|
| All cash | 1.40 | 1.40 | 1.40 + 10.00 | **₹14.20 cr** |
| All PIK | 0 (owes 11.40) | 0 (owes 13.00) | 14.82 | **₹14.82 cr** |

PIK pays more in total, but nothing until the end. The fund reports income it hasn't received, so a high PIK share is a warning.

**Fixed or floating.** A fixed rate never moves. A floating rate is a public benchmark plus a **spread**:

| Benchmark | Spread | Rate charged |
|---|---|---|
| 7% | 5% | 12% |
| Rises to 8% | 5% | 13% |
| Falls to 4%, with a 6% **floor** | 5% | 11% (the floor is used, not 4%) |

**Discount and fees.** Lending ₹9.8 cr and being owed ₹10 cr earns an extra ₹0.2 cr. It's really interest, so it's
spread over the loan's life, not booked as a gain at the end.

**Day count.** Is a quarter "a quarter of a year", or "91 days out of 365"? On ₹10 cr at 14% that's ₹35.00 lakh or ₹34.90
lakh. Small, but it must match the borrower's figure, so every loan states its method.

**TDS.** The borrower may pay part of the interest straight to the tax office. The fund earns ₹35 lakh, banks ₹31.5 lakh (10%
assumed), and holds a ₹3.5 lakh tax credit. That isn't a short payment.

### 2.5 Getting the principal back

A ₹9 cr loan at 14% over three years, with yearly payments:

| Shape | Year 1 | Year 2 | Year 3 | Total interest |
|---|---|---|---|---|
| **Bullet**: all principal at the end | 1.26 | 1.26 | 1.26 + 9.00 | ₹3.78 cr |
| **Amortising**: principal in parts | 3.00 + 1.26 | 3.00 + 0.84 | 3.00 + 0.42 | ₹2.52 cr |

- **Bullet** earns more, but everything depends on one final payment.
- **Amortising** lowers the risk every year, but the returned money must be lent again or paid to investors.
- **Moratorium:** an opening period with no payments, common while a project is being built. The terms must say whether
  interest in that period is added to the loan or waived.
- **Prepayment:** the borrower repays early. Good for safety, bad for income, so there's often a fee.

### 2.6 What a loan is worth

A share's value is a judgement about the future. A loan's value is **its future payments, discounted at the return
investors want today**.

One year left on ₹10 cr at 14%, so ₹11.4 cr is still to come:

| Investors now want | Working | Value today |
|---|---|---|
| 14% | 11.4 ÷ 1.14 | ₹10.00 cr |
| 16%, because the borrower looks riskier | 11.4 ÷ 1.16 | ₹9.83 cr |
| 12%, because rates have fallen | 11.4 ÷ 1.12 | ₹10.18 cr |

- **Required return up, value down**, and the other way round.
- **Yield to maturity** is the same sum in reverse: buy at ₹9.83 cr, hold to the end, earn 16%.
- **Clean value** leaves out accrued interest; **dirty value** includes it.
- If the borrower pays in full, the value drifts back to ₹10 cr by the end, whatever happened in between.

### 2.7 How lenders protect themselves

**Seniority: who is paid first.** A company fails and its assets sell for ₹12 cr:

| Order | Owed | Gets | Recovered |
|---|---|---|---|
| 1. Senior lender | ₹8 cr | ₹8 cr | 100% |
| 2. Junior lender | ₹5 cr | ₹4 cr | 80% |
| 3. Shareholders | – | ₹0 | – |

Junior lenders charge more because they stand further back.

**Security (collateral).** Assets the lender can sell if it isn't paid, like the house behind a home loan. ₹15 cr of
property behind a ₹10 cr loan is **1.5x security cover**: the property could lose a third of its value before the loan
is exposed.

**Covenants.** Promises tested regularly, as an early warning **before** a payment is missed.

| | Last year | This year |
|---|---|---|
| Borrower's debt | ₹40 cr | ₹40 cr |
| Yearly operating profit (EBITDA) | ₹10 cr | ₹8 cr |
| Debt ÷ EBITDA, limit 4x | 4x: passes | **5x: breach** |

No payment has been missed, but the lender can now act: accept it (**waive**), charge more, ask for security, or give time to
fix it (**cure**).

### 2.8 When a loan goes wrong

| Stage | Meaning | Loan of ₹4 cr at 18% |
|---|---|---|
| **Overdue** | A payment was missed; days late are counted | ₹18 lakh due, nothing received |
| **Default** | The agreement is broken, often once a set number of days has passed | 90 days late |
| **Non-accrual** | The fund stops counting interest it doesn't expect | Stops booking ₹72 lakh a year of income that may never come |
| **Impairment** | The loan is marked down to what's likely to come back | ₹4 cr → ₹1.6 cr |
| **Restructuring** | New terms, e.g. longer or cheaper | An alternative to selling the security |
| **Recovery** | What is finally collected | ₹1.6 cr = 40% |
| **Write-off** | The rest is accepted as lost | ₹2.4 cr |

**Why "loans at risk" counts the whole loan:** if ₹18 lakh is late on a ₹4 cr loan, the worry isn't ₹18 lakh. It's the
₹4 cr behind it.

### 2.9 Types of debt fund

| Type | Lends to | Extra needs |
|---|---|---|
| **Performing credit / direct lending** | Established companies, for steady interest | Covenants, schedules |
| **Venture debt** | Venture-backed startups | Usually amortising; often share warrants as well |
| **Mezzanine** | Companies that already have senior loans | Junior rank, PIK, share upside |
| **Real estate credit** | Developers | Staged draws, moratorium, property security |
| **Distressed / special situations** | Troubled companies; often buys loans cheaply | Recovery tracking, large discounts |

Many real deals mix these, which is why section 9 describes instruments as combinations of blocks.

### 2.10 The fund's own life (closed-ended)

| Phase | Investors | Loans |
|---|---|---|
| Raise | Commit capital | – |
| Invest | Capital is called as loans are found | Lending; interest starts early |
| Earn | Regular income, often quarterly | Collecting, monitoring |
| Wind down | Principal is returned as loans mature | Repayments, recoveries |

- **Income arrives from early on**, unlike equity funds, where little comes back for years.
- **Income and returned principal must be kept apart.** They're taxed differently, and returned principal isn't profit.
- **Recycling:** some funds may lend repaid principal again instead of returning it. The fund's documents decide.
- **Fund borrowing:** a fund may borrow briefly to close a loan before investors' money arrives. Rules limit this (section 10).

### 2.11 Quick reference

| Term | Meaning |
|---|---|
| **NCD** | Non-convertible debenture: a loan issued as a security, common in Indian debt funds |
| **Principal / face value** | The amount lent and to be repaid / the same amount per unit |
| **Spread** | The part of a floating rate added to the benchmark |
| **Tranche / draw** | One stage of a loan paid out in parts |
| **Seniority** | The order in which lenders are repaid |
| **EBITDA** | Yearly operating profit before interest, tax, depreciation and amortisation |
| **Coupon** | The interest payment due on a set date |
| **Accrued interest** | Interest earned since the last coupon but not yet paid |
| **Clean / dirty value** | Value without / with accrued interest |
| **Day count** | The rule for turning a yearly rate into days, e.g. actual days ÷ 365. On that rule a 91-day quarter pays ₹34.90 lakh, not ₹35 lakh, so each loan must state its method |
| **Bullet / amortising** | Principal repaid all at maturity / in instalments |
| **Moratorium** | An opening period when some or all payments aren't due |
| **PIK** | Payment in kind: interest added to principal instead of paid in cash |
| **Discount (OID)** | Lending 98 and being repaid 100; the 2 is income earned over the term |
| **Covenant** | A promise by the borrower that is tested, e.g. debt ≤ 4x EBITDA |
| **Non-accrual** | Interest is no longer recognised because it probably won't be paid |
| **TDS** | Tax deducted at source: the borrower pays part of the coupon to the government |
| **Holding** | `AggregatePortfolioInvestment`: one fund's position in one instrument |
| **Portfolio income** | `PortfolioCashflow`: a dated cash amount with a free-text tag, e.g. "Actual" |

---

## 3. One loan, end to end

**The loan:** ₹10 cr NCD, 14% fixed, ₹35 lakh coupon each quarter (equal instalments), 10,00,000 units of ₹100, valued at par.

| Moment | Working | CapHive shows | Should show |
|---|---|---|---|
| Day 45, before the first coupon | ₹35 lakh × 45 ÷ 91 days | Value ₹10.00 cr | ₹10.00 cr + **₹17,30,769** accrued |
| After 3 coupons | 3 × ₹35 lakh = ₹1.05 cr; (10 + 1.05) ÷ 10 | MOIC **1.00x** | MOIC **1.105x** |
| Coupon received net of TDS (10% assumed) | 35 lakh − 3.5 lakh | One amount | Gross ₹35 lakh, TDS ₹3.5 lakh, bank ₹31.5 lakh |
| Coupon capitalised (PIK) | Principal 10 cr + 35 lakh | Entered as a purchase: ledger shows ₹35 lakh leaving the bank | Principal ₹10.35 cr, income ₹35 lakh, **no cash movement** |
| Bought at 98, redeemed at 100 | 2 × 10,00,000 units = ₹20 lakh | Realised gain at redemption | Income spread over the term |
| Coupon missed | Due date passes | Nothing happens | Overdue by N days, alert, credit status review |

---

## 4. What already works

| Area | Why it carries over | Limit |
|---|---|---|
| Commitments, calls, payments | Not tied to asset type | None specific to debt |
| Portfolio IRR | Includes "Actual" portfolio income | Dated cash only, no accrued interest |
| Principal repayment | Can be entered as a part-sale at par | Not matched to a schedule |
| LP allocation | Formula-driven, so it can carry interest | No interest records to read; default company figures leave income out |
| RVPI, TVPI and net IRR | Fair value + typed "Cash In Hand" and "Net Current Assets" entries | Accrued interest counts only if typed in (gap C7) |
| Fund ledger | Accounts for interest income, interest receivable and TDS receivable are in the starter chart | Nothing posts to them automatically |
| Compliance | Can group cost by investee, so single-borrower limits work | Can't read instruments, income or borrowings |
| KPI red/green rules | A base for financial covenants | Per company, with no waiver or cure |

---

## 5. Existing problems debt would expose

File paths are under `app/packs/`.

| # | Problem | Example | Where |
|---|---|---|---|
| **P1** | MOIC leaves out income at fund, company and holding level, while portfolio IRR includes it | The NCD shows 1.00x beside an IRR that counts its coupons | `funds/funds/models/concerns/fund_ratio_calcs.rb:201`, `funds/funds/services/fund_portfolio_calcs.rb:300`, `:335`, `:412` |
| **P2** | Past-date income counts every tag; the stored figure counts only "Actual" | ₹35 lakh Actual + ₹35 lakh Expected gives ₹70 lakh as of a date, ₹35 lakh on the holding | `funds/portfolios/models/aggregate_portfolio_investment.rb:174` |
| **P3** | The multi-company stats cards count every tag, and convert from the instrument's currency although the amount is held in the fund's | A USD loan in an INR fund has its INR coupon converted as if it were USD | `funds/portfolios/views/aggregate_portfolio_investments/_stats_for_multiple_portfolio_companies.html.erb:97`; currency set in `portfolio_cashflow.rb:17` |
| **P4** | The ledger doesn't post portfolio income; it warns you to enter it by hand | Three coupons need three manual entries | `funds/financial_statements/services/ledger/fund_ledger_warnings.rb:84` |
| **P5** | A purchase saves a "cost" price, and the latest price wins, so a new tranche re-marks the whole holding | Marked at 102. Buy 1,00,000 more units at 98: all 11,00,000 are valued at 98 = ₹10.78 cr, not ₹11.22 cr | `funds/portfolios/services/portfolio_investment_create.rb:87`, `core/valuations/services/price_resolver.rb:52` |

**Out of scope, noted for later:** derivative values never reach the open-ended NAV, though a comment says they do
(`funds/derivatives/models/derivative_contract.rb:75`).

**P1 is a decision, not a plain bug.** The holdings assistant documents "Income is not in it"
(`ai/assistants/services/portfolio_assistant_data_manager.rb:507`). Changing it would move published figures for
equity funds with dividends. The safer choice is a separate "MOIC including income".

---

## 6. Gaps

### Critical: the fund can't be run without these

| # | Gap | Today | Needed |
|---|---|---|---|
| **C1** | Loan terms | Name, currency, category, sector, ISIN | Face value, fixed/floating rate, spread, floor, day count, maturity, seniority, security, rating |
| **C2** | Payment schedule | None | Dated interest and principal due; moratorium, step-ups, bullet and amortising |
| **C3** | Accrual | None | Daily accrued interest, clean and dirty value, stop on non-accrual |
| **C4** | Due vs received | One amount and a free-text tag | Receipts matched to dues, part-payments, days overdue, penal interest |
| **C5** | PIK, discount and fees | Workarounds distort cash or gains | Capitalise without cash; spread discount and upfront fees over the term |
| **C6** | Ledger postings | Manual entries | Accrual, receipt, TDS receivable, write-off |
| **C7** | Accrued interest in fund value | Only if typed into the "Net Current Assets" entry | Read from accruals |

**Why C7 still matters in a closed-ended fund:** on day 45, RVPI, TVPI, net IRR and LP statements would all leave out
the ₹17.31 lakh already earned. No units are priced off it, so it can wait for phase 2.

### High: credit control and LP reporting

| # | Gap | Today | Needed |
|---|---|---|---|
| **H1** | Covenants | KPI red/green rules; side-letter obligations face LPs, not borrowers | Per-loan tests with test date, breach, waiver, cure and alerts |
| **H2** | Credit status | None | See the diagram below |
| **H3** | Impairment | Lower the valuation | Reason, approval, expected recovery, interest reversal |
| **H4** | Undrawn borrower commitments | None | Sanctioned, drawn and available, feeding cash planning |
| **H5** | Fund borrowing | None | Facility, draws, repayments, interest, link to the repaying call |
| **H6** | Interest distributions | One typed "Income" total | Built from interest received; split into interest, principal and gain |
| **H7** | Tax | TDS withheld from LPs is handled; TDS on coupons received is not | Gross, TDS and net per receipt; income character per LP |
| **H8** | Credit metrics | IRR, MOIC, DPI, TVPI | Current yield, yield to maturity, average life, average spread, overdue %, loss rate (section 8) |

```mermaid
stateDiagram-v2
    state "Default" as InDefault
    state "Written off" as WrittenOff
    [*] --> Performing
    Performing --> Watch: covenant breach or warning sign
    Watch --> Performing: cured or waived
    Performing --> Overdue: payment missed
    Watch --> Overdue: payment missed
    Overdue --> Performing: paid in full
    Overdue --> InDefault: overdue past the agreed limit
    InDefault --> Restructured: new terms agreed
    InDefault --> Recovered: security enforced or settled
    InDefault --> WrittenOff: no recovery expected
    Restructured --> Performing: pays under the new terms
    Performing --> Repaid: maturity or prepayment
```

### Medium: scale and polish

| # | Gap | Today | Needed |
|---|---|---|---|
| **M1** | Benchmark rates | FX, share and mutual fund prices | MIBOR, SOFR, T-bill; rate reset dates |
| **M2** | Valuation | Price per unit, typed | Discounted cash flow from the schedule, using yield and spread |
| **M3** | Scenarios | Revalue, exit, follow-on, write-off, distribute | Default, recovery, prepayment, rate shock |
| **M4** | Collateral | Documents only | Security cover, charge filing, valuation expiry |
| **M5** | Amendments | Audit trail only | Dated versions of terms; past accruals unchanged |
| **M6** | Reminders | Derivative expiry only | Coupon due, maturity, rate reset, covenant test |

---

## 7. Expected cash, actual cash and accruals

**Three separate records:** what's due, what was received, and what's been earned so far.

### What exists today

Portfolio income is one dated amount with a free-text tag.

| Need | Today | Problem |
|---|---|---|
| Expected | Rows tagged "Expected" | Free text: the dev DB has "Expected", "Expected cash flow" and "Estimated". Past-date income counts them as received (P2) |
| Actual | Rows tagged "Actual" | Feeds portfolio IRR, but isn't linked to the expected row, so no shortfall or days late |
| Principal | A part-sale | Sits apart from interest. Also entering it as "Actual" income would count it twice in IRR |
| Accrual | Nothing | Can only be typed into the ledger |

### What to build

| Record | Holds | Comes from |
|---|---|---|
| **Schedule line** (expected) | Due date, interest, principal, fees; original and revised amounts | Generated from the loan terms |
| **Receipt** (actual) | Date, gross, TDS, net, and the schedule lines it settles | Entered, imported or matched from the bank |
| **Accrual** (earned) | Interest earned to a date | Calculated on demand; saved only when a period is closed |

- **Existing screens keep working:** a receipt creates today's records, an "Actual" income row for interest and a
  part-sale for principal.
- **No daily accrual rows:** they add volume and go stale when terms change. Saving at period close keeps reported
  figures fixed.
- **Original and revised amounts are both kept,** so a restructured loan still shows what was first promised.

```mermaid
flowchart LR
    T[Loan terms] --> S[Schedule lines: expected]
    S --> A[Accrual: earned to date]
    B[Bank or manual entry] --> R[Receipt: actual]
    R -->|settles| S
    R --> I[Portfolio income: Actual]
    R --> P[Part-sale: principal]
    S -->|due minus received| O[Overdue and days late]
    A --> L[Ledger, fund value]
    I --> M[IRR, distributable cash]
    P --> M
```

### One coupon, end to end

₹10 cr NCD from 1 Apr 2026, ₹35 lakh coupon due 1 Jul, 10% TDS assumed, interest spread evenly over the 91 days:

| Date | Expected | Actual | Accrued | Ledger |
|---|---|---|---|---|
| 16 May (day 45) | ₹35 lakh due 1 Jul | – | ₹17.31 lakh | – |
| 30 Jun (quarter close) | Same | – | ₹34.62 lakh, saved | Interest receivable and income +₹34.62 lakh |
| 1 Jul | **Due** | – | Next coupon starts from 0 | Last ₹0.38 lakh of income |
| 10 Jul | Settled, 9 days late | ₹31.5 lakh cash + ₹3.5 lakh TDS | Next coupon accruing | Bank +31.5, TDS receivable +3.5, interest receivable −35 |

If only ₹20 lakh gross arrives, the line stays open with ₹15 lakh overdue.

### Which figure uses which

| Figure | Reads |
|---|---|
| IRR to date | Actual receipts + fair value + interest earned but unpaid |
| Projected IRR, cash forecast | Actual receipts + future schedule lines |
| Overdue and days late | Schedule lines minus receipts |
| Income in the ledger | Accruals, not cash |
| Distributable cash | Actual receipts only |

---

## 8. Ratios for debt funds

**An equity fund asks "how much did we make?". A debt fund also asks "are we being paid, and will we get it back?".**
IRR and TVPI can still look healthy while loans stop paying, so the new ratios measure income, collection and loss.

### 8.1 The example portfolio

At 31 Mar 2027. All loans are bullet, with quarterly coupons. A fourth loan of ₹5 cr was repaid in full, so ₹25 cr has been lent in total.

| Loan | Principal | Rate | Quarterly coupon | Matures in | Fair value | Status |
|---|---|---|---|---|---|---|
| A | ₹10 cr | 14% | ₹0.35 cr | 2 years | ₹10.0 cr | Paying |
| B | ₹6 cr | 16% | ₹0.24 cr | 3 years | ₹5.7 cr | 45 days overdue, still accruing |
| C | ₹4 cr | 18% | ₹0.18 cr | 1 year | ₹1.6 cr | 200 days overdue, non-accrual |
| **Total** | **₹20 cr** | | **₹0.77 cr** | | **₹17.3 cr** | |

### 8.2 Existing ratios that need care

| Ratio | Change for debt | Why |
|---|---|---|
| Portfolio IRR | Add interest earned but unpaid to the ending value, except on non-accrual loans | Otherwise it dips before each coupon and jumps after it |
| MOIC | Add a second figure including income (P1) | A loan repaid at par always shows 1.00x |
| TVPI, RVPI, net IRR | Read accrued interest automatically | It must not also be typed into "Net Current Assets", or it counts twice |
| DPI | Show the split: income and principal returned | A DPI of 0.4x from interest is very different from 0.4x of principal |
| Portfolio Value to Cost | Keep; reads as "how far loans are marked down" | Here 17.3 ÷ 20 = 0.87x, if the loans were bought at par |

### 8.3 New ratios

**Income: what are we earning?**

| # | Ratio | Formula | Example |
|---|---|---|---|
| **R1** | Average coupon | Σ(principal × rate) ÷ principal | (1.40 + 0.96 + 0.72) ÷ 20 = **15.4%** |
| **R2** | Running yield | Yearly interest on accruing loans ÷ fair value of all loans | (1.40 + 0.96) ÷ 17.3 = **13.6%** |
| **R3** | Yield to maturity | Rate that makes future schedule lines equal today's value | Per loan: above the coupon when bought below par |
| **R4** | PIK share | PIK interest ÷ total interest income | 0% here; a rising figure means income without cash |

**Collection: are we being paid?**

| # | Ratio | Formula | Example |
|---|---|---|---|
| **R5** | Collection efficiency | Received against this period's dues ÷ dues this period | 0.35 ÷ 0.77 = **45%** |
| **R6** | Portfolio at risk, 30+ days | Whole principal of loans 30+ days overdue ÷ principal | (6 + 4) ÷ 20 = **50%** |
| **R7** | Portfolio at risk, 90+ days | Same, 90+ days | 4 ÷ 20 = **20%** |
| **R8** | Non-accrual share | Non-accrual principal ÷ principal | 4 ÷ 20 = **20%** |

**Loss: will we get it back?**

| # | Ratio | Formula | Example |
|---|---|---|---|
| **R9** | Loss rate | Principal written off, net of recoveries ÷ total lent | If C settles at ₹1.6 cr: 2.4 ÷ 25 = **9.6%** |
| **R10** | Recovery rate | Recovered ÷ principal at default | 1.6 ÷ 4 = **40%** |
| **R11** | Security cover | Current value of security ÷ principal | ₹15 cr of security on A = **1.5x** |

**Shape: what's the risk made of?**

| # | Ratio | Formula | Example |
|---|---|---|---|
| **R12** | Average life | Σ(principal × years to repayment) ÷ principal | (20 + 18 + 4) ÷ 20 = **2.1 years** |
| **R13** | Largest borrower | Largest borrower's principal ÷ principal | 10 ÷ 20 = **50%** |
| **R14** | Average spread | Σ(principal × spread) ÷ floating-rate principal | Floating-rate loans only (phase 4) |

**LP: what reaches investors?**

| # | Ratio | Formula | Example |
|---|---|---|---|
| **R15** | Distribution yield | Income distributed in 12 months ÷ average paid-in capital | ₹2.1 cr ÷ ₹22 cr = **9.5%** |
| **R16** | Projected net IRR | Net IRR using future schedule lines, less fees and carry | Shown beside net IRR, clearly labelled a projection |

**In plain words, and when to worry:**

| # | The question it answers | Worry when |
|---|---|---|
| R1 | What rate did we agree, on average? | It's far above similar loans: high rates usually mean risky borrowers |
| R2 | What are we really earning on today's value? | It falls well below R1: some loans have stopped earning |
| R3 | What will we earn if everyone pays as promised? | It jumps: the market now doubts the borrower |
| R4 | How much of our income is only on paper? | It rises: borrowers may be short of cash |
| R5 | Of what was due, how much came in? | It's below 100% for more than one period |
| R6 | How much of our money sits with late payers? | It rises, even slightly: this is the early signal |
| R7 | How much sits with seriously late payers? | Loans move here from R6 instead of being cured |
| R8 | How much earns nothing now? | It's lower than R7: income may be overstated |
| R9 | How much have we actually lost? | It nears a year's net income |
| R10 | When loans fail, how much comes back? | It's falling: security is weaker than thought |
| R11 | Could selling the security repay us? | It nears 1.0x, or the valuation is old |
| R12 | How long until our money returns? | It runs past the end of the fund |
| R13 | How much depends on one borrower? | One default could sink the fund |
| R14 | What do we earn above the benchmark? | It shrinks while risk doesn't |
| R15 | What are investors being paid each year? | It's above what the loans earn: capital may be going out as income |
| R16 | Where will investors probably end up? | The gap to net IRR widens each quarter |

### 8.4 Why several are needed

| If you only look at | You'd think | But |
|---|---|---|
| R1 Average coupon | The fund earns 15.4% | C pays nothing |
| R2 Running yield | 13.6% is close to target | B is overdue and still counted; markdowns also shrink the base |
| Overdue **amounts** | A few coupons are late | R6 counts the whole loan: half the book is at risk |

**Headline set:** Net IRR, DPI (with split), R2 running yield, R5 collection efficiency, R7 at risk 90+ days, R9 loss rate.

### 8.5 Rules that keep them honest

| Rule | Reason |
|---|---|
| Principal means outstanding principal, including capitalised PIK interest | One base across every ratio |
| Mixed funds count loans only; the fund's IRR still covers everything | An equity stake has no coupon or due date |
| R13 is a risk measure, not the regulatory limit | The SEBI limit is measured against investable funds |
| R6 and R7 use the oldest unpaid due date | Paying the newest coupon first can't hide an old one |
| Interest is counted gross of TDS | TDS is tax already paid on the fund's income, not a shortfall |
| Nothing to measure shows "n/a", never 0% | 0% overdue on a fund with no loans would mislead |

### 8.6 How they fit today's ratios

| Piece | Today | For debt |
|---|---|---|
| Storage | `FundRatio`: name, value, display text, date, owner | Reuse as is |
| Levels | Fund, company, holding, folio | R1–R14 by fund, company and holding where they make sense; R15–R16 by fund and folio |
| Calculation | `FundPortfolioCalcs`, run by `FundRatiosJob` | A new calculator beside it, run only for funds that hold loans |
| Ratio formulas | Adjust the top, bottom or cashflows of **existing** ratios | Can't create these; they need code |
| Headline list and help text | Fixed lists in `fund_ratio.rb` | Add a debt set |
| Colours | – | For R6–R9, **higher is worse** |

---

## 9. Bespoke instruments: from words to structured terms

**Yes, AI can turn a description or term sheet into JSON that captures a bespoke instrument.** One rule makes it safe:
**AI drafts the terms, a person approves them, and ordinary code calculates the money.** AI never works out an amount.

### 9.1 How it works

```mermaid
flowchart LR
    D[Description or term sheet] --> AI[AI drafts JSON]
    AI --> V{Valid blocks only?}
    V -->|no| F[Listed as not modelled]
    V -->|yes| W[Plain-words read-back and schedule preview]
    F --> W
    W --> Q{Is it right?}
    Q -->|nudge in words| AI
    Q -->|edit a field| V
    Q -->|yes, nothing open| C[Second person approves]
    C --> E[Code builds schedule and accruals]
```

**CapHive already does this for compliance rules** ("Describe in words"), so the pattern can be copied:

| Step | Existing example in `funds/compliance/services/` | For instruments |
|---|---|---|
| Draft from words, fixed JSON shape | `compliance_check_drafter.rb` | Same, from text or a document |
| Check against fixed lists; nothing is run as code | `compliance_definition_validator.rb` | Check against the blocks below |
| Correct the draft | Field edits only | Nudges in words, known figures and field edits (9.4) |
| Say it back in plain words | `compliance_describer.rb` | "12% cash, quarterly, plus 4% PIK…" |
| Test without AI before saving | `compliance_check_draft_test.rb` | Preview the full schedule and IRR |
| List assumptions | `assumptions` in the draft | List open questions and the clause behind each term |

### 9.2 Building blocks

An instrument is a **combination of known blocks**, not free-form JSON or a formula. New combinations need no code; a
new kind of block does.

| Block | Covers |
|---|---|
| `principal` | Face value, issue price, draws in tranches |
| `interest` (one or more) | Fixed, floating, step-up; paid in cash or PIK; frequency; coupon method; what the rate applies to (face value, or principal including PIK) |
| `moratorium` | Which payments pause, until when, and what happens to the interest |
| `repayment` | Bullet, equal instalments, custom dates, cash sweep |
| `fees` | Upfront, commitment, exit, prepayment |
| `redemption_premium` | Fixed amount, percentage, or whatever reaches a target IRR |
| `rate_triggers` | Rate changes on an event, e.g. +2% on a downgrade or default |
| `options` | Call, put, extension, conversion to equity |
| `contingent` | Payments that depend on a figure someone enters, e.g. a share of revenue |
| `not_modelled` | Anything that fits no block, quoted word for word |

### 9.3 Example

**The description:**

> ₹10 cr NCD issued 1 Apr 2026 for 3 years. 12% a year paid quarterly, plus 4% PIK. Six-month interest moratorium.
> Cash rate rises to 13% after two years. 1% upfront fee. Redemption premium so the holder earns an 18% IRR. Holder also
> gets 1% of yearly revenue above ₹100 cr. Holder may nominate one director.

**The draft:**

```json
{
  "schema_version": 1,
  "currency": "INR",
  "issue_date": "2026-04-01",
  "maturity_date": "2029-04-01",
  "principal": { "face_value": "100000000", "issue_price_pct": "100" },
  "interest": [
    { "key": "cash", "pay": "cash", "base": "outstanding_principal", "frequency": "quarterly", "coupon_method": "equal_instalments",
      "rates": [{ "from": "2026-04-01", "pct": "12" }, { "from": "2028-04-01", "pct": "13" }] },
    { "key": "pik", "pay": "pik", "base": "outstanding_principal", "frequency": "quarterly", "coupon_method": "equal_instalments",
      "rates": [{ "from": "2026-04-01", "pct": "4" }] }
  ],
  "moratorium": { "applies_to": ["cash"], "until": "2026-10-01", "treatment": null },
  "repayment": { "type": "bullet" },
  "fees": [{ "type": "upfront", "pct": "1" }],
  "redemption_premium": { "type": "target_irr", "pct": "18" },
  "contingent": [
    { "name": "Revenue share", "pct": "1", "of": "annual_revenue", "above": "1000000000", "needs_input": true }
  ],
  "not_modelled": [{ "text": "Holder may nominate one director", "affects_cash": false }],
  "open_questions": [
    { "field": "moratorium.treatment", "question": "Is interest in the first six months added to principal, or waived?" },
    { "field": "redemption_premium", "question": "Do the upfront fee and revenue share count towards the 18%?" },
    { "field": "interest.pik.frequency", "question": "PIK compounding isn't stated. Quarterly assumed. Correct?" }
  ]
}
```

**Why the questions matter.** The moratorium wording has two readings, and they give different cash:

| Date | If added to principal | If waived |
|---|---|---|
| 1 Jul 2026 | Principal ₹10.400 cr | Principal ₹10.100 cr |
| 1 Oct 2026 | Principal ₹10.816 cr | Principal ₹10.201 cr |
| 1 Jan 2027 | First cash coupon **₹32.45 lakh** | First cash coupon **₹30.60 lakh** |

A confident guess here would be wrong for the life of the loan. So the AI leaves the field empty and asks, and the
instrument can't be approved until it's answered.

### 9.4 Nudging and correcting the AI

The first draft is a starting point. The person steers it until the terms are right, in whichever way is quickest:

| Way to correct | Example | What happens |
|---|---|---|
| **Answer a question** | "Waived" | Fills the empty field |
| **Nudge in words** | "The step-up applies to PIK too" | AI proposes a change to that term only |
| **Point at a term** | Click "PIK 4%": "compounds yearly" | The nudge is limited to that block |
| **Edit directly** | Change 13 to 13.5 | Saved without AI, and **locked** so AI can't change it back |
| **Give a known figure** | "The first cash coupon should be ₹30 lakh" | AI looks for the reading of the terms that gives it |
| **Upload the borrower's schedule** | A spreadsheet of expected payments | Code compares line by line; AI suggests which term explains the gap |

**Known figures are the strongest nudge.** People often can't say which term is wrong, but they know what the payment
should be.

#### The example, corrected in two rounds

| Round | The person says | AI proposes | First cash coupon, 1 Jan 2027 |
|---|---|---|---|
| Start | – | Moratorium treatment left empty | Not known |
| 1 | "Moratorium interest is waived" | `moratorium.treatment`: empty → `waived` | ₹30.60 lakh |
| 2 | "The first coupon should be ₹30 lakh" | `interest.cash.base`: `outstanding_principal` → `face_value` | **₹30.00 lakh** |

In round 2 the AI explains itself: *"₹30.60 lakh charges 12% on principal including PIK. ₹30 lakh is 12% on the original
₹10 cr. Change the base?"* The description never stated the base, so the figure exposed a hidden assumption.

#### Rules for each round

| Rule | Reason |
|---|---|
| AI returns **only the changes**, never a fresh draft | A fix to one term can't quietly alter another |
| Each change shows before → after, for the term **and** the cash schedule | The person judges money, not JSON |
| Nothing changes until the person accepts it | A nudge can be misunderstood too |
| Fields a person edited or confirmed are locked; AI may only ask to change them | Human decisions win |
| Code checks that the known figure is really met | AI saying "fixed" isn't proof |
| If several readings give the figure, AI shows them all | A match alone doesn't prove the reading |
| If no reading gives it, AI says so and changes nothing | It must not bend terms to hit a number |
| If a nudge contradicts the term sheet, both are shown | The person decides, and the reason is kept |
| Every round is kept, with undo | Reviewers can see how the terms were reached |
| After approval, a nudge starts a **new version** and needs approval again | Live terms can't drift |

#### When is the definition good enough?

"Best" needs a test, so an instrument is ready to submit only when:

| Check | Done by |
|---|---|
| Every sentence is linked to a term or listed as not modelled | Code finds unlinked sentences; the person confirms the links |
| No open questions, and every assumption is confirmed | Person |
| The schedule builds: principal returns to zero, dates are in order | Code |
| Known figures or the uploaded schedule match | Code |
| The plain-words read-back is right | Person, then the approver |

#### Getting better over time

- **Approved instruments become examples** for that firm's next draft, so its usual wording is understood sooner.
- **They're never shared between firms.**
- **Common corrections become firm defaults** only when someone chooses to save them, e.g. "PIK compounds yearly unless
  stated". Defaults still appear as assumptions to confirm.

### 9.5 Safeguards

| Risk | Safeguard |
|---|---|
| AI misreads a term | Each term shows the source sentence; plain-words read-back; full schedule preview |
| AI invents a term | Fixed blocks only; a term with no source text is rejected |
| Something doesn't fit | Goes to `not_modelled`. If it affects cash, the instrument is marked **partly modelled** |
| Instrument is too unusual | Upload the schedule as a spreadsheet; receipts, overdue and ratios still work |
| Instructions hidden in a term sheet | Text is treated as data; the AI has no tools and can't save anything |
| Wrong terms go live | A second person approves; later changes create a new dated version |
| Confidential terms leave CapHive | Off until the firm switches it on; send only the text needed; record what was sent |
| AI is unavailable | The same terms can be entered by form |

### 9.6 What it does not do

- **It won't capture literally any instrument.** It captures any combination of the blocks and clearly flags the rest.
- **It doesn't value the instrument.** Options and conversion rights are recorded, not priced.
- **JSON isn't the only copy.** Maturity, rating, seniority and rate type also need ordinary columns, so lists,
  reminders and compliance checks can use them.

---

## 10. Compliance: India and the US

**In short:** CapHive ships rule packs for SEBI and IFSCA only; there is **no US pack**. In both countries the missing piece
is the same: compliance checks can't read loans, ratings or fund borrowing.

| | India | US |
|---|---|---|
| Main limits come from | The regulator: what the fund may hold and borrow | The fund agreement, the adviser's registration and tax structure |
| Best use of CapHive | Computed checks | Computed checks on fund-agreement limits, plus filing duties |
| Rule packs today | `sebi_aif_v1`, `sebi_aif_v1_1`, `ifsca_fm_v1` in `db/seeds/compliance/` | None |

These are starting points for counsel, not legal advice.

### 10.1 India

| Rule | Gap in CapHive | Confidence |
|---|---|---|
| Category II can meet its "primarily unlisted" test with [listed debt rated A or below](https://www.business-standard.com/markets/news/sebi-category-ii-aifs-debt-investments-norms-may-2025-125052400483_1.html) | No rating field; compliance can't read instruments | Confirmed in news and law-firm notes |
| Borrowing only for temporary needs: 30 days, 4 times a year, 10% of investable funds, with a 30-day gap between borrowings ([SEBI paper](https://www.sebi.gov.in/sebi_data/meetingfiles/jul-2024/1719916540463_1.pdf)) | No borrowing records (H5) | Limits confirmed for Category I only; **check the Category II text** |
| RBI-regulated lenders together: [at most 20% of a scheme](https://www.business-standard.com/amp/finance/news/rbi-eases-norms-for-banks-nbfcs-invest-in-aif-schemes-125072901515_1.html) | No check of LPs by regulated-lender type | Confirmed in news |
| A lender above 5% must [provision for the scheme's non-equity exposure to that lender's own borrowers](https://corporate.cyrilamarchandblogs.com/2025/08/rbi-notifies-restrictions-on-investments-by-regulated-entities-in-aifs/) | No link between an LP lender and its borrowers in the portfolio | Confirmed in law-firm notes; **check the effective date** |

### 10.2 US: the manager and the fund

| Rule | What it means for a debt fund | Gap in CapHive |
|---|---|---|
| Venture capital adviser exemption | At most [20% in non-qualifying investments, and borrowing capped at 15% for 120 days](https://www.law.cornell.edu/cfr/text/17/275.203(l)-1). Qualifying investments are equity securities, so a loan fund won't normally fit | No check of either limit |
| Private fund adviser exemption | Available [below $150 million](https://www.law.cornell.edu/cfr/text/17/275.203(m)-1) of private fund assets; above it, expect SEC registration | No firm-wide asset total to test |
| Form PF | Registered advisers over the filing threshold report privately to the SEC. The 2024 changes now apply from [1 July 2027](https://www.sec.gov/files/rules/final/2026/ia-6992.pdf); a proposal would raise the threshold | No borrowing or credit data to report; no filing duty |
| Marketing rule | IRR and MOIC need net beside gross. Yield and coupon may be shown gross on [four conditions](https://www.sec.gov/rules-regulations/staff-guidance/division-investment-management-frequently-asked-questions/marketing-compliance-frequently-asked-questions), including the whole portfolio's gross and net shown at least as prominently | Yield ratios (R1–R4) need a gross label and the fund's gross and net beside them |
| State lender licences | Some states license commercial lenders. California does, with a narrow exemption for [five or fewer loans a year that are incidental to the business](https://california.public.law/codes/financial_code_section_22050) | No borrower state or licence record. **Counsel must check each state** |

### 10.3 US: the investors and tax

| Rule | What it means for a debt fund | Gap in CapHive |
|---|---|---|
| ERISA 25% test | If benefit plans hold [25% or more of any class](https://www.law.cornell.edu/cfr/text/29/2510.3-101), the fund's assets can fall under pension law. The usual way out needs 50% of assets in companies where the fund has management rights, which plain loans often lack | No benefit-plan flag or per-class test |
| Lending income (ECI) | Regularly making US loans [can count as a US business](https://www.dechert.com/knowledge/the-cred/2024/10/structuring-solutions-for-u-s--loan-origination-funds-offered-to.html), so foreign LPs may owe US tax and filings. Funds use a blocker company, or buy loans after a waiting period | No "originated or bought" field, origination date or seller |
| Withholding on foreign LPs | The fund [withholds on that income](https://www.law.cornell.edu/uscode/text/26/1446) at the top US rate for the LP's type | No rate by LP tax type |
| Portfolio interest | Some US interest is [free of US tax for foreign LPs](https://www.law.cornell.edu/uscode/text/26/871), but not for a 10% owner of the borrower, and a non-US statement is needed | No ownership test or form status |
| Borrowing and tax-exempt LPs (UBTI) | Income from assets [bought with borrowed money](https://www.law.cornell.edu/uscode/text/26/514) can be taxable to endowments and pension funds | No borrowing records (H5) |
| Discount taxed before cash (OID) | Discount is [taxed as it accrues](https://www.law.cornell.edu/uscode/text/26/1272). On $9.8m lent for $10m over 5 years, that's roughly $40,000 a year with no cash | No discount accrual (C5) |

### 10.4 What the US changes in the product

| Topic | India default | US default |
|---|---|---|
| Rate | Often fixed | Usually floating: SOFR + spread, with a floor. **Floating rates can't wait until phase 4 for a US fund** |
| Day count | Actual/365 | Actual/360: $10m at 10% for 91 days is $252,778, against $249,315 on 365 |
| Tax on coupons | TDS receivable | Usually none between a US borrower and a US fund; withholding is mostly at LP level |
| Instrument | NCD | Term loan, delayed-draw loan, revolver |
| Limits | SEBI pack | Fund-agreement pack: largest borrower, sector, non-senior share, borrowing |

**Not covered:** EU and UK rules. EU rules for loan-originating funds have applied since April 2026 and include borrowing caps, so
review them before selling to a manager based there.

---

## 11. Recommended approach

**Problem:** loans need new data, and most of the app already reads holdings.

| | Option A: extend holdings (recommended) | Option B: separate loan module |
|---|---|---|
| **What** | New tables for terms, schedule, accruals, receipts and covenants, attached to the instrument and holding | A new `LoanFacility` with its own valuations and NAV |
| **Reuses** | IRR, LP allocation, ledger, LP screens, SEBI reports | Little; each needs a second path |
| **Risk** | Must not change equity figures | Two sources for one fund's value |
| **Mixed funds (debt + equity)** | One portfolio | Two portfolios to combine |

- Option B is what [private_credit_funds.md](../../gtm/us_gtm/private_credit_funds.md) proposes. That doc is partly out of
  date: it lists fund NAV as missing, but open-ended funds now have one (out of scope here).
- Option A adds tables beside the existing models. Any change to the existing models needs separate approval.

```mermaid
erDiagram
    INSTRUMENT ||--o| LOAN_TERMS : "has (new)"
    INSTRUMENT ||--o{ HOLDING : "held as"
    LOAN_TERMS ||--o{ COVENANT : "tested by (new)"
    HOLDING ||--o{ SCHEDULE_LINE : "is due (new)"
    HOLDING ||--o{ ACCRUAL : "earned, saved at close (new)"
    SCHEDULE_LINE }o--o{ RECEIPT : "settled by (new)"
    FUND ||--o{ HOLDING : owns
    FUND ||--o{ BORROWING : "draws (new)"
```

### Phases

| Phase | Scope | Covers | Done when |
|---|---|---|---|
| **0** | Fix or decide the existing problems | P1–P5 | MOIC, IRR and income agree on one holding |
| **1** | Terms (as the section 9 blocks, entered by form), schedule, accrual, receipts with TDS, due-date reminders | C1–C4, H7 (receipts), M6 (coupon, maturity), R1, R5–R7, R12, R13 | The section 3 loan matches a spreadsheet to the rupee |
| **2** | AI drafting and correction of terms (section 9), PIK, discount, ledger, fund value, interest distributions | C5–C7, H6, H7 (LP income character), section 8.2, R2–R4, R15, R16 | Trial balance and fund value tie with no manual entries |
| **3** | Covenants, credit status, impairment, metrics | H1–H3, H8, M6 (covenant tests), R8–R10 | A missed coupon reaches alerts and LP reports |
| **4** | Borrowing, undrawn commitments, floating rates, scenarios, collateral, compliance checks | H4, H5, M1–M5, M6 (rate resets), R11, R14, section 10 | Limits are tested automatically |

Phases 0–2 are the minimum for a closed-ended fund holding fixed-rate Indian NCDs. A US fund also needs floating rates (M1).

---

## 12. Decisions

**Decided:** closed-ended funds only (26/12/2026).

**Still open:**

| # | Decision | Recommendation |
|---|---|---|
| 1 | Start with fixed-rate loans only? | Yes for an Indian fund. A US fund needs floating rates from the start (section 10.4) |
| 2 | Should MOIC include income? | Add a second figure; leave the existing one unchanged |
| 3 | Extend holdings, or build a loan module? | Extend holdings (section 11) |
| 4 | Which coupon methods? | Support both equal instalments and actual days; each loan states which |
| 5 | Which ratios are headline for debt funds? | The six in section 8.4 |
| 6 | When does a loan count as in default or non-accrual? | Suggest 90 days overdue, set per fund, confirmed by a person |
| 7 | May term sheets be sent to an AI provider? | Yes, but off until each firm switches it on |
| 8 | May approved instruments be used as examples for the same firm? | Yes, under the same switch as decision 7 |

---

## 13. FAQ

**Why not let AI calculate the schedule too?**
The same terms must give the same figures every time, and an auditor must be able to follow them. Code does that; AI may not.

**Can we run a debt fund today with workarounds?**
Only a small one, with the interest maths kept outside CapHive. Coupons go in as portfolio income, principal repayments as
part-sales, and accrued interest as a typed ledger entry. MOIC, PIK and overdue tracking would still be wrong or missing.

**Can custom fields hold the rate and maturity?**
They can store them, but nothing would calculate from them: no schedule, accrual or reminders.

**Can't allocation formulas work out the interest?**
A formula can allocate an interest amount to LPs. It doesn't create a schedule, track receipts or update the holding's value.

**Do convertible notes (CCDs, OCDs) need this?**
Conversion into equity already exists as a stock conversion. Interest before conversion has the same gaps as any loan.
