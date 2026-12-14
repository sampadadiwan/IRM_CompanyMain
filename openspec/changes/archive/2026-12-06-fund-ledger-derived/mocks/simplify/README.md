# Fund ledger, simplified: key changes (v2, for approval)

Hand-made mocks of a reworked Ledger, rebuilt after a critique of v1 for simplicity and completeness. Nobody uses the
ledger in production yet, so this is a redesign around what people do, not a polish. Open `index.html` in a browser.
Data: the showcase fund (fund 395 on dev, 382 on staging); India-site wording, with US wording in dashed blue notes.

---

## 1. Why: what confused people (from walking through fund 395)

| # | Confusion | Where it comes from today |
|---|---|---|
| 1 | "Is a posting rule the same as a mapping rule?" | Two kinds of rule with similar names on two tabs |
| 2 | "Is the offset account a separate mapping?" | Set on the account form, in wizard step 3, shown on the Mapping tab, with three names |
| 3 | "Where do I see posting rules?" | At the bottom of a 4,300-pixel Overview |
| 4 | "Are ledger entries written, or worked out?" | Nothing on screen says the lines are worked out each time |
| 5 | "How do AE, mapping rules and accounts relate?" | No screen shows one account with everything that feeds it |
| 6 | Couldn't find the posting-rules note | It sat below 21 accounts |
| 7 | 9 places to go, two called Settings | Statements · Mapping · Layout · Settings · Ledger → 4 pills |
| 8 | The close is split up | This period card on one tab; generate, checks and lock on another |
| 9 | Checks say Passed / Differs, not what was compared | Checks panel |
| 10 | The journal form starts with Debit/Credit | People think "I paid the manager" |

## 2. The idea in one picture

```mermaid
flowchart LR
  subgraph IN["Where figures come from"]
    A["CapHive records"]
    B["Uploads"]
    C["Journal vouchers"]
    D["Adjustments (splits)"]
  end
  A --> L["Lines<br/>worked out each time"]
  B --> L
  C --> L
  D --> L
  L --> ACC["Accounts<br/>each with its ledger"]
  ACC --> ST["Statements<br/>every figure traceable"]
  ST --> CL["Close the period"]
```

## 3. Navigation

```mermaid
flowchart LR
  subgraph TODAY["Today: 9 places"]
    t1["Statements"]
    t2["Mapping"]
    t3["Layout"]
    t4["Settings"]
    t5["Ledger"] --> p1["Overview"]
    t5 --> p2["Day book"]
    t5 --> p3["Journal vouchers"]
    t5 --> p4["Settings"]
  end
  subgraph NEW["v2: 4 tabs + Setup button"]
    n1["Close the period"]
    n2["Statements"]
    n3["Journal vouchers"]
    n4["Accounts<br/>Accounts · Upload rules ·<br/>How CapHive records events ·<br/>All transactions"]
    n5["⚙ Setup"]
  end
  p1 -->|"This period"| n1
  t1 --> n2
  p3 --> n3
  t2 --> n4
  p2 --> n4
  p1 -->|"system accounts,<br/>posting rules, splits"| n4
  t3 --> n5
  t4 --> n5
  p4 --> n5
```

## 4. Key changes (v2)

| # | Change | Mock |
|---|---|---|
| K1 | **Close the period is home.** Six steps; done steps are one line, open ones say what to do; Why is a tooltip | `01_close.html` |
| K2 | **Bank reconciliation in the "as per books / as per bank" layout**, the one place the bank is checked. Other checks as "A vs B", folded when they agree | `01_close.html` |
| K3 | **One Accounts page for every fund** (the Mapping tab, renamed). Ledger on adds *Filled by* (icons) and *Other side* | `02_accounts.html` |
| K4 | **Each account opens on its ledger**; How it's filled and Settings are tabs | `03_account.html` |
| K5 | **How CapHive records events**: a Fixed card per event, adjustments under their line | `04_events.html` |
| K6 | **Journals start from "What happened?"**: one flat list, each with its voucher type (Payment, Receipt, Journal, Contra) | `05_journals.html` |
| K7 | **Journals open on your own work**: Needs my approval (approvers) or My drafts (preparers) | `05_journals.html` |
| K8 | **One lines component** for the account ledger, the trace panel and All transactions: Date · Particulars · Type · No. · Debit · Credit · Balance | `03`, `06`, `08` |
| K9 | **Setup**: four questions while off, one settings list once on, behind a ⚙ button | `07_setup.html` |
| K10 | **One label per site**: Tally's words in India, Xero / QuickBooks words in the US; the accounting term in a tooltip | all |

## 5. What changed from v1 (the critique)

| Critique | v2 |
|---|---|
| Two names on one screen (plain + Tally) | One label per site; the other in a tooltip |
| Same lines in three layouts | One lines component (K8) |
| Close page repeated itself (stat cards, bank twice, teaching box) | Removed; done steps collapse |
| Still 9 destinations | 4 tabs + Setup button; Day book under Accounts |
| Badge overload in Accounts | Source icons with tooltips |
| "Why:" on every card | Tooltip; "What to do" stays |
| Account page opened on configuration | Opens on the ledger |
| Grouped journal picker | Flat list, voucher type as a badge |
| Two layouts per site | One layout; only words change |
| Step 1 couldn't be checked | Checks only uploads without a rule and portfolio dividends |

## 6. Every feature today, and where it lives in v2

| Today | v2 |
|---|---|
| Mapping: preview period, Suggest mapping from statements (AI), Preview statements | Accounts toolbar |
| Mapping: accounts with type, behaviour, flip sign, tax type; add / edit / delete | Accounts list + account Settings tab |
| Mapping rules: exact / any-name, Excluded, 💡 rule flow, edit / delete | Accounts → Upload rules (Placed / Excluded) |
| Unmapped entries with Map / Exclude | Upload rules → For review; Accounts "needs you" line |
| Offset account (settles against) | Other side: Accounts column, account Settings, Setup Q2 |
| System accounts: change, rename, create | Setup Q2 / "Bank and the jobs CapHive fills"; job badge on the account |
| Posting rules, See them | How CapHive records events; See all → All transactions |
| Splits: three kinds, edit, delete | Adjust form on the event cards |
| Conflicts (Exclude / Use as bank statement balance) | Setup Q4 and the Accounts "needs you" line |
| This period card, Open statements, Trial balance (Excel) | Close the period steps; Trial balance on step 4 |
| Generate any period, statement layouts | Statements: Generate another period; Layout choice |
| Allocation run needed before Generate | Close step 4 shows the covering run |
| Checks, warnings, lock with a reason | Close steps 3, 5, 6 |
| Continuity failure (unlock and relock, or adjust) | Close state B with both choices |
| Unlock, Check now (drift), audit support as locked | Periods list on Close; statement page |
| Excel, PDF, statement lines ("FS ·"), Income by tax type | Statement page (actions, More, tab) |
| Drill-down from a figure, Both sides | Trace panel (lines component), No. opens the record with both sides |
| Day book: filters, account ledger, Download Excel | All transactions; account Ledger tab |
| Journals: new, edit, submit, approve, reject (reason), reverse, delete draft, attachments, search, kind / status filters, import from Excel and its results | Journal vouchers (all shown) |
| Setup: template / copy / keep, offsets, start date, fee treatment, bank statement balance, opening balance, Remind approvers, switch-on blockers | Setup Q1–Q4 and the settings list |
| Switch on / off, notifications | Setup (popup on switch on) |
| Xero sync | Setup → Xero |
| 2-minute tour, user guide | Kept (header help); not repeated on every page |

## 7. Decisions

| # | Question | Decision |
|---|---|---|
| D1 | Rename on screen? | **Approved, refined in v2** (and 30/11/2026: "Upload rules" renamed back to **Mapping rules · uploaded entries → accounts**): one label per site (Tally words in India, Xero / QuickBooks in the US); the plain explanation and accounting term in the tooltip |
| D2 | Setup as a four-question wizard | **Approved** |
| D3 | Checks off the statement page | **Approved:** one line there, the detail on Close the period |
| D4 | Mapping tab for ledger-off funds | **Revised and confirmed 30/11/2026:** one design for every fund (Statements · Accounts + ⚙ Setup when off); ledger-only tabs and columns appear when the ledger is on. Accepts loss L1 |
| D5 | Contra and a voucher type on every journal | **Approved (keep).** Needs: journal kinds Payment / Receipt / Journal / Contra / Opening balances (today Payment / Adjustment / Opening balance); Contra needs a second bank account of the fund's own |
| D6 | Tally group names | **Proposed:** worked out from each account's type and job, so no new data |

## 8. What we lose with v2

| # | Lost or harder | Who notices | Severity | Mitigation |
|---|---|---|---|---|
| L1 | **The Mapping tab, Layout tab and Settings tab change for funds *without* the ledger** (D4 revised): Mapping becomes Accounts, Layout and Settings move behind ⚙ Setup | Financial Statements users who don't use the ledger, possibly in production | High if Financial Statements is used in production | Keep today's four tabs for ledger-off funds (D4 as first approved), or keep Layout and Settings as tabs for everyone |
| L2 | **Live checks while editing rules**: today the Mapping tab shows the checks beside the rules and updates as you change them | Anyone mapping a new fund | Medium | Add the checks summary line to the Accounts toolbar, with the detail one click away |
| L3 | **Full checks on the statement page**: v2 shows one line and a link to Close the period | Reviewers and auditors reading a statement; ledger-off funds have no Close page at all | Medium | Ledger-off funds keep today's Checks panel; ledger funds keep the line with an expand |
| L4 | **One more click** to reach Layout, Settings, the Day book and system accounts | Frequent users of those pages | Low | Setup and All transactions are one click from every page |
| L5 | **The Overview as one dashboard** (status, counts, system accounts, posting rules on one page) | Someone wanting the whole ledger at a glance | Low | Close the period plus Setup's settings list cover it, split by job |
| L6 | **The stat cards** (accounts, system accounts set, journals approved / waiting) | — | Low | The journal count is on the Journal vouchers tab badge; the rest is in Setup |
| L7 | **Typing lines straight away**: the journal form opens on "What happened?", so a power user needs "Type the lines myself" (one click) | Experienced accountants | Low | Remember the last choice; keyboard shortcut |
| L8 | **Plain words on the India site**: Tally terms become the labels (Particulars, Books beginning from, Dr/Cr); plain explanations move to tooltips | Ops and client-success staff who aren't accountants | Medium | Tooltips on every label; the guide explains each term |
| L9 | **"Goes up / goes down" signs** give way to Dr/Cr on balances | Newcomers (the showcase guide uses +/−) | Low | The journal preview keeps a "goes down" sentence; the guide explains Dr/Cr |
| L10 | **"Adjustment" as a journal kind** is replaced by Journal for new journals, so two kinds mean the same thing on old records | Anyone filtering journals by kind | Low | Show existing Adjustment journals as Journal |
| L11 | **The "How the mapping works" card** on the Mapping tab | New mappers | Low | Fold its five points into the Upload rules help tooltip |
| L12 | **Bookmarks and links** to the old Overview, Mapping and Day book URLs | Anyone with bookmarks; links in emails and guides | Low | Old routes redirect to their new home |
| L13 | **Feature tests** tied to today's ids and navigation | Developers | One-off cost | Updated in Phase 6 |

Nothing in the engine is lost: every calculation, check, record and download stays (§6).
