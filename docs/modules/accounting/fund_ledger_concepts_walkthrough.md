# Fund Ledger: the concepts, one at a time

A plain-words summary of the fund ledger, built up one concept at a time, with real examples from the
development database. **Alpha AIF I** (fund 383, "Golden Capital", logged in as Meera Iyer), the fund in the deck
`docs/presentations/fund_ledger/`. Every example and link uses this one fund.

Amounts are in ₹ lakh (L).

For the full mechanism, see [fund_ledger_technical_mechanism.md](fund_ledger_technical_mechanism.md). For each
event's accounting, see [fund_ledger_event_mapping.md](fund_ledger_event_mapping.md).

---

## The picture

```mermaid
flowchart LR
    R["CapHive records<br/>(calls, payments, distributions, trades)"] -->|"fixed rules"| T["Transactions<br/>(worked out on the spot)"]
    U["Uploaded entries<br/>(audit fee, interest…)"] -->|"mapping rules"| T
    J["Journals<br/>(typed by a person)"] --> T
    T --> A["Accounts<br/>(running totals)"]
    A --> S["Statements"]
    S -->|"Generate"| G["Totals saved"]
    G -->|"Lock"| L["Totals frozen + Excel of every line"]
```

**The key insight:**

- **Only three things are actually saved:**
  - CapHive's own records;
  - journals;
  - the statement totals, at Generate and at Lock.
- **Everything in between is worked out again each time someone looks:** transactions, lines and balances.

---

## The concepts

| # | Concept | In plain words | Example |
|---|---|---|---|
| 1 | **Account** | A box with a running total | HDFC Bank, TDS payable |
| 2 | **Account type** | What the box holds: owns (asset), owes (liability), investors' share (capital), earns (income), gains, spends (expense) | Bank is an asset; TDS payable is a liability |
| 3 | **System account** | An account labelled "this is the Bank" (or TDS payable…), so CapHive can fill it automatically | "Bank → HDFC Current A/c 0123" |
| 4 | **Transaction** | One event, with 2 or more lines that balance | "Investors paid 95": Bank +95, Drawdown receivable −95 |
| 5 | **Rule** | Fixed code, one per kind of record, that turns a record into a transaction | Investor-payment rule: Bank up, Drawdown receivable down |
| 6 | **Projection** | The rules run each time someone looks; nothing is saved | No "Bank +95" row exists in the DB, only the payment record |
| 7 | **Grouping** | One transaction per call per payment date; no weekly or monthly roll-up | Payments on 15/04 and 18/04 give two transactions |
| 8 | **Journal** | A manual transaction, and the only kind saved as lines in the DB | Journal #7: manager's fee paid, 4.72 |
| 9 | **Split** | Moves part of a rule's line to an account you choose; changes the label, never the total | Carry 0.50 moved from Management fee payable to Carry payable |
| 10 | **Generate** | Works out and saves each account's totals for a period | Q1 totals saved |
| 11 | **Lock** | Freezes those totals in the DB (`frozen_data`) and files every line in an Excel | Q1: Bank 30.23 frozen |
| 12 | **Changed since locked** | Today's records no longer add up to the frozen totals. CapHive warns; the signed numbers don't change | Courier bill added after Lock: Bank 30.23 → 30.13 |
| 13 | **Holding at cost** | A holding with no valuation yet adds no paper gain; the statements warn | PortCo A in May, before its 30 Jun valuation |

### Where to see them in the app

| Concept | Screen |
|---|---|
| System accounts | Fund → Financials ▾ Statements → **Ledger** tab → *System accounts* |
| Rules and splits | **Ledger** tab → *How each event is recorded* |
| Transactions | **Ledger** tab → **Transactions** (filter by Account or Source) |
| Journals | **Ledger** tab → **Manual journals** |
| Locked figures | **Statements** tab → a locked statement (*Changed since locked* when today's records differ) |

---

## What we decided needs fixing

| Item | Problem | Decision | Status |
|---|---|---|---|
| Changed since locked | Recalculated inside page loads: once per locked statement on the Statements list, and again on every statement page, comparative column and drill-down | A nightly job, plus a "Check now" button, stores the result; screens only read it | Built: `FinancialStatementDriftJob` (nightly 02:15 local + **Check now**), stored in `financial_statements.drift_lines` / `drift_checked_at`; page view = 1 query |
| Holdings not yet valued | "No valuation found" broke the Transactions page, previews and statements | Carry at cost until the first valuation; *Holdings at cost* warning (worked example E91) | Built; Cucumber not run |
| *How each event is recorded* card | Hard to read | Up/down pills, account icons and tooltips, splits under their line, an info message | Built |
| Mapping tab, rules table | "Entries 1, This period ₹0" for an entry worth ₹2,00,000: the amount was for the default preview period (last quarter), and the count was of names, not rows | Column headed with the preview dates; "Entries" renamed "Names"; tooltips | Built |
| Transactions page cost | "Both sides" for one transaction ran 160 queries (312 ms) on fund 383: the page builds every transaction in the range plus the holdings' valuation, then keeps one. About 100 queries value 3 holdings one by one, so a 100-holding fund needs about 2,000 | **1.** "Both sides" and the Source filter build only what they show (small). **2.** Value all holdings in a few grouped queries (medium, shared valuation code). **3.** Reset the holdings cache only when this fund's holdings or valuations change, not any valuation in the company (small) | **1 built** (Both sides: 160 → 2 queries; an account the valuation doesn't touch skips it). **3 built** (cache per fund's holdings and instruments). **2 partly**: the "bought by date" check is one query; `as_of` itself (~13 queries per holding per date) is shared valuation code — still open |
| Settles against is hidden | It is set on the account's edit form (Mapping → Statement accounts → Edit). The Mapping tab shows neither the settles-against nor a missing one, so the two halves of an uploaded entry's transaction ("goes to" and "other side") sit on different screens | Mapping rules table gets an **Other side (settles against)** column; Statement accounts table gets a **Settles against** column with **⚠ Not set** and a **Set** button; ✎ opens the account form at that field and returns to Mapping | Built (Mapping tab) |
| Mapping rules can't be copied | **Copy from fund** (Ledger tab) copies accounts, system accounts, settles-against and tax types, but not mapping rules. Sister funds on the same allocation setup each need their rules made again | Copy mapping rules from a sister fund, together with the chart | Built (Ledger tab → Copy from fund) |
| Any-name *Excluded* rules hide new names | A rule like "Carry · (any name) → Excluded" also catches names the allocation engine produces later. If a new name is a real cost, it is excluded silently | Flag names an any-name *Excluded* rule caught for the first time since the last statement, e.g. "3 new names under Carry since 30/06/2026: check they are working numbers" | Built: warning *New names excluded*, compared with the last locked statement |
| Creating mapping rules and settles against is hard | Three screens (rule form, account form, account edit for settles against) and no guidance on map vs exclude | One "Decide" panel per unmapped name: what is it (cost or income / already recorded / working number), which account, paid or owed, which names, a preview of the two lines; saves the rule and the settles-against together | Parked |
| A rule's flow is hard to picture | The Mapping rules table shows a rule's parts but not what happens to the entries it catches | 💡 on every rule row opens "How this rule works": ① what comes in (entry type, names caught this period, amounts) ② what the rule does (account, settles against or why there is no other side) ③ what goes out (the ledger lines with debit/credit, the statements it appears on, a link to the Transactions page). Built from the page's own calculation: one extra query for the whole page | Built |
| How this was missed | The design's query budget had no row for the Transactions page or the drift check, and "≤ 12 + holdings" left the holdings cost open. The budgets are documents, not tests. Test funds have 1–3 holdings. Dev has no cache | Make budgets executable: a Cucumber step asserting a page's query count, on a fund with many holdings and events; every page and job in the budget table, no open "+ N" terms; N+1 checks include existing code the new paths call | Built: `query_budget.feature` (QB1–QB3) + the four rules in the OpenSpec design schema; not run yet |

---

## 14. Ordinary account

**In plain words:** any account that is not a system account. CapHive's events never write to it; only what you
**upload** or **type** fills it.

```mermaid
flowchart LR
    U["① Uploaded line<br/>Non Deal Expense · Audit Fees · 2 · 30 Jun"] -->|"② mapping rule<br/>Audit Fees → Professional fees"| P["Professional fees<br/>(ordinary account) +2"]
    P -->|"③ settles against<br/>HDFC Current A/c 0123"| B["HDFC Current A/c 0123<br/>(system account) −2"]
```

**"Uploaded" means an AccountEntry**, a row in the existing `account_entries` table, uploaded through the fund's
account entries import. Only fund-level rows count (no investor folio). There are no "ledger entries": the ledger has
no table of its own.

### Where it comes from, where it goes, and its contra leg

| Step | What | Alpha AIF I (fund 383) |
|---|---|---|
| ① **Comes from** | A line someone uploads as an account entry (or a journal someone types) | AccountEntry #1628731 "Non Deal Expense · Audit Fees · ₹2,00,000 · 30/06/2026" |
| ② **Goes to** | The account its **mapping rule** names | Rule "Non Deal Expense · Audit Fees → Professional fees" |
| ③ **Contra leg** | The account named by the **settles-against** rule on that account | Professional fees settles against HDFC Current A/c 0123 → Bank −2 |
| **What happens** | When someone looks, CapHive adds the uploaded lines per rule and adds the contra leg. Nothing is saved | One transaction: Professional fees +2, HDFC Current A/c 0123 −2 |

### All of Alpha AIF I's fund-level entries for Q1

| Entry (30 Jun unless noted) | Goes to (mapping rule) | Contra leg (settles against) |
|---|---|---|
| Non Deal Expense · Audit Fees 2.00 | Professional fees +2.00 | HDFC Current A/c 0123 −2.00 (paid at once) |
| Non Deal Expense · Bank Charges 0.05 | Bank and custody charges +0.05 | HDFC Current A/c 0123 −0.05 |
| Non Deal Expense · Courier Charges 0.10 (28 Jun, uploaded after Lock) | Bank and custody charges +0.10 | HDFC Current A/c 0123 −0.10 |
| Fees · Management Fee 4.00 + GST on Mgmt Fee 0.72 | Management fee +4.72 (rule "Fees · any name") | **Management fee payable** +4.72 (owed, not yet paid) |
| Cash In Hand · Cash In Hand 30.23 | **Excluded**: not a ledger line | None. It is the bank statement balance the cash check compares Bank with |
| Financial Statement · "FS · …" rows | Never read: the statements run writes these itself | — |

- **FS rows exist only in funds that have pressed Generate** on Financial Statements. In the dev DB that is 2 funds
  out of 112 with account entries: fund 383 (90 rows) and fund 346 (30 rows). Every other fund has none, so for them
  the skip does nothing.

- **Paid at once vs owed:** the audit fee's contra leg is the Bank, because it was paid. The management fee's contra
  leg is a payable, because it is owed. Paying it later is a journal (Alpha's journal #7: Management fee payable
  −4.72, HDFC Current A/c 0123 −4.72).
- **Not every upload counts.** An *excluded* rule drops working figures such as the bank statement balance.
- **Nothing uploaded means nothing in the account.** If the audit fee is never uploaded, Professional fees stays 0.

### Step by step: one uploaded entry, one generated entry, then 100

**1. One uploaded entry**

```
Uploaded:        Audit Fees · 2.00 · 30 Jun
Mapping rule:    Audit Fees → Professional fees
Settles against: Professional fees → Bank
Ledger shows:    Professional fees +2.00
                 Bank              −2.00
```

**2. One generated entry.** The allocation engine writes it, but it is still just an entry, handled exactly the same
way. The only question is whether it is a real cost, or a working number.

```
Generated:       Carry · Carry provision · 3.00 · 30 Jun        (a real cost)
Mapping rule:    Carry provision → Carry expense
Settles against: Carry expense → Carry payable
Ledger shows:    Carry expense +3.00
                 Carry payable +3.00   (owed to the GP)

Generated:       Reporting · NAV · 550.00 · 30 Jun              (a working number)
Mapping rule:    Reporting · (any name) → Excluded
Ledger shows:    nothing
```

**3. One hundred entries**

| Group | Rows | Has a mapping rule? | Has a settles-against rule? | What the ledger does | Lock |
|---|---|---|---|---|---|
| A. Audit, bank charges, interest | 50 | Yes, to an account | Yes | Counted, both legs | OK |
| B. Reporting figures (NAV, units, %) | 30 | Yes: *Excluded* | — | Ignored | OK |
| C. Legal fees, never mapped | 10 | **No** | — | Not counted; listed as **Unmapped** | **Blocked** |
| D. Stamp duty, all amounts 0 | 5 | No | — | Ignored, because it is zero | OK |
| E. Courier, mapped to *Courier charges* | 5 | Yes | **No** | Counted on one side only; **Balance check fails** with "Courier charges has no 'settles against' rule" | **Blocked** |

- **To unblock C:** add a rule (to an account, or *Excluded*), then Regenerate.
- **To unblock E:** set Courier charges' settles against (Bank or a payable), then Regenerate.
- **The number of rows doesn't matter:** one rule covers every row with that entry type and name. Thousands of
  generated rows usually need only a handful of *Excluded* rules.

### The limits

- **No mapping rule:** the line is *Unmapped*, and Lock is blocked.
- **No settles-against rule:** the line is one-sided, so the Balance check fails and Lock is blocked.
- **Ordinary asset or liability accounts** (e.g. TDS receivable, Accrued expenses): settles against works only on income and expense accounts, so these are filled by **journals only**
  (known gap G8).
