# US SPV Bank Account and Wire to the Company

> **Audience:** product, QA, support. **Companions:** [Mocks](mocks.html) · [Design](design.md) · [Spec](specs/funds/spv-bank-and-wires/spec.md) · [Rules](business-rules.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)
> **Planning only.** Start with the [Workflow Journey](#workflow-journey). [Six decisions](design.md#risks-and-open-questions) need your answer.

## Why

- An SPV collects money from members, then sends it to one company to buy shares.
- CapHive covers the first half. It has no record of the SPV's bank account, the payment to the company, or who approved it.
- Criminals send fake "our bank details changed" emails. A wire sent to the wrong account is usually lost.
- The SPV and the company it bought are not linked: the company is only a typed name.

## What Changes

- US SPVs get a **Bank & Wires** screen: the SPV's bank account, the company's bank details, the wire and the purchase.
- One person enters bank details or a wire. A second person checks them.
- **CapHive does not send money.** You send the wire at your bank; CapHive holds the approval, the proof and the result.
- Other funds stay as they are. Nothing is **BREAKING**.

### Key concepts

```mermaid
flowchart LR
    M["Members"] -->|"money in"| A["SPV's bank account"]
    A -->|"wire, sent<br/>at the bank"| B["Company's<br/>bank account"]
    B --> S["Shares"]
    S -->|"recorded as"| P["Purchase in CapHive"]
```

| Concept | What it means for you | Example |
|---|---|---|
| SPV | A company set up to make one investment for a group of people | Northstar SPV I |
| Target company | The company the SPV buys into | Northstar Robotics |
| Bank details | Bank, routing number, account number, name on the account | First Harbor Bank, ••4410 |
| Routing number (ABA) | 9 digits that identify a US bank | 123456780 |
| Wire | A same-day US bank payment. It can rarely be taken back | $1,940,000 |
| Bank reference | The number the bank gives a wire, used to trace it | 20270121HARB000482 |
| Phone check | Calling the company on a number you already had, to read the details back | Call to its CFO |
| Purchase | CapHive's existing record of what was bought (a portfolio investment) | 97,000 shares, $1,940,000 |

**Two-person check**

- **What:** whoever enters bank details or a wire cannot be the one who approves it.
- **Why:** one tricked or dishonest person is not enough to lose the money.
- **Does not cover:** what is typed at the bank. Your bank should ask for two people too.
- **Example:** Priya enters the wire, Dev approves it.

### Flow Diagram

**Before**

```mermaid
flowchart LR
    A["Bank details<br/>arrive by email"]:::bad --> B["Someone sends<br/>the wire"]:::bad --> C["Proof kept<br/>in a mailbox"]:::bad --> D["Purchase typed in,<br/>not linked"]:::bad
    classDef bad fill:#f8d7da,stroke:#b02a37,color:#000
```

**After**

```mermaid
flowchart LR
    A["Bank details checked<br/>by phone and by<br/>a second person"]:::good --> B["Wire approved"]:::good --> C["Sent at the bank,<br/>proof saved"]:::good --> D["Purchase linked<br/>to the wire"]:::good
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
```

## Workflow Journey

Northstar SPV I raised $2,000,000. It buys 97,000 shares at $20 = $1,940,000. The other $60,000 is for fees and costs.

### Who is involved

| Who | Needs | Does |
|---|---|---|
| Priya, SPV manager | Can edit the SPV | Enters bank details, prepares and sends the wire |
| Dev, approver | Can edit the SPV, has the Approver role | Checks and approves |
| Northstar's finance team | No CapHive login | Reads the bank details back by phone, confirms the money arrived |

### The journey on one page

```mermaid
flowchart TD
    subgraph A["Part A: once"]
        A1["A1 Enter the SPV's<br/>bank account"] --> A2["A2 Choose the<br/>target company"] --> A3["A3 Enter the company's<br/>bank details"] --> A4{"A4 Second person<br/>agrees?"}
        A4 -- "no" --> A3
    end
    subgraph B["Part B: each wire"]
        B1["B1 Prepare wire"] --> B2{"B2 Approver<br/>agrees?"}
        B2 -- "no" --> B1
        B2 -- "yes" --> B3["B3 Send it at the bank,<br/>save the proof"]
        B3 --> B4{"B4 Company<br/>got it?"}
        B4 -- "sent back" --> B1
        B4 -- "yes" --> B5["B5 Record the purchase<br/>and link it"]
    end
    A4 -- "yes" --> B1
```

### Before you start

| Needed | Where |
|---|---|
| A US SPV, with members' money received | As today: capital call and matching |
| Two people who can edit the SPV, one with the Approver role | As today: Users |

### Part A: once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | SPV › Cash Flows › **Bank & Wires** › Add bank account | Type the SPV's details | Checks the routing number, tells approvers | "Waiting for a second person" |
| A2 | Priya | Target company › Choose company | Pick it, or create it on the existing screen | Links SPV and company | A link to the company |
| A3 | Priya | Target company › Add bank details | Type the company's details from the signed agreement | As A1 | "Waiting for a second person" |
| A4 | Dev | Same card › Check | Phone the company, tick "checked by phone", confirm | Records who and when | "Confirmed by Dev" |

### Part B: each wire

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | **Prepare wire** | Amount, date, purchase agreement | Warns if it is more than the money left | Wire #1, "Waiting for approval" |
| B2 | Dev | Wire #1 › Approve | Compare with the agreement, approve | Refuses Priya | "Approved, not sent" |
| B3 | Priya | **Show bank details**, then the bank's own website, then **Mark as sent** | Send it; enter the date and reference, attach the bank's receipt | Logs who saw the numbers | "Sent" |
| B4 | Priya | **Mark as received** | Enter who confirmed and when | Records it | "Received" |
| B5 | Priya | **Record purchase**, then **Link purchase** | Enter the shares on the existing form, link it | Compares the amounts | Wire and purchase point to each other |

### What you see

```
Bank & Wires — Northstar SPV I
 Received $2,000,000 | Wires $1,940,000 | Paid back $0 | Left $60,000

 SPV's bank account                     Target company
 First Harbor Bank  ••4410              Northstar Robotics
 Confirmed by Dev, 01/06/2027           Granite State Bank ••7025, confirmed by Dev

 #  To                  Amount       Status     Purchase
 1  Northstar Robotics  $1,940,000   Received   97,000 shares
```

Check: 2,000,000 − 1,940,000 − 0 = 60,000. "Left" is CapHive's figure, not the bank balance.

### What goes wrong

- An email says Northstar has a new account. Priya enters it. Wires are blocked until it is checked.
- Dev phones the number they already had. The company knows nothing about it. He clicks **Reject**.
- The old details stay in use. No money moved.

### Summary: the minimum actions

| Who | Actions | How often |
|---|---|---|
| Priya | Enter two sets of bank details, choose the company | Once |
| Dev | Check both sets | Once |
| Priya | Prepare, mark sent, mark received, link the purchase | Each wire |
| Dev | Approve | Each wire |

## User Stories

| # | As | I want | So that |
|---|---|---|---|
| US-1 | manager | one checked record of the SPV's account | members get the right wire instructions |
| US-2 | approver | to see the agreement and bank details together | I approve the right payment |
| US-3 | manager | the proof kept with the wire | I can answer an auditor |
| US-4 | manager | the SPV linked to its company and purchase | I can follow the money to the shares |

## UI Behavior

Every screen is drawn in [mocks.html](mocks.html).

| Screen | Behavior |
|---|---|
| SPV › Cash Flows › Bank & Wires | New. Says what to do next |
| Wire page | New. Details, history, proof, purchase |
| Popups | Add bank details, check bank details, choose company, prepare, approve, bank details, sent, received, sent back, cancel, link purchase |
| SPV details card | Target company becomes a link |
| Capital call notice | Can print the SPV's bank account, if the template asks for it |

## What This Feature Does NOT Cover

- Sending money, reading the bank balance, or opening a bank account.
- Wires to anyone else (manager's fees, lawyers), or to a bank outside the US.
- Payments to members: distributions and bank files do that today.
- Changing how deposits are matched, or finding outgoing wires in the bank feed.

## Validation Rules

| Case | Message |
|---|---|
| Bad routing number | "123456789 is not a valid ABA routing number" |
| Bad account number | "Account number must be 4–17 letters or digits" |
| Your own entry | "You entered this, so someone else must check it" |
| Phone check not ticked | "Confirm you checked these details by phone" |
| Bank details missing | "Confirm the SPV's bank account and the company's bank details first" |
| Details changed since the wire was prepared | "The bank details changed. Cancel this wire and prepare it again" |
| Amount blank or 0 | "Enter an amount above 0" |
| No reference or proof | "Enter the bank's reference" / "Attach the bank's receipt" |
| Date in the future | "Enter today or an earlier date" |
| Company changed after a wire | "A wire exists for Northstar Robotics, so the company can't be changed" |

## Behavior Rules

- Bank details are never edited. A change is a new entry; the old one stays in use until the new one is confirmed.
- Only the last 4 digits show. The full number shows only to the person checking it, for an approved wire, and on call notices. Each look on screen is logged.
- A wire is never edited either: cancel it and prepare a new one.
- A wire above the money left is warned about, not blocked.
- Cancelled and sent-back wires stay in the list and stop counting.

## Resolved Design Decisions

| Decision | Why |
|---|---|
| CapHive records, the bank sends | No code sends money today, and doing so needs a licence or a bank partner |
| The purchase uses the existing screen | Valuations, gains and books already follow from it |
| Two people always, whatever the firm's setting | A wire can't be recalled |

## Capabilities

### New Capabilities

- `funds/spv-bank-and-wires`: checked bank details, approved and proven wires, and the link from a US SPV to its company and purchase.

### Modified Capabilities

None.

## Impact

- US SPV page (one screen), SPV details card (one link), call notices of US SPVs (optional fields).

## FAQ

| Question | Answer |
|---|---|
| Does CapHive send the wire? | No. You send it at your bank |
| Must old SPVs use this? | No. Nothing happens until someone adds bank details |
| Do members see this screen? | No. They see the SPV's bank account only on a notice |
| Two payments for one purchase? | Yes. Link both wires to it |

## Design Principle for the Next Phase

- Risk: people trust the record and skip the phone check. Screens must always say who checked, and when.
