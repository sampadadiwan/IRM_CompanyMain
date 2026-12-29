# Debt Fund Management — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **New to debt funds?** Read [Debt funds explained](../../../docs/modules/funds/debt_fund_gap_analysis.md#2-debt-funds-explained) first.

> **Planning phase — no code changes.**

---

## Why

- **CapHive can't run a debt fund today.** It values a holding as quantity × price; a loan needs a rate, a schedule and a daily accrual.
- **A debt fund asks different questions:** are we being paid, who is late, and will we get the money back?
- **Teams answer them in spreadsheets,** one per loan, so a missed coupon can go unnoticed for weeks.
- **No debt fund is live,** so there is no data to migrate.

## What Changes

- A closed-ended fund can be switched on for **loans**. Its **Portfolio** tab gains a **Loans** screen, beside Investments, with five views: Overview, Loan book, Dues, Credit and Period close.
- **Overview** answers "what needs me today?" with one ordered list, and one button per row.
- Each loan has **approved terms**, a **payment schedule**, and a page showing what was due, what came in and what is late.
- Terms can be **typed in**, or **described in words** and drafted by AI, then corrected until right.
- Overdue days, interest earned, covenants, credit status and loan ratios are worked out by CapHive.
- At period end, CapHive prepares the interest and value entries; an approver approves them.
- Equity funds, and funds without the switch, look and calculate exactly as before.

### Key concepts

```mermaid
flowchart LR
    T["Terms<br/>what was agreed"] --> S["Dues<br/>what should be paid"]
    S --> R["Receipts<br/>what was paid"]
    S --> A["Accrued interest<br/>earned so far"]
    R --> O["Overdue<br/>due minus paid"]
    O --> C["Credit status<br/>how worried are we?"]
    A --> P["Period close<br/>books and value"]
    C --> P
```

| Concept | What it means for you | Example |
|---|---|---|
| Loan | One borrower's debt held by one fund | Nila Foods, ₹10 cr at 14% |
| Terms | The approved rules of the loan, in dated versions | 14% a year, quarterly, repaid at the end |
| Due | One payment the borrower must make | ₹35 lakh on 1 Apr 2027 |
| Receipt | Money that arrived, matched to dues | ₹31.5 lakh cash + ₹3.5 lakh TDS |
| Accrued interest | Interest earned but not yet due | ₹34.61 lakh at 31 Mar 2027 |
| Days overdue | Days since the oldest unpaid due date | Kaveri Logistics: 45 |
| Credit status | Performing, Watch, Overdue, Default, Restructured, Closed | Orion Textiles: Default |
| Non-accrual | Stop counting interest as income, because it may never arrive | Orion Textiles, from 11 Dec 2026 |
| Covenant | A promise the borrower must keep, tested on a date | Net debt no more than 4.0x yearly profit |
| Period close | Fixing the period's interest and values so reports don't move | Jan–Mar 2027 |

**Approval on every important change**

- **What:** one person prepares; anyone with the Approver role approves, including the person who prepared it.
- **Covers:** loan terms, non-accrual, value reductions, write-offs, restructures and period closes.
- **Doesn't cover:** recording a receipt or a covenant result. These are facts, can be reversed, and are logged.
- **Example:** Meera enters Vela Solar's terms. Meera or Rahul can approve them, and the page names who did.

### Flow Diagram

**Collecting interest**

```mermaid
flowchart LR
    subgraph B["Before"]
        B1["Look up the due date<br/>in a spreadsheet"] --> B2["Check the bank"] --> B3["Type income<br/>into CapHive"] --> B4["Work out late days<br/>by hand"]
    end
    subgraph N["After"]
        N1["CapHive lists<br/>today's dues"] --> N2["Record receipt,<br/>amounts pre-filled"] --> N3{"Paid in full?"}
        N3 -- "yes" --> N4["Due is settled"]
        N3 -- "no" --> N5["Shortfall stays overdue<br/>and moves up the list"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B1,B2,B3,B4 manual
    class N1,N2,N4,N5 new
```

**Setting up an unusual loan**

```mermaid
flowchart LR
    subgraph B["Before"]
        B1["Read the term sheet"] --> B2["Build a spreadsheet"] --> B3["Hope the formula<br/>is right"]
    end
    subgraph N["After"]
        N1["Paste the description"] --> N2["AI drafts the terms"] --> N3["See the full schedule"] --> N4{"Right?"}
        N4 -- "no: nudge or edit" --> N2
        N4 -- "yes" --> N5["Approver approves"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B1,B2,B3 manual
    class N1,N2,N3,N5 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund manager, can edit the fund | Adds loans, records receipts, follows up late payers |
| Rahul | Approver | Approves terms, credit decisions and closes |
| Anita | Fund accounting | Runs the period close |
| CapHive support | – | Switches loans on for the firm |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund, borrower and<br/>LP commitments exist"]
    end
    subgraph PA["Part A — once per loan"]
        A1["A1 Add loan"] --> A2["A2 Type or describe terms"]
        A2 --> A3{"A3 Schedule right?"}
        A3 -- "no" --> A2
        A3 -- "yes" --> A4["A4 Rahul approves"]
        A4 --> A5["A5 Record the draw"]
    end
    subgraph PB["Part B — every day"]
        B1["B1 Open Overview"] --> B2["B2 Record receipts"]
        B2 --> B3{"B3 Anything late?"}
        B3 -- "yes" --> B4["B4 Note the follow-up,<br/>review status"]
    end
    subgraph PC["Part C — every quarter"]
        C1["C1 Record covenants"] --> C2["C2 Review values"] --> C3["C3 Rahul approves<br/>the close"]
    end
    subgraph PD["Part D — if terms change"]
        D1["D1 New version,<br/>approved again"]
    end
    P0 --> A1
    A5 --> B1
    B3 -- "no" --> C1
    B4 --> C1
    D1 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4,A5,D1 once
    class B1,B2,B3,B4,C1,C2,C3 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| "Debt funds" on for the firm | Shows the feature | CapHive support |
| "Loans" on for the fund | Shows the Loans screen | Fund › Edit › Features |
| Borrower as a portfolio company | The loan belongs to it | Existing portfolio company screen |
| Someone with the Approver role | Terms, decisions and closes need approval | User settings |
| Benchmark rates, floating loans only | The coupon needs them | Loan book › Actions › Benchmark rates |

### Part A — once per loan

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Fund › Portfolio › Loans › Loan book › **Add loan** | Picks the borrower and names the loan | Creates a draft | A four-step form |
| A2 | Meera | Step 2, Terms | Types terms, or chooses **Describe in words** | Checks each term; AI drafts only if switched on | Terms in plain words, with open questions |
| A3 | Meera | Step 3, Check schedule | Reviews every payment | Builds the schedule | Totals, first and last payment, yearly return |
| A4 | Rahul | Loan page › **Approve terms** | Approves or rejects with a reason | Locks the version | "Terms approved" |
| A5 | Meera | Loan page › **Record draw** | Enters date and amount lent | Adds the holding purchase and starts interest | Outstanding ₹10.00 cr |

### Part B — every day

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Fund › Portfolio › Loans | Reads the list from the top | Orders by urgency | "What needs attention", six cards, expected against received |
| B2 | Meera | **Record receipt** on a row | Confirms date, cash and TDS | Settles the oldest due first | Row updates without a page reload |
| B3 | – | Overnight | – | Counts overdue days | Late loans rise in the list |
| B4 | Meera | Loan page › Credit | Notes the call, reviews suggested status | Asks Rahul where approval is needed | The history of what was decided and why |

### Part C — every quarter

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Credit › **Record result** | Enters each covenant's figure | Pass or breach | Breaches join the watchlist |
| C2 | Anita | Period close › **Prepare close** | Confirms each loan's value | Works out interest earned | A checklist, with what blocks the close |
| C3 | Rahul | Period close › **Approve close** | Approves | Saves the figures and a ledger journal | "Closed on 05/04/2027 by Rahul" |

### Part D — if terms change

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| D1 | Meera | Loan page › Terms › **Change terms** | Edits and picks the date it applies from | Keeps past dues; rebuilds future ones after approval | Old and new terms side by side |

### What you see

**Overview, Alpha Credit Fund I, 31 Mar 2027**

```
 Outstanding   Overdue      Received this qtr   Running yield   At risk 90+   Accrued
 ₹20.00 cr     ₹78.00 lakh  45%                 13.6%           20%           ₹46.74 lakh

 What needs attention (6)                                          All · Payments · Credit · Approvals
 1  Orion Textiles   200 days overdue · ₹54.00 lakh     In default since 11/12/2026   [Review recovery]
 2  Kaveri Logistics 45 days overdue · ₹24.00 lakh      45 more days to 90            [Record receipt]
 3  Kaveri Logistics Covenant breached · 4.3x, max 4.0x Fix by 15/04/2027             [Review covenant]
 4  Vela Solar       Terms waiting for approval         Prepared by Meera             [Review terms]
 5  Jan–Mar 2027     Period ends today                  3 loans to value              [Prepare close]
 6  Nila Foods       ₹35.00 lakh due tomorrow           Paid on time so far           [Record receipt]
```

How the cards add up:

- **Outstanding:** 10 + 6 + 4 = ₹20.00 cr.
- **Overdue:** Kaveri 24 + Orion 3 × 18 = ₹78.00 lakh.
- **Received this quarter:** 35 ÷ (35 + 24 + 18) = 45%.
- **Running yield:** interest on accruing loans (1.40 + 0.96) ÷ value of all loans 17.3 = 13.6%.
- **At risk 90+:** Orion's whole ₹4 cr ÷ 20 = 20%.
- **Accrued:** Nila 34.61 + Kaveri 12.13 + Orion 0 = ₹46.74 lakh.

### What goes wrong

Kaveri pays ₹15 lakh of the ₹24 lakh due.

1. Meera records ₹15 lakh. CapHive says **"₹9.00 lakh will stay overdue from 14/02/2027."**
2. The loan stays in the list at ₹9.00 lakh, still 45 days overdue.
3. If the balance is unpaid on 15/05/2027, day 90, CapHive suggests Default and non-accrual.
4. Meera agrees and Rahul approves. If the money comes first, the suggestion disappears.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add the loan and check its schedule | Meera | Once per loan |
| 2 | Approve the terms | Rahul | Once per version |
| 3 | Clear the Overview list | Meera | Daily |
| 4 | Record covenant results | Meera | On each test date |
| 5 | Prepare and approve the close | Anita, Rahul | Every quarter |

---

## User Stories

### US-1: See what needs me today

**As a** fund manager, **I want** one ordered list of loan problems and tasks, **so that** nothing is missed.

- The most urgent item is first, and each row names the loan, the amount, the reason and one action.
- An empty list says "Nothing needs attention" and shows the next due date.

### US-2: Know who has paid

**As a** fund manager, **I want** dues beside receipts, **so that** I can chase shortfalls.

- Part-payments, late payments and TDS are shown separately.
- I can record or reverse a receipt without leaving the list.

### US-3: Set up a loan I can trust

**As a** fund manager, **I want** to see every future payment before approval, **so that** mistakes surface early.

- Nothing is active until someone with the Approver role approves it.

### US-4: Describe an unusual loan in words

**As a** fund manager, **I want** AI to draft the terms and accept my corrections, **so that** bespoke loans fit.

- AI asks when wording is unclear, and shows the effect of each change on payments.

### US-5: Spot trouble early

**As a** credit lead, **I want** covenant breaches and late days on one watchlist, **so that** I act before a default.

### US-6: Close a period once

**As a** fund accountant, **I want** interest and values prepared and approved together, **so that** the books match reports.

### US-7: Track what the fund owes

**As a** fund manager, **I want** the fund's own borrowing and limits, **so that** we stay within them.

---

## UI Behavior

HTML mocks of the key screens are in [`mocks/`](mocks/).

### The Loans screen

| View | The question it answers | Main content |
|---|---|---|
| **Overview** | What needs me today? | Six cards, attention list, expected against received by month, loans by lateness |
| **Loan book** | What do we hold? | One row per loan; **Add loan** |
| **Dues** | Who should pay, and did they? | One row per due; opens on Overdue |
| **Credit** | Who worries us? | Watchlist and covenants |
| **Period close** | Are the books done? | Checklist for the open period; past closes |

**Behavior notes:**
- It's opened from the fund's **Portfolio** tab, beside Investments. The number of overdue loans shows on the Portfolio tab.
- It opens on Overview.
- Every figure has a tooltip saying how it is worked out. Clicking a card opens the rows behind it.
- "As of" time is shown. **Refresh** updates it.
- Fund borrowing appears as a sixth view only once the fund has a facility.

### The loan page

```
 Nila Foods — 14% NCD                                   Performing        [Record receipt] [Actions ▾]
 Outstanding ₹10.00 cr · Next due ₹35.00 lakh on 01/04/2027 · Accrued ₹34.61 lakh · Matures 01/04/2029
 What's next: ₹35.00 lakh is due tomorrow. Nothing is overdue.
 [Payments] [Terms] [Income] [Credit] [Activity ▾]
```

- **Payments** shows each due with its receipts underneath, so expected and actual are never two lists.
- **Income** shows interest earned, cash received and overdue by month, so earned and paid are never confused.
- **Activity** holds notes, tasks, calendar, documents and history, as on an investor's page.
- **Terms** reads in plain words, with older versions below.

### Record receipt

- Amount, date and TDS are pre-filled from the oldest due.
- The popup shows the result before saving: which dues will be settled and what stays overdue.

### Add a charge

- On the loan page, under **Actions**. It's for money owed that the terms don't schedule: penal interest, this year's revenue share, or another fee.
- For penal interest the amount is suggested, with its working. Staff can change it. A reason is required.
- The charge joins Payments with a **Charge** badge and can be cancelled while unpaid.

### Upload a payment list

- On the Terms step of Add loan or Change terms: download the template, fill in dates and amounts, and upload it.
- Problems are listed by row and nothing is saved until they're fixed. A correct file goes to Check schedule, then approval.

### Describe in words

- Left: the description, each sentence marked as used or not modelled. Right: the terms and first payments.
- Below: open questions, a box for corrections, and before → after for each proposed change.

---

## What This Feature Does NOT Cover

| Excluded | Covered in |
|---|---|
| Open-ended credit funds | Out of scope (decided 26/12/2026) |
| Emails or a portal for borrowers | Later, if asked |
| New LP screens | LPs keep today's portfolio and statement screens |
| Automatic benchmark rate feeds | Later; rates are typed in or imported |
| Pricing by discounted cash flow, options and conversion rights | Later |
| What-if scenarios for loans | Later |
| Fund cash planning, bank feeds, more AI agents and other items in the product requirements document | [prd-comparison.md](prd-comparison.md) |
| A ready-made US or updated SEBI rule pack | Needs counsel; the loan data becomes available to packs here |
| US tax forms, K-1s and withholding by LP | [US tax documents](../../../docs/gtm/us_gtm/us_tax_forms.md) |
| Correcting existing equity figures (P1–P5 in the gap analysis) | Separate changes |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Borrower | A portfolio company of the firm | – |
| Face value | More than 0 | – |
| Maturity date | After the issue date | – |
| Rate | 0 to 100% | – |
| Benchmark and spread | Needed for a floating rate; floor optional | No floor |
| Payment frequency | Monthly, quarterly, half-yearly, yearly, or at maturity | Quarterly |
| Interest method | Equal instalments, actual/365, actual/360 or 30/360 | INR: equal instalments; USD: actual/360 |
| Draw | Date within the loan's life; total no more than face value | Remaining amount |
| Receipt date | Not in the future; on or after the first draw | Today |
| Receipt amount | Cash + TDS more than 0 | Oldest due |
| Charge | Amount more than 0; reason required; due date in an open period | Penal interest: worked out from the late payments |
| Penal rate | 0 to 100% a year; optional | None |
| Uploaded payment list | xlsx, up to 2 MB and 600 rows; principal equals the loan amount; drawn in full | – |
| Non-accrual point | 1 to 365 days overdue, set per fund | 90 |
| Description for AI | Up to 10,000 characters | – |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Someone without the Approver role opens the approval | No Approve button: "Only users with the Approver role can approve terms" |
| No other approver exists | "Nobody can approve yet. Give a user the Approver role" |
| Open questions remain | "Answer 2 open questions before submitting" |
| Part-payment | "₹9.00 lakh will stay overdue from 14/02/2027" |
| More than all dues is received | "₹2.00 lakh is more than is due. Keep it on account, or treat it as early repayment" |
| Receipt in a closed period | "Jan–Mar 2027 is closed. Use a date from 01/04/2027, or ask to reopen it" |
| Uploaded principal doesn't add up | "Principal adds up to ₹7.50 cr, but the loan is ₹8.00 cr" |
| Cancelling a part-paid charge | "Money has been received against this. Reverse the receipt first" |
| Rate missing for a floating loan | "Add the SOFR rate for 01/04/2027 to work out this payment" |
| Loan reaches the non-accrual point | "90 days overdue. Mark as default and stop counting interest?" |
| AI is off | "Describe in words is off for your firm. You can still type the terms" |
| AI fails | "Drafting didn't work. Your description is saved. Try again or type the terms" |
| A known figure can't be matched | "No reading of these terms gives ₹30.00 lakh. Nothing was changed" |
| Fund has no loans | "No loans yet" with **Add loan** |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Open- or closed-ended? | Closed-ended only (user, 26/12/2026) |
| 2 | Separate loan system or extend holdings? | **Extend holdings — recommended, needs approval with this proposal** |
| 3 | Fixed-rate only first? | Fixed and floating in phase 1, because US loans usually float; rates typed in |
| 4 | Who changes a status? | CapHive suggests; a person decides; default and non-accrual need approval |
| 5 | AI access | Off until each firm switches it on |
| 6 | Income in MOIC | Existing MOIC unchanged; debt funds add their own ratios |

---

## Capabilities

### New Capabilities

- `funds/debt-loan-terms`: loans, approved terms in versions, schedules, draws and benchmark rates
- `funds/debt-loan-collections`: dues, receipts, TDS, part-payments, overdue days and alerts
- `funds/debt-fund-workspace`: the Loans screen, Overview, lists and the loan page
- `funds/debt-terms-ai-drafting`: describing a loan in words and correcting the draft
- `funds/debt-credit-monitoring`: covenants, credit status, value reductions and loan ratios
- `funds/debt-period-close`: accrued interest, values, ledger journals and interest distributions
- `funds/debt-fund-borrowing`: the fund's own borrowing, and loan data for compliance checks

### Modified Capabilities

None. Existing screens gain links, but no existing requirement changes.

---

## Impact

- **Fund page:** the Portfolio tab becomes a menu with Investments and Loans when loans are on; otherwise it's unchanged.
- **Fund features form and firm settings:** one new switch each.
- **Holding page:** a link to the loan.
- **Fund value and return ratios:** include saved loan interest; zero for funds without loans.
- **Compliance:** packs can read loans and fund borrowing.
- **No change** to LP screens, investor emails or equity funds' figures.

---

## Benefits

1. Late payments appear the next morning, not at quarter end.
2. One place shows what was promised, what was paid and what is at risk.
3. Unusual loans can be set up without a spreadsheet or a developer.
4. Books, ratios and statements use the same approved figures.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | The firm's staff who can already see the fund. Editing needs edit access; approving needs the Approver role |
| Can LPs see loans, late payers or notes? | No. LPs keep the screens they have |
| Does it change equity funds? | No. Without the switch nothing appears and no figure changes |
| Does AI work out any amount? | No. AI drafts terms; CapHive's own code calculates every payment |
| Can a fund hold shares and loans? | Yes. Loan ratios count loans only; fund returns cover both |
| What if a loan is too unusual? | Upload its payment schedule. Receipts, overdue days and ratios still work |
| Are emails sent? | One morning summary to staff who follow loans, plus approval and breach alerts. None to borrowers or LPs |
| Can support switch it off again? | Yes. Screens hide and data is kept |

---

## Design Principle for the Next Phase

- **Add beside, not inside:** new tables next to holdings; every change to an existing model is listed for approval.
- **One home per fact:** dues and receipts are never two competing lists, and a loan never has two outstanding balances.
- **Fast screens:** lists read stored positions; nothing recalculates a schedule per row.
- **Watch the double count:** principal, discount and PIK can reach the ledger twice. The design must show how they don't.
