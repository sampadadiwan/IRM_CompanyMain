# US SPV Exit, Wind-Down and Closing — Manual QA Checklist

> **Audience:** testers on a deployed build. IDs match [design.md](design.md#worked-examples): H happy, E edge, X error, J journey, R role, C cross-cutting.

## Contents

[Test Setup](#test-setup) · [Happy Path](#happy-path) · [Edge Cases](#edge-cases) · [Error Cases](#error-cases) · [UI Journeys](#ui-journeys) · [Role Sweep](#role-sweep) · [Cross-cutting Checks](#cross-cutting-checks) · [Sign-off](#sign-off)

## Test Setup

- A US SPV, Delaware, first sale confirmed. Asha $100,000, Ben $500,000, Chen $1,400,000, all paid in. 100,000 shares. Carry 20%, no fees.
- Users: company admin, staff who can edit, view-only staff, an investor, a user of another firm.
- "Tab" means SPV › **Wind-down**. "Start from" H1 means: do H1 first.

## Happy Path

| ☐ | ID | Start from | Do | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | H1 | Exit paid | Start, Mar 18, 2030, file attached | Tab with 10 items; open cancellation row for Delaware | | |
| ☐ | H2 | H1; escrow $40,000 distributed and completed | Choose it as final; close the offering; generate statements as of Apr 30 | Items 1, 4, 5, 6 done; "3 of 3" | | |
| ☐ | H3 | H1 | Sam confirms item 9 with a note, then undoes it | Name and date shown; then open again | | |
| ☐ | H4 | H2 | Set Apr 30, 2030 | Form 1065 and K-1 due Jul 15, 2030, pending legal review; nightly run makes no 2031 rows | | |
| ☐ | H5 | All items done | Close on Jul 22 | Closed; one email per contact | | |
| ☐ | H6 | H5 | Asha opens the SPV, her statement and K-1 | All open; line "This SPV closed on…" | | |
| ☐ | H7 | H5 | Reopen with a reason, release a corrected K-1, close | Allowed; closed again; no second email; reason in history | | |
| ☐ | H8 | 100,000 shares, no earlier payout | $50 per share | 4,400 / 22,000 / 61,600; manager 12,000 | | |
| ☐ | H9 | H8 | Create; Dev approves; completed | One distribution, one linked sale, holding 0, payments 220,000 / 1,100,000 / 3,080,000 | | |
| ☐ | H10 | H8 created, unapproved | Delete the distribution | Sale, lines and working gone; 100,000 shares held | | |
| ☐ | H11 | H9 | Click twice | One email each; Asha sees "4,400 shares"; no "distribution paid" email | | |

## Edge Cases

| ☐ | ID | Start from | Do | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | E1 | H1 with item 9 confirmed | Cancel; start again | Active, then winding down; item 9 kept; one cancellation row | | |
| ☐ | E2 | H2 | Add another distribution, unpaid | Item 4 open | | |
| ☐ | E3 | Sale at $0, no payout | Mark item 4 "Not needed" with a reason | Item 1 done; item 6 asks for a statement on or after the sale date | | |
| ☐ | E4 | No commitment, purchase or first sale | Start | Items 1, 4, 5, 6, 7 not needed, each with why | | |
| ☐ | E5 | Ben's statement is as of Mar 31 | Open the tab | Item 6 "2 of 3" | | |
| ☐ | E6 | A state renewal is open | Open the tab | Item 7 open and names it | | |
| ☐ | E7 | Test setup | Tax end Dec 31, 2030 | Due Mar 17, 2031 (Mar 15 is a Saturday) | | |
| ☐ | E8 | H4, Form 1065 proven | Change to May 31 | K-1 row due Aug 15; Form 1065 unchanged | | |
| ☐ | E9 | Formation state blank | Start | Cancellation row without a state; asks for it in SPV details | | |
| ☐ | E10 | H8 at $51 | Preview | 4,392 / 21,961 / 61,491; manager 12,156; total 100,000 | | |
| ☐ | E11 | Test setup | 40,000 shares at $50 | Value 2,000,000, no carry: 2,000 / 10,000 / 28,000; 60,000 held | | |
| ☐ | E12 | H9 before completion | Prepare the bank file | 3 left out: "Paid in shares, not cash" | | |
| ☐ | E13 | H1 | Distribution; tax document; receipt on an old call | Allowed | | |
| ☐ | E14 | H5 and an overdue W-8 | Run filing, reminder and compliance jobs | Nothing for this SPV; an active SPV is reminded | | |
| ☐ | E15 | H5; another fund holds the company | New valuation | Other fund updated, no error | | |
| ☐ | E16 | One active, one winding down, one closed SPV | Open the list; choose Closed; All | 2, 1, 3 rows; cards match | | |
| ☐ | E17 | Ordinary fund; active SPV | Add commitment, call, distribution | As before, no extra query on the ordinary fund | | |

## Error Cases

| ☐ | ID | Start from | Do | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | X1 | Two items open; or one reopened after the page loaded | Close directly | Refused, items named | | |
| ☐ | X2 | Test setup | Future decision date; "Not needed" without a reason; tax end before the final payout; reopen without a reason; an `.exe` file | A message each | | |
| ☐ | X3 | Sam (stage actions), Uma, Asha, Rival user; ordinary fund id; unknown item; another fund's distribution; posted stage | Send each request | Refused, nothing changes | | |
| ☐ | X4 | H1 | Form, import | "…is winding down. It takes no new commitments." | | |
| ☐ | X5 | H5 | Direct requests: call, distribution, sale, edit, delete, document upload, SPV details, filing proof | "…is closed. Reopen it to make changes." | | |
| ☐ | X6 | H5 | Import remittances; API create | Row error; refused | | |
| ☐ | X7 | H5; an allocation run queued before | Run it | Stops with the message; no entries | | |
| ☐ | X8 | Test setup | 100,001 shares; 10.5; price 0; no source | A message each | | |
| ☐ | X9 | H9 | Edit or delete the sale | Refused | | |
| ☐ | X10 | Investor, Uma, Rival user, closed SPV, ordinary fund | Open and post | Refused | | |

## UI Journeys

| ☐ | ID | Step | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | J1.1 | SPV details › **Start wind-down** | Form; after saving, the Wind-down tab appears | | |
| ☐ | J1.2 | Point at **Close SPV** with items open | Disabled, with the number of open items | | |
| ☐ | J1.3 | Click a row's button | A form, or the page where that work is done | | |
| ☐ | J1.4 | **Close SPV** with nothing open | Cards say what will happen; Cancel changes nothing | | |
| ☐ | J2.1 | Distributions › **Distribute shares**, preview | Cards equal the table totals | | |

## Role Sweep

| Role | Tab | Confirm, set dates | Start, cancel, close, reopen | Distribute shares |
|---|---|---|---|---|
| Company admin | Yes | Yes | Yes | Yes |
| Staff who can edit | Yes | Yes | No | If they may create distributions |
| View-only staff | Yes | No | No | No |
| Investor, advisor | No | No | No | No |
| Other firm | No | No | No | No |

Repeat each "No" by pasting the address directly: access is refused.

## Cross-cutting Checks

| ☐ | ID | Check | Expected result | Pass / Fail |
|---|---|---|---|---|
| ☐ | C1 | Dates on screens | Site format | |
| ☐ | C2 | Dates in emails | Like Jul 22, 2030 | |
| ☐ | C3 | Phone width | Tables scroll; nothing cut | |
| ☐ | C4 | Note with HTML in it | Shown as text | |
| ☐ | C5 | Ordinary fund: commitment, call, distribution, import, delete | As before | |
| ☐ | C6 | Final tax tasks | "Pending legal review" until reviewed | |

## Sign-off

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
