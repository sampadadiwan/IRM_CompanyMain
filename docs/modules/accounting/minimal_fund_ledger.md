# Minimal fund ledger: the missing half of Financial Statements

Exploration note, written 2026-11-11. **Status: idea, not approved as a design.** This is thinking
captured before an OpenSpec proposal. Nothing here is built. **Decided 2026-11-11: derived ledger**
(see [§13](#13-decision-derived-ledger-not-posted)). Remaining open questions are in
[§15 Open questions for the ops team](#15-open-questions-for-the-ops-team).

**New to accounting?** Read [§2 Accounting for engineers](#2-accounting-for-engineers) first. It
explains every accounting idea this note uses, with programming analogies, in about 10 minutes.
Every later section also has an **In plain terms** box.

**Related documents:**

- [`fund_ledger_requirements_questions.md`](fund_ledger_requirements_questions.md) (2026-10-04):
  questionnaire for a **full double-entry ledger gem**. This note is the lighter alternative.
  [§14](#14-decisions-this-would-change) lists the decisions it would change.
- [`openspec/changes/archive/2026-10-09-fund-financial-statements/`](../../../openspec/changes/archive/2026-10-09-fund-financial-statements/proposal.md):
  the **Financial Statements module** (account entries → mapping → BS / P&L). This note builds on it.

---

## 1. Summary

- **What:** a minimal accounting layer for **AIFs and VC/PE funds**. It works out the *other side*
  (the "contra leg") of every money event and every transactional account entry CapHive already
  holds. The result is a Balance Sheet that balances **by construction**, instead of only when
  someone uploads every balance-sheet figure by hand.
- **Optional:** off by default, switched on per tenant and then per fund. A fund that doesn't use it
  produces its financial statements **exactly as today**: same screens, same mapping, same figures,
  same code path. See [§5](#5-optional-statements-with-or-without-the-ledger).
- **How:** the legs are **derived**, meaning computed at statement time from existing records.
  Only hand-made journals (opening balances, adjustments, paying a payable) are stored.
- **What it reuses:** Financial Statements' accounts are the chart of accounts, so each fund keeps
  its own account heads ([§7](#7-chart-of-accounts)). Its calculator,
  checks, lock, frozen copy, drift banner and PDF/Excel all stay as they are.
- **What it adds:** about ten account **roles** per fund, a **contra rule** per income/expense
  account, event **posters**, **manual journals**, and a **cash tie-out** check.
- **What it never touches:** `AccountEntry` rows, uploads and allocation runs. Every source is
  read only.

```mermaid
flowchart LR
    subgraph Today["Today (built, stays as is)"]
        AE["Fund-level<br/>account entries"] --> MAP["FS mapping rules"]
        MAP --> ACC["FS accounts<br/>(typed)"]
        ACC --> ST["BS · P&L ·<br/>Changes in capital"]
    end
    subgraph New["Minimal ledger (optional, per fund)"]
        EV["Remittances · distributions ·<br/>investments · valuations"] --> POS["Event posters"]
        CR["Contra rules<br/>per account"] --> LEG["Derived legs"]
        POS --> LEG
        MJ["Manual journals<br/>(opening, adjustments)"]
    end
    AE --> CR
    LEG -->|"only if the fund<br/>has the ledger on"| ACC
    MJ -->|"only if on"| ACC
    ST --> TIE{"Balance check +<br/>cash tie-out"}

    classDef exists fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef new fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    class AE,MAP,ACC,ST exists
    class EV,POS,CR,LEG,MJ,TIE new
```

---

## 2. Accounting for engineers

The accounting this note needs is small. It's mostly **one invariant**, a **sign convention**,
and a **handful of fund words**.

### 2.1 The one invariant: the accounting equation

Everything a fund **owns** is funded by either what it **owes** or what its **investors put in
(and earned)**:

```
    Assets  =  Liabilities  +  Capital
```

| Side | What it is | Fund examples |
|---|---|---|
| **Assets** | Things the fund owns or is owed | Cash in the bank, shares in portfolio companies, money investors have been asked for but not yet sent |
| **Liabilities** | Things the fund owes to someone else | Unpaid audit bill, management fee owed to the manager, tax withheld but not yet paid to the government |
| **Capital** (equity) | What belongs to the investors: what they put in, minus what they got back, plus profits | Contributions, distributions, accumulated profit |

**Programming analogy:** it's a **conservation law**, like money in a transfer system. No
transaction may create or destroy value; it can only move it between accounts. Double-entry
bookkeeping is just the discipline of **checking that invariant after every transaction**.

A Balance Sheet is a **snapshot of the equation at a date**. "The Balance Sheet balances" means
the invariant holds.

### 2.2 Why every transaction has two (or more) "legs"

Because the equation must stay true, **every change has to be matched by another change**:

| Transaction | Leg 1 | Leg 2 | Equation after |
|---|---|---|---|
| Investor sends ₹100 | Assets +100 (bank) | Capital +100 (contributions) | both sides +100 ✓ |
| Fund pays a ₹2 audit bill | Assets −2 (bank) | Capital −2 (via an expense, §2.4) | both sides −2 ✓ |
| Fund receives a ₹5 bill, pays later | Liabilities +5 (payable) | Capital −5 (via an expense) | right side +5 −5 = 0, left 0 ✓ |
| Fund buys shares for ₹120 | Assets +120 (investments) | Assets −120 (bank) | left side +120 −120 = 0 ✓ |

Each matched change is a **leg**. A **journal** is one transaction's set of legs, which must net
to zero against the equation.

**CapHive's problem in one sentence:** an `AccountEntry` such as "Audit Fees ₹2" is **only leg 1**.
Nobody ever recorded leg 2 ("bank −2"), so the bank balance is unknown and the Balance Sheet
can't balance.

### 2.3 Debit and credit, translated

Accountants write legs as **debits (Dr)** and **credits (Cr)** instead of + and −. The rule:
**total debits = total credits** in every journal.

| Account type | A debit means | A credit means |
|---|---|---|
| Asset | increase | decrease |
| Expense | increase | decrease |
| Liability | decrease | increase |
| Capital | decrease | increase |
| Income | decrease | increase |

**Programming analogy:** store every leg as **one signed number**, with debits positive and
credits negative. Then the invariant is simply:

```
    SUM(amount) over the legs of any journal  == 0
    SUM(amount) over every leg in the fund    == 0   (the books balance)
```

That's how most ledger software stores it internally. **This note writes legs as + / − in each
account's natural direction** (see §2.5) because that's how CapHive's Financial Statements
already show figures. You'll see "Dr" and "Cr" in the 2026-10-04 doc; they mean the same thing.

### 2.4 Account types, and how profit flows into capital

Financial Statements already types every account (`FinancialStatementAccount::ACCOUNT_TYPES`):

| Type | Statement it appears on | Kind of number | Engineering analogy |
|---|---|---|---|
| `asset` | Balance Sheet | **balance**: value at a date | a gauge |
| `liability` | Balance Sheet | balance | a gauge |
| `capital` | Balance Sheet | balance | a gauge |
| `income` | P&L | **movement**: change over a period | a counter's increase over a window |
| `expense` | P&L | movement | a counter's increase |
| `gain_loss` | P&L | movement | a counter (can go negative) |

**Balance vs movement** is the gauge-vs-counter distinction from Prometheus. "Bank ₹35 on
30 June" is a gauge reading. "Audit fees ₹2 in Q1" is how much a counter went up in a window.

**Where does profit go?** Income, expenses and gains are temporary buckets. Their net result
(profit) **belongs to the investors**, so it is part of **capital**. The full equation is:

```
    Assets  =  Liabilities  +  Contributions − Distributions  +  (Income − Expenses + Gains, since inception)
                               └──────────────────────── Capital ─────────────────────────────────┘
```

The FS calculator already does this fold-in in code (`FinancialStatementCalculator.capital_total`
adds the since-inception P&L result to capital). That's why an expense of 2 "reduces capital by 2"
in the §2.2 table.

### 2.5 Natural sign (CapHive's convention)

FS shows every account as **positive in its normal direction**: an expense of 2 is "+2 expense",
a liability of 5 is "+5 liability", and a distribution, which reduces capital, is "−50". To check a
transaction balances in this convention, put it through the equation:

```
    change in assets  ==  change in liabilities  +  change in capital
    where change in capital = contributions + distributions(negative) + income − expenses + gains
```

The worked example in §8 has a **check** column doing exactly this for every row.

### 2.6 Cash basis vs accrual, and what payables and receivables are

| | Cash basis | Accrual basis |
|---|---|---|
| When an expense is recorded | when the money leaves the bank | when the fund **owes** it (bill received), even if unpaid |
| What bridges "owed" and "paid" | nothing needed | a **payable** (liability) until it's paid |
| Same idea for money coming in | when it arrives | when it's **due**, with a **receivable** (asset) until it arrives |

**Programming analogy:** a payable is a **queued job**. The work is committed (the fund owes it),
and the cash movement completes later. Funds' audited accounts use **accrual**. This note defaults
to cash-like settlement (contra = Bank) for simplicity, with accrual as an opt-in (risk R2).

### 2.7 Fund words used in this note

| Word | Meaning | Where it lives in CapHive |
|---|---|---|
| **Commitment** | An investor's promise to invest up to an amount. **Not** on the Balance Sheet: it's only a promise. Shown in the notes as "unfunded commitments". | `capital_commitments` |
| **Capital call / drawdown** | The fund asks investors for part of their commitment | `capital_calls`, `capital_remittances.call_amount_cents` |
| **Remittance / collection** | The money an investor actually sends against a call | `capital_remittance_payments` |
| **Call receivable** | Called but not yet received: an asset, money owed *to* the fund | derived (calls − collections) |
| **Contribution** | Capital an investor has put in (a capital increase) | derived from calls |
| **Distribution** | Money paid back to investors (a capital decrease). Split into **income/gain** (profit paid out) and **return of capital** (their own money back). | `capital_distribution_payments.income_cents`, `cost_of_investment_cents` |
| **Investments at cost** | What the fund paid for its shares | `portfolio_investments.amount_cents` |
| **Fair value (FV)** | What the shares are worth today. Investment funds must show investments at fair value (Ind AS / ASC 946). | `valuations` |
| **Unrealised gain** | Fair value − cost, on shares still held: a paper profit | `portfolio_investments.unrealized_gain_cents` |
| **Realised gain** | Sale proceeds − cost, on shares sold: a real profit. On sale, the earlier unrealised gain is reversed so it isn't counted twice. | `portfolio_investments.gain_cents` |
| **NAV** (net asset value) | Assets − liabilities, which by the equation equals capital. For an AIF, **NAV per unit** = NAV ÷ units. | "NAV" account entries |
| **Management fee** | What the fund pays its manager, usually a % of commitments or invested capital | fee formulas → account entries |
| **Carried interest (carry)** | The manager's share of profits above a hurdle. VC/PE often accrue it **hypothetically**: a move from LP capital to GP capital, with no cash. AIFs often pay it as distributions on **Class B units**. | "Carry" account entries, waterfalls |
| **GST** (India) | 18% tax on the manager's fee. The AIF usually can't recover it, so it's part of the cost. | an account entry |
| **TDS** (India) | Tax the fund must **withhold** from income it distributes (s.194LBB) and pay to the government. Until paid, it's a liability: **TDS payable**. | `capital_distribution_payments.tax_with_fees_cents` |
| **Pass-through** (India, Cat I/II AIF) | The AIF itself isn't taxed on most income; investors are. So the fund must tell each investor **what kind** of income they got (interest, dividend, short/long-term capital gain), on **Forms 64C / 64D**. | not tracked today (§9) |
| **Opening balance** | The Balance Sheet at the go-live date, typed in once, so the ledger doesn't have to replay the fund's whole history | manual journal (§10) |
| **Tie-out** | Proving two independent numbers agree, e.g. computed bank balance vs the bank statement | FS checks |
| **Ind AS / Indian GAAP; ASC 946** | The accounting rulebooks for Indian AIFs and US investment companies | statement templates |

### 2.8 This note's own terms, with worked examples

The terms below are new: they're this note's vocabulary, not standard accounting words. Each one
has a short worked example, and all the examples use **one running scenario** so they build on
each other.

**The running scenario.** A fund, *Alpha AIF I*, starts a quarter with **nothing in its books**
(so the arithmetic stays simple). During the quarter, three things happen. All three are already
recorded in CapHive today:

| # | What happened in the real world | What CapHive records today |
|---|---|---|
| ① | The fund calls ₹100L; investors pay ₹95L of it (one is ₹5L short) | A capital call of 100, and a `capital_remittance_payments` row: amount 95, payment date 15 Apr |
| ② | The fund pays its auditor ₹2L from the bank | An uploaded account entry: *Non Deal Expense · Audit Fees* = 2 |
| ③ | The manager bills ₹4.72L of fees (incl. GST); the fund hasn't paid yet | A fee-formula account entry: *Fees · Management Fee* = 4.72 |

All figures are in ₹ lakh.

```mermaid
flowchart LR
    R["① remittance payment<br/>(a record)"] -->|"event poster"| L1["Bank +95<br/>Call receivable −95"]
    E2["② entry: Audit Fees 2<br/>(leg 1)"] -->|"contra rule: Bank"| L2["Bank −2<br/>(contra leg)"]
    E3["③ entry: Mgmt Fee 4.72<br/>(leg 1)"] -->|"contra rule: Fee payable"| L3["Fee payable +4.72<br/>(contra leg)"]
    L1 --> CA["Control accounts<br/>Bank 93 · Fee payable 4.72"]
    L2 --> CA
    L3 --> CA
    ROLE["Roles say which real<br/>account is 'Bank' etc."] -.-> CA

    classDef rec fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef leg fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    class R,E2,E3 rec
    class L1,L2,L3,CA leg
```

---

#### Leg

**What it is:** one change to one account, as part of a transaction. A transaction always has at
least two legs, and together they keep the accounting equation (§2.1) true.

**Worked example (①):** the investor's ₹95L arrives.

| Leg | Account | Change | Side of the equation |
|---|---|---|---|
| 1 | Bank | +95 | assets |
| 2 | Call receivable (the investor's IOU) | −95 | assets |

Assets went +95 and −95, so the equation is unchanged. ✓ The money didn't come from nowhere: it
replaced an IOU that the capital call had already created.

**Why it matters:** if CapHive records only one leg, the books can't add up. That's the whole
problem this note solves.

---

#### Contra leg

**What it is:** the leg that an account entry is **missing**. An `AccountEntry` stores one named
amount, which is one leg. The contra leg is its partner on the other side.

**Worked example (②):** the audit fee.

| | Leg 1: expense | Leg 2: where the money went | Balanced? |
|---|---|---|---|
| **CapHive today** | Professional fees +2 (the uploaded entry) | *nothing* | ✗ The P&L shows a ₹2L cost, but no asset went down. The Balance Sheet is ₹2L out. |
| **With the ledger** | Professional fees +2 (same entry, untouched) | **Bank −2 (contra leg, derived)** | ✓ Assets −2 = capital −2 (the expense reduces profit, §2.4) |

**Why it matters:** the uploaded entry is not changed or copied. The ledger only *adds* its
missing partner, on the fly.

---

#### Control account

**What it is:** a balance-sheet account whose balance is built **entirely from other
transactions' legs**. Nobody types a number into it; it's where the "other sides" collect.

**Worked example (①②③ together):**

| Control account | Legs that land in it | Balance at quarter end |
|---|---|---|
| Bank | +95 (①) −2 (②) | **93** |
| Fee payable | +4.72 (③) | **4.72** |
| Call receivable | −95 (①), plus +100 from the capital call itself | **5** (one investor still owes ₹5L) |

Nobody uploaded "Bank = 93" or "Fee payable = 4.72". They **fall out** of the transactions.

**Programming analogy:** a control account is an **aggregate** (`SUM` over legs grouped by
account). Like a running balance in a wallet app, it's computed from the transaction log, never
stored by hand.

---

#### Role

**What it is:** a named slot that tells the ledger code **which of this fund's accounts** plays a
fixed part. The code knows "put collections in *the bank account*". The role says which account
that is for this fund.

**Worked example:** two funds name their bank account differently.

| Fund | Its account name (FS account) | Role it fills |
|---|---|---|
| Alpha AIF I | "HDFC Current A/c 0123" | **Bank** |
| Beta Ventures LP | "Cash at SVB" | **Bank** |

When ① is posted, the code says "Bank +95". For Alpha that lands in "HDFC Current A/c 0123"; for
Beta it would land in "Cash at SVB".

**Why it matters:** account names are each fund's choice, but the posters are fixed code. A role
is the join between the two: set once per fund, about ten in total (§6.1). If a role is empty, the
fund can't switch the ledger on, and the screen names the missing role.

**Programming analogy:** a role is **dependency injection**. The poster depends on an interface
("a Bank account"), and the fund's configuration binds it to a concrete account.

---

#### Contra rule

**What it is:** a setting on each income or expense account that says **which control account
its contra leg goes to**. It's set once per account, and every entry mapped to that account
follows it.

**Worked example:** Alpha's contra rules.

| FS account | Contra rule (settles against) | Meaning in plain terms |
|---|---|---|
| Professional fees | **Bank** | These bills are paid straight away from the bank |
| Management fee | **Fee payable** | The manager is owed this until a payment is recorded |
| Interest income | **Bank** | Interest lands straight in the bank |

Now follow three entries through the rules:

| Entry uploaded | Mapped to (existing FS mapping) | Contra leg produced |
|---|---|---|
| Audit Fees 2 (②) | Professional fees | Bank −2 |
| Legal Fees 1.5 (*uploaded next month, new name*) | Professional fees (same mapping rule) | **Bank −1.5, automatically**: no new setup |
| Management Fee 4.72 (③) | Management fee | Fee payable +4.72 |

**What if an account has no contra rule?** Its entries have only leg 1, so the FS Balance check
fails and names the account: *"Directors' fees: 0.80 has no contra rule"*. The admin sets the rule
and the check passes.

---

#### Event poster

**What it is:** a fixed piece of code for **one kind of CapHive record** (a call, a payment, a
distribution, a purchase, a sale, a valuation). It reads the record's fields and produces **both
legs**. No contra rule is needed, because the record itself says what happened.

**Worked example (①):** the collection poster.

```
  INPUT  capital_remittance_payments row
           amount_cents  = 95  (₹ lakh, for the example)
           payment_date  = 15 Apr 2026

  RECIPE   Bank             + amount
           Call receivable  − amount

  OUTPUT   Bank +95 · Call receivable −95      (dated 15 Apr 2026)
```

**Event poster vs contra rule:**

| | Event poster | Contra rule |
|---|---|---|
| Works on | a CapHive record in its own table (remittance, distribution …) | an uploaded or formula account entry |
| Produces | both legs | only the missing leg |
| Configured by | roles (which accounts) | a setting per FS account |

---

#### Derived ledger

**What it is:** the legs are **computed every time a statement is built**, straight from the
current records. They are never saved.

**Worked example:** someone notices ① was really ₹90L, not ₹95L, and corrects the remittance
payment in CapHive.

| Step | Derived ledger |
|---|---|
| Before the correction | Bank = 95 − 2 = 93 |
| Admin edits the payment 95 → 90 | *(nothing else to do)* |
| Next time anyone opens the statement | Bank = 90 − 2 = **88**, Call receivable = **10**. Correct immediately. |
| If that quarter's statement was already **locked** | The locked copy keeps 93. The existing "changed since locked" banner appears, so someone decides whether to unlock and regenerate. |

**Programming analogy:** a derived ledger is a **pure function** (or a database view) of the source
tables. It can never be stale, because nothing is cached until the lock.

---

#### Posted ledger

**What it is:** the alternative. A *Generate* step **writes** the legs into journal tables once per
period, and statements read those stored rows. This is the 2026-10-04 plan.

**Worked example: the same correction (① 95 → 90):**

| Step | Posted ledger |
|---|---|
| Before the correction | The stored journal says Bank +95 |
| Admin edits the payment 95 → 90 | **The stored journal still says 95**, so the statements are now wrong |
| Period not yet approved | Someone presses *Regenerate*; the journal is rebuilt with 90 |
| Period already approved | CapHive must detect the difference and propose an **adjustment journal** (Bank −5, Call receivable +5) for an approver |

**Why we chose derived (decided 2026-11-11):** the posted ledger is a second copy of the truth that
must be kept in step with the records. The FS lock already freezes the figures at period end, which is the only
point where a stored copy is needed (§13).

---

#### Manual journal

**What it is:** the **only** kind of leg that is stored. It's a balanced set of legs typed in by a
person, for things that have **no record anywhere in CapHive**. It goes through maker-checker: one
person enters it, a different person approves it.

**Worked example 1, opening balance** *(a separate illustration: the running scenario starts from
nothing, so it has no opening balance)*: a fund switches the ledger on from 1 Apr 2026. Its history
before that date isn't replayed. Instead, the accountant types the audited 31 Mar Balance Sheet as
one journal:

| Account | Leg |
|---|---|
| Bank | +50 |
| Investments at cost | +400 |
| Payables | +5 |
| Contributions | +445 |

Check: assets +450 = liabilities +5 + capital +445 ✓. CapHive refuses to save a manual journal
that doesn't balance.

**Worked example 2, paying the manager:** in ③ the fee was left as *owed*. When the fund pays it,
no CapHive record captures that payment, so the accountant enters:

| Account | Leg |
|---|---|
| Fee payable | −4.72 |
| Bank | −4.72 |

Check: assets −4.72 = liabilities −4.72 ✓. Fee payable is now 0 and Bank is 93 − 4.72 = 88.28.

**Worked example 3, audit adjustment:** in May the auditor says the 31 Mar valuation of PortCo A
was ₹10L too high:

| Account | Leg |
|---|---|
| FV adjustment | −10 |
| Change in unrealised gain | −10 |

| Who | Action |
|---|---|
| Meera (accountant, maker) | Enters it, attaches the auditor's letter |
| Ravi (approver, checker) | Approves it. Meera can't approve her own journal. |
| CapHive | Includes it in every statement covering 31 Mar from then on |

---

#### How the terms fit together

```mermaid
flowchart TB
    subgraph SRC["What CapHive already has"]
        REC["Records<br/>(remittances, distributions,<br/>investments, valuations)"]
        ENT["Account entries<br/>(each = leg 1)"]
    end
    subgraph CFG["Set once per fund"]
        ROLE["Roles<br/>(which account is Bank …)"]
        RULE["Contra rules<br/>(per FS account)"]
    end
    MJ["Manual journals<br/>(the only stored legs)"]
    REC -->|"event poster"| LEGS["Legs"]
    ENT -->|"contra rule → contra leg"| LEGS
    ENT -->|"leg 1 as is"| LEGS
    ROLE -.-> LEGS
    RULE -.-> LEGS
    MJ --> LEGS
    LEGS --> CTRL["Control accounts<br/>(Bank, payables, receivables)"]
    LEGS --> STMT["Statements<br/>(derived ledger: computed on demand)"]
    CTRL --> STMT

    classDef src fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef cfg fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef new fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    class REC,ENT src
    class ROLE,RULE cfg
    class MJ,LEGS,CTRL,STMT new
```

| Term | One-line reminder |
|---|---|
| Leg | One change to one account; transactions have two or more |
| Contra leg | The partner leg an account entry is missing |
| Control account | Bank, payables, receivables: balances built only from legs |
| Role | Which of this fund's accounts plays "Bank", "Contributions" … |
| Contra rule | Per account: where its entries' contra legs go |
| Event poster | Code that turns one kind of record into both legs |
| Derived ledger | Legs computed on demand; never stale |
| Posted ledger | Legs stored per period; must be kept in step |
| Manual journal | Stored, balanced, approved legs for things with no record

---

## 3. Why: what the data shows

> **In plain terms:** CapHive knows the fund's *profit and loss* numbers but not its *bank
> balance, bills owed or money owed to it*. Without those, the Balance Sheet can't balance.

### 3.1 Financial Statements solves reporting, not completeness

The FS module maps fund-level account entries onto typed statement accounts and checks
**assets − liabilities = partners' capital** (the §2.1 invariant). That check can only pass if the
fund's account entries already include every balance-sheet figure: cash, receivables, payables,
investments.

### 3.2 They mostly don't

Fund-level account entries in the production data copy (queried 2026-11-11):

| Entry type | Funds using it | Kind of figure |
|---|---|---|
| Reporting | 45 | Derived figures, not transactions |
| Expense / Non Deal Expense / Deal Expense / Fund Expense | 37 / 13 / 8 / 2 | **P&L, transactional** |
| Capital | 28 | Capital movements |
| Cash In Hand | **21** | A bank balance keyed in by hand |
| Income / Non Deal Income | 20 / 10 | **P&L, transactional** |
| NAV | 20 | The result, not an input |
| Fees / Carry | 15 / 7 | Formula output |
| Portfolio FMV | 4 | Investments at fair value |
| Payables, receivables, TDS payable, investments at cost | **≈ 0** | **Missing** |

Also: **298 of 324 funds are INR**. Indian AIFs are most of the user base, not a later phase.

**What this means:**

- Almost every fund has the **P&L side** (expenses, income, fees): leg 1 of each transaction.
- Almost no fund has the **balance-sheet side** (cash, payables, receivables, cost of investments):
  leg 2.
- So a Balance Sheet built from account entries alone either fails the Balance check or leaves
  lines out. The missing piece is **the other leg of each transaction**, not more reporting.

---

## 4. The idea

> **In plain terms:** for every number CapHive already has, work out the matching change on the
> other side of the equation, using a few rules the fund sets once. Then add everything up.

Every number CapHive knows about falls into one of three groups:

```mermaid
flowchart TB
    subgraph A["1. Transactional account entries"]
        A1["Audit Fees, Bank Charges,<br/>Management Fee, GST on fee,<br/>Interest income, Dividend"]
    end
    subgraph B["2. Money events (own tables)"]
        B1["Calls · collections ·<br/>distribution payments ·<br/>buys · exits · valuations"]
    end
    subgraph C["3. Derived figures"]
        C1["NAV · Reporting ·<br/>Portfolio Allocation ·<br/>percentages"]
    end
    A1 -->|"entry = first leg<br/>contra rule adds the second"| L["Derived legs"]
    B1 -->|"poster builds both legs"| L
    C1 -->|"Excluded in the mapping<br/>(never gets a contra)"| X["Not posted"]
    L --> FS["FS accounts → statements"]

    classDef ok fill:#d4edda,stroke:#2e7d32,color:#000
    classDef no fill:#eeeeee,stroke:#757575,color:#000
    class A1,B1,L,FS ok
    class C1,X no
```

- **Group 1, transactional entries:** the account entry stays the first leg. Its FS account's
  **contra rule** produces the second leg on a control account. Nothing is copied out of
  `account_entries`.
- **Group 2, money events:** an **event poster** reads the record and produces both legs.
- **Group 3, derived figures:** these are *results* of other numbers (NAV is assets − liabilities),
  not transactions. They are *Excluded* in the FS mapping, which already forces that choice through
  its Unmapped list. Giving one a contra would invent cash (risk R1).
- **The proof:** if every transactional figure has a contra, the FS **Balance** check passes by
  construction. If it fails, something is unmapped or has no contra rule, and the screen says which.

**Programming analogy:** today CapHive has a log of half-written transfers (only the "to" side).
The ledger supplies the "from" side using rules, then asserts the conservation invariant.

---

## 5. Optional: statements with or without the ledger

> **In plain terms:** the ledger is an add-on. A tenant that never switches it on, or a fund
> inside a tenant that does, keeps producing financial statements exactly the way it does today.

### 5.1 Two modes per fund

```mermaid
flowchart TB
    T{"Tenant has the<br/>Fund ledger feature?"}
    T -->|"no (default)"| A["Every fund:<br/>Mode A — statements only"]
    T -->|"yes"| F{"Fund has<br/>ledger switched on?"}
    F -->|"no (default)"| A2["This fund:<br/>Mode A — statements only"]
    F -->|"yes"| B["This fund:<br/>Mode B — statements + ledger"]

    classDef a fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef b fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    class A,A2 a
    class B b
```

| | **Mode A: statements only** (today) | **Mode B: statements + ledger** |
|---|---|---|
| Who it suits | Funds whose accountant (Tally, Xero, a CA firm) produces the full books and uploads the figures; funds that only want a P&L and a capital statement | Funds that want CapHive to produce a Balance Sheet that balances from CapHive's own records |
| Where Balance Sheet figures come from | **Uploaded** as account entries (Cash, Payables, Investments at FV …) and mapped | **Derived** from events and contra rules; only opening balances and adjustments are typed in |
| Mapping screen | As today | As today, plus a **contra rule** and optional **tax character** per income/expense/gain account |
| Extra setup | none | Fill the ~10 roles (§6.1), enter the opening balance journal |
| Extra screens | none | Roles, Manual journals, Cash tie-out panel, GL drill-down |
| Balance check | Passes only if every BS figure was uploaded | Passes by construction; a failure names the entry with no contra |
| Cash tie-out | not available | available |
| Calculator code path | **today's, unchanged** | today's + derived legs + manual journals |
| Lock, frozen copy, drift banner, PDF / Excel | as today | as today |

### 5.2 Two levels of switch

| Level | Switch | Default | Who sets it | Effect |
|---|---|---|---|---|
| **Tenant** (entity) | `enable_fund_ledger` permission, the same `flag :permissions` pattern as `enable_derivatives`, `enable_evergreen_funds` | off | CapHive support | Makes the ledger available; changes nothing on its own |
| **Fund** | "Keep a ledger for this fund" in the fund's ledger settings (a new, additive table) | off | Fund admin / accountant | Switches that fund to Mode B |

So a tenant can mix: fund X in Mode A (its CA uploads full figures) and fund Y in Mode B (CapHive
derives them).

### 5.3 Worked example: switching a Mode A fund on

**Fund:** "Alpha AIF I", Mode A since 2025. Its accountant uploads quarterly:

- expenses and income (P&L), mapped to expense/income accounts
- **"Cash In Hand"**, mapped to the account *Bank*
- **"Portfolio FMV"**, mapped to the account *Investments at fair value*

**Problem if the ledger is simply switched on:** the posters *also* produce Bank and Investments
legs. Bank would hold the uploaded cash **plus** the derived cash, counted twice.

**So switching on runs a conflict check first:**

```mermaid
flowchart TB
    S["Admin: Keep a ledger for this fund"] --> C{"Any uploaded entry mapped<br/>to an account that a role<br/>now fills?"}
    C -->|"no"| G["Choose go-live date,<br/>enter opening balance journal"]
    C -->|"yes"| L["List the conflicts:<br/>Cash In Hand → Bank<br/>Portfolio FMV → Investments at FV"]
    L --> R["For each: re-point it<br/>Cash In Hand → bank statement<br/>balance for the cash tie-out;<br/>Portfolio FMV → Excluded<br/>(posters supply it)"]
    R --> G
    G --> ON["Mode B from the go-live date"]

    classDef warn fill:#fff3cd,stroke:#b8860b,color:#000
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class L,R warn
    class ON good
```

| Step | What happens | Result |
|---|---|---|
| 1 | Admin ticks *Keep a ledger for this fund* | Conflict check runs |
| 2 | Two conflicts listed | Switch-on is refused until resolved |
| 3 | *Cash In Hand* re-pointed as the **bank statement balance** for the tie-out; *Portfolio FMV* set to *Excluded* | No figure is counted twice. The uploaded cash now *checks* the derived cash instead of duplicating it. |
| 4 | Go-live date 1 Apr 2026; opening balance journal entered from the audited 31 Mar 2026 Balance Sheet | The ledger starts from a known, balanced position (§8, step 0) |
| 5 | Mode B on | Q1 FY27 statements are derived. **Statements before 1 Apr 2026, locked or draft, are untouched** and stay Mode A. |

### 5.4 Switching a fund off again

| What | Happens |
|---|---|
| Locked statements | Keep their frozen figures; nothing recomputes |
| Draft statements | Recompute in Mode A (no derived legs, no manual journals) |
| Roles, contra rules, manual journals | **Kept**, not deleted, so switching back on restores the ledger as it was |
| Re-pointed mappings (§5.3 step 3) | Stay as they are. The admin re-points them back if uploads are again the source. The screen lists them. |

### 5.5 The guarantee for Mode A

- **No behaviour change.** With the ledger off, `FinancialStatementCalculator` runs today's code
  path. Derived legs and manual journals are never queried.
- **No data change.** The ledger never writes to `account_entries` or the FS mapping. Its own
  tables are empty for Mode A funds.
- **Tested both ways.** Every existing FS Cucumber scenario keeps running in Mode A; Mode B gets its
  own scenarios.

---

## 6. Event posters

> **In plain terms:** each kind of CapHive record (a call, a payment, a sale …) has a fixed recipe
> for the two sides of the equation it changes. The poster applies the recipe.

Each poster reads one kind of record and returns legs for a date range. All fields below already
exist in `db/schema.rb`. Every poster is a grouped sum (`GROUP BY fund_id` + date bucket) and
never loads rows: `capital_remittances` and `capital_distribution_payments` are on the CLAUDE.md
large-table list.

| Event | Source | Fields used | Legs | Why these legs (plain terms) |
|---|---|---|---|---|
| Capital call | `capital_remittances` | `call_amount_cents`, `remittance_date` | Call receivable + · Contributions + | Investors now owe the fund (asset), and that money counts as their capital |
| Collection | `capital_remittance_payments` | `amount_cents`, `payment_date` | Bank + · Call receivable − | Cash arrives; the IOU shrinks by the same amount |
| Distribution | `capital_distribution_payments` | `income_cents`, `cost_of_investment_cents`, `tax_with_fees_cents`, `net_payable_cents`, `reinvestment_cents`, `payment_date` | Distributions − (gross) · Bank − (net) · TDS payable + · (reinvestment → Contributions +) | Investors' capital falls by the gross amount. They get the net in cash; the withheld tax is owed to the government until paid. |
| Buy | `portfolio_investments` | `amount_cents`, `investment_date` | Investments at cost + · Bank − | Cash turns into shares |
| Exit | `portfolio_investments` (sells) | `amount_cents`, `cost_of_sold_cents`, `gain_cents` | Bank + · Investments at cost − · Realised gain ± | Shares turn back into cash; the difference to what they cost is profit or loss |
| Valuation | `valuations` / `portfolio_investments` | change in `valuation_cents`; `unrealized_gain_cents` | FV adjustment ± · Change in unrealised gain ± | The shares are worth more or less on paper; the change is a paper gain or loss |
| Derivatives | already post account entries (`DerivativeLedgerPoster`) | | Treated like any group 1 entry: contra rule | |

### 6.1 Roles a fund must fill

> **In plain terms:** the posters need to know *which* of the fund's own accounts is "the bank",
> "money investors owe us", and so on. A role is that pointer, set once.

| Role | Type | Used by |
|---|---|---|
| Bank | asset | collections, distributions, buys, exits, Bank contra rules |
| Call receivable | asset | calls, collections |
| Investments at cost | asset | buys, exits |
| FV adjustment | asset | valuations, exits |
| Contributions | capital | calls, reinvestment |
| Distributions | capital | distributions |
| Realised gain | gain_loss | exits |
| Change in unrealised gain | gain_loss | valuations, exits |
| TDS payable | liability | distributions (AIF) |
| Fee payable | liability | fee contra rule (optional) |

A fund can't switch to Mode B until every role it uses is filled. That's the same idea as the
2026-10-04 doc's "every posting role must be filled" (D9).

---

## 7. Chart of accounts

> **In plain terms:** every fund names its accounts its own way ("HDFC Current A/c" vs "Cash at
> SVB"). That's fine. Each fund already has its own list of accounts in CapHive, the Financial
> Statement accounts, and that list **is** its chart of accounts. The ledger code never looks at
> names: it writes to fixed **roles**, and each fund says which of its own accounts plays each role.
> What's new is only *help building the list*: starter templates, copying from another fund, and
> creating the few ledger accounts a fund doesn't have yet.

**Short answers:**

| Question | Answer |
|---|---|
| Is a chart of accounts needed? | **Yes.** Every leg has to land in an account, so the fund needs a list of accounts. |
| Do we need to build one? | **No.** It already exists: `financial_statement_accounts`, one set per fund. |
| Can funds have different account heads? | **Yes, and they should.** Roles and contra rules make the ledger work with any names. |
| What's missing? | Starter templates, "copy from another fund", and auto-creating missing control accounts when the ledger is switched on. |

### 7.1 What a chart of accounts is

A **chart of accounts** is the list of every account a fund uses, each with a type. Every leg
(§2.2) must land in exactly one of them.

**Programming analogy:** it's the **schema of the buckets**. Like an enum of allowed account
values per fund, every leg's `account_id` must point at a row in it, and each row's type
(asset, liability …) tells the statements where to print it and which way it adds up.

**Example: Alpha AIF I's chart, grouped by type:**

```mermaid
flowchart TB
    COA["Alpha AIF I<br/>chart of accounts"]
    COA --> A["Assets"]
    COA --> L["Liabilities"]
    COA --> C["Capital"]
    COA --> I["Income"]
    COA --> E["Expenses"]
    COA --> G["Gains / losses"]
    A --> A1["HDFC Current A/c 0123"]
    A --> A2["Drawdown receivable"]
    A --> A3["Investment in unlisted equity – cost"]
    A --> A4["Fair value adjustment"]
    L --> L1["Management fee payable"]
    L --> L2["TDS payable u/s 194LBB"]
    C --> C1["Unit capital contributed"]
    C --> C2["Distributions to unitholders"]
    I --> I1["Interest income"]
    E --> E1["Professional fees"]
    E --> E2["Management fee (incl. GST)"]
    G --> G1["Realised gain on investments"]
    G --> G2["Change in unrealised gain"]

    classDef bs fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef pl fill:#d4edda,stroke:#2e7d32,color:#000
    class A,L,C,A1,A2,A3,A4,L1,L2,C1,C2 bs
    class I,E,G,I1,E1,E2,G1,G2 pl
```

Blue accounts print on the **Balance Sheet**; green ones on the **P&L** (§2.4).

### 7.2 Where it lives today

The chart is the fund's **Financial Statement accounts**, which are already built. Everything
else in the feature points at them:

```mermaid
flowchart LR
    ACC["FS account<br/>(one row = one head)<br/>name · type ·<br/>balance or movement"]
    MR["Mapping rules<br/>(existing)"] -->|"send entries to"| ACC
    LR["Layout rows<br/>(existing)"] -->|"print it on<br/>a statement"| ACC
    RO["Roles<br/>(new)"] -->|"say which head is<br/>Bank, Contributions …"| ACC
    CR["Contra rule<br/>(new, per head)"] -->|"where its other<br/>leg goes"| ACC
    MJ["Manual journal lines<br/>(new)"] -->|"post to"| ACC

    classDef exists fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef new fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    class ACC,MR,LR exists
    class RO,CR,MJ new
```

| Today, it has | Today, it doesn't have |
|---|---|
| One row per head, per fund; names unique within the fund | **Hierarchy** (parent accounts). Not needed: statement layouts already group heads under headings with subtotals. |
| A type (`asset liability capital income expense gain_loss`) | **Account codes** (e.g. Tally ledger names, Xero codes). Not needed for statements; added later with the Tally/Xero push. |
| Balance or movement behaviour (§2.4) | **A starter set.** `FinancialStatementSetup` creates the statements and layouts but no accounts. |
| Created by hand, or drafted by the AI from the fund's last statements and approved by a person | **Copy from another fund.** |

### 7.3 Different funds, different heads: how the ledger copes

The ledger code is written against **roles**, never names. Each fund binds each role to one of its
own heads, once.

```mermaid
flowchart LR
    CODE["Collection poster<br/>(same code for every fund)<br/>Bank + amount<br/>Contributions + amount"]
    CODE --> RA["Alpha's roles"]
    CODE --> RB["Beta's roles"]
    RA -->|"Bank"| A1["HDFC Current A/c 0123"]
    RA -->|"Contributions"| A2["Unit capital contributed"]
    RB -->|"Bank"| B1["Cash at SVB"]
    RB -->|"Contributions"| B2["Partners' capital – contributions"]

    classDef code fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    classDef alpha fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef beta fill:#d4edda,stroke:#2e7d32,color:#000
    class CODE code
    class RA,A1,A2 alpha
    class RB,B1,B2 beta
```

**Worked example:** a ₹95L collection arrives for both funds on the same day.

| | Alpha AIF I (Indian AIF) | Beta Ventures LP (US VC) |
|---|---|---|
| Role *Bank* points at | "HDFC Current A/c 0123" | "Cash at SVB" |
| Role *Contributions* points at | "Unit capital contributed" | "Partners' capital – contributions" |
| Legs produced | HDFC Current A/c 0123 +95 · Unit capital contributed +95 | Cash at SVB +95 · Partners' capital – contributions +95 |
| Balance Sheet prints | "HDFC Current A/c 0123 … 95" | "Cash at SVB … 95" |

Same code, two different charts, and each fund's statements use its own words.

### 7.4 Three kinds of heads

Not every head needs a role. Heads fall into three groups:

| Kind | What it is | How many | Needs | Example |
|---|---|---|---|---|
| **Role heads** | Heads the event posters write to | Fixed: about 10 (§6.1) | Assigned to a role, once | Bank, Contributions, TDS payable |
| **Contra-rule heads** | Income and expense heads that account entries are mapped into | **Any number**, the fund's choice | A contra rule each (§2.8) | Professional fees → Bank; Management fee → Fee payable |
| **Other balance heads** | Assets or liabilities the posters don't know about, filled by manual journals (or by uploads in Mode A) | Any number | Nothing extra | Security deposit, Advance to vendor |

**Worked example: why expense heads need no role.** Fund A has 3 expense heads; fund B has 40
(one per kind of fee). Neither needs a role for them. Each head's contra rule says where its other
leg goes, so the 41st head fund B adds tomorrow works as soon as its contra rule is set.

### 7.5 How a fund gets its chart

Four ways in. Two exist today; two are new. Then switching the ledger on fills any gaps.

```mermaid
flowchart TB
    S{"How does the fund<br/>start its chart?"}
    S -->|"has last year's<br/>statements"| AI["AI draft from the PDF/Excel<br/>(exists), person approves"]
    S -->|"same as a sister fund"| CP["Copy from another fund<br/>(new): heads + contra rules + roles"]
    S -->|"brand new fund"| TP["Starter template<br/>(new): Indian AIF or VC/PE"]
    S -->|"wants full control"| BH["Type heads by hand<br/>(exists)"]
    AI --> EDIT["Rename · add · hide heads"]
    CP --> EDIT
    TP --> EDIT
    BH --> EDIT
    EDIT --> SW{"Switch ledger on?"}
    SW -->|"no"| MA["Mode A: chart used for<br/>statements only (as today)"]
    SW -->|"yes"| GAP["Gap check: every role filled?<br/>Missing control heads →<br/>offer to create them"]
    GAP --> MB["Mode B"]

    classDef exists fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef new fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    class AI,BH,MA exists
    class CP,TP,GAP,MB new
```

**Worked example 1: a brand-new fund from a template.** *Gamma AIF II* has no past statements.

| Step | What the admin does | What CapHive does |
|---|---|---|
| 1 | Picks the **Indian AIF** template | Creates its ~20 heads (§7.6), each with its type, its contra rule, and the roles already assigned |
| 2 | Renames "Bank" to "ICICI Escrow A/c 4471" | Only the name changes; the role stays attached |
| 3 | Hides "Dividend income" (the fund only holds unlisted equity) | Hidden from the statements; kept in the chart |
| 4 | Adds "Stamp duty on units" as an expense head, contra rule *Bank* | Placed under Expenses on the P&L automatically (existing `FinancialStatementSetup.place_account`) |
| 5 | Switches the ledger on | Gap check passes: every role is already filled |

**Worked example 2: an existing Mode A fund switching on.** *Alpha AIF I* built its chart with the
AI draft last year. It has expense, income and capital heads, but no bank or payable heads,
because it never uploaded those figures.

| Step | What happens |
|---|---|
| 1 | Admin ticks *Keep a ledger for this fund* |
| 2 | Gap check: roles **Bank, Call receivable, Investments at cost, FV adjustment, TDS payable** have no head |
| 3 | CapHive offers: *"Create these 5 heads with standard names? You can rename them."* For each, the admin either accepts or points the role at an existing head |
| 4 | Admin accepts 4, and points *Investments at cost* at the existing head "Investments – cost" |
| 5 | The conflict check from §5.3 runs next (uploaded figures that would now be counted twice) |

**Worked example 3: copy from a sister fund.** The client launches *Alpha AIF II* with the same
heads as *Alpha AIF I*. *Copy chart from Alpha AIF I* creates the same heads, contra rules and role
assignments in one step. Fund-specific things are **not** copied: mapping rules (entry names
differ per fund), opening balances and manual journals.

### 7.6 What the two starter templates contain

**R** = assigned to a role automatically. Every head can be renamed, hidden or added to.

| Type | **Indian AIF** (Indian GAAP / Ind AS) | **VC/PE** (US GAAP, ASC 946) | Role |
|---|---|---|---|
| Asset | Bank | Cash | **R** Bank |
| Asset | Drawdown receivable | Capital contributions receivable | **R** Call receivable |
| Asset | Investments – cost | Investments – cost | **R** Investments at cost |
| Asset | Fair value adjustment | Unrealised appreciation on investments | **R** FV adjustment |
| Asset | Interest / dividend receivable | Interest and dividends receivable | |
| Asset | TDS receivable (tax deducted on income received) | *(not used)* | |
| Liability | Accrued expenses | Accrued expenses | |
| Liability | Management fee payable | Management fee payable | **R** Fee payable |
| Liability | TDS payable | *(not used)* | **R** TDS payable |
| Liability | *(not used)* | Due to general partner | |
| Capital | Unit capital contributed | Partners' capital – contributions | **R** Contributions |
| Capital | Distributions to unitholders | Partners' capital – distributions | **R** Distributions |
| Income | Interest income | Interest income | |
| Income | Dividend income | Dividend income | |
| Expense | Management fee (incl. GST) | Management fees | |
| Expense | Professional fees | Professional fees | |
| Expense | Trustee and administration fees | Fund administration fees | |
| Expense | Bank and custody charges | Bank and custody charges | |
| Expense | Stamp duty | Organisation costs | |
| Expense | Other expenses | Other expenses | |
| Gain / loss | Realised gain on investments | Net realised gain on investments | **R** Realised gain |
| Gain / loss | Change in unrealised gain | Net change in unrealised appreciation | **R** Change in unrealised gain |

Templates are **seed data** (a YAML file per template), not code. A third template, e.g. a
category III AIF or a fund of funds, is a new file.

### 7.7 Mode A and Mode B

| | Mode A (statements only) | Mode B (statements + ledger) |
|---|---|---|
| Chart of accounts | Same table, as today | Same table |
| Templates and copy-from-fund | Available (useful for any fund) | Available |
| Roles and contra rules | Not used | Required |
| Gap check / auto-create control heads | Never runs | Runs at switch-on |

---

## 8. Worked example: one AIF quarter

**Fund:** a Category II AIF in Mode B, financial year April–March. **Period:** Q1 FY27,
1 Apr – 30 Jun 2026. All figures in **₹ lakh**.

### Step 0: opening balances (stored, one manual journal)

Keyed from the audited 31 March Balance Sheet. The FS AI-suggestion flow already reads these PDFs.

| Account | Type | 31 Mar 2026 |
|---|---|---|
| Bank | asset | 50.00 |
| Investments at cost | asset | 400.00 |
| FV adjustment | asset | 30.00 |
| Payables | liability | 5.00 |
| Contributions | capital | 450.00 |
| Accumulated P&L | capital | 25.00 |

Check: assets 480.00 = liabilities 5.00 + capital 475.00. ✓

**In plain terms:** the fund has ₹50L in the bank and shares that cost ₹400L but are worth ₹430L.
It owes ₹5L in bills. Investors have put in ₹450L, and the fund has made ₹25L of profit so far.

### Steps 1–6: what happens in the quarter (all already in CapHive)

The **Check** column puts each row through the §2.5 equation: Δassets = Δliabilities + Δcapital.

| # | What happened | CapHive record | Legs derived | Check: Δassets = Δliab + Δcapital |
|---|---|---|---|---|
| 1a | Drawdown: 100 called | remittances | Call receivable +100 · Contributions +100 | +100 = 0 + 100 ✓ |
| 1b | 95 of it collected (one LP short) | remittance payments | Bank +95 · Call receivable −95 | (+95 − 95) = 0 ✓ |
| 2 | Invest in PortCo A | portfolio investment | Investments at cost +120 · Bank −120 | (+120 − 120) = 0 ✓ |
| 3 | Audit fee paid | uploaded entry "Audit Fees" 2.00, contra rule **Bank** | Professional fees +2.00 · Bank −2.00 | −2 = 0 + (−2 expense) ✓ |
| 4 | Management fee + 18% GST, not yet paid | formula entry 4.00 + entry "GST on Mgmt Fee" 0.72, contra rule **Fee payable** | Management fee +4.72 · Fee payable +4.72 | 0 = +4.72 + (−4.72 expense) ✓ |
| 5a | Exit PortCo B: proceeds 60, cost 40 | portfolio investment (sell) | Bank +60 · Investments at cost −40 · Realised gain +20 | (+60 − 40) = 0 + 20 ✓ |
| 5b | Reverse B's earlier unrealised gain of 10 (it's now realised) | valuation history | Change in unrealised −10 · FV adjustment −10 | −10 = 0 + (−10) ✓ |
| 5c | Distribute 50 gross (20 income, 30 return of capital); TDS 10% on the income | distribution payments | Distributions −50 · Bank −48 · TDS payable +2 | −48 = +2 + (−50) ✓ |
| 6 | 30 Jun valuation of the rest: +15 | valuations | FV adjustment +15 · Change in unrealised +15 | +15 = 0 + 15 ✓ |

**Why 5b exists (plain terms):** the 31 March Balance Sheet already counted ₹10L of paper profit on
PortCo B. Selling it turned that into ₹20L of real profit, which *includes* the ₹10L. Without 5b
the ₹10L would be counted twice.

### Derived closing Balance Sheet, 30 Jun 2026

| Line | Working | 30 Jun |
|---|---|---|
| Bank | 50 + 95 − 120 − 2 + 60 − 48 | 35.00 |
| Call receivable | 100 − 95 | 5.00 |
| Investments at fair value | cost (400 + 120 − 40) + FV adj (30 − 10 + 15) | 515.00 |
| **Total assets** | | **555.00** |
| Payables | opening | 5.00 |
| Fee payable | step 4 | 4.72 |
| TDS payable | step 5c | 2.00 |
| **Total liabilities** | | **11.72** |
| Contributions | 450 + 100 | 550.00 |
| Distributions | | (50.00) |
| Accumulated P&L | 25 + (20 − 10 + 15 − 2 − 4.72) = 25 + 18.28 | 43.28 |
| **Total capital** | | **543.28** |
| **Liabilities + capital** | 11.72 + 543.28 | **555.00** ✓ |

Nobody uploaded a Bank, Fee payable, TDS payable or Investments-at-cost figure. Every one was
derived. In Mode A, this fund would have had to upload all of them.

### Step 7: the cash tie-out catches a missing entry

The fund keys in its 30 June bank statement balance as the "Cash In Hand" entry (21 funds already
do this): **34.95**.

```mermaid
flowchart LR
    C["Computed Bank<br/>35.00"] --> D{"Difference<br/>0.05 (₹5,000)"}
    S["Bank statement<br/>(Cash In Hand entry)<br/>34.95"] --> D
    D -->|"≠ 0"| W["⚠ Cash tie-out failed<br/>an outflow is missing<br/>(often bank charges, stamp duty)"]
    W --> F["Admin uploads entry<br/>Bank Charges 0.05<br/>(contra: Bank)"]
    F --> R["Recompute: Bank 34.95<br/>difference 0 ✓<br/>BS still balances, P&L 0.05 lower"]

    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class W bad
    class R good
```

**Why this matters (plain terms):** the Balance check proves the books are *consistent*: every
transaction was recorded with both legs. It can't spot a transaction that was **never recorded at
all**, like a bank charge nobody uploaded. The bank statement is an **independent number** from
outside CapHive, so comparing against it proves the books are *complete*.

**Programming analogy:** the Balance check is an internal invariant (like a checksum over your own
data). The cash tie-out is a **reconciliation against an external source of truth**, like comparing
your local replica's row count with the primary's.

### Step 8: lock

The existing FS lock freezes every figure (`financial_statements.frozen_data`). Later edits to the
underlying records show the existing "changed since locked" banner. The frozen legs of a locked
period are exactly the journals a later Tally/Xero push would send, one per event (2026-10-04
doc, Q10.3).

---

## 9. AIF and VC/PE: settings per fund, not separate code

> **In plain terms:** Indian AIFs and US VC/PE funds do the same bookkeeping with different
> labels, a different year, and a few extra tax lines. Those differences are settings, not
> separate code.

| Concern | Indian AIF | US VC/PE | Where it lives |
|---|---|---|---|
| Financial year | April–March | Calendar year | Existing `financial_statement_settings.fiscal_year_start_month` |
| Capital wording | Unit capital / unitholders' funds; NAV per unit | Partners' capital; LP vs GP split | FS layout labels (existing) |
| Withholding | TDS on income distributed (s.194LBB) → **TDS payable** | Rare | Distribution poster + TDS payable role |
| GST on fees | 18%, usually not recoverable → part of the expense | n/a | An ordinary expense entry with a contra rule |
| Carry | Often paid as distributions on Class B units: a capital movement | Hypothetical carry: LP capital → GP capital, no Balance Sheet effect | A capital-to-capital rule |
| Tax character of income | **Cat I/II pass-through**: income and gains tagged interest / dividend / STCG / LTCG / business income for Forms 64C / 64D | Not needed (K-1s are prepared outside CapHive) | Optional `tax_character` tag on income and gain accounts |
| Accounting standard | Indian GAAP / Ind AS | US GAAP, ASC 946 | Seeded statement templates |

The **tax-character tag** is the one item that's genuinely AIF-specific rather than a label. If
realised gains and income are tagged by character, a 64C-ready split per period comes almost free.

### 9.1 Worked example: pass-through split

Same quarter as §8. Realised gain 20.00 on PortCo B, held more than 24 months (unlisted shares).

| Account | Tax character | Q1 |
|---|---|---|
| Realised gain | LTCG | 20.00 |
| Interest income | Interest | 0.00 |
| Change in unrealised gain | *(not taxable until realised)* | 5.00 |

**The 64C view:** LTCG 20.00 for the quarter. The investor split then comes from the existing
allocation run, which already allocates the realised gain entry to folios. *(Whether the split
reads from the allocation run or from the ledger is open: Q4.)*

**In plain terms:** the AIF doesn't pay tax on this ₹20L; each investor does, on their share. They
need to know it was a *long-term capital gain* (taxed differently from interest), so the fund
labels each income account with its tax type once, and every period's figures come out labelled.

---

## 10. What gets stored

> **In plain terms:** only things a person decides (which account is the bank, how each expense
> is settled) and things with no record anywhere else (opening balances, corrections). Everything
> else is computed.

```mermaid
flowchart LR
    subgraph NEW["New, small, fund-scoped (empty for Mode A funds)"]
        R["Ledger roles<br/>~10 per fund"]
        CR["Account settings<br/>contra rule · tax character"]
        MJ["Manual journals + lines<br/>opening · adjustments ·<br/>paying a payable<br/>(maker-checker)"]
        SET["Ledger settings<br/>on / off · go-live date"]
    end
    subgraph RO["Read only"]
        AE["account_entries<br/>(grouped SQL)"]
        REM["capital_remittances /<br/>_payments"]
        DIS["capital_distribution_payments"]
        PI["portfolio_investments ·<br/>valuations"]
    end
    subgraph EXT["Existing, extended"]
        CALC["FinancialStatementCalculator<br/>+ second figure source<br/>(Mode B only)"]
        PERM["Entity permissions<br/>+ enable_fund_ledger"]
    end
    NEW --> CALC
    RO --> CALC
    PERM -.-> SET

    classDef new fill:#fff7ed,stroke:#c2410c,color:#7c2d12
    classDef ro fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    classDef flag fill:#fff3cd,stroke:#b8860b,color:#000
    class R,CR,MJ,SET new
    class AE,REM,DIS,PI ro
    class CALC,PERM flag
```

| Stored item | Why it must be stored |
|---|---|
| Ledger settings (on/off, go-live date) | Mode A vs B per fund (§5); the date the derived ledger starts |
| Roles | Which of the fund's accounts the posters write to. Chosen by a person once. |
| Contra rule per income/expense account | Which control account settles the entry. Not derivable from data. |
| Tax character per income/gain account | AIF pass-through reporting (§9). |
| Manual journals | Opening balances and adjustments have no source record in CapHive. |
| Bank statement balance | **Nothing new**: reuse the "Cash In Hand" account entry funds already upload. |

### 10.1 ⚠ Changes to existing models: need approval first

| Touch | Options | Lean |
|---|---|---|
| Tenant switch | Append `enable_fund_ledger` to the entity `flag :permissions` list (`entity_enabled.rb`), at the **end** so existing bit positions don't move | Required for §5.2 |
| Contra rule + tax character | Columns on `FinancialStatementAccount`, **or** a side table `ledger_account_settings` | Side table (fully additive) |
| Fund switch | Column on `FinancialStatementSetting`, **or** a new `fund_ledger_settings` table | New table (fully additive) |
| `FinancialStatementCalculator` | Adds a second figure source (derived legs + manual journals), used only in Mode B. Mode A runs today's code path (§5.5). | Required |
| `AccountEntry`, uploads, allocation runs | Untouched | Read only |
| Maker-checker | Reuse `app/packs/funds/maker_checker` for manual journals | Reuse |
| Chart of accounts (§7) | Templates and copy-from-fund **create rows** in the existing `financial_statement_accounts` table (no schema change). Switch-on may auto-create missing control heads there too, after the admin confirms. | Flag: writes data into an existing FS table |

---

## 11. Statements this makes cheap (Mode B)

| Statement | Mode A (today) | Mode B |
|---|---|---|
| Balance Sheet | Balances only if every BS figure is uploaded | Balances by construction |
| P&L | ✓ | ✓ (unchanged) |
| Changes in capital | ✓ | ✓, with contributions and distributions from real events |
| **Cash flow (direct method)** | Not possible | Bank legs grouped by role: contributions, investments, exits, expenses, distributions |
| Schedule of investments | Only funds with a "Portfolio FMV" entry (4) | From the buy / exit / valuation posters, per company |
| GL drill-down | Entry list only | Every leg with its source record (remittance, distribution, entry) |
| Tally / Xero push (later) | n/a | Frozen legs of a locked period |

**In plain terms, the cash flow:** "where did the cash come from and go?" Since every Bank leg is
tagged with the event that made it, grouping them answers it directly: +95 from investors, −120
into PortCo A, +60 from selling PortCo B, −48 to investors, −2 in fees.

---

## 12. Risks

| # | Risk | Example | Mitigation |
|---|---|---|---|
| R1 | **Double counting derived figures** | Giving "Portfolio Allocation" or "NAV" a contra would invent cash | Only income/expense/gain accounts take contra rules; derived types must be *Excluded* (FS Unmapped list enforces the choice) |
| R2 | **Cash vs accrual** (§2.6) | Expense with contra *Payable*: who records the payment? | Default contra **Bank** (most AIFs upload what Tally already paid); accrual opt-in per account, payment via manual journal |
| R3 | **Fees inside drawdowns** | AIF calls the fee with capital (`capital_remittances.capital_fee_cents`) **and** posts a fee entry, so the fee is counted twice in capital | Per-fund setting; needs an E-case before design |
| R4 | **Sign conventions** | Fund stores expenses as negatives (`flip_sign`) | Contra follows the natural sign *after* flip, never the raw sign |
| R5 | **Several bank accounts** | Drawdown account vs operating account | v1: one Bank role; multi-bank later, or a role per account |
| R6 | **Foreign currency** | USD investment in an INR fund | Convert on the event date with the rate FS / derivatives already use (`FxRateResolver`); no FX revaluation in v1 |
| R7 | **Large tables** | Summing distribution payments per period | Grouped SQL only, per CLAUDE.md; never load rows |
| R8 | **Switching on double-counts uploads** (§5.3) | Uploaded "Cash In Hand" mapped to *Bank* plus derived Bank legs | Conflict check refuses switch-on until such mappings are re-pointed |

---

## 13. Decision: derived ledger, not posted

> **In plain terms:** the ledger *recomputes* the legs every time someone opens a statement, so
> there's nothing to keep in sync. It does **not** write them down once per period as a second copy
> of the source records. The only stored legs are manual journals; the FS lock freezes the figures
> at period end.

**Decided:** 2026-11-11, by the product owner.

| | |
|---|---|
| **Problem** | Legs can be computed on demand from CapHive's records (derived) or written as journal rows per period (posted). The 2026-10-04 plan assumed posted (its D10). |
| **Decision** | **Derived.** Legs are computed at statement time from current records. Only manual journals (opening balances, adjustments, paying payables) are stored. The period close is the existing FS lock and frozen copy. |
| **Why** | (1) Nothing to keep in sync: a corrected record shows up immediately. (2) The FS lock already freezes figures at period end, the only point a stored copy is needed. (3) Much smaller build: no journal tables per event, no regenerate, reversal, reclassify or adjustment detection. |
| **Not chosen** | **Posted ledger** (generate → pending → approve → final, with adjustment journals for later changes). Rejected because it duplicates the FS lock and adds a second copy of the truth to maintain. |
| **Accepted trade-offs** | No stored journal per event before lock (legs are visible on screen, frozen at lock). A source change after lock is **flagged** by the existing "changed since locked" banner, not proposed as a ready-made adjustment journal; the accountant enters the adjustment as a manual journal. |
| **Would revisit if** | Auditors require a permanent journal per event before period end, or after-lock corrections must arrive as system-proposed adjustment journals. |
| **Where** | `FinancialStatementCalculator` gains the derived-legs source (Mode B only, §5); manual journals in their own table (§10). |

```mermaid
flowchart TB
    Q{"How are legs<br/>kept?"}
    Q -->|"✓ Derived (chosen)"| D["Computed each time a<br/>statement is built.<br/>Stored: manual journals only.<br/>Period close = FS lock."]
    Q -.->|"✗ Posted (not chosen)"| P["Generate writes journal rows.<br/>Pending → approve → final.<br/>Adjustments for later changes."]

    classDef chosen fill:#d4edda,stroke:#2e7d32,color:#000
    classDef rejected fill:#eeeeee,stroke:#757575,color:#000
    class D chosen
    class P rejected
```

**The comparison behind the decision:**

| | **Derived** (chosen) | **Posted** (2026-10-04 plan, not chosen) |
|---|---|---|
| Stored rows | Manual journals only | Every leg, every period |
| Source fixed before close | Recompute | Regenerate |
| Source changed after close | Existing drift banner on the locked statement | Detection proposes adjustment journals |
| Audit trail of figures | FS frozen copy at lock | Journal rows |
| Push to Tally / Xero | Push the frozen legs at lock | Push the stored journals |
| Build size | Small: posters, roles, contra rules, manual journals, cash tie-out | Large: gem, journals, periods, reversal, reclassify, adjustments |
| Weakness | No journal-level history before lock; drift is only flagged, not proposed as an adjustment | Heavier; re-solves what FS lock and freeze already do |

**Programming analogy:** derived is a **view** (or a pure function of the source tables); posted is
a **materialised table** with its own refresh and invalidation logic. The FS lock already acts as
the snapshot at period end, so the materialised copy buys little.

The FS lock and frozen copy already give the "approved period" that the 2026-10-04 doc asked for
in D10. Posted journals would solve that again.

---

## 14. Decisions this would change

From [`fund_ledger_requirements_questions.md` §1.6](fund_ledger_requirements_questions.md):

| Decision there | What this note proposes | Why |
|---|---|---|
| D5: primary market US funds | **AIF and US VC/PE together**, AIF-first defaults | 298 of 324 funds are INR |
| D7: a separate, general-purpose ledger gem | **In-app**, inside `funds/financial_statements` | FS already supplies the chart, statements and lock |
| D10: generate → pending → approve → locked journals | **Replaced (decided 2026-11-11): derived legs, FS lock as the close** (§13) | Avoids building the close twice |
| D1–D4: book of record per fund, push to external systems | **Unchanged**; the push reads frozen legs | |
| D11: additive, existing models untouched | **Unchanged** (see §10.1) | |
| *(new)* ledger is mandatory for statements | **Optional per tenant and per fund** (§5) | Funds whose CA produces the books keep uploading figures |

These should be recorded as explicit decision changes, not left to drift.

---

## 15. Open questions for the ops team

**For:** CapHive's ops team, who onboard clients and see how their funds are actually run day to
day. **Already decided** (don't answer): derived vs posted ledger, derived chosen 2026-11-11 (§13).

**How to use this:** answer inline under each question. Short answers are fine; "don't know" and
"it varies by client" (name the clients) are useful too. Each question says **why we ask** and
gives a **worked example**. Where a question lists options, pick one or describe what clients
really do. A **💡 Suggested** line is our default if nobody objects; confirm it, change it or
cross it out.

```mermaid
flowchart LR
    A["A. How funds run today<br/>(facts ops knows)"] --> B["B. How the ledger<br/>should behave"]
    B --> C["C. Pilot"]
    A -.->|"answers set the defaults"| D["Contra rules · roles ·<br/>opening balances"]
```

### A. How client funds are run today

**QA1. Who keeps each fund's books today, and who uploads the account entries to CapHive?**

*Why we ask:* Mode A (statements only) suits funds whose CA or fund accountant produces full books
elsewhere. Mode B (ledger) suits funds that want CapHive to produce the Balance Sheet (§5).

*Example:* "Alpha AIF I: books in Tally by an external CA; our ops team uploads quarterly expenses
from the CA's ledger extract." That fund could use either mode. "Beta Fund: books in Tally, CA
uploads a full trial balance each quarter." That one should probably stay in Mode A.

> 💡 **Suggested:** Mode A stays the default; Mode B is offered to funds where nobody uploads the
> balance-sheet side today.
>
> _Answer:_

**QA2. When an expense is uploaded, has it already been paid, or is it a bill that may still be
unpaid?**

*Why we ask:* this sets the default **contra rule** (§2.8). "Paid" means its other side is Bank.
"Billed, unpaid" means its other side is a payable, and someone must later record the payment as a
manual journal (risk R2).

*Example:* the ₹2L audit fee is uploaded on 30 June. If it was paid on 20 June, Bank goes down by
2 and nothing else is needed. If it's paid on 15 July, the 30 June Balance Sheet should show
"Payables 2", with Bank unchanged until July.

| Option | Contra default | Extra work for the fund |
|---|---|---|
| (a) Uploads are always paid amounts | Bank | none |
| (b) Uploads are bills; payment comes later | Accrued expenses (payable) | record each payment |
| (c) Mixed, depends on the expense | set per account | set the rule per account once |

> 💡 **Suggested:** (a) as the default, with (c) available per account.
>
> _Answer:_

**QA3. How many bank accounts does a typical fund have, and what is each used for?**

*Why we ask:* v1 plans a single *Bank* role (risk R5). If funds commonly separate a drawdown
(collection) account from an operating account, one Bank figure can't be checked against two bank
statements.

*Example:* Alpha collects drawdowns in "HDFC Collection A/c" and pays expenses from "HDFC
Operating A/c", moving money between them. One Bank role shows their **total**, so the cash
tie-out needs the **total** of both statements.

> 💡 **Suggested:** one Bank role in v1; the cash tie-out compares against the sum of all the
> fund's bank statements.
>
> _Answer:_

**QA4. Can funds give us a bank statement balance at each quarter end? Do the 21 funds that
upload "Cash In Hand" use it for exactly that?**

*Why we ask:* the **cash tie-out** (§8, step 7) compares the derived Bank with the real bank
balance. We plan to reuse the "Cash In Hand" entry instead of adding a new field.

*Example:* derived Bank 35.00 vs Cash In Hand 34.95 → a ₹5,000 difference, which turned out to be
unrecorded bank charges. That only works if Cash In Hand really is the bank statement balance, not
some other figure (e.g. cash net of payables).

> 💡 **Suggested:** reuse Cash In Hand, and confirm its meaning with each client during setup.
>
> _Answer:_

**QA5. When a drawdown includes the management fee, how is the fee recorded? (risk R3)**

*Why we ask:* many AIFs call capital **and** fees together. The remittance then carries a
`capital_fee_cents` part, and a separate fee entry may also exist. If the ledger counts both, the
fee is counted twice.

*Example:* a call of ₹100L = ₹96L capital + ₹4L fee. The investor pays ₹100L. A "Management Fee 4"
entry is also uploaded.

| Option | Ledger legs | Result |
|---|---|---|
| (a) The whole ₹100L is the investor's capital; the fee entry is the fund's expense | Bank +100 · Contributions +100; Mgmt fee +4 · Bank −4 (or Fee payable +4) | Capital 100, fee expense 4. Correct if the fee comes out of the commitment. |
| (b) Only ₹96L is capital; the ₹4L is collected on the manager's behalf and passed on | Bank +100 · Contributions +96 · Fee payable +4 (then Fee payable −4 · Bank −4 when paid over); the fee entry is **Excluded** | Capital 96. The fee never touches the fund's P&L; the fund only passes it through. |
| (c) It varies by fund (PPM terms) | per-fund setting | |

> 💡 **Suggested:** (c), with (a) as the default; it matches most AIF PPMs, where fees are drawn
> from commitments. Please name any clients that work like (b).
>
> _Answer:_

**QA6. Is GST on the management fee uploaded as its own entry, or included in the fee amount?**

*Why we ask:* either works for the ledger, but the fee note on the statements needs to show it
consistently, and the contra rule must cover both entries.

*Example:* fee ₹4.00L + GST ₹0.72L. As two entries ("Management Fee" 4.00, "GST on Mgmt Fee"
0.72) or one entry ("Management Fee" 4.72)?

> 💡 **Suggested:** either. Both map to the same Management fee account with the same contra rule.
>
> _Answer:_

**QA7. When is the TDS withheld on distributions paid to the government, and where is that payment
recorded today?**

*Why we ask:* the distribution poster puts withheld tax into **TDS payable** (§6). Unless the
payment to the government is recorded, TDS payable grows forever.

*Example:* Q1 distribution withholds ₹2L; it's deposited on 7 July. On 30 June the Balance Sheet
should show TDS payable 2. After 7 July, someone must record "TDS payable −2 · Bank −2" (a manual
journal, unless CapHive already holds the challan).

> 💡 **Suggested:** a manual journal per deposit in v1; an upload template later if volumes are high.
>
> _Answer:_

**QA8. How is carried interest handled in client funds: paid out on Class B units, accrued only on
paper, or both?**

*Why we ask:* paid carry is a capital movement with cash (a distribution to the sponsor's units).
Paper (hypothetical) carry only moves capital between investors, with no cash (§9).

*Example:* exit gain ₹20L, carry 20% = ₹4L. Paid: Distributions (Class B) −4 · Bank −4. Paper:
LP capital −4 · GP/Class B capital +4, Bank unchanged.

> 💡 **Suggested:** paid carry flows through the distribution poster as it is; paper carry is
> reported from the allocation run and not posted in v1.
>
> _Answer:_

**QA9. For a fund switching the ledger on, can the client give us an audited Balance Sheet (or
trial balance) as at the go-live date?**

*Why we ask:* the ledger starts from an **opening balance** manual journal (§2.8, §5.3) instead
of replaying history. Without a reliable opening position, nothing after it will tie out.

*Example:* go-live 1 Apr 2026 → the audited 31 Mar 2026 Balance Sheet is keyed in as one journal.
If only an unaudited one exists, the opening figures may change after the audit (an adjustment
manual journal).

> 💡 **Suggested:** require the latest audited Balance Sheet; a trial balance if available.
>
> _Answer:_

**QA10. Do a client's funds usually share the same account heads? Which starter template would
client funds want: Indian AIF, VC/PE (ASC 946), or something else?**

*Why we ask:* this decides whether "copy chart from another fund" and the two starter templates
(§7.5, §7.6) are worth building, and what goes in them.

*Example:* a manager running *Alpha AIF I* and *Alpha AIF II* with identical heads would copy one
fund's chart to the other in one step. A manager whose CA names heads differently per fund would
use the AI draft or a template instead.

> 💡 **Suggested:** build both templates and copy-from-fund; please list any heads missing from
> §7.6 that client funds always have.
>
> _Answer:_

### B. How the ledger should behave

**QB1. If the cash tie-out shows a difference, should it stop the statement being locked, or just
warn?**

*Why we ask:* a difference means something is missing from CapHive (§8, step 7). Blocking forces
it to be fixed; warning lets a fund lock and explain.

*Example:* derived Bank 35.00 vs bank statement 34.95. Block: the accountant must upload the
₹5,000 bank charge before locking. Warn: the lock popup lists "Cash difference ₹5,000" and the
accountant confirms with a reason.

> 💡 **Suggested:** warn, and require a written reason when locking with a difference over ₹1,000 /
> $10.
>
> _Answer:_

**QB2. When can a fund switch the ledger on: any quarter start, or only at a financial-year
start?**

*Why we ask:* YTD columns on the P&L start at the financial-year start. A go-live on 1 Oct means
the Apr–Sep months of that year aren't in the ledger.

*Example:* go-live 1 Oct 2026 with a 30 Sep opening balance. The Q3 P&L is complete, but the
"YTD Apr–Dec" column only covers Oct–Dec unless the opening journal also carries the Apr–Sep P&L
figures.

> 💡 **Suggested:** any quarter start; the opening journal carries the year-to-date P&L so YTD
> stays complete.
>
> _Answer:_

**QB3. Who prepares Forms 64C / 64D for clients today, and would a per-period tax-character split
from CapHive be used?**

*Why we ask:* the optional **tax character** tag (§9) is only worth building if someone will use
its output.

*Example:* Q1 realised gain ₹20L tagged LTCG → CapHive shows "LTCG 20" for the fund and each
investor's share (from the allocation run). Would the CA or RTA use this, or do they compute it
themselves?

> 💡 **Suggested:** build the tag only if at least one client's CA would use it.
>
> _Answer:_

**QB4. Who would enter and who would approve manual journals at a typical client: client staff,
the client's CA, or our ops team on their behalf?**

*Why we ask:* manual journals need maker-checker (§2.8), meaning two different people. We need
to know who those people are to set the roles.

*Example:* the opening balance journal is typed by our ops team during onboarding and approved by
the client's fund accountant. A TDS deposit journal is typed by the client's CA and approved by
the CFO.

> 💡 **Suggested:** maker = anyone with update access to the fund; checker = the existing
> `:approver` role; never the same person.
>
> _Answer:_

### C. Pilot

**QC1. Which two or three funds should pilot the ledger (Mode B), and which should definitely stay
statements-only (Mode A)?**

*Why we ask:* the first funds should be ones where the answers above are simple: one bank account,
expenses uploaded as paid, an audited opening Balance Sheet, and a bank balance each quarter.

*Example:* "Alpha AIF I: single bank account, CA sends paid-expense extracts and a bank statement
each quarter; good pilot." "Beta Fund: full trial balance uploaded already; stays Mode A."

> _Answer:_
