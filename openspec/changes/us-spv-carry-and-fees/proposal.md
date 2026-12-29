# US SPV Fees and Carry on Distributions

> **Audience:** product, QA, support. **Companions:** [Design](design.md) · [Spec](specs/funds/spv-carry-and-fees/spec.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)
> **Planning only.** Start with the [Workflow Journey](#workflow-journey). [Seven decisions](design.md#risks-and-open-questions) need your answer.

## Why

- When an SPV sells its shares, the manager must take its fees and its share of profit (carry) before paying investors.
- CapHive stores the rates (setup fee, management fee, carry) but never uses them. The split is done in a spreadsheet and uploaded.
- A mistake there pays real money to the wrong person.
- The parts after the split already work: payments, approval, notices, bank file, books.

## What Changes

- A new page on US SPVs, **Distribute with fees and carry**, works out each investor's payout and shows every step.
- Creating it makes an ordinary distribution with the fees and carry already deducted.
- Ordinary funds, and the ordinary **New Distribution** and upload on an SPV, stay as they are. Nothing is **BREAKING**.

### Key concepts

```mermaid
flowchart LR
    M["Amount to pay out"] --> S["Each investor's share"]
    S --> F["Fees"]
    F --> C["Money back"]
    C --> P["Profit"]
    P --> K["Carry to manager"]
    P --> I["Rest to investor"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Amount to pay out | Cash from the sale, after sale costs | $5,000,000 |
| Share | The investor's part, by commitment | Asha, 5%: $250,000 |
| Fees | Setup fee (once) and management fee (for the dates you give) | none here: taken when investors paid in |
| Money back | What the investor paid in, returned before any profit | $100,000 |
| Profit | What is left after fees and money back | $150,000 |
| Carry | The manager's part of the profit | 20%: $30,000 |
| Waterfall | This whole order of steps | all rows above |
| Unit class | The group an investor belongs to, holding their three rates | "Member" 20% carry; "Manager" 0% |

**Waterfall across several payouts**

- **What:** the steps look at everything paid so far, not only today's payout.
- **Why:** otherwise an investor could pay carry before getting their money back.
- **Does not cover:** a minimum return before carry (hurdle), or shares handed over instead of cash.
- **Example:** Asha gets $75,000 first (no carry), then $175,000. $25,000 completes her money back, $150,000 is profit, carry is $30,000. One payout gives the same total.

### Flow Diagram

**Before**

```mermaid
flowchart LR
    A["Sale money arrives"] --> B["Work out split<br/>in a spreadsheet"]:::bad --> C["Upload payments<br/>and expense entries"]:::bad --> D["Approve and pay"]
    classDef bad fill:#f8d7da,stroke:#b02a37,color:#000
```

**After**

```mermaid
flowchart LR
    A["Sale money arrives"] --> B["Enter the amount,<br/>check the preview"]:::good --> C["Create distribution"]:::good --> D["Approve and pay"]
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
```

## Workflow Journey

Northstar SPV I raised $2,000,000 and is sold for $5,000,000. Carry is 20%.

### Who is involved

| Who | Does |
|---|---|
| Priya, SPV manager | Enters the amount, checks, creates |
| Dev, approver | Checks and approves |
| Asha, Ben, Chen, investors | Get a notice and the money |

### The journey on one page

```mermaid
flowchart TD
    subgraph A["Before you start"]
        A1["1 Check rates<br/>on unit classes"] --> A2["2 Check all money<br/>is collected"]
    end
    subgraph B["Every payout"]
        B1["3 Enter amount,<br/>date and fees"] --> B2{"4 Anything<br/>to fix?"}
        B2 -- "yes" --> B3["Fix it"] --> B1
        B2 -- "no" --> B4["5 Create<br/>distribution"]
        B4 --> B5{"6 Approver<br/>agrees?"}
        B5 -- "no" --> B6["Delete, start again"] --> B1
        B5 -- "yes" --> B7["7 Notices, bank file,<br/>mark paid"]
    end
    subgraph C["Afterwards"]
        C1["8 Pay the manager<br/>from the SPV's bank"]
    end
    A2 --> B1
    B7 --> C1
```

### Before you start

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| 1 | Priya | SPV › Actions › Fund Setup › Fund Unit Settings | Check the three rates; put anyone who pays no fees in a class with 0% | Nothing new | Rates per class |
| 2 | Priya | SPV › Calls | Check every call is collected | Nothing new | Nothing outstanding |

### Every payout

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| 3 | Priya | SPV › Distributions › **Distribute with fees and carry** | Title, date, amount; tick the setup fee or give management fee dates if owed; **Preview** | Works out every investor; saves nothing | The table below |
| 4 | Priya | Same page | Fix anything listed under "Fix before you can create" | Hides Create until fixed | What is wrong and where |
| 5 | Priya | Same page › **Create distribution** | Confirm in the popup | Creates the distribution, payments, entries and working | The distribution page |
| 6 | Dev | Distribution › **Approve** | Read the **Fees & Carry** tab, approve | Checks payments still match the working | Approved |
| 7 | Priya | Distribution | Generate notices, bank file, mark paid (all as today) | Investors are emailed as today | Paid |
| 8 | Priya | The SPV's bank | Pay the manager | CapHive shows what is owed; it does not send this payment | "Owed to manager $600,000" |

### What you see

```
Distribute with fees and carry — Northstar SPV I
Amount $5,000,000   Date 03/15/2030   Setup fee [ ]   Management fee from [      ] to [      ]

 Paid out $5,000,000 | Fees $0 | Money back $2,000,000 | Carry $600,000 | To investors $4,400,000

Investor   Class    Share       Fees  Money back   Profit      Carry 20%   Gets
Asha       Member     250,000      0     100,000     150,000     30,000      220,000
Ben        Member   1,250,000      0     500,000     750,000    150,000    1,100,000
Chen       Member   3,500,000      0   1,400,000   2,100,000    420,000    3,080,000
Total               5,000,000      0   2,000,000   3,000,000    600,000    4,400,000
                                                   [Cancel]  [Create distribution]
```

Check for Asha: 250,000 − 100,000 = 150,000; × 20% = 30,000; 250,000 − 30,000 = 220,000.

### What goes wrong

- Ben has paid $400,000 of $500,000. The preview says "Ben has $100,000 still to pay. Collect it before paying out." Create is not offered.
- Priya records Ben's payment, clicks **Preview** again, and creates.

### Summary: the minimum actions

| Who | Actions | How often |
|---|---|---|
| Priya | Enter, preview, create | Each payout |
| Dev | Approve | Each payout |

## User Stories

| # | As | I want | So that |
|---|---|---|---|
| US-1 | manager | the split worked out from the SPV's own rates | I don't use a spreadsheet |
| US-2 | manager | to take a fee that was not taken when investors paid in | the SPV can charge at exit |
| US-3 | approver | to see each step per investor | I can check before money moves |
| US-4 | investor | the notice to show fees and carry | I know why I got this amount |

## UI Behavior

| Screen | Behavior |
|---|---|
| SPV › Distributions tab | New button **Distribute with fees and carry**, US SPVs only, next to **New Distribution** |
| New page | Form above, preview below. **Create distribution** appears only with a clean preview |
| Confirm popup | Cards: distribution created, payments created, fees and carry deducted, approval still needed |
| Distribution page | New tab **Fees & Carry**: the saved table, rates used, and "Owed to manager" |

## What This Feature Does NOT Cover

- Hurdle, catch-up, tiered carry. An SPV class with a hurdle is stopped, not guessed.
- Fees taken when investors pay in (call fees do this today), expense reserve.
- Sending the manager's money, clawing back carry, tax withholding, in-kind payouts.
- Estimated carry in returns while the shares are still held.

## Validation Rules

| Case | Message |
|---|---|
| No amount, zero or negative | "Enter an amount above 0" |
| Money outstanding | "<name> has <amount> still to pay. Collect it before paying out." |
| Fees above a share | "Fees for <name> are more than their share. Lower the fees or the period." |
| Earlier distribution unapproved | "Approve or delete <title> first." |
| Earlier upload with deductions | "<title> has deductions CapHive did not work out. Use New Distribution or an upload instead." |
| Rates missing | "<name> is in class <class>, which has no rates. Add it in Fund Unit Settings." |
| Hurdle set | "Class <class> has a hurdle, which is not supported here." |
| Setup fee twice | "The setup fee was already taken on <title>." |
| Management dates overlap | "Management fee is already taken up to <date>." |
| Figures changed since preview | "Something changed since the preview. Check the new figures." |
| Paid in not in proportion to commitments | Warning only: "Investors have not paid in proportion to their commitments. The amounts paid are right, but notices will share face value and income by commitment %." |
| Title or date missing; "to" before "from" | "Enter a title" / "Enter the payout date" / ""To" is before "from"" |
| Title already used | "A distribution with this title already exists" |
| Approve before payments exist | "The payments are still being created. Try again in a minute." |
| Change the date or a fee line | "The date and fees of this distribution cannot be changed, because its fees and carry were worked out from them. Delete it and create it again." |
| Delete with a later payout | "Delete <later title> first. Its carry was worked out from this distribution." |
| Bulk delete of its entries | "<n> entries were left out because they belong to <title>. Delete that distribution to remove them." |

## Behavior Rules

- Fees come first, then money back, then the profit split.
- Money back means everything the investor paid in, fees included.
- Carry is worked out per investor and rounded to the cent. The manager's total is the sum.
- A saved working never changes. To correct it, delete the distribution and create it again.
- Approval is refused when payments no longer match: "Payments don't match the fees and carry working. Delete this distribution and create it again."

## Resolved Design Decisions

| Decision | Why |
|---|---|
| Rates come from the investor's unit class | Already stored; a 0% class is how you waive |
| The manager gives the management fee dates | CapHive can't know what was agreed or already taken |
| Result is an ordinary distribution | Approval, notices, bank file and books already work |

## Capabilities

### New Capabilities

- `funds/spv-carry-and-fees`: works out fees, money back and carry for a US SPV payout and creates the distribution.

### Modified Capabilities

None. Existing distributions keep their behavior.

## Impact

- Distribution page (one tab), SPV Distributions tab (one button), Account Entries (these entries can't be deleted by hand).
- Investors receive the notices they receive today, with fee and carry lines.

## Benefits

- No spreadsheet between the sale and the payment; every cent has a visible reason.

## FAQ

| Question | Answer |
|---|---|
| Which SPVs? | US SPVs of firms with SPVs switched on |
| Do old SPVs change? | No. Nothing happens until someone uses the new page |
| How do I waive carry for a friend of the firm? | Put them in a unit class with 0% carry |
| Can I still upload my own split? | Yes, as today |
| What if the sale loses money? | No carry. Investors get their share |

## Design Principle for the Next Phase

- Risk: a second way of paying investors. The design must only produce inputs for the existing distribution.
