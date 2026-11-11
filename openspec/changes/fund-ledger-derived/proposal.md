# Fund Ledger (derived) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from switching the ledger on to a locked Balance Sheet that balances.
> **Background reading:** [docs/modules/accounting/minimal_fund_ledger.md](../../../docs/modules/accounting/minimal_fund_ledger.md) — the exploration note this proposal is built from, including an accounting primer for non-accountants (§2) and the ops-team questions (§15).

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Financial Statements can't balance on their own.** The Financial Statements module builds a Balance Sheet from a fund's account entries, but funds upload only one side of each transaction: the expense or the income. Almost nobody uploads the other side (cash, money owed, money due), so the Balance Sheet is out by everything the fund ever spent or earned.
- **The data proves it.** Across production funds, almost every fund uploads expenses and income; almost none upload bank balances, payables, receivables or the cost of investments. Only 21 funds key in a cash figure at all.
- **Most of our funds are Indian AIFs.** 298 of 324 funds are in INR. They also need things a US VC/PE fund doesn't: tax withheld on distributions (TDS), GST on fees, and income labelled by tax type for pass-through reporting.
- **CapHive already knows the other side.** Calls, collections, distributions, investments, exits and valuations are all recorded in CapHive. A small set of rules can work out the missing side of every transaction, instead of asking funds to upload it.

```mermaid
flowchart LR
    U["Fund uploads<br/>Audit Fees ₹2L"] --> PL["P&L: expense +2<br/>capital −2"]
    U -.->|"never recorded"| BK["Bank −2"]
    PL --> BS{"Balance Sheet<br/>balances?"}
    BK -.-> BS
    BS -->|"no: out by 2"| X["Balance check fails"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class BK,X bad
```

---

## What Changes

- **An optional fund ledger**, switched on per tenant (by CapHive support) and then per fund (by the fund's team). Off by default.
- **Funds that leave it off see no change at all.** Their financial statements work exactly as today.
- **For funds that switch it on, CapHive works out the missing side of every transaction**:
  - from each uploaded expense or income, using a one-time rule per account ("audit fees are paid from the bank");
  - from calls, collections, distributions, investments, exits and valuations, using fixed recipes.
- **The Balance Sheet then balances by construction.** If it doesn't, the screen names the account or entry that's missing its other side.
- **A cash check** compares CapHive's bank balance with the bank statement balance the fund already uploads ("Cash In Hand"), so a missing expense can't hide.
- **Manual journals** cover what CapHive has no record of: the opening balance, paying a bill, depositing TDS, an auditor's adjustment. Each one needs a second person to approve it.
- **Help to build the account list**: an Indian AIF and a VC/PE starter template, and "copy from another fund".
- **Indian AIF needs**: TDS owed on distributions, GST inside fees, and an optional tax-type label on income and gain accounts with a per-period summary.
- **Drill-down from any statement line** to every transaction behind it.
- No **BREAKING** changes. Existing statements, uploads, allocation runs and mappings are untouched.

### Key concepts

```mermaid
flowchart TB
    subgraph SET["Set once per fund"]
        CH["Chart of accounts<br/>(the fund's list of accounts)"]
        RO["System accounts<br/>which account is 'Bank' …"]
        CR["Settles against<br/>(per expense / income account)"]
    end
    subgraph DATA["Already in CapHive"]
        AE["Account entries<br/>(one side each)"]
        EV["Calls · collections ·<br/>distributions · investments ·<br/>exits · valuations"]
    end
    MJ["Manual journals<br/>(opening balance, payments,<br/>adjustments — approved)"]
    AE -->|"+ settles against"| SIDES["Both sides of<br/>every transaction"]
    EV -->|"fixed recipes"| SIDES
    MJ --> SIDES
    RO -.-> SIDES
    CR -.-> SIDES
    CH -.-> RO
    SIDES --> FS["Financial statements<br/>+ Balance check + Cash check"]
```

| Concept | What it means for you | Example |
|---|---|---|
| **Ledger mode** | A fund either uses statements only (today) or statements plus the ledger | Alpha AIF I: ledger on; Beta Fund: statements only |
| **Leg** | One side of a transaction; every transaction has at least two | Paying the audit fee: expense +2, bank −2 |
| **Other side** | The leg an uploaded entry doesn't carry; the ledger works it out | "Audit Fees 2" → "Bank −2" |
| **Chart of accounts** | The fund's list of accounts, each with a type; already exists in Financial Statements | "HDFC Current A/c", "Professional fees" |
| **System account** | Which of the fund's own accounts plays a fixed part such as "Bank"; CapHive fills it from its records and journals. Not a user's role (Approver, Company admin), which controls what a person may do | System account *Bank* → "HDFC Current A/c 0123" |
| **Settles against** | A setting on each expense or income account saying where its other side goes | Professional fees → Bank; Management fee → Fee payable |
| **Recipe** | The fixed rule CapHive uses to turn a call, payment, distribution, purchase, sale or valuation into both legs | Collection of 95 → Bank +95, Drawdown receivable −95 |
| **Manual journal** | A set of legs typed by a person, for something CapHive has no record of; must add up to zero and be approved by someone else | Paying the manager: Fee payable −4.72, Bank −4.72 |
| **Opening balance** | The manual journal that records the fund's position on the day before go-live, from its audited Balance Sheet | 31 Mar 2026: Bank 50, Investments 430, … |
| **Go-live date** | The first day of a financial year from which the ledger counts; statements before it stay statements-only | 1 Apr 2026 |
| **Cash check** | CapHive's bank balance compared with the bank statement balance ("Cash In Hand") | 30.28 vs 30.23 → ₹5,000 difference |
| **Tax type** (AIF) | An optional label on income and gain accounts: interest, dividend, short-term or long-term capital gain, business income | Realised gain → LTCG |
| **Drill-down** | From any statement line, the list of every leg behind it, each linked to its source | Bank 30.23 → 9 legs: opening balance, collection, purchase, audit fee … |

**Ledger mode — statements only vs statements plus ledger**

- **What:** a per-fund choice. *Statements only* is how Financial Statements works today; *statements plus ledger* adds the other sides, manual journals and the cash check.
- **Why:** funds whose accountant already produces full books elsewhere (and uploads every figure) don't need the ledger and shouldn't be forced to change.
- **Does NOT cover:** mixing both inside one period. A fund is in one mode from its go-live date.
- **Example:** Alpha AIF I switches on from 1 Apr 2026. Its Q4 FY26 statements (before go-live) stay as they were; Q1 FY27 onward use the ledger.

**Settles against — one rule per account, not per entry**

- **What:** each expense and income account says where its entries' other side goes: the bank (paid straight away) or a payable / receivable (owed, settled later).
- **Why:** set once, so every future entry mapped to the account, including new names, is handled automatically.
- **Does NOT cover:** paying a payable later. That's a manual journal (or, for TDS, the deposit journal).
- **Example:** "Legal Fees 1.5" is uploaded for the first time next month. It maps to *Professional fees* (an existing mapping rule), which settles against Bank, so Bank −1.5 appears with no new setup.

**Manual journal — two people, always balanced**

- **What:** a dated set of lines (account + amount) that must add up to zero, with an optional attachment.
- **Why:** opening balances, payments of bills, TDS deposits and audit adjustments have no record anywhere else in CapHive.
- **Does NOT cover:** editing after approval. A mistake is fixed with **Reverse**, which creates the opposite journal for approval.
- **Lifecycle:** Draft → **Submit for approval** → Approved (or Rejected, back to Draft with a reason).
- **Rules:** the person who prepared it can't approve it; only approved journals count in statements; a journal dated inside a locked statement's period can't be approved until that statement is unlocked.
- **Example:** Meera enters "TDS deposit, 7 Jul 2026: TDS payable −2.00, Bank −2.00" and attaches the challan; Ravi approves it.

**Cash check — proving nothing is missing**

- **What:** at the statement end date, CapHive's derived bank balance is compared with the fund's "Cash In Hand" entry (its bank statement balance).
- **Why:** the Balance check proves the books are consistent; it can't spot a transaction nobody recorded. The bank statement is an independent number.
- **Does NOT cover:** line-by-line bank reconciliation.
- **Example:** CapHive's Bank 30.28, Cash In Hand 30.23 → "Cash check: difference ₹5,000 — an outflow may be missing (bank charges, stamp duty)". Locking is still allowed, with a written reason.

### Flow Diagram

**Producing a Balance Sheet** — today the fund must upload every Balance Sheet figure by hand or the statement doesn't balance; with the ledger, CapHive works them out.

```mermaid
flowchart LR
    subgraph Before
        A1["Upload expenses<br/>and income"] --> B1["Upload bank, payables,<br/>receivables, investments<br/>by hand"]
        B1 --> C1["Generate statements"]
        C1 --> D1{"Balances?"}
        D1 -- "no" --> E1["Hunt for the<br/>missing figure"]
        E1 --> B1
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B1,E1 manual
```

```mermaid
flowchart LR
    subgraph After
        A2["Upload expenses, income<br/>and Cash In Hand"] --> C2["Generate statements"]
        C2 --> W2["CapHive adds the<br/>other side of every<br/>transaction"]
        W2 --> D2{"Balance check +<br/>cash check pass?"}
        D2 -- "no" --> E2["Screen names the<br/>missing piece"]
        E2 --> A2
        D2 -- "yes" --> L2["Lock"]
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class W2,E2 new
```

**Locking a statement** — today every check must pass; with the ledger, a cash difference is a warning that needs a written reason.

```mermaid
flowchart LR
    subgraph Before
        K1["Click Lock"] --> Q1{"All checks pass,<br/>nothing unmapped?"}
        Q1 -- "yes" --> L1["Locked"]
        Q1 -- "no" --> R1["Lock disabled"]
    end
```

```mermaid
flowchart LR
    subgraph After
        K2["Click Lock"] --> Q2{"All checks pass,<br/>nothing unmapped?"}
        Q2 -- "no" --> R2["Lock disabled"]
        Q2 -- "yes" --> C2{"Cash difference?"}
        C2 -- "no" --> L2["Locked"]
        C2 -- "yes" --> W2["Popup: give a reason"]
        W2 --> L2
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C2,W2 new
```

---

## Workflow Journey

> One fund, *Alpha AIF I* (Category II AIF, financial year April–March, figures in ₹ lakh), from "ledger not available" to a locked Q1 FY27 Balance Sheet that balances.

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| **Sam** | CapHive support | Switches the Fund ledger feature on for the client |
| **Meera** | Fund admin (update access to the fund) | Sets up the ledger, enters manual journals, generates statements |
| **Ravi** | Accountant (update access, **approver** role, tagged *Fund accounting*) | Approves manual journals, reviews and locks statements |
| **Priya** | Read-only fund user | Views statements and drill-downs; changes nothing |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Financial Statements set up:<br/>accounts, mapping, layouts"]
        Z2["Accounting allocation run<br/>for the period completed"]
        Z3["Audited Balance Sheet<br/>as at go-live − 1 day"]
    end
    subgraph PA["Part A — once per fund (setup)"]
        A1["A1 Sam turns on<br/>Fund ledger for the client"] --> A2["A2 Meera opens<br/>Financial Statements › Ledger"]
        A2 --> A3{"A3 Chart of accounts<br/>ready?"}
        A3 -- "no" --> A3a["Template / copy from<br/>fund / AI draft"]
        A3a --> A4
        A3 -- "yes" --> A4["A4 Set system accounts"]
        A4 --> A5["A5 Set 'settles against'<br/>(+ tax type) per account"]
        A5 --> A6["A6 Choose go-live date,<br/>enter opening balance"]
        A6 --> A7["A7 Ravi approves<br/>opening balance"]
        A7 --> A8{"A8 Switch on:<br/>gaps or conflicts?"}
        A8 -- "yes" --> A8a["Create missing accounts /<br/>re-point conflicting mappings"]
        A8a --> A8
    end
    subgraph PB["Part B — every quarter"]
        B1["B1 Upload expenses, income,<br/>Cash In Hand (as today)"] --> B2["B2 Manual journals for<br/>payments → Ravi approves"]
        B2 --> B3["B3 Generate statements"]
        B3 --> B4{"B4 Balance + cash<br/>checks pass?"}
        B4 -- "no" --> B5["B5 Drill down, fix:<br/>upload / journal / rule"]
        B5 --> B3
        B4 -- "yes" --> B6["B6 Ravi locks<br/>(reason if cash differs)"]
        B6 --> B7["B7 Download Excel / PDF"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["A record behind a locked<br/>period is corrected"] --> C2["'Changed since locked'<br/>banner (as today)"]
        C2 --> C3["Unlock → regenerate → lock,<br/>or adjustment journal"]
    end
    P0 --> A1
    A8 -- "no" --> B1
    B7 -.-> C1

    classDef today fill:#eeeeee,stroke:#757575,color:#000
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class Z1,Z2,Z3 today
    class A1,A2,A3,A3a,A4,A5,A6,A7,A8,A8a once
    class B1,B2,B3,B4,B5,B6,B7 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Financial Statements set up for the fund | The ledger adds to its accounts and statements | Fund › Financial Statements (exists) |
| Accounting allocation run for the quarter | Statements can only be generated after it (as today) | Fund › Allocations (exists) |
| Audited Balance Sheet as at the day before go-live | Becomes the opening balance journal | Client's auditor / CA |
| A second person with the **approver** role | Manual journals need someone other than the preparer | Entity › Users (exists) |
| "Cash In Hand" uploaded each quarter (recommended) | Feeds the cash check | Account entry upload (exists) |

### Part A — once per fund (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Sam | Entity › Edit › Permissions | Ticks **Fund ledger** | Makes the ledger available to every fund of the client; nothing changes yet | A **Ledger** pill appears on each fund's Financial Statements page, showing "Off" |
| A2 | Meera | Fund › Financial Statements › **Ledger** | Opens the pill | Shows setup status: chart, system accounts, settles-against rules, go-live, opening balance | Checklist of 5 setup items, all "To do" |
| A3 | Meera | Ledger › Chart of accounts › **Start from template** / **Copy from fund** | Picks *Indian AIF* (or copies from Alpha AIF II) | Creates the missing accounts, each with its type, settles-against rule and system account; existing accounts are kept | "18 accounts created, 7 system accounts set" |
| A4 | Meera | Ledger › System accounts | Points any system account not set at an account | Saves the system account | System accounts card: 10 of 10 assigned |
| A5 | Meera | Financial Statements › Mapping › account › **Edit** | Sets **Settles against** (Bank / a payable / a receivable) and, for AIFs, **Tax type** | Saves the rule | The account row shows "Settles against: Bank · Tax type: —" |
| A6 | Meera | Ledger › **Go-live** | Picks 1 Apr 2026, then **Enter opening balance** | Opens a journal form dated 31 Mar 2026 with one line per Balance Sheet account | Opening balance form; Save is disabled until debits and credits net to zero |
| A7 | Ravi | Ledger › Manual journals › Opening balance › **Approve** | Approves | Records Ravi as approver; refuses if Ravi prepared it | "Opening balance approved by Ravi" |
| A8 | Meera | Ledger › **Switch on** | Clicks Switch on | Runs the **gap check** (every system account has an account) and the **conflict check** (no uploaded entry is mapped to an account the recipes now fill) | Either "Ledger on from 1 Apr 2026", or a list of gaps / conflicts with a fix button per row |

### Part B — every quarter

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Account entries › Upload (exists) | Uploads Q1 expenses, income and **Cash In Hand 30.23** | As today | As today |
| B2 | Meera, Ravi | Ledger › Manual journals › **New** | Meera enters "Fee paid to manager, 10 Jun: Fee payable −4.72, Bank −4.72"; Ravi approves | Validates the journal adds up to zero; records preparer and approver | Journal shows "Approved" |
| B3 | Meera | Financial Statements › **Generate** (exists) | Generates Q1 FY27 | Builds statements from mapped entries **plus** every derived leg and approved journal | Draft statements |
| B4 | Ravi | Statement › Checks panel | Reviews checks | Balance, NAV, capital, roll-forward (as today) plus the **cash check** | Checks panel (mockup below) |
| B5 | Ravi | Statement line › **drill-down** | Clicks "Bank 30.28" | Lists every leg behind the line with its source | Leg list; finds no bank charges this quarter |
| B5a | Meera | Account entries › Upload | Uploads "Bank Charges 0.05" (settles against Bank) | — | — |
| B3′ | Meera | Financial Statements › **Regenerate** | Regenerates | Recomputes | Bank 30.23; cash check passes |
| B6 | Ravi | Statement › **Lock** | Locks | Freezes every figure (as today); with a cash difference, asks for a reason first | "Locked on 15 Jul 2026 by Ravi" |
| B7 | Priya | Statement › Download | Excel / PDF | As today, plus a "Ledger" sheet listing legs per account | Files download |

### What you see

**Ledger pill, after setup:**

```
┌─ Alpha AIF I › Financial Statements ─────────────────────────────────────────────┐
│  Statements   Mapping   Layout   Settings   [Ledger]                              │
│                                                                                   │
│  Ledger: ● On from 1 Apr 2026                                [ Switch off ]       │
│                                                                                   │
│  Setup                                   System accounts                                    │
│  ✓ Chart of accounts   22 accounts       Bank ............ HDFC Current A/c 0123  │
│  ✓ System accounts               10 of 10          Drawdown recv ... Drawdown receivable    │
│  ✓ Settles against     14 of 14          Investments cost  Investments – cost     │
│  ✓ Opening balance     approved (Ravi)   FV adjustment ... Fair value adjustment  │
│  ✓ Conflicts           none              Contributions ... Unit capital contrib.  │
│                                          TDS payable ..... TDS payable u/s 194LBB │
│  Manual journals: 2 approved · 0 waiting for approval        [ View journals ]    │
└───────────────────────────────────────────────────────────────────────────────────┘
```

**The quarter's transactions** (all already in CapHive except the two journals):

| Date | What happened | Legs CapHive works out |
|---|---|---|
| 31 Mar | Opening balance (journal) | Bank 50 · Investments cost 400 · FV adj 30 · Payables 5 · Unit capital 450 · Accumulated P&L 25 |
| 1 Apr | Drawdown 3: 100 called | Drawdown receivable +100 · Unit capital +100 |
| 15 Apr | 95 collected | Bank +95 · Drawdown receivable −95 |
| 2 May | Bought PortCo A | Investments cost +120 · Bank −120 |
| 20 May | Sold PortCo B: proceeds 60, cost 40, earlier paper gain 10 | Bank +60 · Investments cost −40 · Realised gain +20 · FV adj −10 · Unrealised −10 |
| 25 May | Distribution 2: gross 50, TDS 2 | Distributions −50 · Bank −48 · TDS payable +2 |
| 30 Jun | Fee formula 4.00 + GST 0.72 (settles against Fee payable) | Management fee +4.72 · Fee payable +4.72 |
| 10 Jun | Fee paid (journal) | Fee payable −4.72 · Bank −4.72 |
| 30 Jun | Upload "Audit Fees 2" (settles against Bank) | Professional fees +2 · Bank −2 |
| 30 Jun | Valuation: remaining holdings +15 | FV adj +15 · Unrealised +15 |

**Checks panel — first draft (bank charges not yet uploaded):**

```
┌─ Checks — Q1 FY27 (1 Apr – 30 Jun 2026) ────────────────────────────────────────┐
│  ✓ Balance            assets 550.28 = liabilities 7.00 + capital 543.28         │
│  ✓ NAV tie-out        543.28 = NAV entry 543.28                                  │
│  ✓ Partners' capital  543.28 = Σ investor capital 543.28                         │
│  ✓ Roll-forward       475.00 + 100.00 − 50.00 + 18.28 = 543.28                   │
│  ⚠ Cash check         CapHive's Bank 30.28 vs Cash In Hand 30.23                 │
│                       difference 0.05 — less cash in the bank than CapHive        │
│                       expects: a payment may be missing (bank charges,            │
│                       stamp duty).                              [ Drill down ]   │
└─────────────────────────────────────────────────────────────────────────────────┘
```

**The arithmetic behind the first draft:**

```
  Bank                  50 + 95 − 120 + 60 − 48 − 4.72 − 2                        =  30.28
  Drawdown receivable   100 − 95                                                   =   5.00
  Investments at FV     cost (400 + 120 − 40) + FV adj (30 − 10 + 15) = 480 + 35   = 515.00
                                                                    Total assets   = 550.28

  Payables 5.00 + Fee payable (4.72 − 4.72) 0.00 + TDS payable 2.00                =   7.00
  Unit capital (450 + 100) 550.00 − Distributions 50.00
    + Accumulated P&L 25 + (20 − 10 + 15 − 4.72 − 2) = 25 + 18.28 = 43.28          = 543.28
                                                     Liabilities + capital         = 550.28 ✓
```

- The Balance check passes: every transaction CapHive knows about has both sides.
- The cash check still fails: the bank statement shows 0.05 less. Something left the bank that CapHive doesn't know about.

**Final Balance Sheet after the fix (see What goes wrong):**

```
  Assets                                     Liabilities and capital
  Bank (HDFC Current A/c 0123)    30.23      Payables                     5.00
  Drawdown receivable              5.00      TDS payable u/s 194LBB       2.00
  Investments at fair value      515.00      Unit capital contributed   550.00
                                             Distributions              (50.00)
                                             Accumulated P&L             43.23
  Total                          550.23      Total                      550.23  ✓
```

### What goes wrong

**Path 1 — a bank charge nobody uploaded (caught by the cash check):**

| # | What happened | What the screen shows | Fix |
|---|---|---|---|
| 1 | The bank deducted ₹5,000 of charges in June; nobody uploaded them | Cash check ⚠: CapHive's Bank 30.28 vs Cash In Hand 30.23, difference 0.05 | Ravi clicks **Drill down** on Bank: 8 legs, no bank charges |
| 2 | Meera uploads "Bank Charges 0.05" (maps to *Bank and custody charges*, settles against Bank) and clicks **Regenerate** | Bank 30.23; Accumulated P&L 43.23; Balance ✓ (550.23 = 7.00 + 543.23); cash check ✓ | — |
| 3 | Ravi locks | "Locked on 15 Jul 2026 by Ravi" | — |
| 3′ | *Alternative:* the difference can't be explained yet | Lock popup asks for a reason; Ravi writes "Bank charges awaited from bank, ₹5,000" | Locked with the reason stored; it shows on the statement |

**Path 2 — switching on with a conflict (step A8):**

- Alpha uploads "Cash In Hand" mapped to the *Bank* account, as it did before the ledger.
- Switch on refuses: "Cash In Hand is mapped to Bank, which the ledger now works out. Bank would count your cash twice."
- Fix button **Use as bank statement balance** re-points Cash In Hand to feed the cash check instead; Switch on then succeeds.

**Path 3 — an expense account with no rule:**

- Meera adds a new account *Directors' fees* and maps "Director Sitting Fees 0.80" to it, but leaves **Settles against** blank.
- Balance check ✗: "Directors' fees: 0.80 has no 'settles against' rule".
- Fix: edit the account, choose Bank, regenerate.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Turn on Fund ledger for the client | Sam (support) | Once per client |
| 2 | Chart of accounts from template / copy | Meera | Once per fund |
| 3 | System accounts + settles-against rules | Meera | Once per fund (and per new account) |
| 4 | Opening balance journal | Meera prepares, Ravi approves | Once per fund |
| 5 | Switch on | Meera | Once per fund |
| 6 | Upload entries + Cash In Hand | Meera | Every quarter (as today) |
| 7 | Payment journals (fees, TDS deposits) | Meera prepares, Ravi approves | Every quarter |
| 8 | Generate, review, lock | Meera, Ravi | Every quarter (as today) |

---

## User Stories

### US-1: Switch the ledger on for a client

**As** CapHive support, **I want** to make the fund ledger available to a client, **so that** their funds can opt in.

**Acceptance criteria:**
- Entity › Edit › Permissions has a **Fund ledger** checkbox, off by default.
- With it off, no fund of the client shows the **Ledger** pill, and every ledger screen and action is refused.
- Turning it on changes no figures; each fund stays statements-only until its team switches it on.

### US-2: Switch the ledger on for a fund

**As** a fund admin, **I want** to switch a fund to statements plus ledger from a go-live date, **so that** CapHive produces a Balance Sheet that balances.

**Acceptance criteria:**
- **Switch on** is enabled only when the chart, system accounts, settles-against rules and an **approved** opening balance are in place.
- The gap check lists every system account not set, offering **Create account** (standard name, editable) or **Use existing**.
- The conflict check lists every mapping rule that sends uploaded entries to a balance-sheet account or to the realised / unrealised gain accounts (the ledger fills those itself), with **Use as bank statement balance** (for Cash In Hand on Bank) or **Exclude**.
- Statements whose end date is before the go-live date are never affected.

### US-3: Set where each account's other side goes

**As** a fund admin, **I want** each expense and income account to say what it settles against, **so that** every entry mapped to it gets its other side automatically.

**Acceptance criteria:**
- The account form has **Settles against**: Bank (default), or any liability or asset account of the fund.
- Accounts of type asset, liability or capital have no settles-against field.
- An income or expense account without the rule makes the Balance check fail with "Directors' fees: 0.80 has no 'settles against' rule".

### US-4: Enter and approve manual journals

**As** a fund admin and an approver, **we want** to record opening balances, payments and adjustments as journals approved by a second person, **so that** the ledger covers what CapHive has no record of.

**Acceptance criteria:**
- A journal has a date, a description, a kind (Opening balance / Payment / Adjustment / Reversal), at least two lines (account + amount) and an optional attachment.
- **Save** is refused unless the lines add up to zero: "Lines add up to 0.30, not zero".
- **Approve** is shown only to approvers who did not prepare it; a direct request by the preparer is refused.
- Only approved journals count in statements. **Reject** returns it to draft with a reason; **Reverse** creates the opposite journal as a new draft.
- A journal dated inside a locked statement's period can't be approved: "Q1 FY27 statements are locked. Unlock them first."
- Only one opening balance journal per fund, dated the day before go-live.

### US-5: Check the cash

**As** an approver, **I want** CapHive's bank balance compared with the bank statement balance, **so that** a missing transaction can't hide.

**Acceptance criteria:**
- With the ledger on and Cash In Hand set as the bank statement balance, every statement shows a **Cash check** row.
- A difference of 1 unit or more shows ⚠ with the difference and a direction hint ("more cash than CapHive expects" / "less").
- Locking with a cash difference asks for a reason (required, ≥ 10 characters), stored with the lock.
- Without a Cash In Hand entry at the end date: "Cash check skipped — no bank statement balance on or before 30 Jun 2026".

### US-6: Drill down from a statement line

**As** any fund user, **I want** to click a statement line and see every leg behind it, **so that** I can explain or fix a number.

**Acceptance criteria:**
- The drill-down lists date, source (entry name, call, distribution, journal…), amount and a link to the source record.
- Its total equals the line on the statement.
- Read-only users can drill down; they can't edit anything from it.

### US-7: Start a chart of accounts quickly

**As** a fund admin, **I want** to start from a template or copy another fund's accounts, **so that** I don't type 20 accounts by hand.

**Acceptance criteria:**
- **Start from template** offers *Indian AIF* and *VC/PE (US GAAP)*; it creates only accounts whose names don't exist yet in the fund, with system accounts and settles-against rules.
- **Copy from fund** lists the funds of the same client the user can update; it copies accounts, system accounts and settles-against rules, never mapping rules, journals or opening balances.

### US-8: Label income by tax type (AIF)

**As** a fund admin of an AIF, **I want** income and gain accounts labelled by tax type, **so that** each period's income is split by type for pass-through reporting.

**Acceptance criteria:**
- Income and gain accounts have an optional **Tax type**: Interest, Dividend, STCG, LTCG, Business income, Not taxable until realised.
- A ledger-on fund's statements show an **Income by tax type** panel and Excel sheet with fund-level totals per type.
- Untagged accounts appear under "Not tagged".

---

## UI Behavior

### Financial Statements › Ledger (new pill)

```
┌─ Alpha AIF I › Financial Statements › Ledger ───────────────────────────────────┐
│  Ledger: ○ Off                                    [ Switch on ] (disabled ⓘ)    │
│                                                                                 │
│  Setup                                                                          │
│  ✓ Chart of accounts   22 accounts        [ Start from template ▾ ] [ Copy… ]   │
│  ✗ System accounts               8 of 10            [ Assign ]                            │
│  ✓ Settles against     14 of 14                                                 │
│  ○ Go-live             not set            [ Set go-live ]                       │
│  ○ Opening balance     not entered        [ Enter opening balance ]             │
└─────────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The pill appears only when the client has Fund ledger on.
- **Switch on** stays disabled until every setup row is ✓; its tooltip names what's missing.
- Each setup row's button opens its form in a Bootstrap modal; saving refreshes only that row (no page reload).
- Switch on / off asks for confirmation in a popup with action-summary cards ("Q1 FY27 onward will include derived legs", "Statements before 1 Apr 2026 are not touched").

### Manual journal form

```
┌─ New manual journal ────────────────────────────────────────────────────── ✕ ┐
│  Date [ 10/06/2026 ]   Kind [ Payment ▾ ]                                     │
│  Description [ Management fee Q1 paid to manager                      ]       │
│                                                                               │
│  Account                          Amount (natural sign)                       │
│  [ Management fee payable ▾ ]     [ −4.72 ]                                   │
│  [ HDFC Current A/c 0123  ▾ ]     [ −4.72 ]                                   │
│  [ + Add line ]                                                               │
│                                                                               │
│  Check: Δ assets −4.72 = Δ liabilities −4.72 + Δ capital 0.00   ✓ balanced    │
│  Attachment [ Choose file ]  invoice_Q1_fee.pdf                               │
│                                          [ Cancel ]  [ Save draft ]           │
└───────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The balance line updates as amounts are typed; **Save draft** is disabled while it shows ✗.
- Amounts are entered in each account's natural sign (as statements show them), with a tooltip explaining it.
- Dates use the user's locale format (`f.date_field`).

### Statement drill-down

```
┌─ Bank (HDFC Current A/c 0123) — Q1 FY27 ────────────────────────────── ✕ ┐
│  Date        Source                                    Amount            │
│  31/03/2026  Opening balance (journal #12)              50.00 (opening)  │
│  15/04/2026  Collections — Drawdown 3                   95.00            │
│  02/05/2026  Purchase — PortCo A                      −120.00            │
│  20/05/2026  Exit — PortCo B                            60.00            │
│  25/05/2026  Distribution 2 (net of TDS)              −48.00            │
│  10/06/2026  Journal #14 — Mgmt fee paid                −4.72            │
│  30/06/2026  Entry — Audit Fees (Professional fees)     −2.00            │
│  30/06/2026  Entry — Bank Charges                       −0.05            │
│                                              Closing    30.23            │
└──────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Opens in a modal; each source links to its record (call, distribution, entry list filtered, journal).
- A line made of more than 200 legs pages them; the total is always shown.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Stored ("posted") journals per transaction, regenerate/approve per period | Not planned — decided derived (see the exploration note §13) |
| Pushing journals to Tally / Xero / QuickBooks | Later phase (uses the frozen legs of locked statements) |
| Cash flow statement, schedule of investments | Later phase (built from the same legs) |
| Several bank accounts with a cash check per account | Later phase; v1 has one Bank system account, compared with the fund's total bank balance |
| Foreign-currency revaluation | Later phase; foreign amounts convert on the transaction date |
| Investor-level tax-type split, Forms 64C / 64D | Later phase; v1 gives fund-level totals |
| Line-by-line bank reconciliation, payables / receivables sub-ledgers (vendors, bills) | Not planned |
| Auto-reversing accruals | Later phase; use **Reverse** by hand |
| LP-facing financial statements | Later phase |
| Changing account entries, uploads or allocation runs | Never — the ledger only reads them |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Fund ledger (entity permission) | On/off, CapHive support only | Off |
| Ledger switch (fund) | Needs: every system account set, every income/expense account with a settles-against rule, an approved opening balance, no conflicts | Off |
| Go-live date | First day of the fund's financial year; refused while a locked statement ends on or after it | — |
| System account | Points at one account of the same fund, of the system account's type (e.g. Bank → asset) | Unassigned |
| Settles against | Income/expense accounts only; target is an asset or liability account of the same fund | Bank |
| Tax type | Income and gain accounts only; one of the listed types or blank | Blank |
| Drawdown fees | "Part of investors' capital" or "Collected for the manager" | Part of investors' capital |
| Manual journal lines | ≥ 2 lines; each account belongs to the fund; lines add up to zero (difference under 0.01) | — |
| Manual journal date | On or after go-live − 1 day; opening balance exactly go-live − 1 day | Today |
| Manual journal attachment | Existing documents upload; up to 10 MB each (a limit the journal sets as the document's owner) | None |
| Lock reason (cash difference) | Required when the cash check shows a difference; 10–500 characters | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Client without Fund ledger | No Ledger pill; statements exactly as today |
| Fund with ledger off | Statements exactly as today, including figures |
| Statement ending before go-live | Built statements-only, as today |
| Statement period spanning go-live | Generate refused: generate up to the day before go-live, or from go-live |
| Entry dated before go-live | Not counted in ledger figures; the opening balance stands in for it |
| Expense uploaded on an account without a settles-against rule | Balance check fails naming the account and amount |
| Distribution with TDS withheld | Bank falls by the net paid; TDS payable rises by the tax; capital falls by the gross |
| Exit of a holding | Bank rises by the proceeds; cost falls; realised gain shows; the earlier paper gain is reversed |
| Valuation change | Investments' fair-value adjustment and the change in unrealised gain move together |
| Manual journal not yet approved | Not in statements; Ledger pill shows "1 waiting for approval" |
| Preparer tries to approve | Approve not shown; a direct request is refused: "You prepared this journal, so someone else must approve it" |
| Journal dated in a locked period | Approve refused until the statement is unlocked |
| Cash In Hand missing at the end date | Cash check skipped, with the reason |
| Cash difference ≥ 1 | ⚠ row; Lock asks for a reason |
| Source record changed after lock | "Changed since locked" banner, as today |
| Ledger switched off | Draft statements regenerate statements-only; locked ones keep their frozen figures; setup and journals are kept |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Derived or posted ledger? | **Derived**: legs worked out each time statements are built; only manual journals are stored; the existing lock is the period close |
| 2 | Mandatory or optional? | **Optional**, per client and per fund; off by default |
| 3 | Separate chart of accounts? | **No**: the Financial Statements accounts are the chart |
| 4 | Default "settles against" for expenses | **Bank** (assumption from ops question QA2 — expenses are usually uploaded once paid) |
| 5 | Fees inside drawdowns | Per-fund setting; default **part of investors' capital** (assumption, QA5) |
| 6 | How many bank accounts | **One Bank system account**; cash check against the total of all bank statements (assumption, QA3) |
| 7 | Bank statement balance | **Reuse the Cash In Hand entry**, re-pointed at switch-on (assumption, QA4) |
| 8 | Cash difference at lock | **Warn and require a reason**, never block (assumption, QB1) |
| 9 | Go-live timing | **First day of a financial year** — simpler than the ops suggestion (any quarter start) because year-to-date columns then never straddle go-live; revisit if clients need mid-year go-live (QB2) |
| 10 | Who approves journals | Anyone with the **approver** role and update access who did not prepare it (assumption, QB4) |
| 11 | Carry | Paid carry flows through distributions; paper carry is not posted (assumption, QA8) |
| 12 | TDS deposit | Recorded as a manual payment journal (assumption, QA7) |

> Rows 4–12 use the 💡 suggested defaults from the ops-team questions in the
> [exploration note §15](../../../docs/modules/accounting/minimal_fund_ledger.md#15-open-questions-for-the-ops-team).
> If ops answers differently, the design changes before build.

---

## Capabilities

### New Capabilities

- `funds/fund-ledger`: ledger mode per client and per fund, system accounts, settles-against rules, recipes for calls/collections/distributions/investments/exits/valuations, drawdown-fee setting, go-live, switch-on gap and conflict checks, switch off, drill-down, tax type.
- `funds/fund-ledger-manual-journals`: manual journals (opening balance, payment, adjustment, reversal) with balance validation, attachments and two-person approval.
- `funds/fund-ledger-chart-of-accounts`: starter templates and copy-from-fund for a fund's statement accounts.

### Modified Capabilities

- `funds/financial-statement-generation`: the statement formula includes derived legs and approved journals for ledger-on funds; a cash check joins the completeness warnings, and locking with a cash difference needs a reason.

---

## Impact

- **Financial Statements pages**: a new Ledger pill; settles-against and tax type on the account form; a cash check row; drill-down on statement lines; template / copy buttons on the chart.
- **The statements calculation**: ledger-on funds add derived legs and approved journals; ledger-off funds compute exactly as today.
- **Entity permissions**: a new Fund ledger checkbox (support only).
- **Reads, never writes**: account entries, capital calls, remittances and payments, distributions and payments, portfolio investments and valuations.
- **New records**: ledger settings, system accounts, account settings, manual journals and lines, journal attachments.
- **Notifications**: journal waiting for approval, approved, rejected; ledger switched on/off — all to internal users only.
- **Excel / PDF**: a Ledger sheet and an Income by tax type sheet for ledger-on funds.

---

## Benefits

1. A Balance Sheet that balances without uploading bank, payables, receivables or investment figures by hand.
2. A cash check that catches missing transactions before statements are locked.
3. Every statement figure explainable to an auditor, line by line, back to its CapHive record.
4. Indian AIF needs (TDS owed, GST in fees, income by tax type) handled without custom templates.
5. New funds set up in minutes from a template or a sister fund.
6. Funds happy with today's statements are not touched.

---

## FAQ

| Question | Answer |
|---|---|
| Who can switch the ledger on? | CapHive support for the client; then a fund admin with update access per fund |
| Does switching it on change any past statements? | No. Statements ending before the go-live date and every locked statement keep their figures |
| Do our uploads change? | No. Keep uploading expenses, income and Cash In Hand as today. Stop uploading figures the ledger now works out (the switch-on conflict check tells you which) |
| Is this a replacement for Tally / Xero? | No. It makes CapHive's own statements balance. A push to those systems is a later phase |
| What if we pay a bill weeks after the expense? | Set that account to settle against a payable, then record the payment as a manual journal when it's paid |
| Can one person enter and approve a journal? | No. The preparer can never approve their own journal |
| What happens if we switch the ledger off? | Draft statements go back to statements-only; locked ones keep their frozen figures; journals and setup are kept, so switching back on restores everything |
| Do investors see any of this? | No. Ledger screens and notifications are for the fund team only |
| Does this cost extra / change billing? | Not part of this change; enabling is a per-client support switch |
| How is it built? | See [design.md](design.md) |

---

## Design Principle for the Next Phase

- **Reuse Financial Statements end to end.** Its accounts are the chart, its calculator produces the figures, its checks, lock, frozen copy, drift banner and downloads stay as they are. The ledger is one more figure source, not a second reporting path.
- **Never write to account entries.** Derived legs are computed in memory and grouped in SQL; the only stored ledger rows are settings and manual journals.
- **Ledger off must be byte-identical to today.** A ledger-off fund must never query a ledger table.
- **Reuse maker–checker.** Manual journals use the existing preparer log and approval rules, not a new approval system.
- **Risks to handle head-on in design:**
  - double counting when uploads already carry figures the recipes now produce (conflict check);
  - unrealised gains on exits (reverse the paper gain once, never twice);
  - fees inside drawdowns;
  - sign conventions (the existing "flip sign" setting);
  - large tables (calls, remittances and distribution payments summed in SQL, never loaded row by row).
