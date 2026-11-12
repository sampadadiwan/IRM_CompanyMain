# Fund Ledger — review from the fund accountant's and CFO's chair

A critique of the derived fund ledger as designed in `openspec/changes/fund-ledger-derived/` and built under
`app/packs/funds/financial_statements/` (ledger services, models, features). Written as the person who has to
close the books every quarter and sign them off for the auditor, the trustee and SEBI / the LPs.

- **Reviewed:** proposal, design, business rules (H/E/X 1–85), the recipes (`FundLedgerLegDeriver`), the
  calculator's ledger branch, mirror, splits, warnings, lock / unlock, journals, day book, templates and the
  Cucumber features under `features/funds/fund_ledger/`.
- **Companion docs:** [minimal_fund_ledger.md](minimal_fund_ledger.md) (why derived),
  [fund_ledger_event_mapping.md](fund_ledger_event_mapping.md) (gaps G1–G7 and splits),
  [fund_ledger_requirements_questions.md](fund_ledger_requirements_questions.md) (ops questions).
- **Figures** in the worked examples are the design's shared setup: Alpha AIF I, ₹ lakh, financial year
  April–March, go-live 1 Apr 2026, opening balance on 31 Mar 2026 (Bank 50, Investments – cost 400,
  FV adjustment 30, Payables 5, Unit capital 450, Accumulated P&L 25).

## Status (2026-11-12)

Built: the pilot minimum (A1, A3, C1) plus C2 and D1 — `openspec/changes/fund-ledger-derived/business-rules.md` section
8 (H36, H37, E86–E90, X29), `features/funds/fund_ledger/cfo_review.feature`.

| Item | Status | Where the user sees it |
|---|---|---|
| A1 Continuity | **Built** — check `continuity`: every asset, liability and capital account's opening vs the previous locked set's frozen closing; failed blocks Lock; skipped with no locked set the day before. Computed both in the calculator and in the refresh job (the figures the run wrote) | Statements → Checks → **Continuity** (tooltip; **How checks work** card) |
| A3 Support as locked | **Built** — `FundLedgerLockSupportJob` after lock: the statements Excel with a **Transactions** sheet, filed as a Document owned by the set in the firm's private "Ledger support" folder; downloaded through `financial_statements/:id/support` after authorising the set | Locked set → **Ledger support as locked** button; drill-down of a drifted locked set says its lines are live and links the file |
| C1 Trial balance | **Built** — `FundLedgerTrialBalance`: opening and closing from the set's figures, period Dr / Cr from the Transactions page's lines, a **Not itemised** column so every row reconciles | Statements Excel → **Trial balance** sheet (and in the support file). Not an on-screen tab yet |
| C2 Dr / Cr on the journal form | **Built** — Debit / Credit columns, converted to the natural sign on save (as the import); journal page shows Debit / Credit and totals | Journal form and journal page |
| D1 Lock reason in downloads | **Built** — printed under the checks in the PDF and the Excel | PDF, Excel Checks sheet |
| A2, A4, B1–B4, C3, C4, D2, D3, E1–E3 | Not built | — |

## Table of contents

1. [Verdict in one screen](#1-verdict-in-one-screen)
2. [Key concepts used in this review](#2-key-concepts-used-in-this-review)
3. [What is right, and why an accountant cares](#3-what-is-right-and-why-an-accountant-cares)
4. [Gaps and improvements](#4-gaps-and-improvements)
   - [A. Integrity of the books across periods](#a-integrity-of-the-books-across-periods)
   - [B. Completeness: what the recipes and rules cannot yet record](#b-completeness-what-the-recipes-and-rules-cannot-yet-record)
   - [C. The accountant's everyday tools](#c-the-accountants-everyday-tools)
   - [D. Controls and audit trail](#d-controls-and-audit-trail)
   - [E. Presentation](#e-presentation)
5. [Priority: value against added complexity](#5-priority-value-against-added-complexity)
6. [Things I checked and found sound](#6-things-i-checked-and-found-sound)
7. [What not to build (keep it simple)](#7-what-not-to-build-keep-it-simple)
8. [Questions for the CFO / ops before the pilot](#8-questions-for-the-cfo--ops-before-the-pilot)
9. [FAQ](#9-faq)

---

## 1. Verdict in one screen

**The design is sound and I would run a fund on it.** The accounting model is right: natural-sign
figures, every recipe balanced by construction, a base date (go-live eve) so pre-ledger history cannot double
count, maker–checker on every typed figure, and a lock that freezes what was published. The cash check is the
single most valuable control in the whole module, because it is the only check that catches what nobody
recorded.

**Where it is weak is between periods, not within one.** Everything the design proves is proved *inside* a
statement set. Nothing proves that Q2's opening equals Q1's locked closing, that the opening balance journal
agrees with what CapHive already knows about the fund on go-live eve, or that the support behind a locked
figure stays the same after the lock. Those three are the questions an auditor asks first, and each is cheap to
add because every number involved is already computed somewhere.

**Top five changes, all small:**

| # | Change | Why it matters | Size |
|---|---|---|---|
| 1 | **Continuity check**: a set's opening balances must equal the previous locked set's closing | Today Q2 can lock with an opening that no longer matches locked Q1 | S |
| 2 | **Opening balance tie-out** on the opening journal page: Bank, Investments – cost, FV adjustment, Drawdown receivable and capital each shown next to what CapHive already holds for go-live eve | A wrong opening figure is carried forever; nothing flags it today | S–M |
| 3 | **Freeze the ledger support at lock**: attach the period's Transactions Excel to the locked set | Drill-down on a locked set recomputes live and plugs the difference into a "not itemised" line | S |
| 4 | **Settles-against for plain asset accounts** (TDS receivable, liquid funds / FDs, prepaid): asset +x → Bank −x | Today every such movement is a manual journal; a debt AIF has one per interest receipt | S–M |
| 5 | **Trial balance** sheet / tab and **Dr / Cr entry** on the journal form | The two things every accountant and auditor reaches for; both are reads of data already built | S |

Everything else below is either a question for ops, a presentation nicety, or something I recommend *not*
building yet.

```mermaid
flowchart LR
    classDef ok fill:#d4edda,stroke:#2e7d32,color:#000
    classDef gap fill:#fff3cd,stroke:#b8860b,color:#000
    OB["Opening balance<br/>journal (31 Mar)"]:::gap
    Q1["Q1 FY27<br/>generate → checks → lock"]:::ok
    Q2["Q2 FY27<br/>generate → checks → lock"]:::ok
    SUP["Support for a<br/>locked figure"]:::gap
    OB -- "A2: does it tie to<br/>CapHive at go-live eve?" --> Q1
    Q1 -- "A1: does Q2 opening =<br/>Q1 locked closing?" --> Q2
    Q1 -. "A3: drill-down recomputes<br/>live after lock" .-> SUP
```

- **Green:** proved inside a period today (Balance, NAV, capital, roll-forward, cash, ledger warnings).
- **Amber:** the three seams this review adds checks for.

---

## 2. Key concepts used in this review

| Term | Meaning here | Where it lives |
|---|---|---|
| **Derived ledger** | Legs are computed from CapHive's records every time statements are built; only manual journals are stored | `FundLedgerLegDeriver`, design D1 |
| **System account** | The fund's own account that plays a fixed part (Bank, Drawdown receivable, Contributions, …) which the recipes fill | `FundLedgerSystemAccount::KINDS` |
| **Plain account** | Any account that is not a system account. Income / expense accounts are fed by uploaded entries; balance-sheet plain accounts only by journals (D6) | `FundLedgerSwitchCheck::LEDGER_FILLED_TYPES` |
| **Settles against** | Per income / expense account: the asset or liability that takes the other side of each uploaded entry | `FundLedgerMirror` |
| **Recipe** | A fixed rule turning one record kind (call, collection, distribution, trade, holding value, journal) into balanced legs | `FundLedgerLegDeriver` private methods |
| **Split** | Moves part of one recipe line to an account the fund picks, by fee name, custom amount or category; never unbalances | `FundLedgerSplit`, `FundLedgerSplitter` |
| **Go-live eve** | The day before go-live; every ledger figure is measured from here; the opening journal is dated here | `FundLedgerSetting#go_live_eve` |
| **Statement set** | One period's generated statements with checks; Draft until locked | `FinancialStatement` |
| **Lock** | Freezes figures, rendered statements, mapping and checks into `frozen_data`; needs a reason when the cash check or a ledger warning is open | `FinancialStatementLock` |
| **Drift** | A locked set whose current recomputation differs from its frozen figures by ≥ 1 unit | `FinancialStatement#drift` |
| **Continuity** | The accountant's rule: closing balance of the last closed period = opening balance of the next | not implemented (A1) |
| **Tie-out** | Comparing a book figure with an independent figure for the same thing (bank statement, investor ledger, portfolio) | checks `nav`, `capital`, `cash` |

---

## 3. What is right, and why an accountant cares

| Design choice | Why I would defend it to an auditor |
|---|---|
| Recipes balance by construction; realised gain is *computed* as proceeds − cost (D12) | The Balance Sheet cannot fail for a reason the ledger caused. A plugged gain column is the classic source of "the portfolio report says 22, the books say 20" |
| Base date = go-live eve; the opening journal stands in for history (D4) | Pre-ledger P&L is counted exactly once. Many in-house ledgers get this wrong and show inception-to-date income in year 2 |
| Go-live only at a financial-year start (D5) | YTD columns never straddle the switch. Mid-year go-live is a comparatives nightmare; the restriction is the right call |
| One source per account: balance-sheet accounts are ledger-filled, P&L accounts upload-fed (D6) with a conflict check at switch-on | Stops the most common double count (uploaded "Cash In Hand" plus derived Bank) before it happens, and names the rule |
| Cash check against an independent figure, warns rather than blocks, requires a written reason to lock (D10, D11) | Completeness, not just consistency. The reason travels in `frozen_data`, which is exactly what an audit file needs |
| Two-person approval on every journal, preparer log reused, always on regardless of the firm toggle (D7, D8) | Segregation of duties on every typed number; support acting as the user is still a preparer (E27) |
| Approved journals are final; corrections are reversals; approval into a locked period refused (E51, X11) | No silent edits of posted entries |
| Holdings valued at each cut-off, so an exit reverses the paper gain once (D13, E46) | Unrealised-to-realised transfers are the second most common error in PE books |
| Other Fees, carry, TDS kept in custom fields: handled by a liability default plus splits by fee name, custom amount or category, capped at the line (E79–E85) | Detail is added by carving out of a balanced leg; nothing can be added that unbalances |
| Ledger warnings (unexplained deductions, negative deductions, misfit splits, portfolio income) need a lock reason, same as cash | Every "we knew and accepted it" is recorded against the locked set |
| Day book with Dr / Cr, per-account ledger with running balance, Excel of both, journal import with Dr / Cr columns | This is the general ledger an auditor asks for; running balance = the Balance Sheet figure (H24) |
| Tenant isolation, same-fund validations on every account id, never-permitted `status` / `approved_by` | Covered by X5, X16, X19–X27 |

---

## 4. Gaps and improvements

Each item: the situation, a worked case with figures, what happens today (with the code that does it), the
suggested change, the same case afterwards, and the size (S / M / L). "Size" is added complexity, not effort.

### A. Integrity of the books across periods

#### A1. Continuity: a set's opening must equal the previous locked set's closing — **S**

- **Situation.** Q1 FY27 is locked on 15 Jul with Bank 30.23. On 2 Aug an April collection of 95 is corrected
  to 90 in CapHive (a keying error found during Q2 work).
- **Today.**
  - Q1 shows the "Changed since locked" banner: Bank locked 30.23, current 25.23 (`FinancialStatement#drift`).
  - Q2 is generated. Its `opening` figure for Bank is **recomputed live**: B(30 Jun) from today's records =
    25.23 (`FinancialStatementCalculator#ledger_figures`, cut-off `"opening" => start_date - 1`).
  - Q2's roll-forward check uses that live opening, so it passes. The Balance check passes. The cash check
    at 30 Sep passes if the bank statement agrees with current data.
  - **Q2 locks cleanly with Bank opening 25.23 while locked Q1 says closing 30.23.** The only trace is the
    banner on Q1, which the Q2 approver never sees.
  - The prior-year-end comparative column does read the locked set (`FinancialStatementPresenter#comparative`),
    but only for the FY-end date, not quarter to quarter.
- **Why it matters.** The first thing an auditor does with quarterly accounts is agree each opening to the
  previous signed closing. A break there means either Q1 is misstated or Q2 is; the books must say which.
- **Suggested change.** One more check, `continuity`, in the same shape as the others:
  - find the locked set ending on `start_date − 1` (same query the presenter uses);
  - for every balance-sheet account, compare the current `opening` with the locked set's frozen `balance`;
  - status `failed` when any account differs by ≥ 1 unit, note naming the accounts and both figures;
  - skipped when there is no locked set ending the day before (first period, or previous set still draft).
  - Treat it like the Balance check: a failed continuity blocks Lock. The fix is either unlock Q1,
    regenerate and relock (the correction belongs to Q1), or reverse the correction and book an adjustment
    journal in Q2 (the correction belongs to Q2). Both paths exist today.
- **Same case afterwards.** Q2's checks show "✗ Continuity — Bank: opening 25.23, but Q1 FY27 was locked with
  closing 30.23". Ravi cannot lock Q2 until he decides where the 5 belongs.
- **Size S:** one query plus one comparison in `FinancialStatementCalculator.checks` (needs the fund and
  `start_date`); one row in the checks partial; `CHECK_KEYS` gains `continuity`; two scenarios.

```mermaid
flowchart LR
    L1["Q1 locked<br/>frozen balance 30.23"] -->|"must equal"| O2["Q2 opening<br/>live B(30 Jun) 25.23"]
    O2 --> C{"continuity<br/>check"}
    C -- "≠" --> X["Lock refused:<br/>fix Q1 or adjust in Q2"]
    C -- "=" --> OK["Lock allowed"]
```

#### A2. Opening balance tie-out: agree the opening journal to what CapHive already knows — **S–M**

- **Situation.** Meera keys the opening journal from the audited Balance Sheet: Investments – cost 400,
  FV adjustment 30, Drawdown receivable 0, Bank 50. CapHive's own portfolio for the same fund says remaining
  cost on 31 Mar 2026 is 405 (an acquisition cost the auditor capitalised differently), and there is an
  unpaid call of 8 due 20 Mar.
- **Today.**
  - The journal is balanced, so it saves; Ravi approves; the ledger switches on. Nothing compares the typed
    figures with anything.
  - **Investments – cost** is thereafter `400 + buys − cost of sold` (Trades recipe). When every pre-go-live
    holding is eventually sold, CapHive's `cost_of_sold` adds up to 405, so the account ends at **−5** and
    stays there.
  - **FV adjustment** moves by `unrealised_at(d) − unrealised_at(eve)` (Holdings recipe). If the typed 30 is
    not CapHive's 28 at eve, Investments at fair value is off by 2 on every Balance Sheet until someone finds
    it; the NAV tie-out will show a 2 that nobody can place.
  - **Drawdown receivable** 0 but the 8 is collected on 10 Apr: the Collections recipe books Bank +8,
    Receivable −8, so the receivable shows **−8** from April onward (the Calls recipe ignores a call due before
    go-live, by design).
- **Why it matters.** The opening balance is the only typed figure that lives forever. Everything after it is
  derived, so every error in it is permanent and shows up as unexplainable small differences a year later.
- **Suggested change.** On the opening journal page (and in the switch-on blockers as *warnings*, not
  refusals), show a tie-out card, one row per system account, "Your figure · CapHive's figure at 31 Mar 2026 ·
  Difference":
  | System account | CapHive's figure at go-live eve | Already computable by |
  |---|---|---|
  | Bank | latest bank statement balance entry on or before eve | `FinancialStatementCalculator.latest_value(..., folio: false)` |
  | Investments – cost | Σ remaining cost of holdings at eve | `AggregatePortfolioInvestment#as_of(eve)` (cost side) |
  | FV adjustment | Σ (fair value − remaining cost) at eve | `FundLedgerLegDeriver#unrealised_at(eve)` — already cached |
  | Drawdown receivable | Σ (call amount + other fees − collected) for live calls due ≤ eve | one conditional-sum query, same shape as the Calls / Collections recipes |
  | Unit capital (contributions − distributions) | Σ investors' capital entries at eve | `latest_value(..., folio: true)` (the capital tie-out's reader) |
  - A difference is information, not a block: the audited figure may legitimately differ (e.g. the auditor
    capitalised expenses CapHive did not). But the difference is now *seen* and can be explained in the
    journal's description before approval.
- **Same case afterwards.** The card shows "Investments – cost: yours 400, CapHive 405, difference −5" and
  "Drawdown receivable: yours 0, CapHive 8, difference −8". Meera fixes the receivable (it was simply missed) and
  writes "Cost 400 per audited BS; CapHive 405 includes ₹5L advisory fee expensed by auditor" in the description.
  Ravi approves with both facts in front of him.
- **Size S–M:** every reader exists; the only new query is unpaid calls at a date. One partial. No new tables.

#### A3. Freeze the ledger support at lock — **S**

- **Situation.** Q1 FY27 locked 15 Jul. In November the auditor opens the locked Q1 statement and clicks Bank
  30.23 to see the legs. Meanwhile the April collection was corrected (A1's case).
- **Today.**
  - The drill-down recomputes legs **live** (`FinancialStatementsController#legs` builds a fresh
    `FundLedgerContext` and `FundLedgerLegs`), but the figure it must total to is the **frozen** 30.23.
  - `FundLedgerLegs` guarantees "the legs always add up to the figure shown" by appending one line for
    whatever is not itemised. So the auditor sees collection 90 and a **balancing line of 5** with a generic
    label, and the popup still says 30.23. The support has silently changed under a locked figure.
  - `frozen_data` holds figures, rendered statements, mapping and checks, not the transactions.
- **Why it matters.** A locked figure's support must be as fixed as the figure. The current behaviour is
  worse than "support unavailable" because it looks complete.
- **Suggested change.** At lock, enqueue the existing Transactions download job for the set's period
  (`FundLedgerDayBookDownloadJob`, both sheets) and file the result in the statement's documents folder, named
  "Ledger support as locked · Q1 FY27 · 15 Jul 2026". On a locked set, the drill-down popup shows a note "Live
  recomputation — the support as locked is attached" whenever the set has drifted.
- **Same case afterwards.** The auditor downloads the frozen Excel: collection 95, Bank 30.23, no plug line.
  The live popup, if opened, says plainly that it has moved on.
- **Size S:** the job, the document owner plumbing and the lock hook all exist.

#### A4. Period control on source edits — **M, and touches existing screens (needs product-owner approval)**

- **Situation.** Q1 is locked. In August someone uploads an expense dated 15 May (missed invoice) or edits a
  May distribution payment's net amount.
- **Today.** Allowed without warning. The Q1 banner shows drift later; A1 would then stop Q2.
- **Why it matters.** Accountants expect "books closed through 30 Jun" to mean the system pushes back at the
  moment of the edit, not at the next statements run.
- **Suggested change (smallest useful).** A fund-level "closed through" date = end date of the latest locked
  set (derived, not stored). On account-entry upload / edit and on capital-remittance-payment and
  distribution-payment forms, a warning banner when the record's date ≤ closed-through: "Q1 FY27 is locked.
  This change will show as drift; book it as an adjustment in the open period unless Q1 will be reopened."
  Warn only; no block (a block would break corrections the accountant *wants* to flow into a reopened period).
- **Size M** because it touches uploads and three existing forms; worth it only after the pilot confirms
  drift is a real pain. Listed here so the choice is explicit.

### B. Completeness: what the recipes and rules cannot yet record

#### B1. Settles-against for plain **asset** accounts — **S–M**

- **Situation (debt AIF, every month).** Interest of 1.20 from an NCD is uploaded. The investee deducted TDS
  of 0.12; the bank received 1.08.
- **Today.**
  - "Interest income 1.20" settles against Bank: Bank +1.20. Correct income, **wrong bank**.
  - "TDS receivable" is a plain asset account (the Indian AIF template has it) and under D6 it cannot take
    uploaded entries; the switch-on conflict check refuses a rule into any asset / liability / capital
    account (`LEDGER_FILLED_TYPES`).
  - The only route is a manual journal "TDS receivable +0.12, Bank −0.12", prepared and approved, per
    receipt. The same applies to:
    - treasury: buying and redeeming liquid mutual fund units / fixed deposits with undeployed capital (the
      largest Balance Sheet line of most Indian AIFs between drawdown and deployment);
    - prepaid expenses, security deposits, GST input credit where claimable;
    - advance tax paid.
- **Why it matters.** The design says manual journals are for "what has no record". These *do* have a record:
  the accountant already uploads them as account entries today. Forcing journals for them turns the ledger
  into more work than the spreadsheet it replaces, for the most frequent transactions a debt or early-stage
  fund has.
- **Suggested change.** Allow a settles-against rule on a plain asset account whose target is the Bank (or
  any asset): mirror rule *asset +x → target −x*. The conflict check then exempts plain asset accounts that
  have a rule (system accounts stay ledger-only). `FundLedgerMirror` gains one branch:
  `effect = 1 for income, −1 for expense, +1 for a plain asset with sign flipped on the target`. Journals still
  cover anything odd.
- **Same case afterwards.** Upload "Interest income 1.20" and "TDS receivable 0.12 (mapped to TDS receivable,
  settles against Bank)". Ledger: Interest income +1.20, Bank +1.20 − 0.12 = +1.08, TDS receivable +0.12.
  Balance ✓, Bank agrees with the statement.
- **Alternative that needs no code:** record liquid funds / FDs as portfolio investments of an "instrument"
  company. Then the Trades and Holdings recipes handle purchase, redemption and valuation. Worth saying in
  the user guide either way. It does not help TDS receivable or prepaid.
- **Size S–M:** one mirror branch, one validation relaxation, one conflict-check exemption, a line label
  in `FundLedgerLegs`, three scenarios.

```mermaid
flowchart LR
    E["Uploaded entry<br/>TDS receivable +0.12"] --> R{"rule on a plain<br/>asset account"}
    R -- "today" --> X["conflict at switch-on;<br/>journal every time"]
    R -- "proposed" --> M["mirror: Bank −0.12"]
    M --> B["Balance ✓ · Bank 1.08"]
```

#### B2. Distributions declared but not yet paid at period end — **question first, S if wanted**

- **Situation.** The IC approves a distribution of 50 on 28 Jun; payments complete on 3 Jul.
- **Today.** The Distributions recipe reads `completed` payments on `payment_date`. At 30 Jun nothing is
  booked: no "Distribution payable", capital still 50 higher.
- **Why it matters.** Calls are recognised when *due* (receivable); distributions only when *paid*. Under
  Ind AS / AIF practice a declared distribution is a liability at period end, and the NAV tie-out will differ
  by 50 if the NAV entry is post-declaration.
- **Suggested change, if ops confirms the practice.** A per-fund setting, like the drawdown-fee treatment:
  "Recognise distributions on: payment date (default) / approval date". With "approval date": Distributions
  −gross and Distribution payable +net on the distribution's approval date; the payment then clears the
  payable (Bank −net, payable −net). One more system account, one more branch in the recipe and in
  `FundLedgerLegs`.
- **Size S**, but only if there is a fund that needs it. Default stays as today.

#### B3. New funds: an opening balance of zero should not be required — **S**

- **Situation.** Gamma AIF II had its first close on 15 Sep 2026; go-live must be 1 Apr 2026 (FY start).
  There is nothing on 31 Mar 2026.
- **Today.** Switch-on refuses without an *approved opening journal dated on the eve*
  (`FundLedgerSwitchCheck#opening_approved?`). A journal needs at least two lines that balance, and a zero
  amount passes (`FundLedgerJournalLine` only checks numericality), so Meera types two zero lines and Ravi
  approves a journal that says nothing.
- **Why it matters.** New funds are the natural pilot candidates and the cleanest ledgers. A ceremonial zero
  journal is the first thing they will see and it reads as a bug.
- **Suggested change.** Switch-on accepts "no opening balance" when the fund has no live record dated on or
  before the eve (no call due, no payment, no trade, no non-excluded fund-level entry). The Ledger tab's
  setup row then says "Opening balance: not needed — nothing before 1 Apr 2026".
- **Size S:** one existence query per record kind, already written in the switch check's style.

#### B4. Year-end close of the P&L into Accumulated P&L — **presentation only, do not build a close**

- **Situation.** FY28, Q1. The Balance Sheet has two capital lines: "Accumulated P&L 25" (the opening
  journal, static forever) and the `net_result` row "Accumulated net result" = income − expenses + gains
  *since go-live eve*, which now carries FY27's full-year result plus Q1 FY28.
- **Today.** Arithmetically right (`capital_total` = capital accounts + net result since inception). But the
  `balance` figure of every P&L account is now multi-year, so a drill-down on "Management fee" in the
  balance column lists 15 months of legs, and the two capital lines together are what an accountant calls
  one line.
- **Suggested change.** No closing journal (that would store derived figures, against D1). Instead:
  - label the Balance Sheet row "Accumulated net result since 1 Apr 2026", or merge it for display with
    the opening journal's Accumulated P&L line ("Reserves and surplus"), in the layout only;
  - default the drill-down of a P&L account to the `ytd` column, keep `balance` as an option.
- **Size S**, cosmetic. Listed so nobody builds a year-end close for it.

### C. The accountant's everyday tools

#### C1. Trial balance — **S**

- **Situation.** The auditor asks, as always, for "the TB as at 30 Jun with opening, debits, credits,
  closing".
- **Today.** There is no trial balance anywhere (`grep -i "trial balance"` finds nothing in the pack or the
  user guide). The day book has every line with Dr / Cr; the per-account ledger has a running balance; the
  statements have balances. The TB is one `GROUP BY account` away.
- **Suggested change.** A "Trial balance" tab on the Transactions page and a sheet in the statement Excel:
  one row per account: opening (at start − 1), period debits, period credits, closing; totals row with
  debits = credits. Built from `FundLedgerDayBook`'s rows for the period (already debit / credit per line)
  plus the calculator's `opening` figures.
- **Size S.**

#### C2. Debit / Credit entry on the journal form — **S**

- **Situation.** Meera records the fee payment on the form: "Management fee payable −4.72, HDFC −4.72".
- **Today.** The form takes amounts in the account's **natural sign** with a tooltip; the Excel import takes
  **Debit / Credit** columns (H26); the Transactions page shows **Dr / Cr**. Three screens, two conventions.
  Every accountant thinks in Dr / Cr; "a liability going down is negative" is a translation they will get
  wrong at month-end at 9 pm.
- **Suggested change.** Debit and Credit columns on the form (one of the two per line), converted to natural
  sign on save with the same rule the import already uses (`FundLedgerLegs.debit?` inverted). The live
  balance line shows "Debits 4.72 = Credits 4.72". Store nothing new.
- **Size S.**

#### C3. Journal voucher numbers per fund and financial year — **S**

- **Situation.** The auditor's working paper references "journal #14". #14 is the database id, global across
  every fund of every client, and a deleted draft leaves a gap.
- **Suggested change.** A `number` assigned on **approval** (approved journals are final and never deleted,
  so the sequence has no gaps): `JV/FY27/0003`, unique per fund, counter taken under the fund's row lock.
  Drafts show "Draft (no number yet)". The id stays the URL.
- **Size S:** one column, one line in `FundLedgerJournalAction.approve`, displayed where "#14" is today.

#### C4. Attachment rules by journal kind — **S, policy choice**

- **Situation.** An "Adjustment" of 10 to FV adjustment / Change in unrealised gain is approved with the
  description "per auditor".
- **Today.** Attachments are optional on every kind.
- **Suggested change.** Require at least one attachment to *submit* an `opening` (the audited Balance Sheet)
  or `adjustment` journal; keep `payment` and `reversal` optional (the invoice is usually on the entry).
  One validation in `FundLedgerJournalAction.submit`, one message.
- **Size S.** Decide with the CFO; some firms will want it on payments too.

### D. Controls and audit trail

#### D1. Lock reason: show it everywhere the figure is shown — **S**

- The reason is stored in `lock_reason` and `frozen_data`, but today it is rendered only on the statement
  page (`financial_statements/show.html.erb`); neither `FinancialStatementPdf` nor the Excel Checks sheet
  prints it. The auditor reads the PDF, not the page. Print it under the Checks on both.

#### D2. Unlock needs a reason and a notice as strong as lock — **S**

- `FinancialStatementUnlockGuard` demotes affected sets and notifies FundAccounting users once. Pair it
  with a required reason (10–500 characters, like lock) stored on the set, so the audit trail reads
  "locked by Ravi 15 Jul (reason …) · unlocked by Meera 2 Aug (reason …) · relocked …".

#### D3. Approver independence beyond "not a preparer" — **no change, note for the policy**

- Today: `:approver` role + update access + not in the preparer log. That is the right v1 rule. Two things to
  write down rather than build: (a) support users signed in as the client can prepare but should never
  approve (E27 covers the preparer side; confirm the approve side is refused for support sessions);
  (b) a per-fund "approvers must carry the FundAccounting tag" is only a notification rule today, not an
  authorisation rule, which is fine but should be said in the user guide.

### E. Presentation

#### E1. Statement of cash flows from the Bank ledger — **later, cheap**

- The per-account ledger for Bank already names the other side of every line (H25). Grouping Bank's lines
  by the other side's account type gives a direct-method cash flow statement: operating (P&L other sides),
  investing (Investments – cost), financing (Contributions, Distributions). Not for now; worth knowing it is
  one grouping away, so nobody designs a separate engine.

#### E2. Schedule of investments — **later, cheap**

- Cost, fair value and unrealised gain per holding at the end date are what the Holdings recipe already
  computes per `AggregatePortfolioInvestment`. A sheet per holding is a read, not a recipe.

#### E3. Multiple bank accounts — **keep D9 for v1**

- Most Indian AIFs run at least two bank accounts (drawdown / escrow and operating). One Bank system
  account with the cash check against the *total* is acceptable for v1 as long as the user guide says to
  upload Cash In Hand as the total of all accounts. Per-account cash checks would need bank tagging on every
  payment record, which is the right thing to refuse for now.

---

## 5. Priority: value against added complexity

| Rank | Item | Value to the close | Size | Touches existing models? |
|---|---|---|---|---|
| 1 | A1 Continuity check | Blocks the most embarrassing audit finding | S | No |
| 2 | A3 Freeze support at lock | Makes locked figures defensible | S | No (documents owner exists) |
| 3 | A2 Opening tie-out card | Stops permanent errors at birth | S–M | No |
| 4 | B1 Settles-against on plain asset accounts | Removes most manual journals for debt / treasury | S–M | `FundLedgerMirror`, switch check |
| 5 | C1 Trial balance | Auditor's first request | S | No |
| 6 | C2 Dr / Cr on the form | Fewer sign errors, one convention | S | No |
| 7 | B3 No zero opening for new funds | First impression for pilots | S | No |
| 8 | C3 Voucher numbers | Working-paper references | S | New column |
| 9 | D2 Unlock reason | Symmetry of the audit trail | S | `financial_statements` column |
| 10 | C4 Attachment by kind | Policy; cheap | S | No |
| 11 | B2 Distribution payable | Only if ops confirms | S | New system account |
| 12 | A4 Period-control warnings | After pilot feedback | M | Yes — uploads and payment forms |
| — | B4, E1, E2 | Presentation / later | — | — |

Items 1–7 together add roughly: two checks, one card, one mirror branch, one tab / sheet, one form change.
No new engine, no stored legs, no change to D1–D15.

---

## 6. Things I checked and found sound

Listed so the reader knows these were looked at, not skipped.

| Area | What I checked | Result |
|---|---|---|
| Sale with earlier paper gain (E46) | FV adjustment 30 − 10 + 15 = 35; realised 20; unrealised change 5 | Correct; the sold lot leaves `unrealised_at`, so the reversal happens once |
| Stock conversion (E80) | `conversion_date: nil` filter in Trades | Fixed as G2 recommended |
| Other Fees on calls (E79) | Receivable +other, Other fees collected +other; collections clear it | Receivable no longer goes negative (G1 fixed) |
| Distribution with TDS and reinvestment (E38, E39) | gross / net / tax / reinvested columns; residual to Fee payable with a warning when unexplained | Right default; splits move carry to Carry payable |
| Drawdown fees for the manager (E37) | Contributions +(call − fee), Fee payable +fee | Correct |
| GST inside the management fee | Fee + GST entries both map to the fee account, settle against Fee payable | Correct for an AIF that cannot claim input credit |
| Flip sign (E17) | Applied before the mirror | Correct |
| Payment after quarter end (E35) | Receivable carries; Bank untouched | Correct cut-off |
| Journals before go-live (E28) | Only the opening may be dated on the eve | Correct |
| Approve into a locked period (X11, E51) | Refused, names the locked set | Correct |
| Go-live fixed once an opening is approved (E49) | Validation on the setting | Correct |
| Ledger-off funds (E15) | Returns before any ledger query | Byte-identical path |
| Large tables | Every recipe is one conditional-sum `pick`; splits pluck ids and JSON values only | Complies with the CLAUDE.md hygiene rules |
| Security | Same-fund checks on every account id; `status` / `approved_by` never permitted; tenant scoping; download job re-authorises | Covered by the security feature |

---

## 7. What not to build (keep it simple)

| Tempting addition | Why to refuse it for now |
|---|---|
| Stored / posted journals per transaction | D1 was decided for good reasons; A3 gives the auditor the frozen support without storing legs |
| A year-end closing journal | Arithmetic already closes P&L into capital; B4's label change is enough |
| Investor-level (folio) ledgers | The capital tie-out check already agrees fund capital to Σ investor capital; folio books are a different product |
| Per-bank-account cash checks | Needs bank tagging on every payment; wait for a fund that insists |
| Auto-reversing accruals | Reverse by hand exists; frequency too low to justify |
| FX revaluation | Fund-currency only; the one or two USD-asset AIFs can journal it quarterly |
| A rules engine for recipes | Splits cover the real variants (fee name, amount field, category) without a DSL |
| Mid-year go-live | D5 is right; onboard at FY start, use B3 for new funds |

---

## 8. Questions for the CFO / ops before the pilot

| # | Question | My recommendation |
|---|---|---|
| 1 | When Q2 opening ≠ locked Q1 closing (A1), should the system refuse Q2's lock, or warn with a reason? | Refuse. Continuity is not a judgement call; the fix paths exist |
| 2 | Is a declared-but-unpaid distribution a liability at quarter end for the pilot fund (B2)? | Ask the fund's auditor; default stays "on payment" |
| 3 | Which plain asset accounts does the pilot upload today (TDS receivable, liquid funds, prepaid)? | Decides whether B1 is pilot-critical or post-pilot |
| 4 | How many bank accounts does the pilot fund run, and is "Cash In Hand" uploaded as the total? | If not the total, the cash check will warn every quarter |
| 5 | Must the opening balance attach the audited Balance Sheet (C4)? | Yes for `opening` and `adjustment` |
| 6 | Voucher number format (C3): `JV/FY27/0001` or the client's own pattern? | Fixed pattern; no per-client format in v1 |
| 7 | Who may unlock, and must they give a reason (D2)? | Same role as lock; reason required |

---

## 9. FAQ

**Q: Is the derived approach itself a risk for an auditor?**
No, provided the support is frozen at lock (A3). An auditor cares that a signed figure and its support do
not move; whether the legs were stored or computed is invisible to them.

**Q: Why rank the continuity check above everything else?**
Because it is the only gap that lets a *wrong set be locked without any warning on that set*. Every other
gap either warns somewhere or is a convenience.

**Q: Doesn't B1 reopen the double-counting problem D6 closed?**
No. D6's problem was an uploaded figure landing on an account a *recipe* also fills (Bank, gains). B1 only
allows rules on plain asset accounts that no recipe touches, and each such entry gets a mirror leg, so the
books still balance and Bank still comes from one place per transaction.

**Q: Would any of this slow the statements run?**
A1 is one query on `financial_statements`. A2 runs on the journal page, not in the run. A3 is a background
job. B1 adds no query (the mirror is in memory). C1 reuses the day book's rows.

**Q: What is the minimum for the pilot?**
A1, A3 and C1. They are three small reads and give the pilot's accountant the three things they will ask for
in the first week: "does it roll forward", "can I keep the support", "where is the TB".
