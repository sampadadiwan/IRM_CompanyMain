# The Ledger Showcase Fund — one small fund that walks every part of the fund ledger

A walkthrough, for fund accounting, operations and client teams, of one demo fund built so that every part of the fund
ledger, and of producing financial statements with the ledger switched on, happens at least once. Every amount, check
result and message below is what CapHive actually produced for this fund. Nothing is typed in by hand.

> **Where to find it:** sign in as **Meera Iyer** (Golden Capital demo). Sidebar → **Funds** → **Ledger Showcase Fund**
> → **Financials ▾ → Statements** → **Ledger** tab. On the development site it is fund **395**. **Ravi Menon** is the
> second person who approves journals. The site's own help is the [Fund Ledger User Guide](../user_guides/fund_ledger_user_guide.md)
> and the [Financial Statements User Guide](../user_guides/financial_statements_user_guide.md).

> **Words:** this doc uses the India site's words (Bank, Journal voucher, Day book). The development site runs as the US
> site, so its screens say **Cash**, **Journal entry** and **Journal report** for the same things. See
> [Terms in India and the US](../user_guides/fund_ledger_user_guide.md#terms-in-india-and-the-us).

All amounts are in **₹ lakh** (1 lakh = ₹1,00,000) unless they show the ₹ sign. Dates are dd/mm/yyyy.

---

## Contents

1. [The idea in one minute](#1-the-idea-in-one-minute)
2. [Key terms](#2-key-terms)
3. [The fund in one picture](#3-the-fund-in-one-picture)
4. [Before the ledger: the fund's statements-only past](#4-before-the-ledger-the-funds-statements-only-past)
5. [Setting the ledger up — the six steps](#5-setting-the-ledger-up--the-six-steps)
6. [Q1 FY27 (Apr–Jun 2026) — every kind of event, locked with a reason](#6-q1-fy27-aprjun-2026--every-kind-of-event-locked-with-a-reason)
7. [Switching the ledger off and on again](#7-switching-the-ledger-off-and-on-again)
8. [Q2 FY27 (Jul–Sep 2026) — paying what Q1 left owing, locked clean](#8-q2-fy27-julsep-2026--paying-what-q1-left-owing-locked-clean)
9. [October 2026 — the open period](#9-october-2026--the-open-period)
10. [Every journal voucher in the fund](#10-every-journal-voucher-in-the-fund)
11. [The four splits](#11-the-four-splits)
12. [The Day book and the downloads](#12-the-day-book-and-the-downloads)
13. [Exceptions the team will meet — what CapHive refused, and what to do](#13-exceptions-the-team-will-meet--what-caphive-refused-and-what-to-do)
14. [What this fund does not show, and why](#14-what-this-fund-does-not-show-and-why)
15. [Issues found while building it](#15-issues-found-while-building-it)
16. [Who did what, and who was told](#16-who-did-what-and-who-was-told)
17. [Building it again](#17-building-it-again)
18. [Frequently Asked Questions](#18-frequently-asked-questions)

---

## 1. The idea in one minute

- **In plain words:** with the ledger on, CapHive writes **both sides** of every money event. A fund uploads only its
  expenses and income; CapHive adds where the money went, and the Balance Sheet balances without anyone uploading a
  bank figure.
- **What CapHive fills itself:** calls, collections, distributions, purchases, sales and valuations, using fixed
  **posting rules**.
- **What people type in:** only what CapHive has no record of, as **journal vouchers** that a second person approves:
  the opening balance, paying the manager, depositing TDS.
- **Everyday analogy:** a bank passbook. Every line has a date, an amount and the account on the other side, and the
  closing balance is simply the opening plus every line.

```mermaid
flowchart LR
  subgraph CH["CapHive already knows"]
    A["Capital calls<br/>and collections"]
    B["Distributions"]
    C["Purchases, sales,<br/>valuations"]
  end
  subgraph UP["The fund uploads"]
    D["Expenses and income<br/>(account entries)"]
  end
  subgraph JV["People type in"]
    E["Journal vouchers<br/>(maker + approver)"]
  end
  A --> L["Fund ledger<br/>both sides of every event"]
  B --> L
  C --> L
  D -->|"+ offset account"| L
  E -->|"once approved"| L
  L --> S["Balance Sheet, P&L,<br/>checks, trial balance"]
```

**One example from this fund.** On 25/04/2026 Banyan Family Office paid 60.06 against Drawdown 2. Nobody typed
anything: CapHive raised **HDFC Current A/c 0123** by 60.06 and lowered **Drawdown receivable** (what investors still
owe) by 60.06. The bank went up because the money arrived, and the receivable went down because Banyan no longer owes
it.

---

## 2. Key terms

| Term | Meaning | Example in this fund |
|---|---|---|
| **Ledger start date** | The first day the ledger counts. Everything before it is summed up by the opening balance | 01/04/2026, the first day of FY27 |
| **Opening balance** | A journal holding the audited Balance Sheet on the day before the start date | JV #62, dated 31/03/2026 |
| **System account** | One of 11 fixed jobs CapHive fills itself (Bank, Drawdown receivable, TDS payable…). The fund chooses which of its accounts does each job, and what it's called | The Bank job is done by **HDFC Current A/c 0123** |
| **Your accounts** | Every other account: expenses, income, payables, extra capital lines. Filled only by uploads, journals and splits | Professional fees, Carry payable, Return of capital |
| **Posting rule** | The fixed recipe for what CapHive writes for one kind of event | A collection: Bank up, Drawdown receivable down |
| **Offset account** | For an expense or income account: where its uploads' other side goes. The Bank means paid straight away; a payable means owed | Audit fee → Bank; management fee → Management fee payable |
| **Journal voucher (JV)** | Lines typed in (or imported) for something CapHive has no record of. Must balance, and needs a second person's approval | JV #65, management fee paid |
| **Maker–checker** | The person who prepares or edits a journal can never approve it; someone else (with the Approver role) must | Meera prepares, Ravi approves |
| **Split** | A fund rule that moves part of one posted line to an account it picks. The line gives up exactly what the split takes, so nothing unbalances | Carry kept back from a distribution → Carry payable |
| **Conflict** | A mapping rule still sending uploads into an account the ledger now fills itself, which would count them twice | The uploaded bank balance mapped into the bank account |
| **Bank reconciliation** | CapHive's bank figure compared with the uploaded bank statement balance | Q1: 0.10 apart → warning |
| **Continuity** | Each period's opening must equal the closing of the locked period before it | Q2's openings equal Q1's locked closings ✓ |
| **Locking** | Freezes a period's statements; the figures never change again unless unlocked | Q1 and Q2 are locked |
| **Audit support as locked** | The Excel filed automatically at lock: statements, checks, lock reason, trial balance, and every line behind every figure | Filed for Q1 and Q2 |
| **Day book** | Every transaction the ledger counts, with debits and credits | 30 transactions, debits = credits = 1,017.85 |

---

## 3. The fund in one picture

```mermaid
flowchart TB
  F["Ledger Showcase Fund<br/>Golden Capital · INR · year April–March<br/>commitment 1,000"]
  F --> LP1["Banyan Family Office<br/>committed 600"]
  F --> LP2["Coastal Pension Trust<br/>committed 400"]
  F --> H1["Northwind Logistics<br/>400 shares, cost 300<br/>half sold May 2026"]
  F --> H2["Aurora Fintech CCPS<br/>80, cost 80<br/>bought May 2026"]
  F --> H3["Saffron Foods<br/>30, cost 30<br/>bought Oct 2026"]
  F --> P["People<br/>Meera prepares · Ravi approves<br/>both tagged Fund accounting"]
```

```mermaid
timeline
  title The fund's life
  Before 01/04/2026 : Statements only : Drawdown 1 (40%) : Northwind bought
  Setup : Six wizard steps : Opening balance approved : Ledger switched on
  Q1 FY27 Apr–Jun : Call with Other Fees : Buy, sale : Distribution with TDS, carry, reinvestment : Locked with a reason
  Q2 FY27 Jul–Sep : Late payment : Journals typed and imported : Reversal : Return of capital : Locked clean
  Oct 2026 : Dividend : New holding : Journals waiting, draft, rejected : Draft statements
```

**Where the fund stands at each period end (Balance Sheet):**

| Account | 31/03/2026 (opening) | 30/06/2026 (Q1, locked) | 30/09/2026 (Q2, locked) | 31/10/2026 (Oct, draft) |
|---|---:|---:|---:|---:|
| HDFC Current A/c 0123 (bank) | 95.00 | 230.71 | 211.35 | 182.85 |
| Drawdown receivable | — | 10.24 | — | — |
| Investments – cost | 300.00 | 230.00 | 230.00 | 260.00 |
| Fair value adjustment | 20.00 | 15.00 | 28.00 | 28.00 |
| **Total assets** | **415.00** | **485.95** | **469.35** | **470.85** |
| Accrued expenses | 5.00 | — | — | — |
| Management fee payable | — | 5.90 | 5.90 | 5.90 |
| TDS payable | — | 2.00 | — | — |
| Other fees collected | — | 0.10 | — | — |
| Carry payable | — | 1.00 | — | — |
| **Total liabilities** | **5.00** | **9.00** | **5.90** | **5.90** |
| Unit capital contributed | 400.00 | 505.00 | 505.00 | 505.00 |
| Distributions to unitholders | — | −50.00 | −50.00 | −50.00 |
| Return of capital | — | — | −20.00 | −20.00 |
| Accumulated P&L | 10.00 | 10.00 | 10.00 | 10.00 |
| Profit this year (P&L) | — | 11.95 | 18.45 | 19.95 |
| **Total capital** | **410.00** | **476.95** | **463.45** | **464.95** |
| **Liabilities + capital** | **415.00** | **485.95** | **469.35** | **470.85** |

Every column balances. Every figure in it comes from the fund's records, its uploads and its approved journals; none
was uploaded as a Balance Sheet number.

---

## 4. Before the ledger: the fund's statements-only past

**Why the fund has a past:** most funds that switch the ledger on have used Financial Statements without it for a
while. The past is what makes the setup realistic: some accounts already exist, and two old mapping rules clash with
the ledger.

- **Its own accounts (from before):** Cash at bank, Professional fees, Interest income, Realised gain on investments.
- **Its mapping rules (from before):**
  - Non Deal Expense · Audit Fees → Professional fees
  - Income · Interest → Interest income
  - Cash In Hand · HDFC statement balance → Cash at bank. *The bank balance used to be uploaded straight into the bank account.*
  - Gain · Realised Gain → Realised gain on investments. *Gains used to be uploaded.*
- **What happened then:**
  - Drawdown 1: 40% of commitments (400) called, due 01/07/2025, all paid on 10/07/2025.
  - Northwind Logistics: 400 shares bought on 01/08/2025 for 300 (0.75 a share).
  - Northwind valued at 0.80 a share on 31/03/2026 (320, so 20 above cost).
  - An audit fee of 3.00 and a bank balance of 95 uploaded for 31/03/2026.
- **What the ledger does with all this:** nothing directly. Records dated before 01/04/2026 never count. The audited
  Balance Sheet of 31/03/2026, entered as the opening balance, stands in for them.

---

## 5. Setting the ledger up — the six steps

```mermaid
flowchart LR
  A["1 Accounts<br/>template"] --> B["2 System accounts<br/>change + rename"] --> C["3 Offset accounts"] --> D["4 Start date"] --> E["5 Opening balance<br/>sent · reminded · approved"] --> F["6 Conflicts fixed<br/>Switch on"]
  A -.->|"Switch on refused:<br/>4 things missing"| X1["✗"]
  E -.->|"refused: opening waiting,<br/>2 conflicts"| X2["✗"]
  F -.->|"refused: 2 conflicts"| X3["✗"]
```

Switch on was tried three times along the way, as a real user would, and each time CapHive said what was missing.

### Step 1 — Accounts: the Indian AIF template

- **What we did:** **Use this template → Indian AIF**.
- **What happened:** 21 accounts were created and **3 skipped**, because the fund already had Professional fees,
  Interest income and Realised gain on investments. All 11 system accounts were set. The template never changes an
  account the fund already has.
- **Tidy-up:** five template accounts the fund will never use were deleted (Interest / dividend receivable, TDS
  receivable, Trustee and administration fees, Stamp duty, Other expenses), so no statement line sits empty forever.
- **Switch on tried now: refused.** *"Choose the ledger start date, Set the offset account of Interest income and
  Professional fees, Approve the opening balance first, and Resolve 2 mapping conflicts."*
  - **Why the offset accounts are missing:** the template only sets offsets on accounts it creates. Interest income and
    Professional fees were the fund's own, so they still need one.

### Step 2 — System accounts: Change, then Rename

- **The situation:** the template made a new account called "Bank" and gave it the Bank job. But the fund's real bank
  account is its own **Cash at bank**.
- **Change:** the Bank job moves to Cash at bank.
- **Rename:** Cash at bank becomes **HDFC Current A/c 0123**. It's the same account; only the name on the statements
  changes.
- **Delete the spare "Bank": refused at first.** *"Bank is where other accounts settle. Change their settles-against
  rule first."* The template's own expense and income accounts still pay from it. Step 3 points them at the real bank,
  and then the spare account can be deleted.
- **Tried on purpose:** giving the Bank job to an expense account. Refused: *"Bank must be an asset account."*
- **Added by hand (Mapping tab → Add account),** for the splits later:
  - **Deal and exit costs** (expense)
  - **Return of capital** (capital)

### Step 3 — Offset accounts

| Account | Offset account | Meaning |
|---|---|---|
| Professional fees, Interest income, Deal and exit costs | HDFC Current A/c 0123 | Paid or received straight away |
| Bank and custody charges, Dividend income (template) | HDFC Current A/c 0123 | Repointed from the spare "Bank" |
| Management fee (incl. GST) (template) | Management fee payable | Owed to the manager until a journal pays it |

- **Tax types (Mapping → Edit → Ledger box):**
  - Interest income → **Interest**
  - Realised gain on investments → **LTCG**
  - From the template: Dividend income → **Dividend**; Change in unrealised gain → **Not taxable until realised**
- **Flip sign:** set on Bank and custody charges, because the bank's export shows charges as negative numbers.
  CapHive turns −0.05 into a 0.05 expense.
- **Tried on purpose:** an expense account as an offset account. Refused: *"Offset account must be an asset or
  liability account."*

### Step 4 — Start date

- **Ledger start date: 01/04/2026.**
- **Fees called with capital: part of investors' capital.** No call in this fund includes a fee inside the call amount.
- **Tried on purpose:** 01/10/2026, a mid-year date. Refused: *"Ledger start date must be the first day of a financial
  year (e.g. 01/04/2027)."*
- **Bank statement balance:** skipped here. It gets set in step 6, by fixing a conflict.

### Step 5 — Opening balance (JV #62, dated 31/03/2026)

| What the fund owns | | What it owes, and investors' capital | |
|---|---:|---|---:|
| HDFC Current A/c 0123 | 95.00 | Accrued expenses | 5.00 |
| Investments – cost | 300.00 | Unit capital contributed | 400.00 |
| Fair value adjustment | 20.00 | Accumulated P&L | 10.00 |
| **Total** | **415.00** | **Total** | **415.00** |

- Meera sent it for approval, then clicked **Remind approvers**, so Ravi was alerted twice.
- **Switch on tried now: refused.** *"Approve the opening balance first and Resolve 2 mapping conflicts."*
- **Meera tried to approve her own opening balance: refused.** *"You prepared this journal, so someone else must approve
  it."*
- **Ravi approved it.**

### Step 6 — Conflicts, then Switch on

- **Switch on tried: refused.** *"Resolve 2 mapping conflicts."* The two old rules are now a problem:

| Conflict, as CapHive explains it | Fix used | Why |
|---|---|---|
| "Cash In Hand · HDFC statement balance is mapped to HDFC Current A/c 0123, which the ledger now works out. Bank would count your cash twice." | **Use as bank statement balance** | The uploaded balance is still useful, as the figure the bank reconciliation compares against |
| "Gain · Realised Gain is mapped to Realised gain on investments, which the ledger fills from portfolio sales and valuations." | **Exclude** | CapHive now works the gain out from the sale itself |

- **Switch on: done.** The ledger is on from 01/04/2026, and both Fund accounting users were alerted. A second click
  changed nothing and sent no second alert.

---

## 6. Q1 FY27 (Apr–Jun 2026) — every kind of event, locked with a reason

### What happened, and what CapHive wrote

| Date | Event | What CapHive wrote (both sides) | Typed by anyone? |
|---|---|---|---|
| 15/04 | **Drawdown 2** due: 10% = 100, plus Other Fees 0.30 (Stamp Duty 0.06 Banyan, 0.04 Coastal; Default Interest 0.20 Coastal) | Drawdown receivable +100.30 · Unit capital contributed +100 · Other fees collected +0.10 · Interest income +0.20 *(split)* | No |
| 20/04 | Opening accrued expenses paid (JV #63) | Accrued expenses −5 · Bank −5 | Yes: journal, approved by Ravi |
| 25/04 | Banyan pays 60.06 | Bank +60.06 · Drawdown receivable −60.06 | No |
| 30/04 | Coastal pays 30 of its 40.24 | Bank +30 · Drawdown receivable −30 | No |
| 10/05 | **Buy** 80 Aurora Fintech CCPS for 80 | Investments – cost +80 · Bank −80 | No |
| 20/05 | **Sell** 200 Northwind for 175; the broker kept a 2.00 exit cost | Bank +173 · Deal and exit costs +2 *(split)* · Investments – cost −150 · Realised gain +25 | No |
| 05/06 | **Distribution 1**: gross 50 | Distributions −50 · Bank −42 (net paid) · TDS payable +2 · Carry payable +1 *(split)* · Unit capital +5 (Coastal reinvests) | No |
| 30/06 | Uploads: management fee 5.00 + GST 0.90 | Management fee +5.90 · Management fee payable +5.90 (owed) | Uploaded |
| 30/06 | Uploads: audit fee 1.50, bank charges −0.05, interest 1.20 | Professional fees +1.50 · Bank and custody charges +0.05 · Interest income +1.20 · Bank −1.50 −0.05 +1.20 | Uploaded |
| 30/06 | **Valuations**: Northwind 0.825 a share (165), Aurora at cost (80) | Fair value adjustment −5 · Change in unrealised gain −5 | No |

### Five worked examples

**A. A call with Other Fees, and a split that turns one of them into income**
- **The event:** Drawdown 2 asks for 100. On top of that, CapHive charged Other Fees of 0.30: Stamp Duty of 0.06
  (Banyan) and 0.04 (Coastal), and Default Interest of 0.20 (Coastal paid late on an earlier call).
- **The fixed posting rule:** the investors owe 100.30 from the due date. The 0.30 goes to **Other fees collected**,
  money held to pass on, not the fund's income.
- **Why a split:** stamp duty is paid onward to the state, but default interest is the fund's own income. Split
  *Capital call — Other Fees* by the fee name "Default Interest" → Interest income.
- **The result:** Other fees collected 0.10 (stamp duty, paid onward in Q2), Interest income +0.20. The total is still
  0.30, so nothing unbalances.

**B. A short payment carries into the next quarter**
- Coastal owed 40.24 and paid 30 on 30/04/2026.
- **Drawdown receivable on 30/06/2026 = 100.30 − 60.06 − 30 = 10.24.** That's what the Balance Sheet shows as still
  owed by investors.
- The rest arrived on 05/07/2026 (Q2), which took the receivable to zero.

**C. A sale with an exit cost**
- Half of Northwind (200 of 400 shares, cost 150) was sold for 175. The broker kept 2, so the bank received 173.
- **Realised gain = 175 − 150 = 25.** It's worked out from the sale itself, never uploaded (that's why the old
  "Realised Gain" upload rule was excluded).
- The exit cost was recorded on the sale as a number field (exit cost ₹2,00,000). Split *Sale — Received in the bank*
  by that field → Deal and exit costs.
- **Lines:** Bank +173, Deal and exit costs +2 = 175 received; Investments – cost −150; Realised gain +25.

**D. A distribution with tax, carry and a reinvestment**

| | Gross | TDS withheld | Carry kept back | Reinvested | Paid out (net) |
|---|---:|---:|---:|---:|---:|
| Banyan Family Office | 30.00 | 1.20 | 0.60 | — | 28.20 |
| Coastal Pension Trust | 20.00 | 0.80 | 0.40 | 5.00 | 13.80 |
| **Total** | **50.00** | **2.00** | **1.00** | **5.00** | **42.00** |

- **Distributions to unitholders −50** (the gross).
- **Bank −42** (what actually left the bank).
- **TDS payable +2** (owed to the government until deposited).
- **Unit capital contributed +5** (Coastal's reinvestment becomes new capital).
- **Carry payable +1:** the carry was kept back as an Expense fee named "Carry Paid in distribution". Without a split
  it would sit in Management fee payable mixed with the fee. Split *Distribution — Other deductions* by that fee name →
  Carry payable.

**E. Valuations: why the unrealised gain went down by 5 in a good quarter**
- **31/03/2026:** Northwind 400 shares, cost 300, value 320 → 20 of paper gain.
- **The sale:** half of that paper gain (10) belonged to the shares sold. It became part of the realised gain of 25,
  so it leaves the paper gain.
- **30/06/2026:** the remaining 200 shares, cost 150, value 165 → 15 of paper gain. Aurora is at cost → 0.
- **Change in unrealised gain = 15 − 20 = −5.** It looks like a loss but isn't: the gain moved from "paper" to
  "realised", and the realised side is 25.

### The bank, line by line (HDFC Current A/c 0123 in Q1)

| Date | What | Change | Balance |
|---|---|---:|---:|
| 31/03 | Opening balance | | 95.00 |
| 20/04 | Opening accruals paid (JV #63) | −5.00 | 90.00 |
| 25/04 | Banyan pays Drawdown 2 | +60.06 | 150.06 |
| 30/04 | Coastal pays part of Drawdown 2 | +30.00 | 180.06 |
| 10/05 | Aurora bought | −80.00 | 100.06 |
| 20/05 | Northwind sold (net of the exit cost) | +173.00 | 273.06 |
| 05/06 | Distribution 1 paid (net) | −42.00 | 231.06 |
| 30/06 | Audit fee, bank charges, interest | −0.35 | **230.71** |

### Q1's profit: 11.95

| Income | | Expenses | |
|---|---:|---|---:|
| Interest income (1.20 + 0.20 default interest) | 1.40 | Management fee (incl. GST) | 5.90 |
| Realised gain on investments | 25.00 | Professional fees | 1.50 |
| Change in unrealised gain | −5.00 | Bank and custody charges | 0.05 |
| | | Deal and exit costs | 2.00 |
| **Total** | **21.40** | **Total** | **9.45** |

- **Income by tax type** (on the statement's panel): Interest 1.40 · LTCG 25.00 · Not taxable until realised −5.00.

### The checks, and locking with a reason

| Check | Result | What it means here |
|---|---|---|
| Balance | ✓ Passed | Assets = liabilities + capital |
| NAV tie-out | ✓ Passed | The uploaded NAV agrees with partners' capital |
| Capital tie-out | ✓ Passed | Each LP's uploaded closing capital adds up to partners' capital |
| Roll-forward | ✓ Passed | Opening capital + this period's movements = closing capital |
| **Bank reconciliation** | ⚠ Warning | *"CapHive's Bank ₹2,30,71,000.00 vs HDFC statement balance ₹2,30,61,000.00 — difference ₹10,000.00: less cash in the bank than CapHive expects: a payment may be missing (bank charges, stamp duty)"* |
| Continuity | Skipped | *"Skipped — no locked statements end on 31/03/2026"*. Q1 is the first period |
| No entries feed this line | ⚠ Warning ×2 | Dividend income and Return of capital have nothing yet; they're used later |

- **The story behind the warning:** HDFC took ₹10,000 of June bank charges on 30/06/2026, but the bank's advice hadn't
  arrived, so the fund hadn't uploaded them.
- **Lock without a reason: refused.** *"Give a reason (10–500 characters) for locking with a cash difference."*
- **Locked by Ravi with the reason:** *"HDFC debited Rs 10,000 of June bank charges on 30 Jun; the advice is awaited and
  will be booked in Q2"*. The reason is shown on the locked statements and printed in their PDF and Excel.
- **Audit support as locked:** filed automatically at lock, as "Audit support as locked — Ledger Showcase Fund —
  01/04/2026 – 30/06/2026". It contains the statements, the checks with the reason, the trial balance, every line
  behind every figure and every transaction since the start date. It never changes, even if records are corrected
  later.

---

## 7. Switching the ledger off and on again

This was done while Q1 was still a draft, between generating Q1 and locking it.

```mermaid
flowchart LR
  A["Q1 draft<br/>ledger on<br/>Bank 230.71 · every check ✓"] -->|"Switch off"| B["Q1 regenerated<br/>mapped uploads only<br/>Bank 0 · Balance ✗"]
  B -->|"Switch on"| C["Q1 regenerated<br/>ledger on again<br/>same figures as before"]
  C -->|"Lock"| D["Q1 locked"]
```

- **With the ledger off,** Q1 showed only what the fund uploads:
  - the bank was 0;
  - Professional fees showed 4.50, because without the ledger every upload counts, including the 3.00 audit fee dated
    31/03/2026, before the start date;
  - the Balance check failed by 9.25, and the NAV and capital tie-outs failed;
  - 17 lines warned "no entries feed this line".
- **Switched back on:** every figure came back. Setup, system accounts, splits and journals are all kept while the
  ledger is off.
- **Important limit:** this only works before anything is locked. Once Q1 and Q2 were locked, the switch-on check
  says: *"Unlock 01/04/2026 – 30/06/2026 and 01/07/2026 – 30/09/2026 first."* Switching on would change the figures of
  a locked period, so CapHive won't allow it. See [Issues found](#15-issues-found-while-building-it).

---

## 8. Q2 FY27 (Jul–Sep 2026) — paying what Q1 left owing, locked clean

### What happened

| Date | Event | What it cleared or changed | How it got in |
|---|---|---|---|
| 05/07 | Coastal pays the rest of Drawdown 2, 10.24 | Drawdown receivable 10.24 → 0 | CapHive record |
| 07/07 | TDS on Distribution 1 deposited, 2.00 (JV #66) | TDS payable 2 → 0 | **Imported from Excel** |
| 10/07 | Management fee for Q1 paid, 5.90 (JV #65) | Management fee payable 5.90 → 0, then Q2's fee 5.90 owed again | Typed; **invoice attached** |
| 12/07 | Carry paid to the GP, 1.00 (JV #67) | Carry payable 1 → 0 | **Imported from Excel** |
| 15/07 | Stamp duty paid onward, 0.10 (JV #68) | Other fees collected 0.10 → 0 | Typed |
| 20/07 | Legal opinion fee booked as **3.00** by mistake (JV #69) | Professional fees +3, Bank −3 | Typed, approved |
| 25/07 | **Reversal** of JV #69 (JV #70) | Professional fees −3, Bank +3 | Reverse button, approved |
| 25/07 | Legal fee booked correctly, 0.30 (JV #71) | Professional fees +0.30, Bank −0.30 | Typed, approved |
| 15/08 | **Distribution 2**: return of capital, 20 (Banyan 12, Coastal 8) | Return of capital −20 *(split)*, Bank −20 | CapHive record |
| 30/09 | Uploads: fee 5.00 + GST 0.90, audit fee 1.50, bank charges −0.10 (June's, as promised), interest 1.30 | P&L lines; fee owed; the rest through the bank | Uploaded |
| 30/09 | Valuations: Northwind 0.85 (170), Aurora CCPS 1.10 (88) | Fair value adjustment +13 · Change in unrealised gain +13 | CapHive record |

### Worked example: correcting an approved journal

1. The legal fee was 0.30 (₹30,000) but was typed as 3.00, and Ravi approved it (JV #69).
2. **An approved journal is never edited.** Meera clicked **Reverse**, which made JV #70: every line the other way
   round, dated 25/07/2026, as a draft.
3. JV #70 needs approval like any other journal; Ravi approved it. JV #69 + JV #70 now add up to zero.
4. Meera typed the correct 0.30 as JV #71, and Ravi approved it.
5. Q2's Professional fees: 1.50 audit + 3.00 − 3.00 + 0.30 = **1.80**. All three journals stay visible, which is the
   audit trail.

### Worked example: importing journals from Excel

The accountant's file had six rows, making three journals (rows with the same Journal Ref make one journal):

| Journal Ref | Lines (rupees) | Result |
|---|---|---|
| J-TDS-Q1 | TDS payable Debit 2,00,000 · hdfc current a/c 0123 Credit 2,00,000 | ✓ Imported (JV #66). The lower-case account name still matched |
| J-CARRY-Q1 | Carry payable Debit 1,00,000 · HDFC Current A/c 0123 Credit 1,00,000 | ✓ Imported (JV #67) |
| J-COURIER | Professional fees Debit 2,000 · HDFC Current A/c 0123 Credit 1,999.70 | ✗ *"Journal J-COURIER not imported: Lines don't balance: difference ₹0.30"*. **Both** its rows were refused: a journal comes in whole or not at all |

- **The upload's result:** 6 rows, 2 failed. The two imported journals arrive **Waiting for approval**.
- **Meera (who uploaded) tried to approve: refused.** *"You prepared this journal, so someone else must approve it."*
  Ravi approved both.
- **The same file uploaded again:** all 6 rows failed. For example: *"Journal J-TDS-Q1 not imported: This Journal Ref
  was already imported (journal #66)."* Uploading a file twice can never create journals twice.

### Worked example: a return of capital, by a choice field

- Distribution 2 is marked **Distribution Type = Return of capital** on each payment.
- Split *Distribution — Gross* by the choice field `distribution_type` = "Return of capital" → **Return of capital** (a
  capital line). Every payment with that value moves whole; any other distribution stays in "Distributions to
  unitholders".
- The capital section therefore tells the two apart: Distributions −50 (income paid out in Q1) and Return of capital
  −20 (capital given back in Q2).

### Q2's checks: all clear, locked without a reason

| Check | Result |
|---|---|
| Balance, NAV, capital, roll-forward | ✓ Passed |
| Bank reconciliation | ✓ Passed: the 30/09 HDFC balance of 211.35 agrees |
| **Continuity** | ✓ *"Openings agree with 01/04/2026 – 30/06/2026, locked"*: every Q2 opening equals Q1's locked closing |
| No entries feed this line | ⚠ Dividend income (used in October) |

- Q2's profit: 6.50. Interest 1.30 + unrealised 13.00 − fee 5.90 − professional fees 1.80 − bank charges 0.10.
- **Locked by Ravi, no reason needed.** The audit support was filed.

---

## 9. October 2026 — the open period

October is left as a **draft**, so the Overview's **This period** card has real work on it.

| Date | Event | State |
|---|---|---|
| 10/10 | Q2's management fee paid, 5.90 (JV #73) | **Waiting for approval**, so it isn't in the figures yet; Management fee payable still shows 5.90 |
| 12/10 | Northwind pays a dividend of 1.50 | Recorded as a portfolio cashflow, which the ledger doesn't read, so it was **also** entered as JV #72 (Bank +1.50, Dividend income +1.50) and approved |
| 15/10 | Courier charges, 0.02 (JV #75) | **Rejected** by Ravi: *"Paid from the operating account, not HDFC 0123"*. Back to draft |
| 20/10 | Saffron Foods bought, 30 | Investments – cost 260, Bank −30 |
| 31/10 | Legal fees accrued, 0.40 (JV #74) | **Draft**, not sent yet |

**October's checks:**

| Check | Result | What to do |
|---|---|---|
| Balance, NAV, capital, roll-forward | ✓ Passed | — |
| Continuity | ✓ Passed against locked Q2 | — |
| **Bank reconciliation** | ⚠ *"CapHive's Bank ₹1,82,85,000.00 vs HDFC statement balance ₹2,11,35,000.00 — difference ₹28,50,000.00: more cash in the bank than CapHive expects…"* | October's bank statement isn't uploaded yet, so CapHive compares with the latest one it has (30/09). Upload the 31/10 balance and regenerate |
| **Portfolio income** | ⚠ *"1 portfolio income receipt (₹1,50,000.00) — dividends or interest from portfolio companies — in this period. The ledger doesn't read them…"* | A reminder only. It was handled by JV #72; Lock never asks for a reason for this one |

**The This period card** walks the close for October:
- ⚠ Bank reconciliation differs (upload the October balance).
- ✗ Journal vouchers approved (one waiting).
- ✓ Statements generated.
- ✓ Checks (none failed; warnings to review).
- ○ Locked.

```mermaid
flowchart LR
  A["1 Bank reconciliation<br/>⚠ upload Oct balance"] --> B["2 Journals approved<br/>✗ JV #73 waiting"] --> C["3 Generated ✓"] --> D["4 Checks ✓<br/>2 warnings"] --> E["5 Locked ○"]
```

---

## 10. Every journal voucher in the fund

| JV | Date | Kind | Description | Lines | Status | How it came in |
|---|---|---|---|---|---|---|
| #62 | 31/03/2026 | Opening balance | Audited Balance Sheet at 31/03/2026 | Bank 95, Investments 300, FV adj 20 / Accrued 5, Unit capital 400, Accumulated P&L 10 | Approved | Setup wizard step 5 |
| #63 | 20/04/2026 | Payment | Opening accrued expenses paid | Accrued expenses −5, Bank −5 | Approved | Typed |
| #65 | 10/07/2026 | Payment | Management fee paid | Fee payable −5.90, Bank −5.90 | Approved | Typed; invoice attached |
| #66 | 07/07/2026 | Payment | TDS on Distribution 1 deposited | TDS payable −2, Bank −2 | Approved | Excel (J-TDS-Q1) |
| #67 | 12/07/2026 | Payment | Carry paid to the GP | Carry payable −1, Bank −1 | Approved | Excel (J-CARRY-Q1) |
| #68 | 15/07/2026 | Payment | Stamp duty paid onward | Other fees collected −0.10, Bank −0.10 | Approved | Typed |
| #69 | 20/07/2026 | Payment | Legal opinion fee paid | Professional fees +3, Bank −3 | Approved | Typed (wrong amount) |
| #70 | 25/07/2026 | Reversal | Reversal of journal #69 | Professional fees −3, Bank +3 | Approved | Reverse button |
| #71 | 25/07/2026 | Payment | Legal opinion fee paid (corrected) | Professional fees +0.30, Bank −0.30 | Approved | Typed |
| #72 | 12/10/2026 | Adjustment | Dividend received from Northwind Logistics | Bank +1.50, Dividend income +1.50 | Approved | Typed |
| #73 | 10/10/2026 | Payment | Management fee paid | Fee payable −5.90, Bank −5.90 | **Waiting for approval** | Typed |
| #74 | 31/10/2026 | Adjustment | Legal fees accrued for October | Professional fees +0.40, Accrued +0.40 | **Draft** | Typed |
| #75 | 15/10/2026 | Payment | Courier charges paid | Professional fees +0.02, Bank −0.02 | **Draft (rejected)** | Typed |

- **How to read the signs:** "+" means the account goes up and "−" means it goes down. For example, paying the fee
  lowers what's owed (Fee payable −5.90) and lowers the bank (Bank −5.90). The journal form and the Day book show the
  same lines as Debit and Credit.
- **Only Approved journals count** in the statements. Draft, waiting and rejected ones have no effect on any figure.

---

## 11. The four splits

Each split is set up once, on the Ledger tab: **Overview → Posting rules → Split**. It applies to every event of that
kind since the ledger start date.

| Line split | How much moves | To | What it did in this fund |
|---|---|---|---|
| Capital call — Other Fees | **A fee, by name**: "Default Interest" | Interest income | 0.20 of Drawdown 2's Other Fees became income; the stamp duty stayed in Other fees collected |
| Distribution — Other deductions | **A fee, by name**: "Carry Paid in distribution" | Carry payable | Distribution 1's carry of 1.00 shows as owed to the GP, not mixed into the manager's fee |
| Sale — Received in the bank | **A number field**: `exit_cost` | Deal and exit costs | Northwind's 2.00 exit cost became an expense; the bank shows the 173 actually received |
| Distribution — Gross | **A choice field, by value**: `distribution_type` = "Return of capital" | Return of capital | Distribution 2 (20) shows as capital returned, apart from income distributions |

```mermaid
flowchart LR
  L["Posted line<br/>e.g. Other deductions 1.00<br/>→ Management fee payable"] -->|"split takes 1.00"| S["Carry payable 1.00"]
  L -->|"what's left: 0.00"| R["Management fee payable"]
```

The line always gives up exactly what the split takes, on the same side, so the transaction still balances and the
bank never changes.

---

## 12. The Day book and the downloads

- **Day book from 31/03/2026 to 31/10/2026:** **30 transactions**, debits = credits = **1,017.85**, "Balanced".
  - 10 from CapHive records: calls, collections, distributions, trades and the valuation change.
  - 10 uploaded entries.
  - 10 journal vouchers.
- **One account's ledger:** click **HDFC Current A/c 0123**. Every row shows the other side, the debit or credit, and
  the running balance. It ends on the Balance Sheet figure.
- **Download Excel:** built in the background. Two files were filed for Meera, each with an alert and an email:
  - the whole Day book;
  - Bank's account ledger.
- **From a statement figure:** on a ledger statement, click any figure (for example Bank 230.71 in Q1). That lists
  every line behind it, names the account on the **other side** of each, and **Both sides** opens that one transaction
  in the Day book.
- **Trial balance:** in the statements' Excel (or **Trial balance (Excel)** on the This period card). For every account
  it shows the opening, this period's debits and credits, and the closing.

---

## 13. Exceptions the team will meet — what CapHive refused, and what to do

Each was tried against the real system. Where trying it needed data changed first, the change was undone afterwards,
so the fund itself stays clean.

| # | What was tried | What CapHive said | What to do |
|---|---|---|---|
| 1 | Switch on right after the template | "Choose the ledger start date, Set the offset account of Interest income and Professional fees, Approve the opening balance first, and Resolve 2 mapping conflicts" | Work through the setup steps; each item has a Fix link |
| 2 | Bank job on an expense account | "Bank must be an asset account" | Pick an asset account |
| 3 | Delete the spare Bank while accounts pay from it | "Bank is where other accounts settle. Change their settles-against rule first." | Repoint their offset accounts (step 3), then delete |
| 4 | An expense account as an offset account | "Offset account must be an asset or liability account" | Use the Bank or a payable |
| 5 | Start date of 01/10/2026 | "Ledger start date must be the first day of a financial year (e.g. 01/04/2027)" | Use the first day of a financial year |
| 6 | Switch on while the opening waits | "Approve the opening balance first and Resolve 2 mapping conflicts" | Ask the approver (**Remind approvers**) |
| 7 | The preparer approves the opening | "You prepared this journal, so someone else must approve it" | A second person with the Approver role approves |
| 8 | Switch on with two conflicts | "Resolve 2 mapping conflicts" | **Use as bank statement balance** or **Exclude** |
| 9 | Lock Q1 with a bank difference and no reason | "Give a reason (10–500 characters) for locking with a cash difference." | Write why the bank differs |
| 10 | Approve a journal dated inside locked Q1 (25/06) | "01/04/2026 – 30/06/2026 statements are locked. Unlock them first." | Date it in the open period, or unlock Q1 |
| 11 | The uploader approves an imported journal | "You prepared this journal, so someone else must approve it" | Someone else approves |
| 12 | The same journal file uploaded twice | "Journal J-TDS-Q1 not imported: This Journal Ref was already imported (journal #66)" | Nothing to do: nothing was duplicated |
| 13 | An imported journal that doesn't balance | "Journal J-COURIER not imported: Lines don't balance: difference ₹0.30" | Fix the row in the file and upload just that journal |
| 14 | A typed journal that doesn't balance (4.72 against 4.42) | "Lines don't balance: difference ₹30,000.00" | Check each amount's column |
| 15 | A journal with one line | "A journal needs at least two lines" | Add the other side |
| 16 | A payment dated 31/03/2026 | "Only the opening balance can be dated before the ledger start date" | Date it on or after 01/04/2026 |
| 17 | A second opening balance | "Opening key This fund already has an opening balance" | Change the existing one, or reverse and re-enter. (The "Opening key" in front is a wording slip; see §15) |
| 18 | Change the start date while the ledger is on | "Switch the ledger off to change the ledger start date" | Switch off first |
| 19 | Generate 01/01/2026 – 30/06/2026 | "This period starts before the ledger start date (01/04/2026). Generate up to 31/03/2026, or from 01/04/2026." | Split the period at the start date |
| 20 | Regenerate locked Q1 | "These statements are locked." | Unlock first, if the change belongs there |
| 21 | A Q1 collection corrected 30 → 29 after Q1 was locked; Q2 regenerated | Continuity failed: "Drawdown receivable: opening ₹11,24,000.00, but 01/04/2026 – 30/06/2026 was locked with closing ₹10,24,000.00; HDFC Current A/c 0123: opening ₹2,29,71,000.00, but … locked with closing ₹2,30,71,000.00. Unlock and relock … if the change belongs there, or reverse it and book an adjustment journal in this period." | Decide where the difference belongs: unlock, regenerate and relock Q1, or reverse it and adjust in Q2 |
| 22 | No bank statement balance set up | "Skipped — no bank statement balance set up" | Pick the bank balance upload under Settings |
| 23 | Money kept back from a distribution with no fee or split behind it | "₹1,00,000.00 deducted from distributions in this period isn't explained by an Expense fee or a split, so it sits in Management fee payable as one amount…" | Record the deduction as a fee on the distribution, or add a split |
| 24 | A payment paid more than its gross | "1 distribution payment paid more than gross after tax: the deduction is negative, so Management fee payable goes down instead of up…" | Check the signs of the Expense fees |
| 25 | A split asking for more than its line has (₹5,00,000 on each of two payments) | "₹10,00,000.00 from splits didn't fit: a split can't move more than its line has, so the rest stayed where it was…" | Check the values in the custom field |
| 26 | An expense upload whose account has no offset account | Balance failed by ₹3,50,000.00: every audit fee upload since the start date (1.50 + 1.50 + 0.50) lost its bank side | Set the account's offset account |
| 27 | Approve a journal you edited | "You prepared this journal, so someone else must approve it" | Anyone who edits becomes a preparer; someone else approves |
| 28 | Switch on again after switching off, with Q1 and Q2 locked | "Unlock 01/04/2026 – 30/06/2026 and 01/07/2026 – 30/09/2026 first" | Don't switch off a fund with locked periods unless you mean to unlock them |

Items 23, 24 and 25, like the bank difference, make **Lock** ask for a reason. The Portfolio income warning never does.

---

## 14. What this fund does not show, and why

| Part of the ledger | Why it isn't in the fund | Where it's covered |
|---|---|---|
| **Stock conversion** (Aurora's CCPS into equity) | It is a real path (the ledger posts nothing for a conversion), but today a conversion breaks the figures of earlier locked periods. See §15. It can be switched back on when building the fund | §15 |
| **Copy from another fund** (step 1) | A choice instead of the template; the template path is shown | [User guide, setup](../user_guides/fund_ledger_user_guide.md#setting-up-a-fund-once) |
| **+ Create new** system account (step 2) | The template already filled all 11 jobs, so none was missing | Same |
| **Fees collected for the manager** | One setting per fund; this fund keeps fees as investors' capital, and no call includes a fee inside the call amount | [User guide, how the figures are worked out](../user_guides/fund_ledger_user_guide.md#how-the-figures-are-worked-out) |
| **"No valuation yet" warning** | Saffron Foods was bought in October, but every purchase is valued at cost on the day it's bought, so the warning didn't appear. It appears only when a holding has no valuation at all | — |
| **"Not tagged" income** | Every income and gain account in this fund has a tax type | — |
| **US words** | Each site uses its own words; this fund is an Indian AIF | [Terms in India and the US](../user_guides/fund_ledger_user_guide.md#terms-in-india-and-the-us) |

---

## 15. Issues found while building it

1. **A stock conversion changes the figures of locked periods. This is a bug.**
   - **What should happen:** converting Aurora's 80 CCPS (cost 80) into 80 equity shares on 01/09/2026 moves the cost
     to the new shares from that date. Nothing before 01/09/2026 should change.
   - **What happens:** after the conversion, CapHive reports the CCPS holding on 30/06/2026 as 80 shares with a cost
     of **0**, so it shows a paper gain of 80 that never existed.
   - **The effect:** Q1's fair value adjustment, already locked at 15, recomputes as **95**. Q2's continuity check then
     fails: *"Fair value adjustment: opening ₹95,00,000.00, but 01/04/2026 – 30/06/2026 was locked with closing
     ₹15,00,000.00"*. Q2 can't be locked.
   - **Where it lives:** the portfolio's "holding as of a date" calculation, outside the ledger. Any as-of report of a
     converted holding for a date before its conversion is likely affected too.
   - **For now:** the conversion is left out of the fund. It can be added back when building the fund once fixed (§17).
2. **The second-opening-balance message starts with "Opening key".** Users see *"Opening key This fund already has an
   opening balance"*. The words "Opening key" are an internal field name leaking into the message.
3. **The user guide overstates switching back on.** It says switching the ledger on again "restores everything".
   That's true only while no period since the start date is locked. With locked periods, Switch on asks you to unlock
   them first (§7, item 28).

---

## 16. Who did what, and who was told

| Action | Who | Who was told |
|---|---|---|
| Prepared and submitted every journal, uploaded the Excel, switched on/off, generated statements, downloaded the Day book | **Meera** (update access) | Approvers tagged Fund accounting (Ravi) on each submission; once per Excel upload |
| Approved / rejected journals, locked Q1 and Q2 | **Ravi** (update access + Approver role) | Meera, on each approval or rejection |
| Ledger switched on / off | Meera | Every Fund accounting user who can see the fund (Meera and Ravi) |
| Day book Excel ready | Meera | Meera (alert with a one-day link, and email) |
| Splits added | Meera | Nobody (draft statements show them once regenerated) |
| Calls, distributions | — | **No investor was told anything**: the LP-side records were created without notices |

---

## 17. Building it again

Operations can build a fresh copy on the development or staging site (never production) with
`bin/rails fund_ledger:showcase_fund ENTITY_ID=1972 USER_ID=413 APPROVER_ID=414 EXECUTE=1`.
- Without `EXECUTE=1`, it only prints what it would do.
- Each run creates a **new** fund and changes nothing that already exists.
- `FUND_NAME=…` names the fund; `WITH_CONVERSION=1` adds Aurora's stock conversion, once the issue in §15 is fixed.
- Every figure, check and message the run produced is saved alongside the build, which is where the numbers in this
  doc came from.

---

## 18. Frequently Asked Questions

**Why does the Balance Sheet balance when the fund never uploaded a bank figure?**
Because CapHive writes the other side of every event itself. A collection raises the bank and lowers the receivable;
a distribution lowers the bank by the net paid and records the TDS owed; an uploaded audit fee lowers the bank through
its offset account. The bank figure, 230.71 at 30/06/2026, is the opening 95 plus those lines (see the line-by-line
table in §6).

**Why is the uploaded bank balance excluded, if the bank figure matters so much?**
Because the ledger now works the bank out itself; counting the upload as well would double the cash. The upload is
still used, as the figure the bank reconciliation compares against. That's what **Use as bank statement balance** set
up in step 6.

**How do I get the carry kept back from a distribution to show as owed to the GP?**
Add a split on the distribution's **Other deductions** line, by the fee's name ("Carry Paid in distribution"), to
**Carry payable**. In this fund that put Distribution 1's 1.00 into Carry payable; JV #67 then paid it in July.

**What happens if the bank figure and the bank statement don't agree when I lock?**
Lock asks for a reason of 10–500 characters and keeps it with the frozen statements, on screen and in the PDF and
Excel. Q1 was locked with a ₹10,000 difference and the reason "HDFC debited Rs 10,000 of June bank charges…"; the
charges were then uploaded in Q2, where the reconciliation passes.

**How do I fix a journal that was approved with the wrong amount?**
Click **Reverse** on it. That creates a draft with every line the other way round, which needs approval too. Then
enter the right journal. JV #69 (3.00), its reversal JV #70 and the correct JV #71 (0.30) show the whole sequence.

**What happens if the same journal file is uploaded twice?**
Every journal in it is refused, with "This Journal Ref was already imported (journal #…)", so nothing is created twice.
In this fund the second upload of the July file failed all 6 rows.

**What happens if one journal in an Excel file is wrong?**
Only that journal is refused, and every one of its rows says why. The other journals in the file are imported. In this
fund J-COURIER was 0.30 rupees out, so both its rows were refused while J-TDS-Q1 and J-CARRY-Q1 came in.

**Why can't I approve a journal I imported, typed or edited?**
Anyone who prepares or edits a journal is recorded as its preparer, and a preparer can never approve it. That's
maker–checker: Meera prepares, Ravi approves. Ravi was refused too, on a journal he had edited.

**Why does October's bank reconciliation warn by 28.50 when nothing is wrong?**
October's bank statement hasn't been uploaded yet, so CapHive compares October's bank (182.85) with the latest
statement it has, from 30/09/2026 (211.35). The difference is October's own movements: the Saffron purchase (−30) and
the dividend (+1.50). Upload the 31/10 balance and regenerate.

**Why is the Northwind dividend both a warning and a journal?**
CapHive records the dividend as a portfolio cashflow, but the ledger doesn't read portfolio cashflows. The warning
reminds the team to record it in the ledger, which JV #72 did. The warning stays as a reminder and never asks for a
reason at Lock.

**Why did the unrealised gain go down in Q1 when Northwind's price went up?**
Half of Northwind was sold, and its share of the paper gain (10) became realised gain. The remaining shares rose from
0.80 to 0.825 a share, adding 5. So the paper gain went from 20 to 15 (−5), while the realised gain was 25. See
example E in §6.

**Can the ledger be switched off and on again?**
Yes, while nothing since the start date is locked. Switching off regenerates draft statements from uploads only, and
switching on brings every figure back, as §7 showed on Q1. Once periods are locked, Switch on asks you to unlock them
first.

**Why wasn't the stock conversion included?**
A conversion today makes CapHive misstate the holding's cost for dates before the conversion, which changes locked
figures and fails the next period's continuity check. It's described in §15 and can be added back once fixed.

**Where is the support the auditors need for a locked quarter?**
Open the locked statement set and click **Audit support as locked**. It's the Excel filed at the moment of locking, for
Q1 and Q2 here, and it never changes afterwards.
