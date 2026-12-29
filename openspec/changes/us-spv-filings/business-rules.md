# US SPV Filings — Business Rules (worked examples)

> Companion to [design.md](design.md). H = happy path, E = edge case, X = error case.
> One row = one Cucumber scenario. Spec names are from [specs/](specs/).
> Features: **F** = `features/funds/spv_filings/filings.feature`, **R** = `features/funds/spv_filings/state_rules.feature`, **V** = `features/funds/spv_filings/verification.feature`, **S** = `features/security/spv_filings.feature`.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Priya Ventures | US |
| SPV | Northstar SPV I | `vehicle_type=spv`, `market=us`, CIK 0001999999 (stubbed), 506(b), 3(c)(1), offering USD 2,000,000 |
| Investors | Asha (CA), Ben (NY), Chen (TX), Devi (Singapore), Eli (US, no state), Fay (FL) | |
| Calendar | 2027 US federal holidays | Jan 18 is a holiday |
| Test rules | CA 15 days; NY 15; TX 15; FL not required | Test data, not legal advice |
| Confirmation | From section 2 on, first sale is confirmed unless said | |

## 1. Phase 1 — first sale and dates

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Proposal from signature | Asha's document e-signed Mon Mar 1, 2027 | Refresh filings | Proposed Mar 1 with source; first sale still blank; rows provisional | Proposed from the first signature | F |
| H12 | Confirm | H1 | Click Confirm | First sale Mar 1; rows not provisional; who and when recorded | Confirmed | F |
| H2 | Change with reason | H12 | Change to Mar 2 with reason | Open dates move; audit holds old, new, reason | Changed with a reason | F |
| E1 | Earliest of several signatures | Ben signed Mar 1, Asha Mar 3 | Refresh | Proposes Mar 1 | Proposed from the first signature | F |
| E2 | Earlier signature after confirmation | Confirmed Mar 5 | Refresh twice with a Mar 1 signature | Mar 5 kept; warning; one alert | Earlier signature appears | F |
| E3 | No signed document | Paper signatures only | Open tab | Prompt to enter the date; no filings | Proposed from the first signature | F |
| E25 | Daily chase | H1, not confirmed | Daily job twice today, once tomorrow | 2 reminders, not 3; banner on Filings list | Unconfirmed is chased | F |
| E26 | Late and unconfirmed | H1, today Mar 17 | Daily job | Provisional rows Overdue from Mar 16; admins also told | Unconfirmed is chased | F |
| E27 | Not a sale | H1, Ben signed Mar 3 | Reject with reason | Mar 3 proposed; rows re-dated | Rejected proposal | F |
| X13 | Proof before confirming | H1 | Upload proof | "Confirm the first sale date first" | Proof before confirmation | F |
| X1 | No reason | H12 | Change without reason | "Say why the date is changing" | Refused change | F |
| X2 | Future date | H12 | Enter tomorrow | "The date can't be in the future" | Refused change | F |

## 2. Phase 2 — generation and state rules

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H3 | Northstar filings | Confirmed first sale Mar 1; Asha, Ben, Chen | Refresh | Form D, CA, NY, TX all due Mar 16, 2027 | Form D and state notices | F |
| H4 | New state later | H3; Gus (WA, rule 15) signs Apr 1 | Refresh | WA due Apr 16, 2027 | New state later | F |
| E4 | Refresh twice | H3 | Refresh again | Same 4 rows | Form D and state notices | F |
| E5 | Weekend | First sale Mar 5, 2027 | Refresh | Due Mon Mar 22 | Weekend and holiday | F |
| E6 | Holiday | First sale Jan 3, 2027 | Refresh | Due Jan 19 | Weekend and holiday | F |
| E7 | Non-US | Devi commits | Refresh | No state row | Non-US investor | F |
| E8 | Missing state | Eli commits | Refresh | Warning names Eli | Investor with no state | F |
| E9 | Only sale removed | TX open, Chen removed | Refresh | TX "Not required — no sales" | State with no sales any more | F |
| E10 | Removed but evidenced | TX evidenced, Chen removed | Refresh | TX unchanged | State with no sales any more | F |
| E11 | Offering closed | Amendment open | Mark closed | Not required | Offering closed | F |
| E24 | Investor moves | H3; Asha's KYC state changed to NY | Refresh | CA filing and sale unchanged | Investor moves after the sale | F |
| E12 | Ordinary fund | A closed-ended fund | Open fund | No tab, no rows | Other vehicles | F |
| H5 | Firm override | Priya Ventures: CA 10 days | Refresh | CA due Mar 11 | Firm override | R |
| E13 | Other firm unaffected | H5 | Second firm refreshes | CA 15 days | Firm override | R |
| E14 | FL not required | Fay commits | Refresh | "Not required" with source | State not required | R |
| E15 | No rule | Investor in a state with no rule | Refresh | 15 days, "Assumed — check rule" | Missing rule | R |
| E16 | Rule edit after filing | CA evidenced, NY open | Both rules changed to 20 days | NY moves, CA does not | Firm override | R |
| E28 | Pending legal review | Seed rules; H3 | Open list; record a review for CA | Badge on NY and TX, gone for CA | Pending legal review | R |
| E29 | Unknown need | Investor in GU | Refresh | Filing created, "Assumed — check rule" | Missing rule | R |
| X3 | Bad rule values | Admin | Save 400 days or a second default for same state and date | Refused with message | Unauthorised rule edit | R |
| X4 | Rule edit not allowed | Employee | Edit override; admin edits default | Refused | Unauthorised rule edit | S |

## 3. Phase 3 — proof, list, reminders

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | State receipt | H3 | Upload NY receipt, filed Mar 10, by Counsel | Evidenced | Evidenced | F |
| H7 | Form D filed, amendment created | H3 | Upload copy, accession, filed Mar 12, 2027 | Evidenced; amendment due Sun Mar 12, 2028 (not rolled) | Yearly amendment | F |
| H8 | State renewal | NY rule renews every 48 months | NY evidenced | Renewal row 48 months after filing | Yearly amendment | F |
| H9 | List and counts | Two SPVs | Open Filings | Cards equal rows | List and counts | F |
| E17 | Reminder once | Due in 7 days | Daily run twice | One notification to Compliance-tagged users, none to investors | Reminder once | F |
| X5 | No file | Open row | Save without proof | "Upload the proof" | Missing proof or bad values | F |
| X6 | Bad accession / future date | Form D row | Enter "123" or tomorrow | Refused | Missing proof or bad values | F |
| X7 | Investor, other firm, viewer | Signed in as each | Visit list, tab, upload URL | Refused | Not allowed | S |

## 4. Phase 4 — verification (SEC stubbed)

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Verified | H7, stub matches | Check again | Verified, checked time | Verified | V |
| H11 | Counsel filed | Open Form D, CIK set, stub has D | Weekly sweep | Accession and date recorded, Verified | Filed by someone else | V |
| E18 | Investor count only | Stub says 18, books 19 | Check | Verified; count shown as information | Information only | V |
| E19 | Offering within 10% | SEC 2,000,000, books 2,150,000 | Check | Verified | Information only | V |
| E20 | Offering over 10% | Books 2,300,000 | Check | Differs | Material difference | V |
| E21 | Late filing | Filed Mar 18 | Check | Verified, "Filed 2 days late" | Information only | V |
| E22 | Later difference | Verified; books exemption now 506(c) | Monthly run twice | Differs, history of 2+, one alert | Later difference | V |
| E23 | State row | NY notice | Open | No Check button | State filings | V |
| X8 | Wrong exemption | Stub 06c, books 506(b) | Check | Differs, "ask counsel" | Material difference | V |
| X9 | Accession not found | Wrong number | Check | Stays Evidenced, message | Not found | V |
| X10 | SEC down / 429 / bad XML | Stub 503, 429, junk | Check | No change, message | SEC unavailable | V |
| X11 | No CIK | CIK blank | Open filing | Asks for CIK, no request made | No CIK | V |
| X12 | Cross-firm check | Other firm's user | POST check | Refused | Cross-firm access | S |

## Coverage

- Happy H1–H12, Edge E1–E29, Error X1–X13: 54 rows, 4 feature files.
- All scenarios drive the real screens in Playwright; scheduled runs are triggered by their job in a step, then read on screen.
