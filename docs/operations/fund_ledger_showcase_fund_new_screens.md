# The Ledger Showcase Fund on the new screens

A companion to [The Ledger Showcase Fund: a guided tour](fund_ledger_showcase_fund.md). That guide explains the fund, its
ledger and its statements step by step. This one walks through the **same fund on the reworked ledger screens**, showing
for every step **which tab, pill and button to use, and what the screen shows for this fund**.

- **Who it's for:** the same reader as the original: someone new to fund accounting and to CapHive.
- **What to read first:** nothing. Fund, statement and double-entry basics are linked to the original guide's Part 1
  where they're needed, not repeated here.
- **What's real:** every figure, label and state below was read off the new screens for this fund.

> **Every figure ties to a screen.** Each ledger line of this fund has been checked against the figure shown on the
> page it came from (call, remittances, distribution payments, sale, entries, journals, commitments and the fund page):
> [The Ledger Showcase Fund: tick and tie](fund_ledger_showcase_tieout.md). It lists what didn't tie at first and how
> each was fixed, and has a read-only task to re-run the check.

> **Where these screens exist.** Only on the `fund-ledger-simplify` branch, so this guide links to a **development
> server** (`http://localhost:3001`, fund **395**). **Staging (fund 382, used by the original guide) still shows the old
> screens** until this branch is deployed there. The fund is the same in both places; only database ids differ:
>
> | | Development (this guide) | Staging (the original guide) |
> |---|---|---|
> | Fund | 395 | 382 |
> | Journal voucher numbers | #62 – #75 | #21 – #34 (each 41 lower) |
> | Statement sets Q1 / Q2 / October | 18 / 19 / 20 | 9 / 10 / 11 |
> | Preparer / approver | Meera Iyer (413) / Ravi Menon (414) | FM21 User (379) / FM7 User1 (103) |

> **Words and dates.** Like the original, this guide uses the **India site's** words and dd/mm/yyyy dates. The development
> server runs as the **US site**, so its screens say *Cash*, *Journal entries*, *Journal report* and *Close package as
> locked*, and show dates as mm/dd/yyyy (01/04/2026 here is 04/01/2026 there). [§4](#4-words-on-the-two-sites) lists both.

Amounts are in **₹ lakh** (1 lakh = ₹1,00,000) unless they show the ₹ sign, as in the original.

---

## Contents

**Start here**
- [If you know the old screens: read this first](#if-you-know-the-old-screens-read-this-first)
- [What changed from the previous screens, at a glance](#what-changed-from-the-previous-screens-at-a-glance)
- [Concepts index](#concepts-index): every concept, with a link to where it's explained
- [How to read this guide](#how-to-read-this-guide)

**Part 1: The new screens in one picture**
1. [The map: four tabs and a Setup button](#1-the-map-four-tabs-and-a-setup-button)
2. [Where things moved](#2-where-things-moved)
3. [The four sources, on screen](#3-the-four-sources-on-screen)
4. [Words on the two sites](#4-words-on-the-two-sites)

**Part 2: The tour on the new screens**
5. [Setting the ledger up: four questions](#5-setting-the-ledger-up-four-questions)
6. [The Setup page, once the ledger is on](#6-the-setup-page-once-the-ledger-is-on)
7. [Accounts: what fills each account](#7-accounts-what-fills-each-account)
8. [Q1 on the new screens: where each event shows up](#8-q1-on-the-new-screens-where-each-event-shows-up)
9. [Closing Q1 on Close the period](#9-closing-q1-on-close-the-period)
10. [Q2: journal vouchers on the new screens](#10-q2-journal-vouchers-on-the-new-screens)
11. [October: an open period, step by step](#11-october-an-open-period-step-by-step)

**Part 3: Reference**
12. [Every screen, with its link](#12-every-screen-with-its-link)
13. [Refusals: where you meet them now](#13-refusals-where-you-meet-them-now)
14. [What we lose with the new screens](#14-what-we-lose-with-the-new-screens)
15. [Known gaps on this branch](#15-known-gaps-on-this-branch)
16. [Frequently Asked Questions](#16-frequently-asked-questions)

---

## If you know the old screens: read this first

**The one idea:** nothing you learned in [the original guide](fund_ledger_showcase_fund.md) changes. The four sources,
posting rules, mapping rules, offset accounts, journals, checks and locking all work exactly as it explains. What changed
is how the screens are grouped: before, one page per kind of setting or record; now, **one tab per job you do**.

```mermaid
flowchart LR
  subgraph JOB["The job"]
    j1["Close a quarter<br/>(guide §9)"]
    j2["Read the statements"]
    j3["Record what CapHive can't see<br/>(journals)"]
    j4["Understand where a figure<br/>comes from (guide §4)"]
    j5["Set things up once<br/>(guide §8)"]
  end
  subgraph TAB["The tab"]
    t1["Close the period"]
    t2["Statements"]
    t3["Journal vouchers"]
    t4["Accounts"]
    t5["⚙ Setup"]
  end
  j1 --> t1
  j2 --> t2
  j3 --> t3
  j4 --> t4
  j5 --> t5
```

### The original guide's sections, and where you now see them

| In the original guide | What it taught | On the new screens |
|---|---|---|
| [Three words: account entry, mapping rule, offset account](fund_ledger_showcase_fund.md#three-words-to-know-first-account-entry-mapping-rule-offset-account) | An upload → its mapping rule gives line 1 → the account's offset account gives line 2 | **Accounts → Mapping rules** (the rules); the **Other side** column on each account; the **account page → How it's filled** shows all of it for one account (Professional fees: "Rows named Non Deal Expense · Audit Fees come here", paid from HDFC) |
| [The relationship, drawn](fund_ledger_showcase_fund.md#the-relationship-drawn) | How the three fit together | The **Accounts** list draws it per row: *Filled by* icons (where figures come from), *Other side* (where line 2 goes) |
| [The posting rules](fund_ledger_showcase_fund.md#the-posting-rules-what-caphive-works-out-for-each-event) and [how a posting rule works](fund_ledger_showcase_fund.md#how-a-posting-rule-works-inputs-the-steps-outputs) | Fixed recipes for CapHive's own records | **Accounts → How CapHive records events**: one Fixed card per event, with the fund's last real one |
| [System accounts](fund_ledger_showcase_fund.md#system-accounts-the-jobs-the-posting-rules-write-to) | Which account does the Bank job, and the other ten | A badge on the account in **Accounts** (HDFC Current A/c 0123 shows "Bank"); change them in **⚙ Setup → System accounts** |
| [Splits](fund_ledger_showcase_fund.md#splits-how-a-split-changes-a-posted-line) | Move part of a line to another account | Called **Adjustments**: indented under the line they change on How CapHive records events, with **Adjust** |
| [A journal's life](fund_ledger_showcase_fund.md#a-journals-life-draft-to-approved) | Draft → waiting → approved | **Journal vouchers**, opening on your own work: Meera sees her drafts, Ravi what waits for him |
| [From lines to a statement figure](fund_ledger_showcase_fund.md#from-lines-to-a-statement-figure) | Opening + lines = closing | **Account page → Ledger**: HDFC in Q1 runs from ₹95,00,000 to ₹2,30,71,000 Dr, line by line |
| [What each check compares](fund_ledger_showcase_fund.md#what-each-check-compares) | Every check is "A vs B" | **Close the period → step 5** shows exactly that: ledger says, compared with, difference |
| [Time: start date, opening balance, periods and locks](fund_ledger_showcase_fund.md#time-start-date-opening-balance-periods-and-locks) | Locked periods are frozen | **Close the period → Periods**: Q1 and Q2 locked (Check now, Audit support, Unlock), October open |
| [Setting the ledger up: the six steps](fund_ledger_showcase_fund.md#8-setting-the-ledger-up-the-six-steps) | Template, system accounts, offsets, start date, opening balance, conflicts | **⚙ Setup → setup wizard**: four questions (steps 2+3 and 4+5 merged); once on, Setup is a settings list |
| [Closing Q1](fund_ledger_showcase_fund.md#q1-close-step-1-generating-the-statements) (generate, checks, lock with a reason) | The close, step by step | **Close the period**: the same steps, on one page |
| [The Day book and the downloads](fund_ledger_showcase_fund.md#15-the-day-book-and-the-downloads) and the drill-down | Every transaction; the lines behind a figure | **Accounts → All transactions**, and the **trace** you get by clicking a statement figure; both use the same table as the account ledger |

### One quarter end to end (Q1 FY27, fund 395)

| # | What happens | Then (old screens) | Now (new screens) |
|---|---|---|---|
| 1 | **Set up** (guide §8) | Six wizard steps on the Ledger tab | **⚙ Setup → four questions**. Question 2 asks, on one screen, "HDFC Current A/c 0123 is your bank" and paid or owed for each bill (Professional fees paid from HDFC, Management fee owed) |
| 2 | **Events happen** (guide §9, Q1-A to Q1-H) | Read them in the Day book or the drill-down | **Accounts → HDFC Current A/c 0123 → Ledger**: the same eight lines as the guide's "bank, line by line" table, each with its **Type** (Collection, Purchase, Sale, Distribution, Upload, Payment) and the other side under **Particulars** |
| 3 | **A bill is uploaded** (guide §4, Source 2) | The Mapping tab | **Accounts → Professional fees → How it's filled**: the mapping rule and "paid from HDFC" side by side — the guide's three-step picture on one screen |
| 4 | **The manager is paid** (JV #65) | A blank Debit / Credit grid | **Journal vouchers → New → "What happened?" → Paid the manager**: it fills Management fee payable and HDFC, shows each balance before → after (₹5,90,000 → ₹0), and Ravi approves with a popup that says what approving does |
| 5 | **Close Q1** (guide §9 close steps) | This period card on one tab, Lock on the statement page | **Close the period**: step 3 the bank reconciliation with the ₹10,000 as a "not explained" row; step 5 the checks as A vs B; step 6 Lock, asking for the reason exactly as the guide describes |
| 6 | **Read a figure** (guide §15) | The drill-down popup | Click HDFC's figure on the Q1 Balance Sheet: the trace shows the path Balance Sheet → Bank Accounts → HDFC, subtotals by source, then the lines, ending at ₹2,30,71,000 |

### What will feel different at first

| The original guide's word | On the new screens |
|---|---|
| Offset account | **Other side** |
| Posting rules | **How CapHive records events** |
| Split | **Adjustment** |
| Conflict | **Counted twice** |
| Mapping tab | **Accounts** (the rules: **Mapping rules** pill) |
| Ledger tab | Gone: its pieces are on the tabs by job ([§2](#2-where-things-moved) lists every old place and its new home) |

- The guide's word is in the **tooltip** of each new label.
- On the India site the wording follows **Tally**: Particulars, Books beginning from, balances with **Dr / Cr**.

---

## What changed from the previous screens, at a glance

**In one line:** every ledger concept and calculation is the same; the screens are organised by the job people do, the
names are plainer, and journals gain a voucher type. The details are in the tour below; this is the summary.

### Navigation

| Before | Now |
|---|---|
| Statements · Mapping · Layout · Settings · Ledger → Overview · Day book · Journal vouchers · Settings (9 places, two called Settings) | Ledger on: **Close the period · Statements · Journal vouchers · Accounts** + **⚙ Setup** |
| Funds without the ledger: Statements · Mapping · Layout · Settings | **Statements · Accounts** + ⚙ Setup (one design for every fund) |
| — | Accounts pills: Accounts · Mapping rules · How CapHive records events · All transactions |

### Screen by screen

| Screen | What changed |
|---|---|
| **Close the period** (new home, replaces the Overview) | Six steps; done ones collapse to one line, open ones say what to do. Bank reconciliation as per books / not yet in the bank / as per bank. Checks as "A vs B". A continuity break offers both ways out. Periods list with Check now, Audit support, Unlock |
| **Accounts** (was Mapping) | Grouped by Tally group (India) or account class (US); *Filled by* and *Other side* columns; Dr/Cr in India; the posting-rules note at the top |
| **Mapping rules** pill | For review (today's Unmapped) · Placed · Excluded; Excluded says what each upload is kept for |
| **How CapHive records events** (was the posting rules card) | One Fixed card per event, adjustments under the line they change, the fund's last real event |
| **Account page** (new) | Ledger (default) · How it's filled · Settings |
| **One lines table** | Account ledger, the trace on a statement and All transactions (was Day book): Date · Particulars · Type · No. · Debit · Credit · Balance |
| **Statement page** | Checks panel → one expandable line on ledger funds (ledger-off funds keep the full panel) |
| **Journal vouchers** | Opens on your own work (Needs my approval / My drafts); new entries start from "What happened?"; popups say what Approve, Reject and Reverse do |
| **Setup** | Four questions while off; one settings list once on |

### Names on screen

| Concept | Before | Now |
|---|---|---|
| Mapping rules | Mapping rules | **Mapping rules** · uploaded entries → accounts |
| Posting rules | Posting rules | **How CapHive records events** |
| Offset account | Offset account / settles against | **Other side** |
| Split | Split | **Adjustment** |
| Conflict | Conflicts | **Counted twice** |
| India-site words | — | Tally's: Particulars, Books beginning from, Dr/Cr (US: Xero / QuickBooks words, [§4](#4-words-on-the-two-sites)) |

### Data and behaviour

- **Journal voucher types:** Payment, Receipt, Journal and **Contra** (money moved between the fund's own bank accounts),
  beside Opening balance and Reversal. Old "Adjustment" journals show as Journal; the Excel import accepts the new types.
  No migration.
- **Redirects:** old links (Overview, old wizard steps) land on the new pages; fixing a conflict, changing a system account,
  saving settings and switching on or off return to the page you came from.

### Unchanged

Posting rules, mapping rules, offset accounts, the 11 system accounts and splits; lines worked out each time, never
stored; journals approved by a second person; start date, opening balance, checks, locking with a reason, continuity
and audit support.

What the new screens give up is in [§14](#14-what-we-lose-with-the-new-screens); what isn't finished is in
[§15](#15-known-gaps-on-this-branch).

---

## Concepts index

Each concept links to where **this** guide shows it on screen; the last column links to the original guide's explanation.

| Concept | Where to see it on the new screens | Explained in the original |
|---|---|---|
| Fund words (commitment, call, distribution, TDS, carry, NAV) | — | [The words](fund_ledger_showcase_fund.md#the-words) |
| Balance Sheet, P&L, the close | [Close the period](#9-closing-q1-on-close-the-period) | [Financial statements](fund_ledger_showcase_fund.md#2-financial-statements-in-five-minutes) |
| Double entry, debit and credit | [One account's ledger](#one-account-ledger-first) | [Double entry](fund_ledger_showcase_fund.md#3-double-entry-in-five-minutes) |
| Account entry (upload) and mapping rule | [Mapping rules](#mapping-rules) | [Three words to know first](fund_ledger_showcase_fund.md#three-words-to-know-first-account-entry-mapping-rule-offset-account) |
| Other side (offset account) | [Accounts, Other side column](#the-accounts-page) and [How it's filled](#one-account-ledger-first) | [Offset account](fund_ledger_showcase_fund.md#three-words-to-know-first-account-entry-mapping-rule-offset-account) |
| The four sources | [The four sources, on screen](#3-the-four-sources-on-screen) | [The four sources](fund_ledger_showcase_fund.md#the-four-sources-and-who-does-what) |
| Posting rules (How CapHive records events) | [How CapHive records events](#how-caphive-records-events) | [The posting rules](fund_ledger_showcase_fund.md#the-posting-rules-what-caphive-works-out-for-each-event) |
| System accounts (the jobs) | [Setup page](#6-the-setup-page-once-the-ledger-is-on) and the job badges on [Accounts](#the-accounts-page) | [System accounts](fund_ledger_showcase_fund.md#system-accounts-the-jobs-the-posting-rules-write-to) |
| Adjustments (splits) | [How CapHive records events](#how-caphive-records-events) | [Splits](fund_ledger_showcase_fund.md#splits-how-a-split-changes-a-posted-line) |
| Worked out, never stored | [The trace panel](#the-trace-panel-where-a-figure-comes-from) | [Worked out each time](fund_ledger_showcase_fund.md#worked-out-each-time-never-stored) |
| Journal vouchers and their types | [Q2: journal vouchers](#10-q2-journal-vouchers-on-the-new-screens) | [A journal's life](fund_ledger_showcase_fund.md#a-journals-life-draft-to-approved) |
| Maker–checker | [The journal lists for Meera and Ravi](#the-journal-list-opens-on-your-own-work) | [CapHive's ledger words](fund_ledger_showcase_fund.md#5-caphives-ledger-words) |
| Bank reconciliation (cash reconciliation) | [Close step 3](#step-3-bank-reconciliation-as-per-books--as-per-bank) | [What each check compares](fund_ledger_showcase_fund.md#what-each-check-compares) |
| Checks as "A vs B" | [Close step 5](#step-5-the-checks-as-a-vs-b) | [What each check compares](fund_ledger_showcase_fund.md#what-each-check-compares) |
| Locking, lock reason, audit support | [Close step 6 and the Periods list](#step-6-lock-and-the-periods-list) | [Time and locks](fund_ledger_showcase_fund.md#time-start-date-opening-balance-periods-and-locks) |
| Continuity | [Close step 5](#step-5-the-checks-as-a-vs-b) | [Time and locks](fund_ledger_showcase_fund.md#time-start-date-opening-balance-periods-and-locks) |
| Day book | [All transactions](#all-transactions-the-day-book) | [The Day book](fund_ledger_showcase_fund.md#15-the-day-book-and-the-downloads) |

---

## How to read this guide

- **Part 1** is the map: what's on each tab, where every old screen went, and which words each site uses.
- **Part 2** follows the fund in the same order as the original guide: setup, Q1, its close, Q2, October.
- **Part 3** is reference: links, refusals, losses, gaps, FAQs.

Each tour step uses the original's layout, plus one line saying where to look:

| Label | What it tells you |
|---|---|
| **On screen** | The tab → pill → button, and a link |
| **Context** | Where things stand before the step |
| **What we did** | The clicks, or the real-world event |
| **Why** | The business reason |
| **What happened** | What the screen now shows, with this fund's figures |
| **If it's refused** | What CapHive says, and where |

---

# Part 1: The new screens in one picture

## 1. The map: four tabs and a Setup button

**The idea:** the old Ledger had nine places to go (five tabs plus four pills, two of them called Settings). The new
screens are organised by the **job** you're doing, not by the object in the database.

```mermaid
flowchart LR
  subgraph TABS["Financial Statements · Ledger Showcase Fund"]
    C["Close the period<br/>(ledger on)"]
    S["Statements"]
    J["Journal vouchers<br/>(ledger on, or a journal exists)"]
    A["Accounts"]
  end
  G["⚙ Setup<br/>(button, top right)"]
  A --> A1["Accounts"]
  A --> A2["Mapping rules"]
  A --> A3["How CapHive records events<br/>(ledger on)"]
  A --> A4["All transactions<br/>(ledger on)"]
```

| Tab | The job | What's on it | Fund 395 today |
|---|---|---|---|
| **Close the period** | Close a quarter or month | Six steps for the newest period, a Periods list on the right | October 2026, draft, 3 of 6 steps done |
| **Statements** | Read and download statements | The statement sets; each one with its checks in one line, every figure traceable | Q1 and Q2 locked, October draft |
| **Journal vouchers** | Record what CapHive has no record of | Opens on *your* work: drafts for a preparer, approvals for an approver | 1 waiting (JV #73), 2 drafts, 10 approved |
| **Accounts** | See and arrange the accounts | Accounts · Mapping rules · How CapHive records events · All transactions | 21 accounts, 9 mapping rules, 4 adjustments |
| **⚙ Setup** | Set up once, change rarely | Ledger on/off, the setup answers, layouts, settings, system accounts | Ledger on from 01/04/2026 |

- **Funds without the ledger** get the same design minus the ledger: **Statements · Accounts** and ⚙ Setup.
- **The ledger's state** sits beside ⚙ Setup in the page header: *Ledger on from 01/04/2026*.
- **The Journal vouchers tab carries a count** of journals waiting for approval (1 for this fund).

## 2. Where things moved

| Old screen (staging today) | New home |
|---|---|
| Ledger → **Overview**: This period card | **Close the period** tab |
| Ledger → Overview: status, Switch on / off, Setup card | **⚙ Setup** → Ledger |
| Ledger → Overview: System accounts card | **⚙ Setup** → System accounts |
| Ledger → Overview: Conflicts, accounts without an offset account | **⚙ Setup**, and one "needs you" line on **Accounts** |
| Ledger → Overview: Posting rules · how each event is recorded | **Accounts → How CapHive records events** |
| Ledger → Overview: stat cards | Gone (the journal count is on the Journal vouchers tab) |
| Ledger → **Day book** | **Accounts → All transactions** |
| Ledger → **Journal vouchers** | **Journal vouchers** tab |
| Ledger → **Settings** | **⚙ Setup** → Ledger settings, Balance as per bank |
| **Mapping** tab: accounts | **Accounts** tab |
| Mapping tab: rules and Unmapped entries | **Accounts → Mapping rules** (For review · Placed · Excluded) |
| Account **Edit** form | The account page's **Settings** tab |
| **Layout** tab | **⚙ Setup** → Layouts |
| **Settings** tab (statements) | **⚙ Setup** → Statement settings |
| Statement page: Checks panel | A small *Checks* card on the statement, with *Show checks*; the full detail on **Close the period** |
| The drill-down popup | The **trace panel**: drill path, subtotals by source, the same lines table as every ledger |
| Six-step setup wizard | **Four questions** (⚙ Setup → Review setup answers) |
| Old links (Overview, old wizard steps) | Redirect to their new home |

## 3. The four sources, on screen

The original guide explains the [four places a figure comes from](fund_ledger_showcase_fund.md#the-four-sources-and-who-does-what).
The new screens show them with the same icon everywhere:

| Source | Icon (badge colour) | Where you see it |
|---|---|---|
| CapHive records | building (blue) | *Filled by* on Accounts; **Type** column of every ledger (Collection, Purchase, Sale, Distribution…); How CapHive records events |
| Uploads | upload arrow (grey) | *Filled by*; **Type: Upload**; Mapping rules |
| Journal vouchers | notebook (green) | *Filled by*; **Type: Payment / Receipt / Journal / Contra / Reversal / Opening balances** |
| Adjustments (splits) | split arrows (neutral) | *Filled by*; indented under the line they change on How CapHive records events |

```mermaid
flowchart LR
  R["CapHive records"] --> L["Lines<br/>(worked out each time)"]
  U["Uploads"] --> L
  J["Journal vouchers"] --> L
  D["Adjustments"] --> L
  L --> AP["Each account's Ledger tab"]
  L --> TP["The trace panel on a statement"]
  L --> AT["All transactions"]
  L --> ST["Statement figures"]
```

All three views of lines (an account's Ledger, the trace panel, All transactions) now use **one table**: Date ·
Particulars (the account on the other side) · Type · No. · Debit · Credit · Balance, with a subtotals-by-source line on top.

## 4. Words on the two sites

One label per site; the accounting term is in the tooltip.

| India site (this guide) | US site (the development server) |
|---|---|
| Bank (the Bank job) | Cash |
| Journal voucher (JV) | Journal entry (JE) |
| Day book | Journal report |
| Bank reconciliation | Cash reconciliation |
| Audit support as locked | Close package as locked |
| Narration | Description |
| Contra (voucher type) | Transfer |
| TDS | Withholding tax |
| Account groups: Bank Accounts · Current Assets · Investments · Current Liabilities · Duties & Taxes · Capital Account · Indirect Incomes · Indirect Expenses | Cash and bank · Current assets · Investments · Liabilities · Taxes payable · Equity · Revenue · Expenses |
| Balances with **Dr / Cr** (₹2,30,71,000 Dr) | Balances as + / − |
| Dates dd/mm/yyyy | Dates mm/dd/yyyy |

> The setup wizard's labels ("Books beginning from", "Opening balances", "Balance as per bank") are India wording on both
> sites for now; see [Known gaps](#15-known-gaps-on-this-branch).

---

# Part 2: The tour on the new screens

## 5. Setting the ledger up: four questions

**On screen:** ⚙ Setup → **Review setup answers** (while the ledger is off: **Start setup** / **Continue setup**).
[Open the wizard](http://localhost:3001/fund_ledger_setup?fund_id=395&step=review).

**The idea:** the original's [six steps](fund_ledger_showcase_fund.md#8-setting-the-ledger-up-the-six-steps) become four
questions on one page. The open question shows in full; answered ones collapse to one line with **Change**.

```mermaid
flowchart LR
  Q1["1 Which accounts?<br/>(old step 1)"] --> Q2["2 Your bank, and is each<br/>bill paid or owed?<br/>(old steps 2 + 3)"]
  Q2 --> Q3["3 Books beginning from,<br/>and opening balances<br/>(old steps 4 + 5)"]
  Q3 --> Q4["4 Anything counted twice?<br/>then Switch on<br/>(old step 6)"]
```

For fund 395 the page says **"4 of 4 answered"**, with these one-line summaries:

| Question | Summary on screen |
|---|---|
| 1 · Which accounts? | 21 accounts on the statements |
| 2 · Your bank, and is each bill paid or owed? | HDFC Current A/c 0123 · 5 paid from the bank, 1 owed |
| 3 · Books beginning from, and opening balances | From 01/04/2026 · opening balances approved by Ravi Menon |
| 4 · Anything counted twice? | The ledger is on from 01/04/2026. Nothing is counted twice |

### Question 1: Which accounts?

- **Context:** the fund already had four accounts from its statements-only past.
- **What we did:** chose the **Indian AIF template**. The other choices are *copy another fund* or *keep these accounts*.
- **Why:** it makes a standard chart of accounts in one click and gives every CapHive job an account.
- **What happened:** 21 accounts added, 3 of the fund's own kept, 5 unused ones removed (the original's
  [step 1](fund_ledger_showcase_fund.md#step-1-accounts-from-the-indian-aif-template)).

### Question 2: Your bank, and is each bill paid or owed?

- **Context:** the posting rules need to know which account is the bank; every uploaded bill needs a second side.
- **What we did:** picked **HDFC Current A/c 0123** as the bank (renamed from Cash at bank). The other ten jobs are
  folded under "other accounts CapHive fills" and were already right. In the paid-or-owed table: Professional fees, Bank
  and custody charges, Deal and exit costs, Interest income and Dividend income **paid from the bank**; Management fee
  **owed** in Management fee payable.
- **Why:** this one question replaces two old steps (system accounts, offset accounts), because both answer "where does
  the money go?".
- **What happened:** "HDFC Current A/c 0123 · 5 paid from the bank, 1 owed".
- **If it's refused:** a bank that isn't an asset: *"Bank must be an asset account."* An expense as the other side:
  *"Offset account must be an asset or liability account."*

### Question 3: Books beginning from, and opening balances

- **Context:** the ledger counts from one date; everything before it is one journal.
- **What we did:** books beginning from **01/04/2026**; fees called with capital: part of investors' capital; balance as
  per bank: *Cash In Hand · HDFC statement balance*; the audited Balance Sheet at 31/03/2026 (owns 415 = owes 5 + capital
  410), then **Send for approval** and **Remind approvers**. Ravi approved it (JV #62).
- **Why:** the old steps 4 and 5 were one decision (the starting point), split across two screens.
- **What happened:** "From 01/04/2026 · opening balances approved by Ravi Menon".
- **If it's refused:** a mid-year date: *"Ledger start date must be the first day of a financial year (e.g. 01/04/2027)."*
  Unbalanced lines: *"Lines don't balance"*. Meera approving her own: *"You prepared this journal, so someone else must
  approve it."*

### Question 4: Anything counted twice?

- **Context:** two old mapping rules still fed accounts the ledger now fills itself.
- **What we did:** *Cash In Hand · HDFC statement balance* → **Use it as the balance as per bank**; *Gain · Realised Gain*
  → **Stop counting it**. Then **Switch the ledger on**, which asks first with four action-summary cards.
- **Why:** otherwise the bank and the gains would be counted twice.
- **What happened:** "The ledger is on from 01/04/2026. Nothing is counted twice." Below the conflicts, the question also
  lists anything else Switch on still needs (locked statements after the start date, accounts with no other side), each
  with **Fix**.

## 6. The Setup page, once the ledger is on

**On screen:** ⚙ Setup. [Open it](http://localhost:3001/financial_statements/setup_home?fund_id=395).

- **Context:** everything set up once and changed rarely now lives here, so the day-to-day tabs stay short.
- **What's on it for fund 395:**

| Section | Shows | Buttons |
|---|---|---|
| Ledger | On from 01/04/2026 · "Statements from 01/04/2026 include the other side of every transaction and approved journal entries" | Review setup answers · Switch off |
| Settings | Layouts (3 statements) · Statement settings · Ledger settings (start 01/04/2026, fees part of investors' capital) · Balance as per bank (Cash In Hand · HDFC statement balance) | Open / Change |
| System accounts | 11 of 11 needed: each job and the fund's account doing it (Bank → HDFC Current A/c 0123, Fee payable → Management fee payable, …) | Change · Rename |
| Conflicts / accounts without an other side | Only when there are any (none here) | Fix |
| How CapHive fills your accounts | The 2-minute tour (13 slides) | — |

- **Switch off** asks first, as before. **If it's refused:** switching back on with Q1 and Q2 locked: *"Unlock 01/04/2026 –
  30/06/2026 and 01/07/2026 – 30/09/2026 first"* (the original's [§10](fund_ledger_showcase_fund.md#10-switching-the-ledger-off-and-on-again)).

## 7. Accounts: what fills each account

### The Accounts page

**On screen:** Accounts → **Accounts**. [Open it for Q1](http://localhost:3001/financial_statement_mappings?fund_id=395&period_start=2026-04-01&period_end=2026-06-30).

At the top, with the ledger on, a blue note: **"Mapping rules are for uploaded entries only. Capital calls, payments,
distributions, purchases, sales and valuations need no rule: CapHive records them itself…"** with a button to How
CapHive records events. Below it:

- **Toolbar:** the figures' dates, Suggest mapping from statements, Preview statements, and a checks line. For Q1 it reads
  *"4 agree · 3 warnings"* (the ₹10,000 bank difference, and no entries yet in Dividend income and Return of capital),
  with **Show the checks**.
- **Needs you:** one line when all is clear: *"Nothing needs you: 0 uploaded rows waiting for a rule, every income and
  expense account has its other side, nothing counted twice."*
- **Two cards, Balance Sheet and Profit & Loss**, in the site's groups:

| Group (India) | Account | Job badge | Filled by (hover for detail) | Q1 | Balance 30/06 |
|---|---|---|---|---:|---:|
| Bank Accounts | HDFC Current A/c 0123 | Bank | records · uploads (other side of 5 accounts) · journals · adjustment (exit cost) | 135.71 | 230.71 Dr |
| Current Assets | Drawdown receivable | Drawdown receivable | records (calls, payments) | 10.24 | 10.24 Dr |
| Investments | Investments – cost | Investments at cost | records (bought, sold) · journals (opening) | (70.00) | 230.00 Dr |
| Investments | Fair value adjustment | Fair value adjustment | records (valuations) · journals (opening) | (5.00) | 15.00 Dr |
| Current Liabilities | Management fee payable | Fee payable | records · uploads (other side of Management fee) · journals | 5.90 | 5.90 Cr |
| Current Liabilities | Carry payable | — | journals · adjustment (carry fee) | 1.00 | 1.00 Cr |
| Current Liabilities | Other fees collected | Other fees collected | records · journals (JV #68 pays it onward) · adjustment (Default Interest out) | 0.10 | 0.10 Cr |
| Duties & Taxes | TDS payable | TDS payable | records (tax withheld) · journals (JV #66 deposits it) | 2.00 | 2.00 Cr |
| Capital Account | Unit capital contributed | Contributions | records (calls, reinvestment) · journals (opening) | 105.00 | 505.00 Cr |
| Capital Account | Distributions to unitholders | Distributions | records · adjustment (return of capital out) | (50.00) | 50.00 Dr |

| Group (India) | Account | Filled by | Other side | Q1 |
|---|---|---|---|---:|
| Indirect Incomes | Interest income | uploads (Income · Interest) · adjustment (Default Interest in) | HDFC Current A/c 0123 | 1.40 |
| Indirect Incomes | Realised gain on investments | records (sales) | — (worked out by CapHive) | 25.00 |
| Indirect Incomes | Change in unrealised gain | records (valuations) | — | (5.00) |
| Indirect Expenses | Management fee (incl. GST) | uploads (Management Fee, GST on Mgmt Fee) | Management fee payable | 5.90 |
| Indirect Expenses | Professional fees | uploads (Audit Fees) · journals | HDFC Current A/c 0123 | 1.50 |
| Indirect Expenses | Deal and exit costs | adjustment (exit cost on sales) | HDFC Current A/c 0123 | 2.00 |
| Indirect Expenses | Bank and custody charges (sign flipped) | uploads (Bank Charges) | HDFC Current A/c 0123 | 0.05 |
| | **Profit this period, which goes into investors' capital** | | | **11.95** |

(Accrued expenses, Accumulated P&L, Return of capital and Dividend income also appear, with their Q1 figures 0 / 10 / 0 / 0.)

- **Why it helps:** the original guide needed a whole section to draw how an
  [account entry, a mapping rule and an offset account fit together](fund_ledger_showcase_fund.md#the-relationship-drawn).
  Here every row says it: *Filled by* is the mapping-rule and posting-rule side, *Other side* is the offset account.
- **Each row's buttons:** **Ledger** (the account page), Edit, Delete.

### Mapping rules

**On screen:** Accounts → **Mapping rules**. [Open it for Q1](http://localhost:3001/financial_statement_mappings?fund_id=395&view=rules&period_start=2026-04-01&period_end=2026-06-30).

Three tabs: **For review (0)** · **Placed (5)** · **Excluded (4)**.

| Tab | What it holds | Fund 395 |
|---|---|---|
| For review | Uploaded rows no rule matches (the old *Unmapped*), each with **Map** / **Exclude** | Empty |
| Placed | Rules that send rows to an account, with that account's other side | Below |
| Excluded | Rules that keep rows off the statements, with what reads them | Bank statement balance (bank reconciliation), NAV (NAV check), each investor's capital (capital check), Realised Gain |

| Entry type · name | Goes to | Other side | Q1 |
|---|---|---|---:|
| Fees · GST on Mgmt Fee | Management fee (incl. GST) | Management fee payable | ₹90,000 |
| Fees · Management Fee | Management fee (incl. GST) | Management fee payable | ₹5,00,000 |
| Income · Interest | Interest income | HDFC Current A/c 0123 | ₹1,20,000 |
| Non Deal Expense · Audit Fees | Professional fees | HDFC Current A/c 0123 | ₹1,50,000 |
| Non Deal Expense · Bank Charges | Bank and custody charges | HDFC Current A/c 0123 | (₹5,000) |

The 💡 on each rule still opens "How this rule works".

### How CapHive records events

**On screen:** Accounts → **How CapHive records events**. [Open it](http://localhost:3001/fund_ledger_setting/events?fund_id=395).

The intro says these lines are **fixed, the same for every fund, and not mapping rules**; what you can change is which
account does each job (⚙ Setup) and **adjustments**. Fund 395 has **4 adjustments**. One card per event:

| Event (Fixed) | Lines (account · goes · by) | Adjustment under it | Last real event | See all |
|---|---|---|---|---|
| Capital call | Drawdown receivable up · Unit capital contributed up · Other fees collected up | Other Fees fee "Default Interest" → Interest income | Drawdown 2, due 15/04/2026 | 1 |
| Investor pays | HDFC up · Drawdown receivable down | — | Coastal Pension Trust paid ₹10,24,000 on 05/07/2026 | 3 |
| Distribution | Distributions down (gross) · HDFC down (net) · TDS payable up · Unit capital up (reinvested) · Management fee payable up (other deductions) | "distribution_type" = "Return of capital" → Return of capital; Expense fee "Carry Paid in distribution" → Carry payable | Coastal Pension Trust: ₹8,00,000 gross on 15/08/2026 | 4 |
| Investment bought | Investments – cost up · HDFC down | — | 30 Saffron Foods bought for ₹30,00,000 on 20/10/2026 | 2 |
| Investment sold | HDFC up (proceeds) · Investments – cost down · Realised gain up | custom field "exit_cost" → Deal and exit costs | 200 Northwind Logistics sold for ₹1,75,00,000 on 20/05/2026 | 1 |
| Valuation | Fair value adjustment and Change in unrealised gain, up or down | — | holdings valued on 20/10/2026 | See them |

- **Adjust** on a splittable line opens "Adjust: move part of a line to another account" with the three kinds (a fee by
  name, a number field, a choice field's value). See the original's [four splits](fund_ledger_showcase_fund.md#14-the-four-splits).
- **"Not CapHive's records"** and **"Not recorded by the ledger"** (stock conversions, portfolio dividends, commitment
  changes) are listed at the bottom.

### One account: ledger first

**On screen:** Accounts → **Ledger** on a row, or click an account name. Tabs: **Ledger** · **How it's filled** · **Settings**.

**Professional fees, Q2** ([open](http://localhost:3001/financial_statement_accounts/345?period=2026-07-01..2026-09-30)).
Subtotals on top: *Opening ₹1,50,000 · Uploads ₹1,50,000 · Journals ₹30,000 = ₹3,30,000*.

| Date | Particulars | Type | No. | Debit | Credit | Balance |
|---|---|---|---|---:|---:|---:|
| | Opening balance (year to date before 01/07/2026) | | | | | ₹1,50,000 Dr |
| 20/07 | HDFC Current A/c 0123 · JV #69 Legal opinion fee paid | Payment | 69 | ₹3,00,000 | | ₹4,50,000 Dr |
| 25/07 | HDFC Current A/c 0123 · JV #70 Reversal of journal #69 | Reversal | 70 | | ₹3,00,000 | ₹1,50,000 Dr |
| 25/07 | HDFC Current A/c 0123 · JV #71 Legal opinion fee paid (corrected) | Payment | 71 | ₹30,000 | | ₹1,80,000 Dr |
| 30/09 | HDFC Current A/c 0123 · Upload: Non Deal Expense · Audit Fees | Upload | Entry | ₹1,50,000 | | ₹3,30,000 Dr |
| | **Closing balance at 30/09/2026** | | | ₹4,80,000 | ₹3,00,000 | **₹3,30,000 Dr** |

- **Particulars** is the account on the other side; **Both sides** on each row opens the whole transaction.
- **How it's filled** ([open](http://localhost:3001/financial_statement_accounts/345?period=2026-07-01..2026-09-30&tab=filled)):
  CapHive records: none (calls, payments, distributions and trades only fill the accounts doing CapHive's jobs) ·
  Uploads: rows named Non Deal Expense · Audit Fees · Journals: 3 approved · Adjustments: none. Then **Other side of
  uploads: paid from HDFC Current A/c 0123**, explained with the account's own 30/09 upload, which becomes Professional
  fees ₹1,50,000 (mapping rule) and HDFC ₹1,50,000 (this setting). *"Journal entries don't use this: whoever types one
  picks both sides."*
- **Settings:** name, type, behaviour, other side, flip sign, tax type, Delete (the old Edit form).

**HDFC Current A/c 0123, Q1** ([open](http://localhost:3001/financial_statement_accounts/344?period=2026-04-01..2026-06-30)):
*Opening ₹95,00,000 · CapHive records ₹1,41,06,000 · Uploads (₹35,000) · Journals (₹5,00,000) = ₹2,30,71,000*, the same
ten lines as the original's [bank, line by line](fund_ledger_showcase_fund.md#the-bank-line-by-line-hdfc-current-ac-0123-in-q1).

### All transactions (the Day book)

**On screen:** Accounts → **All transactions**. [Open it](http://localhost:3001/fund_ledger_transactions?fund_id=395).

- **30 transactions**: 10 from CapHive records, 10 uploaded entries, 10 journal vouchers; **Balanced, ₹10,17,85,000**
  (1,017.85 lakh), as in the original's [§15](fund_ledger_showcase_fund.md#15-the-day-book-and-the-downloads).
- Each transaction is a block with both sides and its **Type · No.**; the first is JV #62, the opening balances
  (debits = credits = ₹4,15,00,000).
- Filters (period, source, account, search) and **Download Excel** are unchanged; choosing an account adds **Open the
  account**.

## 8. Q1 on the new screens: where each event shows up

**Context:** the events are the original's [Q1](fund_ledger_showcase_fund.md#9-q1-fy27-apriljune-2026-every-kind-of-event-then-the-first-close).
Nothing about recording them changed; what changed is where you **see** them.

| Q1 event | Recorded by | Where to see it now | Figures |
|---|---|---|---|
| Drawdown 2 with Other Fees (15/04) | CapHive records + adjustment | How CapHive records events → Capital call; Drawdown receivable's ledger | Receivable +100.30; Default Interest 0.20 to Interest income |
| Opening accruals paid (20/04) | JV #63 (Payment) | Journal vouchers → Approved; HDFC ledger | Accrued expenses −5, HDFC −5 |
| Banyan pays 60.06, Coastal 30 (25/04, 30/04) | CapHive records | HDFC ledger, Type *Collection*, No. *Call* | Receivable left 10.24 |
| Aurora bought (10/05) | CapHive records | HDFC ledger, Type *Purchase* | Investments – cost +80, HDFC −80 |
| Northwind sold, exit cost (20/05) | CapHive records + adjustment | HDFC ledger, Type *Sale*; Deal and exit costs' ledger | HDFC +173, exit cost 2, realised gain 25 |
| Distribution 1 (05/06) | CapHive records + adjustment | HDFC ledger, Type *Distribution*; Carry payable's ledger | HDFC −42, TDS +2, carry +1, reinvested +5 |
| Quarter-end uploads (30/06) | Uploads | Mapping rules → Placed; HDFC ledger, Type *Upload* | Fee 5.90 owed; audit 1.50, charges 0.05 paid; interest 1.20 received |
| Valuations (30/06) | CapHive records | How CapHive records events → Valuation | FV adjustment −5 |

### The trace panel: where a figure comes from

**On screen:** Statements → Q1 → click a figure (e.g. HDFC Current A/c 0123 ₹2,30,71,000).
[Open the trace](http://localhost:3001/financial_statements/18/legs?account_id=344&column=balance).

- **Drill path:** Balance Sheet · 01/04/2026 – 30/06/2026 → Bank Accounts → HDFC Current A/c 0123.
- **Subtotals:** CapHive records ₹1,41,06,000 · Uploads (₹35,000) · Journals ₹90,00,000 = **₹2,30,71,000**. (Journals here
  include the opening balances, JV #62's ₹95,00,000, and JV #63's −₹5,00,000.)
- **Then the same lines table** as the account page, from 31/03 *Opening balances · 62* to the closing row *"Closing = the
  figure on the statement ₹2,30,71,000 Dr"*.
- **Why it matters:** the lines are worked out from today's records every time ([worked out, never stored](fund_ledger_showcase_fund.md#worked-out-each-time-never-stored)),
  and the panel ends on exactly the figure you clicked.

## 9. Closing Q1 on Close the period

**On screen:** Close the period → Periods → **01/04/2026 – 30/06/2026**.
[Open Q1's close](http://localhost:3001/fund_ledger_setting?fund_id=395&statement_id=18).

**The idea:** the original's [Q1 close](fund_ledger_showcase_fund.md#q1-close-step-1-generating-the-statements) ran across
two tabs. Here it's one page of six steps; finished steps are one line, open ones say **What to do**, and **Why** is in
the ⓘ tooltip.

```mermaid
flowchart LR
  S1["1 Nothing left<br/>unrecorded"] --> S2["2 Journal vouchers<br/>approved"] --> S3["3 Bank<br/>reconciliation"] --> S4["4 Statements<br/>generated"] --> S5["5 Checks<br/>agree"] --> S6["6 Lock"]
```

Q1 is locked, so the header reads **Locked · 5 of 6 steps done** (step 3 carries the explained difference).

| Step | What the screen shows for Q1 |
|---|---|
| 1 Nothing left unrecorded | 0 uploads waiting for a rule |
| 2 Journal vouchers approved | None waiting for approval (the 1 draft and 1 rejected are October's) |
| 3 Bank reconciliation | *₹10,000 apart, explained at lock*, with the reason; **Show the reconciliation** (below) |
| 4 Statements generated | Generated 29/11/2026 by Meera Iyer · allocation run #1937 covers the period · Trial balance · Open |
| 5 Checks agree | 4 of 5 agree; Continuity *"Skipped — no locked statements end on 31/03/2026"*; 2 reminders: no entries in Dividend income, Return of capital (*"A reminder; Lock doesn't ask"*) |
| 6 Lock | Locked 29/11/2026 by Ravi Menon · reason · **Audit support as locked** |

### Step 3: bank reconciliation, "as per books / as per bank"

| HDFC Current A/c 0123 · 30/06/2026 | Amount |
|---|---:|
| Balance as per books (CapHive's Bank) | ₹2,30,71,000 Dr |
| Less: not explained by any line · *less in the bank than CapHive expects: a payment may be missing (bank charges, stamp duty)* | ₹10,000 |
| **Balance as per bank** · HDFC statement balance, uploaded for 30/06/2026 | **₹2,30,61,000 Dr** |

- **Context:** the bank statement is dated at the period end, so there are no later lines to explain the gap.
- **Why:** this is the original's [bank warning](fund_ledger_showcase_fund.md#q1-close-step-2-reading-the-checks),
  laid out the way a Tally user reconciles a bank.
- **What happened:** Ravi locked Q1 with the reason *"HDFC debited Rs 10,000 of June bank charges on 30 Jun; the advice is
  awaited and will be booked in Q2"*.
- **If it's refused:** locking with a difference and no reason: the reason box (10–500 characters) is required.

### Step 5: the checks as "A vs B"

**Show the comparisons** opens:

| Check | Ledger says | Compared with | Q1 |
|---|---|---|---|
| Balance | Total assets | Liabilities + partners' capital | Agree |
| NAV tie-out | Partners' capital | The uploaded NAV | Agree |
| Partners' capital tie-out | Partners' capital | Each investor's uploaded closing capital, added up | Agree |
| Roll-forward | Opening capital + this period's movements | Closing capital | Agree |
| Continuity | This period's openings | The last locked period's closings | Skipped (first period) |

See [what each check compares](fund_ledger_showcase_fund.md#what-each-check-compares) for the reasoning.

### Step 6: Lock, and the Periods list

The **Periods** card on the right lists every period, newest first, each locked one with **Check now** (re-check today's
records against the locked figures), **Audit support as locked**, and **Unlock**; *Before 01/04/2026* shows *Opening
balances, JV #62*. **Generate any period** opens the Statements tab for other date ranges.

On the statement page itself, Q1's checks are small cards: *"4 of 5 checks agree · Cash reconciliation: ₹10,000 apart,
explained at lock · 2 warnings · Today's records still give these figures"*, with **Show checks** and **Close the period**.

## 10. Q2: journal vouchers on the new screens

**Context:** Q2 cleared what Q1 left owing ([original §11](fund_ledger_showcase_fund.md#11-q2-fy27-julyseptember-2026-clearing-what-q1-left-owing)),
mostly with journal vouchers. On the new screens a journal starts from **"What happened?"**.

### The "What happened?" picker

**On screen:** Journal vouchers → **New journal voucher**. [Open it](http://localhost:3001/fund_ledger_journals/new?fund_id=395).

```mermaid
flowchart LR
  P["What happened?"] --> PAY["Payment<br/>Paid the manager · Deposited TDS ·<br/>Paid carry · Paid other fees onward ·<br/>Paid a bill"]
  P --> REC["Receipt<br/>Received a dividend"]
  P --> CON["Contra<br/>Moved money between<br/>two of the fund's bank accounts"]
  P --> JNL["Journal<br/>A bill is owed · Correct a mistake ·<br/>Something else"]
```

| Choice | Type | What it fills | Q2 journal it matches |
|---|---|---|---|
| Paid the manager | Payment | Dr Management fee payable, Cr HDFC | JV #65, 5.90, invoice attached |
| Deposited TDS | Payment | Dr TDS payable, Cr HDFC | JV #66, 2.00 (imported from Excel) |
| Paid carry | Payment | Dr Carry payable, Cr HDFC | JV #67, 1.00 (imported) |
| Paid other fees onward | Payment | Dr Other fees collected, Cr HDFC | JV #68, 0.10 |
| Paid a bill | Payment | Dr an expense, Cr HDFC | JV #69 / #71 |
| Correct a mistake | Journal | Approvers pick an approved journal and **Reverse** it | JV #70 reverses #69 |
| Received a dividend | Receipt | Dr HDFC, Cr Dividend income | JV #72 (October) |
| A bill is owed | Journal | Dr an expense, Cr Accrued expenses | JV #74 (October, draft) |
| Moved money | Contra | Dr one bank, Cr the other | — (needs a second bank account of the fund's own) |
| Something else | Journal | Type the lines yourself | — |

- **Why:** people think "I paid the manager", not "debit Fee payable". The type badge also tells a Tally user which
  voucher it is.
- **What happened (the form):** the choice fills the accounts and the narration; the **effect table** shows each
  account's Debit, Credit and balance **now → after** from the newest statements, with a balanced line; **Type the lines
  myself** goes straight to the grid. Buttons: **Save draft**, **Save and send for approval**.
- **Old journals** of kind Adjustment show as **Journal**.

### Correcting an approved journal (JV #69 → #70 → #71)

- **Context:** a legal fee of 0.30 was approved as 3.00 (JV #69).
- **What we did:** an approver opened JV #69 and clicked **Reverse** (in the picker: *Correct a mistake*), Ravi approved
  the reversal JV #70, then Meera entered the right 0.30 as JV #71.
- **What happened:** Professional fees' Q2 ledger shows all three lines (table in [§7](#one-account-ledger-first)),
  Type *Payment / Reversal / Payment*, ending at ₹1,80,000 for the quarter.

### Q2's close

[Open Q2's close](http://localhost:3001/fund_ledger_setting?fund_id=395&statement_id=19): step 3 *"HDFC Current A/c 0123
₹2,11,35,000.00 Dr agrees with the bank statement of 30/09/2026"*; step 5 *"5 of 5 agree"*, with Continuity *"01/04/2026 –
30/06/2026 closings, as locked: Agree"*; step 6 locked 29/11/2026 by Ravi Menon, no reason needed. The statement page
reads *"5 of 5 checks agree · Cash reconciliation agrees · 1 warning · Today's records still give these figures"*.

## 11. October: an open period, step by step

**On screen:** Close the period (it opens on the newest period). [Open it](http://localhost:3001/fund_ledger_setting?fund_id=395).

The header reads **01/10/2026 – 31/10/2026 · Draft · 3 of 6 steps done**, with **User guide** and **2-minute tour**.

### Step 1: Nothing left unrecorded (done)

- **What the screen shows:** 0 uploads waiting for a rule, and *"1 portfolio income receipt (₹1,50,000.00) — dividends or
  interest from portfolio companies — in this period. The ledger doesn't read them…"* with **New journal voucher**.
- **Why:** this is the one gap the ledger can detect but not fill itself; JV #72 already records the Northwind dividend.

### Step 2: Journal vouchers approved (open)

- **What the screen shows:** *1 waiting*, and the table:

| JV | Type | Date | What it does | Amount | State |
|---|---|---|---|---:|---|
| #73 | Payment | 10/10/2026 | Management fee paid | ₹5,90,000 | Waiting for approval · **Review** |

- **What to do (on screen):** *"someone with the Approver role, who didn't prepare them, approves or rejects this journal
  voucher. Drafts and rejected ones don't hold up the close."* Below: *"Also: 1 draft and 1 rejected."*

#### The journal list opens on your own work

**On screen:** Journal vouchers. [Open it](http://localhost:3001/fund_ledger_journals?fund_id=395).

| Signed in as | Opens on | Rows |
|---|---|---|
| **Meera** (preparer) | **My drafts (2)** · Waiting for approval (1) · Approved (10) · All (13) | #74 Journal, 31/10, *Legal fees accrued for October* (Professional fees up · Accrued expenses up), ₹40,000, Draft: Submit · Edit · Delete · View. #75 Payment, 15/10, *Courier charges paid*, ₹2,000, **Rejected** *"Paid from the operating account, not HDFC 0123"*: Fix · Delete · View |
| **Ravi** (approver) | **Needs my approval (1)** · My drafts (0) · Waiting (1) · Approved (10) · All (13) | #73 Payment, 10/10, *Management fee paid* (Management fee payable down · HDFC down), ₹5,90,000: Approve · Reject · View |

- **Why:** maker–checker ([original](fund_ledger_showcase_fund.md#a-journals-life-draft-to-approved)) means each person has a
  different next action; the list now starts there.
- **Approve** asks first with action-summary cards: counts in the period's figures · can't be edited afterwards · the
  preparer is told. **Reject** asks for a reason, and its cards say the journal goes back to draft, doesn't count, and
  Meera sees the reason.
- **If it's refused:** Meera approving her own: *"You prepared this journal, so someone else must approve it."*

### Step 3: Bank reconciliation (open)

| HDFC Current A/c 0123 · 31/10/2026 | Amount |
|---|---:|
| Balance as per books (CapHive's Bank) | ₹1,82,85,000 Dr |
| Add: payment not yet in the bank statement · 20/10/2026 Purchase — Saffron Foods | ₹30,00,000 |
| Less: receipt not yet in the bank statement · 12/10/2026 JV #72 — Dividend received from Northwind Logistics | (₹1,50,000) |
| **Balance as per bank** · HDFC statement balance, uploaded for 30/09/2026 — the latest; none for 31/10/2026 yet | **₹2,11,35,000 Dr** |

- **Context:** October's bank statement isn't uploaded yet, so CapHive compares with 30/09.
- **What happened:** the two October lines explain the whole ₹28,50,000; the original guide had to
  [explain this in prose](fund_ledger_showcase_fund.md#octobers-checks).
- **What to do (on screen):** *"upload the 31/10/2026 bank statement balance. If the bank shows the items above, the
  difference disappears."* Buttons: **Upload the 31/10/2026 bank balance** · **HDFC Current A/c 0123 ledger**.

### Steps 4 and 5 (done)

- **4:** generated 29/11/2026 by Meera Iyer · allocation run #1943 covers the period · **Generate again** · **Trial balance**.
- **5:** *"5 of 5 agree: Balance, NAV tie-out, Partners' capital tie-out, Roll-forward, and Continuity"*; Continuity
  compares with *01/07/2026 – 30/09/2026 closings, as locked*.

### Step 6: Lock (open)

- The reason box shows, because step 3 still has a difference: *"Why does the bank differ? (10–500 characters; shown on
  the locked statements and kept with their figures)"*.
- A warning under it: *"JV #73 still waits for approval and won't be in the locked figures."*
- **Lock 01/10/2026 – 31/10/2026** is the button; nothing changes until it's clicked.

---

# Part 3: Reference

## 12. Every screen, with its link

Development server, signed in as Meera (or Ravi for approvals).

| Screen | Link |
|---|---|
| Close the period (October) | http://localhost:3001/fund_ledger_setting?fund_id=395 |
| Close the period (Q1 / Q2) | http://localhost:3001/fund_ledger_setting?fund_id=395&statement_id=18 · …&statement_id=19 |
| Statements | http://localhost:3001/financial_statements?fund_id=395 |
| Q1 / Q2 / October statements | http://localhost:3001/financial_statements/18 · /19 · /20 |
| Trace: HDFC in Q1 | http://localhost:3001/financial_statements/18/legs?account_id=344&column=balance |
| Journal vouchers | http://localhost:3001/fund_ledger_journals?fund_id=395 |
| New journal voucher | http://localhost:3001/fund_ledger_journals/new?fund_id=395 |
| JV #62 – #75 | http://localhost:3001/fund_ledger_journals/62 … /75 |
| Accounts | http://localhost:3001/financial_statement_mappings?fund_id=395 |
| Mapping rules | http://localhost:3001/financial_statement_mappings?fund_id=395&view=rules |
| How CapHive records events | http://localhost:3001/fund_ledger_setting/events?fund_id=395 |
| All transactions | http://localhost:3001/fund_ledger_transactions?fund_id=395 |
| Account pages | HDFC [344](http://localhost:3001/financial_statement_accounts/344) · Professional fees [345](http://localhost:3001/financial_statement_accounts/345) · Interest income [346](http://localhost:3001/financial_statement_accounts/346) · Realised gain [347](http://localhost:3001/financial_statement_accounts/347) · Dividend income [362](http://localhost:3001/financial_statement_accounts/362) · Management fee [363](http://localhost:3001/financial_statement_accounts/363) · Bank charges [365](http://localhost:3001/financial_statement_accounts/365) · Deal and exit costs [369](http://localhost:3001/financial_statement_accounts/369) |
| ⚙ Setup | http://localhost:3001/financial_statements/setup_home?fund_id=395 |
| Setup wizard | http://localhost:3001/fund_ledger_setup?fund_id=395&step=review |

## 13. Refusals: where you meet them now

The messages are unchanged (the original's [§16](fund_ledger_showcase_fund.md#16-every-refusal-what-caphive-said-why-and-what-to-do)
lists all 28); only where they appear moved.

| Refusal (original §16 #) | Where you meet it now |
|---|---|
| Switch on with things missing (1, 6, 8) | Setup wizard question 4 ("Also needed before Switch on", each with Fix) and ⚙ Setup |
| Bank job on a non-asset; expense as other side (2, 4) | Setup question 2; account Settings tab |
| Mid-year start date (5) | Setup question 3 |
| Preparer approves (7, 11, 27) | Journal voucher page; the list never offers Approve to the preparer |
| Lock with a bank difference and no reason (9) | Close step 6 (reason box) |
| Approve into a locked period (10) | Journal voucher page |
| Same file twice; unbalanced import (12, 13) | Journal vouchers → Import from Excel results |
| Unbalanced, one-line, pre-start journals (14–17) | New journal voucher form (the balanced line and Save stay disabled) |
| Continuity broken by a later edit (21) | Close step 5: each account with both figures, and the two ways out |
| Distribution deductions, negative deductions, splits that didn't fit (23–25) | Close step 5 warnings (Lock asks for a reason); Accounts checks line |
| Switch on again with locked periods (28) | ⚙ Setup |

## 14. What we lose with the new screens

Nothing in the engine is lost: every calculation, check, record and download is still there. What changes is where
things are and how many clicks they take.

| # | What we lose | Who notices | What softens it |
|---|---|---|---|
| L1 | Funds **without** the ledger also see Mapping renamed to Accounts, with Layout and Settings moved behind ⚙ Setup (decided: one design for every fund) | Financial Statements users without the ledger | The same page, one click to Setup |
| L2 | Checks updating live beside the rules on the old Mapping tab | Anyone mapping a new fund | The checks line on Accounts, with Show the checks |
| L3 | The full Checks panel on the statement page (ledger funds) | Reviewers and auditors | A small card with Show checks; funds without the ledger keep the full panel |
| L4 | One more click to Layout, Settings, the Day book and system accounts | Frequent users | ⚙ Setup and All transactions are on every page |
| L5 | The Overview as one dashboard | Anyone wanting it all at a glance | Close the period + ⚙ Setup |
| L6 | The stat cards | — | The count on the Journal vouchers tab |
| L7 | Typing journal lines straight away | Experienced accountants | Type the lines myself; the last choice is remembered |
| L8 | Plain words on the India site (Tally words are the labels) | Non-accountants | A tooltip on every label |
| L9 | +/− on balances (Dr/Cr on the India site) | Newcomers | The journal preview still says "goes down" |
| L10 | The *Adjustment* journal kind (old ones show as Journal) | Anyone filtering by type | Filter by Journal |
| L11 | The "How the mapping works" card | New mappers | The Mapping rules tooltip |
| L12 | Old bookmarks | Anyone with saved links | Old links redirect |

## 15. Known gaps on this branch

- **US words in the setup wizard and a few labels** are still the India wording ("Books beginning from", "Opening
  balances", "Balance as per bank").
- **A trace of more than 200 lines** restarts its running balance on each page.
- **Step 3's upload button** opens the general account-entry upload, not a shortcut for the bank balance.
- **Staging still runs the old screens**, so the original guide's links (fund 382) show the old layout.
- **The Fund Ledger and Financial Statements user guides** still describe the old screens.

## 16. Frequently Asked Questions

**Where did the Ledger tab go?**
It was split by job: the close is the **Close the period** tab, journals are the **Journal vouchers** tab, the Day book
and posting rules are pills under **Accounts**, and everything set up once is behind **⚙ Setup**. See [§2](#2-where-things-moved).

**Where do I see the posting rules now?**
Accounts → **How CapHive records events**, one card per event. The blue note at the top of Accounts links there, and says
plainly that mapping rules are only for uploaded rows.

**Where do I set an account's other side (offset account)?**
On the account page's **Settings** tab, or for several accounts at once in setup question 2. The Accounts page shows it in
the *Other side* column, and the account's **How it's filled** tab explains it with its own latest upload.

**Why does Close the period open on October, not Q1?**
It opens on the newest period since the ledger start date, because that's the one being closed. Pick any other period
from the **Periods** card on the right.

**Why does the October bank reconciliation list a purchase and a dividend?**
The latest bank statement uploaded is from 30/09, so every bank line after that date is "not yet in the bank statement".
Saffron's ₹30,00,000 payment and the ₹1,50,000 dividend explain the whole ₹28,50,000.

**Why does Meera see My drafts but Ravi sees Needs my approval?**
The list opens on each person's next action. Meera prepares journals, so her drafts and rejected ones come first; Ravi
approves, so the journals waiting for someone other than their preparer come first.

**What is a Contra voucher, and why hasn't this fund used one?**
A transfer between two of the fund's own bank accounts. Fund 395 has one bank account (HDFC), and CapHive's own records
always use the account doing the Bank job, so it has nothing to transfer.

**Are the figures on the account page stored, or worked out?**
Worked out from today's records each time, like everything on the ledger ([original](fund_ledger_showcase_fund.md#worked-out-each-time-never-stored)).
That's why a locked period's line on the statement says whether *today's records still give these figures*.

**What happened to the six setup steps?**
They're four questions now: bank and paid-or-owed are one question, start date and opening balances another. Old links to
the six steps redirect to the right question.

**Is anything lost?**
No calculation, check, record or download. A few things are a click further away; see [§14](#14-what-we-lose-with-the-new-screens).
