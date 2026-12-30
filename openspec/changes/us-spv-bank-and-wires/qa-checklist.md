# US SPV Bank Account and Wires — Manual QA Checklist

> **Audience:** testers on a deployed build. IDs match [business-rules.md](business-rules.md), which also holds the test data: H happy, E edge, X error, J journey, R role, C cross-cutting.

## Contents

[Test Setup](#test-setup) · [Happy Path](#happy-path) · [Edge Cases](#edge-cases) · [Error Cases](#error-cases) · [UI Journeys](#ui-journeys) · [Role Sweep](#role-sweep) · [Cross-cutting Checks](#cross-cutting-checks) · [Sign-off](#sign-off)

## Test Setup

- Use the [shared setup](business-rules.md#shared-setup). Leave the firm's maker–checker setting off.
- Screen: SPV › Cash Flows › **Bank & Wires**. Use two browsers, one as Priya and one as Dev.
- No real money and no real account numbers. The two routing numbers in the setup pass the check digit.

## Happy Path

| ☐ | ID | Start from | Do | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | H1 | Setup | Priya adds it; Dev ticks the phone check and confirms | Dev sees the full number while checking, and the view is logged; then in use, showing ••4410, both names, date | | |
| ☐ | H2 | Setup | Priya picks Northstar Robotics | Name is a link on the SPV | | |
| ☐ | H3 | H2 | Priya adds it; Dev confirms | In use; **Prepare wire** offered | | |
| ☐ | H4 | Ready | Priya prepares $1,940,000; Dev approves | "Approved, not sent"; Left $60,000 | | |
| ☐ | H5 | H4 | Priya shows bank details, then marks sent with reference and receipt | Full number shown once asked and logged; "Sent" | | |
| ☐ | H6 | H5 | Priya marks received, "J. Cole, CFO" | "Received" with name and date | | |
| ☐ | H7 | H6 | Priya records 97,000 shares for $1,940,000 on the existing form, then links it | Wire shows the purchase; nothing left to do | | |
| ☐ | H8 | H1, template with the bank fields | Notices generated | Notice shows bank, 123456780 and the full account | | |

## Edge Cases

| ☐ | ID | Start from | Do | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | E1 | H1 | Priya adds another; a notice is made; Dev confirms; another notice | First notice has the old account, second the new; admins told | | |
| ☐ | E2 | Ready | $1,000,000 and $940,000, both linked to H7's purchase | Total equals the purchase; no difference shown | | |
| ☐ | E3 | Ready | Priya prepares $2,100,000 | Warning "$100,000 more than the money left" for both; Dev may approve | | |
| ☐ | E4 | H5 | Marked sent back, "Name mismatch" | Left $2,000,000; new wire allowed; #1 stays listed | | |
| ☐ | E5 | Ready, a change waits | Dev rejects, "Company did not ask for this" | Old account in use; Prepare wire back | | |
| ☐ | E6 | — | Routing "123-456 780" | Saved as 123456780 | | |
| ☐ | E7 | H6 | Purchase of $1,950,000 linked | "Purchase is $10,000 more than its wires" | | |
| ☐ | E8 | Ready | Prepare, then approve, each clicked twice | One wire, one approval | | |
| ☐ | E9 | Ordinary fund; SPV with no market | Open the page; make a notice | No screen; notice as before | | |
| ☐ | E10 | H4 | Priya cancels, "Price changed" | "Cancelled"; Left $2,000,000 | | |
| ☐ | E11 | H7 | The purchase is deleted on its own page | Wire asks for a purchase again | | |
| ☐ | E12 | H6, $20,000 distribution completed | Open the screen | Left $40,000 | | |

## Error Cases

| ☐ | ID | Start from | Do | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | X1 | — | Routing 123456789; account "12"; blank name | Message per field, nothing saved | | |
| ☐ | X2 | Dev entered the account; Dev prepared a wire | Dev confirms / approves | Both refused, though the firm's setting is off | | |
| ☐ | X3 | Waiting details | Dev confirms unticked | Refused | | |
| ☐ | X4 | An account missing, waiting, or no company | Prepare by direct request | Refused | | |
| ☐ | X5 | H4 prepared, then approved | Priya enters new company details | Approve and Show bank details refused; Mark as sent still allowed | | |
| ☐ | X6 | Ready | Blank, 0, −1 | "Enter an amount above 0" | | |
| ☐ | X7 | H4 | No reference; a .zip; tomorrow's date; received before sent | Refused, nothing saved | | |
| ☐ | X8 | H6 | A sale; another SPV's; another company's | Refused | | |
| ☐ | X9 | H4 | Choose another company | Refused | | |
| ☐ | X10 | A conversion SPV with H4 and no money received | Undo creation | Refused: "A wire has been approved, so this SPV cannot be undone." | | |
| ☐ | X11 | Cancelled or received wire | Approve, cancel or mark sent directly | Refused, unchanged | | |
| ☐ | X12 | Template with the bank fields | Generate | No notice; "Confirm the SPV's bank account first" | | |
| ☐ | X13 | Investor; other firm; Ravi; staff without Approver; ordinary fund's id | Direct requests | Refused; Ravi may only look | | |
| ☐ | X14 | CapHive support signed in as Dev | Confirm, approve, show bank details | Refused | | |

## UI Journeys

| ☐ | ID | Step | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | J1 | Open the screen on a new SPV | "Next" says to add the SPV's bank account; no Prepare wire button | | |
| ☐ | J2 | Follow "Next" until it says all done | Each step names who must act | | |
| ☐ | J3 | Compare every screen with [mocks.html](mocks.html) | Same parts, same words | | |
| ☐ | J4 | Cancel each popup | Nothing saved | | |
| ☐ | J5 | Cause an error in each popup | Message in the popup; typed values kept | | |

## Role Sweep

| ID | Role | Sees the screen | Enters, prepares | Confirms, approves | Full number |
|---|---|---|---|---|---|
| R1 | Edits the SPV, not an Approver | Yes | Yes | No | Approved wire |
| R2 | Edits the SPV, Approver | Yes | Yes | Not own entries | While checking; approved wire |
| R3 | Read-only staff | Yes | No | No | No |
| R4 | Investor or adviser | No | No | No | No |
| R5 | Another firm | No | No | No | No |
| R6 | Support signed in as a client | Yes | Yes | No | No |

## Cross-cutting Checks

| ☐ | ID | Check | Expected result | Pass / Fail |
|---|---|---|---|---|
| ☐ | C1 | Every screen and email | Only the last 4 digits, except the check popup, Show bank details and the call notice | |
| ☐ | C2 | Dates | Site format on screen; like Jan 21, 2027 in emails | |
| ☐ | C3 | Phone width | Tables scroll; nothing cut | |
| ☐ | C4 | Security events | One entry each time the full number was shown | |
| ☐ | C5 | Fund ledger, if on | Cash out appears once, from the purchase | |
| ☐ | C6 | Company name with HTML | Shown as text | |
| ☐ | C7 | Ordinary fund: page, call notice, purchase | As before | |

## Sign-off

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
