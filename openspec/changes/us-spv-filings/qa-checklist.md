# US SPV Filings — Manual QA Checklist

> **Audience:** Testers on a deployed build. **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)
> IDs: H happy, E edge, X error, J journey, R role, C cross-cutting.

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging |
| Accounts | company admin, employee with fund view only, employee with fund update, investor, support |
| Second entity | a user of another firm |
| Seed data | shared setup in business-rules.md; use a real public Form D CIK only for reading |
| Background work | "Refresh filings" and "Check again"; ask a developer to run the reminder and sweep jobs |
| SEC failures (X10) | ask a developer to simulate |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Proposal from signature | Asha's document e-signed Mon Mar 1, 2027 | Refresh filings | Proposed Mar 1 with source; first sale still blank; rows provisional | | |
| ☐ | H2 | Change with reason | H12 | Change to Mar 2 with reason | Open dates move; audit holds old, new, reason | | |
| ☐ | H3 | Northstar filings | Confirmed first sale Mar 1; Asha, Ben, Chen | Refresh | Form D, CA, NY, TX all due Mar 16, 2027 | | |
| ☐ | H4 | New state later | H3; Gus (WA, rule 15) signs Apr 1 | Refresh | WA due Apr 16, 2027 | | |
| ☐ | H5 | Firm override | Priya Ventures: CA 10 days | Refresh | CA due Mar 11 | | |
| ☐ | H6 | State receipt | H3 | Upload NY receipt, filed Mar 10, by Counsel | Evidenced | | |
| ☐ | H7 | Form D filed, amendment created | H3 | Upload copy, accession, filed Mar 12, 2027 | Evidenced; amendment due Sun Mar 12, 2028 (not rolled) | | |
| ☐ | H8 | State renewal | NY rule renews every 48 months | NY evidenced | Renewal row 48 months after filing | | |
| ☐ | H9 | List and counts | Two SPVs | Open Filings | Cards equal rows | | |
| ☐ | H10 | Verified | H7, stub matches | Check again | Verified, checked time | | |
| ☐ | H11 | Counsel filed | Open Form D, CIK set, stub has D | Weekly sweep | Accession and date recorded, Verified | | |
| ☐ | H12 | Confirm | H1 | Click Confirm | First sale Mar 1; rows not provisional; who and when recorded | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Earliest of several signatures | Ben signed Mar 1, Asha Mar 3 | Refresh | Proposes Mar 1 | | |
| ☐ | E2 | Earlier signature after confirmation | Confirmed Mar 5 | Refresh twice with a Mar 1 signature | Mar 5 kept; warning; one alert | | |
| ☐ | E3 | No signed document | Paper signatures only | Open tab | Prompt to enter the date; no filings | | |
| ☐ | E4 | Refresh twice | H3 | Refresh again | Same 4 rows | | |
| ☐ | E5 | Weekend | First sale Mar 5, 2027 | Refresh | Due Mon Mar 22 | | |
| ☐ | E6 | Holiday | First sale Jan 3, 2027 | Refresh | Due Jan 19 | | |
| ☐ | E7 | Non-US | Devi commits | Refresh | No state row | | |
| ☐ | E8 | Missing state | Eli commits | Refresh | Warning names Eli | | |
| ☐ | E9 | Only sale removed | TX open, Chen removed | Refresh | TX "Not required — no sales" | | |
| ☐ | E10 | Removed but evidenced | TX evidenced, Chen removed | Refresh | TX unchanged | | |
| ☐ | E11 | Offering closed | Amendment open | Mark closed | Not required | | |
| ☐ | E12 | Ordinary fund | A closed-ended fund | Open fund | No tab, no rows | | |
| ☐ | E13 | Other firm unaffected | H5 | Second firm refreshes | CA 15 days | | |
| ☐ | E14 | FL not required | Fay commits | Refresh | "Not required" with source | | |
| ☐ | E15 | No rule | Investor in a state with no rule | Refresh | 15 days, "Assumed — check rule" | | |
| ☐ | E16 | Rule edit after filing | CA evidenced, NY open | Both rules changed to 20 days | NY moves, CA does not | | |
| ☐ | E17 | Reminder once | Due in 7 days | Daily run twice | One notification to Compliance-tagged users, none to investors | | |
| ☐ | E18 | Investor count only | Stub says 18, books 19 | Check | Verified; count shown as information | | |
| ☐ | E19 | Offering within 10% | SEC 2,000,000, books 2,150,000 | Check | Verified | | |
| ☐ | E20 | Offering over 10% | Books 2,300,000 | Check | Differs | | |
| ☐ | E21 | Late filing | Filed Mar 18 | Check | Verified, "Filed 2 days late" | | |
| ☐ | E22 | Later difference | Verified; books exemption now 506(c) | Monthly run twice | Differs, history of 2+, one alert | | |
| ☐ | E23 | State row | NY notice | Open | No Check button | | |
| ☐ | E24 | Investor moves | H3; Asha's KYC state changed to NY | Refresh | CA filing and sale unchanged | | |
| ☐ | E25 | Daily chase | H1, not confirmed | Daily job twice today, once tomorrow | 2 reminders, not 3; banner on Filings list | | |
| ☐ | E26 | Late and unconfirmed | H1, today Mar 17 | Daily job | Provisional rows Overdue from Mar 16; admins also told | | |
| ☐ | E27 | Not a sale | H1, Ben signed Mar 3 | Reject with reason | Mar 3 proposed; rows re-dated | | |
| ☐ | E28 | Pending legal review | Seed rules; H3 | Open list; record a review for CA | Badge on NY and TX, gone for CA | | |
| ☐ | E29 | Unknown need | Investor in GU | Refresh | Filing created, "Assumed — check rule" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | No reason | H12 | Change without reason | "Say why the date is changing" | | |
| ☐ | X2 | Future date | H12 | Enter tomorrow | "The date can't be in the future" | | |
| ☐ | X3 | Bad rule values | Admin | Save 400 days or a second default for same state and date | Refused with message | | |
| ☐ | X4 | Rule edit not allowed | Employee | Edit override; admin edits default | Refused | | |
| ☐ | X5 | No file | Open row | Save without proof | "Upload the proof" | | |
| ☐ | X6 | Bad accession / future date | Form D row | Enter "123" or tomorrow | Refused | | |
| ☐ | X7 | Investor, other firm, viewer | Signed in as each | Visit list, tab, upload URL | Refused | | |
| ☐ | X8 | Wrong exemption | Stub 06c, books 506(b) | Check | Differs, "ask counsel" | | |
| ☐ | X9 | Accession not found | Wrong number | Check | Stays Evidenced, message | | |
| ☐ | X10 | SEC down / 429 / bad XML | Stub 503, 429, junk | Check | No change, message | | |
| ☐ | X11 | No CIK | CIK blank | Open filing | Asks for CIK, no request made | | |
| ☐ | X12 | Cross-firm check | Other firm's user | POST check | Refused | | |
| ☐ | X13 | Proof before confirming | H1 | Upload proof | "Confirm the first sale date first" | | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Filings | open from the company menu | cards: Due in 30 days, Overdue, Verified, Evidenced | | |
| ☐ | J1.2 | Filings | filter by SPV, state, status | rows and cards change together | | |
| ☐ | J1.3 | Filings | Upload proof on a row | only that row and the cards change | | |
| ☐ | J2.1 | SPV › Filings | open the tab | first sale with its source, warnings, rows | | |
| ☐ | J2.2 | SPV › Filings | Mark offering closed | action-summary popup, then rows Not required | | |
| ☐ | J2.3 | SPV › Filings, Filings list | with an unconfirmed date | red alert and banner; rows "Provisional"; fund tab badge | | |
| ☐ | J3.1 | Filing page | Check again | comparison with "On SEC record" and "In CapHive" columns | | |

## Role Sweep

| ID | Screen / action | Admin | Viewer employee | Editor employee | Investor | Other firm |
|---|---|---|---|---|---|---|
| R1 | Filings list and tab | ✓ | ✓ | ✓ | ✗ | ✗ |
| R2 | Upload, check, change date | ✓ | ✗ | ✓ | ✗ | ✗ |
| R3 | Firm state rule | ✓ | ✗ | ✗ | ✗ | ✗ |
| R4 | Default state rule (support only) | ✗ | ✗ | ✗ | ✗ | ✗ |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Alerts (new, due, overdue, differs) | to Compliance-tagged users only, dates like `Mar 16, 2027`, none to investors | | |
| ☐ | C2 | Screen dates | user's locale format | | |
| ☐ | C3 | Narrow width | usable | | |
| ☐ | C4 | Other firm with direct URL | refused | | |
| ☐ | C5 | Fund page, calendar, weekly digest, company menu | unchanged apart from filing entries | | |
| ☐ | C6 | Empty list | says filings appear after the first sale | | |
| ☐ | C7 | Looks like the reference screens | matches design Screen standards | | |
| ☐ | C8 | User without edit rights posting directly | refused | | |
| ☐ | C9 | Support signed in as client | actions are recorded with the support person | | |
| ☐ | C11 | Fund named `<b>Test</b>` | shown as text | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
