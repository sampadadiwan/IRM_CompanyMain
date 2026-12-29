# US SPV Exit, Wind-Down and Closing — Proposal

> **Audience:** product, QA, support. **Companions:** [Mocks](mocks.html) · [Design](design.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)
> **Planning only.** Start with the [Workflow Journey](#workflow-journey). [Seven decisions](design.md#risks-and-open-questions) need your answer.
> **CapHive does not give legal or tax advice and files nothing.** Every legal date or step here [needs a lawyer or accountant to confirm it](design.md#legal-facts-and-sources).

## Why

- An SPV exists for one investment. After the exit it must pay out, file its last return, be dissolved and stop.
- Today a fund can't be marked closed. Dead SPVs stay in the list, keep sending reminders and still accept new calls.
- Nothing shows what is left to do, so a missed step (a final return, a state filing) is found late.
- Investors may receive shares instead of cash. CapHive distributions hold money only.

## What Changes

- **Wind-down tab:** a checklist of ten items. CapHive works out six from its own records; a person confirms four.
- **Closed SPV:** no new activity, no reminders. Investors and staff can still open everything. It can be reopened with a reason.
- **Final tax year:** the last Form 1065 and K-1 tasks are dated from the day the SPV ended, not from December.
- **Distribute shares:** hands the shares to investors, with fees and carry taken in shares.
- US SPVs only. Existing funds do not change. Nothing is **BREAKING**.

| Needed from another change | Used for |
|---|---|
| [us-spv-carry-and-fees](../us-spv-carry-and-fees/proposal.md) | Every payout split, cash or shares |
| [us-spv-k1-and-tax-tasks](../us-spv-k1-and-tax-tasks/proposal.md) | Final K-1 delivery and tax tasks |

### Key concepts

```mermaid
flowchart LR
    X["Exit"] --> P["Final payout"]
    P --> T["Final return<br/>and K-1s"]
    P --> D["Dissolution<br/>filed"]
    T --> C["Closed"]
    D --> C
    C -. "reopen" .-> W["Winding down"]
    W --> C
```

| Concept | What it means for you | Example |
|---|---|---|
| Exit | The SPV no longer holds the investment | Sold for $5,000,000 |
| In-kind | Investors get the shares, not cash | Asha gets 4,400 shares |
| Winding down | Paying out, filing and ending the SPV. New investors are stopped | Since Mar 18, 2030 |
| Final distribution | The last payout. You say which one it is | "Escrow release", $40,000 |
| Final tax year | The SPV's last tax year. It ends the day its affairs end, often mid-year | Jan 1 – Apr 30, 2030 |
| Certificate of cancellation | The state filing that ends the company | Delaware, May 6, 2030 |
| Closed | Nothing new can be recorded. Everything stays readable | Jul 22, 2030 |

**Winding down and closed are different**

| | Active | Winding down | Closed |
|---|---|---|---|
| New commitments | Yes | **No** | **No** |
| Calls, payouts, sales, statements, K-1s, filing proof | Yes | Yes | **No** |
| Filing and eligibility reminders | Yes | Yes | **No** |
| Open and download (staff and investors) | Yes | Yes | Yes |

### Flow Diagram

Before:

```mermaid
flowchart LR
    A["Shares sold"] --> B["Pay out"] --> C["Track the rest<br/>in a spreadsheet"]:::bad --> D["SPV stays open<br/>for ever"]:::bad
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
```

After:

```mermaid
flowchart LR
    A["Shares sold<br/>or handed over"] --> B["Pay out"] --> C["Work through<br/>the checklist"]:::good --> D["Close"]:::good
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
```

## Workflow Journey

Northstar SPV I: Asha (5%), Ben (25%), Chen (70%); $2,000,000 paid in; 100,000 shares; carry 20%.

### Who is involved

| Person | Role |
|---|---|
| Priya | Company admin at the GP. Starts, confirms, closes, reopens |
| Dev | Approves distributions, as today |
| Lawyer, accountant | Outside CapHive. Draft and file |
| Asha, Ben, Chen | Investors. Get money or shares, K-1s, a closing email |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z["Members' decision<br/>to end the SPV"]
    end
    subgraph PA["Part A — exit"]
        A1{"Cash or<br/>shares?"}
        A1 -- "cash" --> A2["A2 Record the sale,<br/>distribute"]
        A1 -- "shares" --> A3["A3 Distribute shares"]
    end
    subgraph PB["Part B — wind down"]
        B1["B1 Start wind-down"] --> B2["B2 Settle money,<br/>final payout"]
        B2 --> B3["B3 Final statements"]
        B2 --> B4["B4 Final return, K-1s"]
        B2 --> B5["B5 State cancellation"]
        B3 --> B6["B6 Bank and other<br/>accounts closed"]
        B4 --> B6
        B5 --> B6
        B6 --> B7["B7 Close"]
    end
    subgraph PC["Part C — later, if needed"]
        C1["C1 Reopen"]
    end
    Z --> A1
    A2 --> B1
    A3 --> B1
    B7 -.-> C1
    C1 -.-> B7
```

The order inside Part B is a suggestion. Only **Close** waits for everything.

### Part A — exit

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A2 | Priya | SPV › Portfolio, then Distributions | Record the sale; **Distribute with fees and carry** | As in the carry change | A distribution to approve |
| A3 | Priya | SPV › Distributions › **Distribute shares** | Holding, shares, date, price per share and its source; **Preview**; **Create** | Same fees and carry working, then turns it into whole shares | Shares per investor and for the manager |
| A3b | Dev, Priya | The distribution | Approve; instruct the transfer agent; mark completed; **Tell investors** | Takes the shares out of the SPV's holding. Keeps the payout out of the bank file | "Paid in shares" |

### Part B — wind down

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | SPV details › **Start wind-down** | Decision date, signed decision (file) | Stops new commitments; adds the state cancellation task | Wind-down tab, 10 items |
| B2 | Priya | Wind-down tab | Confirm nothing more is coming in and bills are paid; choose the final distribution | Checks every payout is approved and completed | Items turn Done |
| B3 | Priya | SPV › Commitments | Generate statements (as today) | Counts investors with a statement dated after the final payout | "3 of 3" |
| B4 | Priya | Wind-down tab › **Set final tax year** | Enters the day the SPV's affairs ended | Creates the last tax tasks now | "Form 1065, due Jul 15, 2030" |
| B5 | Priya | Filings › state cancellation | Uploads the state's proof | Marks it filed | Done |
| B6 | Priya | Wind-down tab | Confirms bank, registered agent and IRS accounts | Records who and when | Done |
| B7 | Priya | **Close SPV** | Confirms on the summary cards | Checks everything again, then locks | "Closed Jul 22, 2030" |

### Part C — later, if needed

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | Wind-down tab › **Reopen** | Gives a reason | Back to Winding down; nothing is lost | Add the late document, close again |

### What you see

[mocks.html](mocks.html) shows every new or changed screen.

```
Northstar SPV I › Wind-down                     [Cancel wind-down] [Close SPV: 2 items open]
 Item                               Status   Detail                              Next
 Investment fully exited            Done     0 of 100,000 shares left
 Nothing more to come in            Done     Priya, Apr 30, 2030                 Undo
 Final distribution paid            Done     Escrow release, 3 of 3 paid         Change
 Final return and K-1s              Open     K-1s 0 of 3 · Form 1065 due Jul 15  Open filings
 Bank account closed                Open     You confirm this                    Confirm
```

### What goes wrong

- Priya clicks **Close SPV** in June. It stays disabled: "2 items open". The K-1s are not out.
- In September the accountant corrects Ben's K-1. Upload is refused: "Northstar SPV I is closed. Reopen it to make changes."
- She reopens it, releases the corrected K-1, and closes again the same day.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Start wind-down | GP admin | Once |
| 2 | Confirm four items, choose the final payout, set the final tax year | GP | Once |
| 3 | Upload proof for the final return and state cancellation | GP | Once |
| 4 | Close | GP admin | Once |

## User Stories

- **US-1:** as a GP, I want one list of what is left before I can close an SPV.
- **US-2:** as a GP, I want a closed SPV to stop asking for things and refuse new entries.
- **US-3:** as an investor, I want my statements and K-1s to stay available after the SPV ends.
- **US-4:** as a GP, I want to hand shares to investors with carry worked out, not in a spreadsheet.

## UI Behavior

| Screen | Change |
|---|---|
| SPVs list | Stage column and filter. Closed SPVs are hidden until you ask for them |
| SPV details card | Stage; **Start wind-down** |
| Wind-down tab | New |
| SPV › Distributions | **Distribute shares** button |
| Distribute shares page; **Shares** tab on the distribution | New |
| Investor's SPV page and payment page | One line: SPV closed; shares received |

## What This Feature Does NOT Cover

| Excluded | Where / why |
|---|---|
| Carry and fee arithmetic | Carry change |
| K-1 upload, consent, yearly tasks, extensions | K-1 change |
| Preparing or filing returns, consents, state forms | Lawyer and accountant |
| Moving the shares at the transfer agent or broker | Outside CapHive |
| One payout with both cash and shares | Make two distributions |
| Tracking expense reserves, or paying the manager | You confirm both are settled |
| Deleting an SPV | Records must be kept |
| Closing ordinary funds, or SPVs of other markets | Later, if asked |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Decision date | Not in the future | today |
| Confirm date | Not in the future, not before the decision | today |
| "Not needed" and Reopen | Reason required | — |
| Final tax year ends on | Not before the final distribution date; not in the future | the final distribution date |
| Shares to hand out | Whole number, above 0, at most what the SPV holds | all |
| Price per share | Above 0; source required | — |

## Behavior Rules

| Scenario | What the user sees |
|---|---|
| New commitment while winding down | "Northstar SPV I is winding down. It takes no new commitments." |
| Anything new after closing | "Northstar SPV I is closed. Reopen it to make changes." |
| Close with items open | Button disabled: "2 items open" |
| Something changed since the page opened | "An item is open again: Final distribution paid." Nothing is closed |
| A done item becomes untrue while winding down | It returns to Open by itself |
| Investment was a total loss | Record a sale at $0; mark the final distribution "Not needed" with a reason |
| Shares don't divide evenly | Whole shares only; the left-over shares go to the investors with the largest fractions |
| Bank file for a share payout | "Paid in shares, not cash". No row is written |

## Resolved Design Decisions

| Decision | Resolution |
|---|---|
| Is a closed SPV deleted or hidden from investors? | No. They keep everything |
| Can it be reopened? | Yes, by a company admin with a reason |
| Who says the bank account is closed? | A person. CapHive can't see it |

## Capabilities

### New Capabilities

- `funds/spv-wind-down`: checklist, final tax year, closing, reopening, blocked activity.
- `funds/spv-in-kind-distribution`: a payout in shares.

### Modified Capabilities

- None in `openspec/specs/`. The two sibling changes are not archived; what this adds to them is in the [design](design.md#changes-to-existing-code-needs-approval).

## Impact

- Firms with US SPVs: one tab, one button, one list filter.
- Investors: one closing email; one email for a share payout.

## Benefits

- An SPV can't be closed with something open, and a closed one costs no attention.

## FAQ

| Question | Answer |
|---|---|
| Does Close dissolve the company? | No. The state filing does. Close only locks the record in CapHive |
| Can an investor's new contact get access after closing? | Yes. Contacts are managed on the stakeholder, not the SPV |
| Does the SPV leave the Funds list? | No, only the SPVs list hides it. See [question 4](design.md#risks-and-open-questions) |
| Are Indian funds affected? | No |

## Design Principle for the Next Phase

- Work out what CapHive can know; ask a person only for the rest; keep one lock, checked in one place.
