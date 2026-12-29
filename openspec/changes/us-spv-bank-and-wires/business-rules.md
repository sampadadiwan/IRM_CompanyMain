# US SPV Bank Account and Wires — Business Rules (worked examples)

> Companion to [design.md](design.md). H = happy path, E = edge case, X = error case. One row = one Cucumber scenario.
> Features: **B** = `features/funds/spv/spv_bank_and_wires.feature`, **S** = `features/security/spv_bank_and_wires.feature`.

## Shared setup

| Record | Data |
|---|---|
| Firm | Priya Ventures, `enable_spv` on, maker–checker setting **off** |
| SPV | Northstar SPV I, US, USD; $2,000,000 received from members |
| People | Priya (edits the SPV), Dev (edits it, Approver), Mira (edits it, Approver), Ravi (read only) |
| Company | Northstar Robotics, a portfolio company; instrument Series B Preferred, USD |
| SPV's account | First Harbor Bank, 123456780, ending 4410 |
| Company's account | Granite State Bank, 987654320, ending 7025 |
| Wire | $1,940,000 |

"Ready" means both accounts confirmed and the company linked.

## Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | SPV's account | Setup | Priya adds it; Dev ticks the phone check and confirms | Dev sees the full number while checking, and the view is logged; then in use, showing ••4410, both names, date | Details confirmed | B |
| H2 | Link company | Setup | Priya picks Northstar Robotics | Name is a link on the SPV | Company linked | B |
| H3 | Company's account | H2 | Priya adds it; Dev confirms | In use; **Prepare wire** offered | Details confirmed | B |
| H4 | Prepare and approve | Ready | Priya prepares $1,940,000; Dev approves | "Approved, not sent"; Left $60,000 | Wire approved | B |
| H5 | Send | H4 | Priya shows bank details, then marks sent with reference and receipt | Full number shown once asked and logged; "Sent" | Sent and received | B |
| H6 | Arrive | H5 | Priya marks received, "J. Cole, CFO" | "Received" with name and date | Sent and received | B |
| H7 | Purchase | H6 | Priya records 97,000 shares for $1,940,000 on the existing form, then links it | Wire shows the purchase; nothing left to do | Purchase linked | B |
| H8 | Call notice | H1, template with the bank fields | Notices generated | Notice shows bank, 123456780 and the full account | Notice prints details | B |

## Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | SPV's account changes | H1 | Priya adds another; a notice is made; Dev confirms; another notice | First notice has the old account, second the new; admins told | Change confirmed | B |
| E2 | Two wires, one purchase | Ready | $1,000,000 and $940,000, both linked to H7's purchase | Total equals the purchase; no difference shown | Several wires for one purchase | B |
| E3 | More than the money left | Ready | Priya prepares $2,100,000 | Warning "$100,000 more than the money left" for both; Dev may approve | More than the money left | B |
| E4 | Sent back | H5 | Marked sent back, "Name mismatch" | Left $2,000,000; new wire allowed; #1 stays listed | Sent back | B |
| E5 | Change rejected | Ready, a change waits | Dev rejects, "Company did not ask for this" | Old account in use; Prepare wire back | Change rejected | B |
| E6 | Spaces and dashes | — | Routing "123-456 780" | Saved as 123456780 | Details confirmed | B |
| E7 | Amounts differ | H6 | Purchase of $1,950,000 linked | "Purchase is $10,000 more than its wires" | Purchase linked | B |
| E8 | Double click | Ready | Prepare, then approve, each clicked twice | One wire, one approval | Wire approved | B |
| E9 | Other funds | Ordinary fund; SPV with no market | Open the page; make a notice | No screen; notice as before | Others unchanged | B |
| E10 | Cancel | H4 | Priya cancels, "Price changed" | "Cancelled"; Left $2,000,000 | Wire cancelled | B |
| E11 | Purchase deleted | H7 | The purchase is deleted on its own page | Wire asks for a purchase again | Purchase linked | B |
| E12 | Paid back to members | H6, $20,000 distribution completed | Open the screen | Left $40,000 | Wire approved | B |

## Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Bad details | — | Routing 123456789; account "12"; blank name | Message per field, nothing saved | Invalid details | B |
| X2 | Maker checks own work | Dev entered the account; Dev prepared a wire | Dev confirms / approves | Both refused, though the firm's setting is off | Maker cannot confirm | B |
| X3 | No phone check | Waiting details | Dev confirms unticked | Refused | Maker cannot confirm | B |
| X4 | Not ready | An account missing, waiting, or no company | Prepare by direct request | Refused | Wire not allowed | B |
| X5 | Details change under a wire | H4 prepared, then approved | Priya enters new company details | Approve and Show bank details refused; Mark as sent still allowed | Wire blocked by a change | B |
| X6 | Bad amount | Ready | Blank, 0, −1 | "Enter an amount above 0" | Wire not allowed | B |
| X7 | Incomplete proof | H4 | No reference; a .zip; tomorrow's date; received before sent | Refused, nothing saved | Incomplete proof | B |
| X8 | Wrong purchase | H6 | A sale; another SPV's; another company's | Refused | Purchase does not fit | B |
| X9 | Company change | H4 | Choose another company | Refused | Company locked | B |
| X10 | Undo SPV | A conversion SPV with H4 and no money received | Undo creation | Refused: "A wire has been approved, so this SPV cannot be undone." | Undo blocked | B |
| X11 | Wrong state | Cancelled or received wire | Approve, cancel or mark sent directly | Refused, unchanged | Wire not allowed | B |
| X12 | Notice, nothing confirmed | Template with the bank fields | Generate | No notice; "Confirm the SPV's bank account first" | Notice without confirmed details | B |
| X13 | Not allowed | Investor; other firm; Ravi; staff without Approver; ordinary fund's id | Direct requests | Refused; Ravi may only look | Not allowed | S |
| X14 | Support session | CapHive support signed in as Dev | Confirm, approve, show bank details | Refused | Not allowed | S |
