# US SPV Fees and Carry — Manual QA Checklist

> **Audience:** testers on a deployed build. IDs match [design.md](design.md#worked-examples): H happy, E edge, X error, J journey, R role, C cross-cutting.

## Contents

[Test Setup](#test-setup) · [Happy Path](#happy-path) · [Edge Cases](#edge-cases) · [Error Cases](#error-cases) · [UI Journeys](#ui-journeys) · [Role Sweep](#role-sweep) · [Cross-cutting Checks](#cross-cutting-checks) · [Sign-off](#sign-off)

## Test Setup

- A US SPV with Asha $100,000, Ben $500,000, Chen $1,400,000, all called and received. Class Member: 1% setup, 2% management, 20% carry.
- Users: manager, approver, staff without create, an investor, a user of another firm.
- "Preview" means SPV › Distributions › **Distribute with fees and carry**, fill in, **Preview**. Start each row from the setup unless it says otherwise.

## Happy Path

| ☐ | ID | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | H1 | Preview $5,000,000, no fees | Net 220,000 / 1,100,000 / 3,080,000; carry 600,000 | | |
| ☐ | H2 | Tick setup fee; management 01/01/2029 to 12/31/2029 | Asha fees 3,000, carry 29,400, net 217,600; total net 4,352,000 | | |
| ☐ | H3 | Create, approve $1,500,000; then preview $3,500,000 | Asha carry 0, then 30,000 | | |
| ☐ | H4 | H1, **Create distribution**, confirm | Unapproved distribution; payments equal the preview | | |
| ☐ | H5 | Approver approves; mark paid | Approved; ledger, if on, shows Fee payable 600,000 | | |
| ☐ | H6 | Open **Fees & Carry** | Same table and rates; Owed to manager $600,000 | | |
| ☐ | H7 | Delete the unapproved distribution, create again | Works; old fee and carry entries gone from Account Entries | | |

## Edge Cases

| ☐ | ID | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | E1 | Preview $1,200,000, then $2,000,000 | Carry 0 both times | | |
| ☐ | E2 | Put Asha in a class with 0% rates, preview $5,000,000 | Asha 250,000; carry 570,000 | | |
| ☐ | E3 | SPV with three equal $10 investors, preview $100 | Carry $4.67 each, $14.01 total | | |
| ☐ | E4 | After H5, Asha pays in $50,000 more; preview so her share is $20,000 | Carry 0; excess $6,000 shown | | |
| ☐ | E5 | Import a $500,000 distribution, preview $4,500,000 | Asha net 195,000; warning names the import | | |
| ☐ | E6 | Asha paid $1,000 fee on top of her call; preview her share $250,000 | Carry 29,800; net 220,200 | | |
| ☐ | E7 | Management fee from and to the same day | Asha $5.48 | | |
| ☐ | E8 | Double-click Create in the popup | One distribution | | |
| ☐ | E9 | Ordinary fund; SPV › New Distribution | No new button on the fund; payments as before | | |
| ☐ | E10 | After H4 run an allocation over the date, then recompute fees | Payments unchanged | | |

## Error Cases

| ☐ | ID | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | X1 | Setup fee ticked, amount $10,000 | "Fees for Asha are more than their share. Lower the fees or the period." | | |
| ☐ | X2 | Ben has paid $400,000; preview | "Ben has $100,000 still to pay. Collect it before paying out." | | |
| ☐ | X3 | Leave a distribution unapproved; preview | "Approve or delete <title> first." | | |
| ☐ | X4 | Investor in a class with no rates; class with a hurdle | "…which has no rates. Add it in Fund Unit Settings." / "…has a hurdle, which is not supported here." | | |
| ☐ | X5 | After H2: tick setup fee; overlap the dates | "The setup fee was already taken on <title>." / "Management fee is already taken up to <date>." | | |
| ☐ | X6 | Earlier upload with an expense line; preview | "<title> has deductions CapHive did not work out. Use New Distribution or an upload instead." | | |
| ☐ | X7 | Preview; record a receipt in another tab; create | "Something changed since the preview. Check the new figures." Nothing created | | |
| ☐ | X8 | After H4 edit a payment, approve | "Payments don't match the fees and carry working. Delete this distribution and create it again." | | |
| ☐ | X9 | After H4 change the date, a fee line, delete an entry singly and with Delete Results; delete with a later payout | Each refused | | |
| ☐ | X10 | Amount 0 or blank; blank or used title; no date; "to" before "from" | "Enter an amount above 0"; a message per field | | |
| ☐ | X11 | See [Role Sweep](#role-sweep) | Refused | | |

## UI Journeys

| ☐ | ID | Step | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | J1.1 | Open the page | Breadcrumb SPVs › SPV › page; both fees empty | | |
| ☐ | J1.2 | Preview | Five cards equal the table totals | | |
| ☐ | J1.3 | Create | Popup lists what will happen; Cancel saves nothing | | |
| ☐ | J1.4 | Generate notices and the bank file after approval | Notice shows fee and carry lines; file has net amounts, no manager row | | |

## Role Sweep

| Role | Button | Direct link | Fees & Carry tab |
|---|---|---|---|
| Manager who may create distributions | Yes | Yes | Yes |
| Staff without create | No | Refused | As the distribution page |
| Investor | No | Refused | No |
| Other firm | No | Refused | Refused |
| Manager, ordinary fund's id in the link | No | Refused | No tab |

## Cross-cutting Checks

| ☐ | ID | Check | Expected result | Pass / Fail |
|---|---|---|---|---|
| ☐ | C1 | Dates on screens | Site format | |
| ☐ | C2 | Investor email | As today, date like Mar 15, 2030 | |
| ☐ | C3 | Phone width | Table scrolls; nothing cut | |
| ☐ | C4 | Maker–checker on: creator approves | Refused | |
| ☐ | C5 | Investor name with HTML | Shown as text | |
| ☐ | C6 | Ordinary fund: create, approve, pay, delete a distribution | As before | |

## Sign-off

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
