# US SPV K-1 Delivery and Tax Tasks — Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey).** Planning only, no code changes.
> **CapHive does not prepare K-1s or tax returns.** The SPV's accountant does. CapHive delivers the finished files and tracks dates.

---

## Why

- Every investor in a US SPV needs a **Schedule K-1** each spring to file their own tax return.
- Today K-1s would be emailed by hand: no proof of delivery, and a real risk of sending one investor's tax details to another.
- The existing bulk import (Fund Docs) matches files by folio number, but the investor can see a file **as soon as it is imported**. Nobody can check the matches first.
- Tax deadlines are not tracked. The Filings screen covers only Form D and state notices.

## What Changes

- **Tax documents** tab on a US SPV: upload a ZIP, check who each file belongs to, release, see who has opened.
- **Corrected K-1** replaces the old one. A wrongly released file can be **withdrawn** at once.
- **Electronic delivery consent** is recorded per investor. Without it, CapHive lists the investor for a paper copy.
- **Yearly tax tasks** appear by themselves in the existing **Filings** screen, calendar and reminders.
- Every tax date carries its source and shows **"Pending legal review"** until an accountant or lawyer confirms it.
- US SPVs only. No other fund changes.

### Key concepts

```mermaid
flowchart LR
    P["Accountant<br/>prepares K-1s"] --> U["Uploaded<br/>and matched"]
    U --> R["Released"]
    R --> D["Delivered"]
    R --> O["Opened"]
    C["Consent"] --> D
    T["Tax rule"] --> K["Tax task<br/>with a due date"]
    D --> K
```

| Concept | What it means for you | Example |
|---|---|---|
| Schedule K-1 | One investor's share of the SPV's yearly tax return | Lena's K-1 for 2027 |
| Tax year | The calendar year the K-1 is about, not the year it is sent | 2027, sent in March 2028 |
| Matched | CapHive knows which investor the file belongs to. The investor sees nothing yet | `K1_F-0002.pdf` → Lena Ortiz |
| Released | The investor can open it and is emailed | Released Mar 10, 2028 |
| Consent | The investor agreed to get K-1s electronically instead of on paper | Lena agreed Jan 20, 2028 |
| Delivered | Released **with** consent, or a paper copy recorded as posted | 17 of 18 delivered |
| Opened | Someone on the investor's side opened the file in CapHive | Lena, Mar 11, 2028 |
| Withdrawn | Taken back after release, with a reason | Sent to the wrong investor |
| Tax task | One tax duty of the SPV with a due date | Form 1065 for 2027 |
| Extension | More time to file, asked for on IRS Form 7004 | Mar 15 → Sep 15, 2028 |

- **Delivered and Opened are different.** Not opening a K-1 does not make it undelivered.
- **Opened does not mean downloaded or read.** CapHive records opens only.

### Flow Diagram

Before:

```mermaid
flowchart LR
    A["Accountant sends<br/>18 PDFs"] --> B["Email each one<br/>by hand"] --> C["Hope the address<br/>is right"] --> D["Answer 'where is<br/>my K-1?'"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A,B,C,D manual
```

After:

```mermaid
flowchart LR
    A["Accountant sends<br/>18 PDFs"] --> B["Upload one ZIP"] --> C["CapHive matches<br/>by folio number"] --> D["Check and release"] --> E["Investors emailed,<br/>opens recorded"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,E new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Priya | GP, can edit the SPV | Uploads, checks, releases, closes tasks |
| Accountant | Outside CapHive | Prepares the return and K-1s |
| Lena | Investor in Northstar SPV I | Consents, opens her K-1 |
| CapHive support | Support | Keeps the default tax rules |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z["US SPV with a<br/>confirmed first sale"]
    end
    subgraph PA["Part A — once per investor"]
        A1["A1 Investor gives consent"]
    end
    subgraph PB["Part B — every year"]
        B1["B1 Tax tasks appear"] --> B2["B2 Upload ZIP"] --> B3["B3 Check matches"] --> B4["B4 Release"]
        B4 --> B5["B5 Post paper copies"] --> B6["B6 Close the tasks"]
    end
    subgraph PC["Part C — when needed"]
        C1["C1 Record an extension"]
        C2["C2 Corrected K-1"]
        C3["C3 Withdraw"]
    end
    Z --> A1 --> B1
    B1 -.-> C1
    B4 -.-> C2
    B4 -.-> C3
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Confirmed first sale date | Decides the first tax year | SPV › Filings |
| Folio number on each file name | Matching | Give the accountant the folio list |
| Approved investor contact | Someone must receive the email | Stakeholder users |

### Part A — once per investor

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Lena | SPV › Tax documents | Reads the notice, clicks **Agree to electronic delivery** | Records who, when and which wording | "You will get K-1s electronically. You can change this at any time." |

### Part B — every year

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | — | Filings | — | In January, adds the tasks for the year that ended | "Form 1065, tax year 2027, due Mar 15, 2028" |
| B2 | Priya | SPV › Tax documents › Upload | Choose tax year and ZIP | Reads each file name, finds the folio | "18 files: 17 matched, 1 needs an investor" |
| B3 | Priya | Same list | Open files, choose the investor for the last one | Saves the choice | 18 matched |
| B4 | Priya | **Release 18** | Confirms on the summary cards | Investors can open and their contacts are emailed; those without consent are told a paper copy follows | "Released to 18 investors" |
| B5 | Priya | Row › **Record paper copy** | Posts it, enters the date | Marks it delivered | "Posted Mar 12, 2028" |
| B6 | Priya | Filings | Uploads proof for Form 1065. The K-1 task closes by itself when all are delivered | Marks done | Evidenced |

### Part C — when needed

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | Form 1065 task › **Record extension** | Enters the date Form 7004 was filed | Moves Form 1065 and K-1 dates | "Extended to Sep 15, 2028" |
| C2 | Priya | Row › **Upload corrected K-1** | Upload, then release | Old one marked Replaced | "Corrected" badge |
| C3 | Priya | Row › **Withdraw** | Gives a reason | Investor loses access at once | "Withdrawn. Opened by 1 person before that." |

### What you see

GTM mocks S17 and S18 (`docs/gtm/us_spv_mocks/index.html`) are the starting point; differences are in [design › What users see](design.md#what-users-see).

```
Northstar SPV I › Tax documents             Tax year [2027 v]  [Upload]
 [18 Expected] [18 Released] [17 Delivered] [11 Opened]
 Investor              Folio   File            Status     Delivery             Opened        Actions
 Harbor Family Office  F-0001  K1_F-0001.pdf   Released   Emailed Mar 10       2 people      v
 Lena Ortiz            F-0002  K1_F-0002.pdf   Released   Emailed Mar 10       Mar 11, 2028  v
 Omar Haddad           F-0018  K1_scan_17.pdf  Released   Paper copy needed    Not opened    v
```

- 18 released − 1 waiting for a paper copy = **17 delivered**.

### What goes wrong

- Priya picks the wrong investor for `K1_scan_17.pdf` and releases it.
- She clicks **Withdraw**. The link stops working at once and the row says who had already opened it.
- She uploads it again for the right investor. **CapHive cannot undo what was already seen**; she tells her lawyer.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Give consent | Investor | Once |
| 2 | Upload, check, release | GP | Once a year per SPV |
| 3 | Upload proof of filing | GP | Once per task |

---

## User Stories

- **US-1 Deliver K-1s:** as a GP, I want to upload all K-1s at once and check them before anyone sees them.
- **US-2 Get my K-1:** as an investor, I want my K-1 in one place, and only mine.
- **US-3 Answer "where is my K-1?":** as a GP, I want to see released, delivered and opened per investor.
- **US-4 Never miss a tax date:** as a GP, I want each year's tax duties created with dates I can trace to a source.

## UI Behavior

- **SPV › Tax documents tab** (fund staff): year picker, cards, list, upload, release.
- **SPV › Tax documents tab** (investor): consent, own documents by year.
- **Filings screen and tab:** tax tasks sit beside Form D and state notices, with a "Tax" filter.
- **Tax rules:** list and form, like State rules.

## What This Feature Does NOT Cover

| Excluded | Why / where |
|---|---|
| Preparing or filing K-1s, Form 1065 or any return | The accountant's work |
| Data export for the accountant | Separate change |
| Tax-adviser login limited to tax documents (mock S18) | Later |
| Reading tax numbers out of PDFs | See [design D5](design.md#d5-matching-by-folio-number-only) |
| Paying taxes, working out amounts, withholding | Later or never |
| Funds that are not US SPVs | Out of scope |
| Closing an SPV | Wind-down change. Here: a "last tax year" setting |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Upload | ZIP of PDFs, or one PDF | — |
| Tax year | First sale year to the current year | Last ended year |
| Extension filed date | On or before the original due date, not in the future | today |
| Paper copy date | Not before release, not in the future | today |
| Withdraw reason | Required | — |

## Behavior Rules

| Scenario | What user sees |
|---|---|
| No folio found in the file name | "Choose an investor" |
| Release with unmatched files | Only matched files are released; the rest stay |
| Second K-1 for the same investor and year | "Lena Ortiz already has a K-1 for 2027. Upload it as a correction." |
| No consent | "Paper copy needed" |
| No approved contact | "No one to notify. Add a user for this investor." |
| File is not a PDF | "Only PDF files can be delivered" |
| Rule not reviewed | "Pending legal review" on the task |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | New tracker for tax tasks? | No. Same Filings table and screens |
| 2 | Visible on upload? | No. Only after release |
| 3 | Attach the K-1 to the email? | No. Sign-in link only |
| 4 | Who prepares K-1s? | The accountant, never CapHive |

Decisions still needed are in [design › open questions](design.md#risks-and-open-questions).

---

## Capabilities

### New Capabilities
- `funds/spv-tax-documents`: upload, match, release, consent, opens, correction, withdrawal.
- `funds/spv-tax-tasks`: yearly tax tasks, tax rules, extensions.

### Modified Capabilities
- None in `openspec/specs/`. `us-spv-filings` is not archived yet; its filing sync must learn to leave tax rows alone (design, approval table).

## Impact

- Filings screen, tab, calendar, weekly digest and reminders gain tax rows for firms with US SPVs.
- Investors in US SPVs gain a Tax documents tab and one kind of email.

## Benefits

1. No K-1 reaches an investor unchecked.
2. "Where is my K-1?" has an answer on screen.
3. Tax dates are not kept in someone's head.

## FAQ

| Question | Answer |
|---|---|
| Is this tax advice? | No. Dates come from published sources and need your accountant's confirmation. |
| Why ask for consent? | IRS Rev. Proc. 2012-17 asks for it when a K-1 is sent electronically instead of on paper ([source](https://www.irs.gov/irb/2012-10_IRB)). Needs lawyer/accountant confirmation. |
| Can an investor without consent still open it? | Yes, and a paper copy is still needed. |
| Are Indian funds affected? | No. |

## Design Principle for the Next Phase

- Keep one filings table and one release step; new document types are new kinds, not new screens.
