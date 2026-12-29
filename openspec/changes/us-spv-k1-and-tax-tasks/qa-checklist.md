# US SPV K-1 Delivery and Tax Tasks — Manual QA Checklist

> **Audience:** Testers on a deployed build. **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md)
> IDs: H happy, E edge, X error, J journey, R role, C cross-cutting. Use fictional PDFs only, never a real K-1.

## Contents

- [Test Setup](#test-setup) · [Happy Path](#happy-path) · [Edge Cases](#edge-cases) · [Error Cases](#error-cases) · [UI Journeys](#ui-journeys) · [Role Sweep](#role-sweep) · [Cross-cutting Checks](#cross-cutting-checks) · [Sign-off](#sign-off)

## Test Setup

- Shared setup in [business-rules.md](business-rules.md#shared-setup), plus a user of a second firm.
- Nightly and daily jobs, and rows that need another date: ask a developer to run them.

## Happy Path

| ☐ | ID | What to check | Before you start | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Matched by folio | ZIP: `K1_F-0002.pdf`, `K1_F-0003.pdf`, `K1_scan_17.pdf` | Upload | Lena and Ben matched by file name; one needs an investor | | |
| ☐ | H2 | Person chooses | H1 | Choose Omar for the scan | Matched, "by Priya" | | |
| ☐ | H3 | Release | H2 | Release on Mar 10, 2028 | 3 released; each investor sees own; one email per contact, fixed subject, no attachment | | |
| ☐ | H4 | With consent | H3 | Look at Lena | Delivered Mar 10 | | |
| ☐ | H5 | Opened | H3 | Lena's contact opens it Mar 11 | Opened Mar 11, by name | | |
| ☐ | H6 | Paper copy | E6 | Record posted Mar 12 | Delivered Mar 12, paper | | |
| ☐ | H7 | Corrected K-1 | H4 | Upload correction, release | New one current; old "Replaced" for Lena too; emailed | | |
| ☐ | H8 | Withdrawn | H5 | Withdraw, "Wrong investor" | Lena refused; staff see she opened it Mar 11; reason, person and time kept | | |
| ☐ | H9 | Tasks appear | Jan 1, 2028 | Nightly run | Form 1065 and K-1s due Mar 15, 2028; Delaware tax due Jun 1, 2028 | | |
| ☐ | H10 | Extension | H9 | Record Form 7004 filed Mar 10 | Both due Sep 15, 2028; original Mar 15 shown | | |
| ☐ | H11 | K-1 task closes | H9, two of three delivered | Third recorded as posted Mar 12 | Closed, Mar 12 | | |
| ☐ | H12 | Added task | H9 | Add "California return", 2027, with a date | Listed, on the calendar | | |

## Edge Cases

| ☐ | ID | What to check | Before you start | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Index sheet | `index.xlsx` maps `scan.pdf` to F-0018 | Upload | Omar, matched by index | | |
| ☐ | E2 | Two investors in one name | `F-0002_F-0018.pdf` | Upload | Needs an investor | | |
| ☐ | E3 | Similar folios | Folios F-1 and F-10; file `K1_F-10.pdf` | Upload | Matches F-10 only | | |
| ☐ | E4 | Two folios, one KYC | `K1_F-0003_F-0004.pdf` | Upload | Ben, one row; Expected stays 3 | | |
| ☐ | E5 | Uploaded again before release | H1 | Upload `K1_F-0002.pdf` again | Lena has one held file, the new one | | |
| ☐ | E6 | No consent | H3 | Look at Omar | "Paper copy needed"; Omar can open it | | |
| ☐ | E7 | No contact | Omar has no approved contact | Release | "No one to notify"; not delivered | | |
| ☐ | E8 | Consent after release | E6 | Omar agrees Mar 14 | Emailed; delivered Mar 14 | | |
| ☐ | E9 | Consent withdrawn later | H4 | Lena withdraws consent | Still delivered; next year asks for paper | | |
| ☐ | E10 | Double click | H2 | Release twice | One email each | | |
| ☐ | E11 | Staff preview | H3 | Priya opens Lena's K-1 | Still "Not opened" | | |
| ☐ | E12 | Second run | H9 | Run again | No new rows | | |
| ☐ | E13 | Old SPV | First sale 2023; today Jan 2, 2028 | Nightly run | Only 2027 rows | | |
| ☐ | E14 | First sale not confirmed | Proposed date only | Nightly run | No tax rows | | |
| ☐ | E15 | Foreign member | Devi, Singapore | Nightly run | 8804/8805 and 1042/1042-S added, "Accountant decides" | | |
| ☐ | E16 | Last tax year | Last tax year 2027 | Jan 1, 2029 run | No 2028 rows | | |
| ☐ | E17 | Securities refresh | H9 | Refresh filings, then close the offering | Tax rows still open | | |
| ☐ | E18 | Weekend, rolls | Tax year 2030 | Run in Jan 2031 | Mar 15, 2031 is a Saturday → Mon Mar 17 | | |
| ☐ | E19 | Weekend, does not roll | Tax year 2029 | Run in Jan 2030 | Delaware stays Sat Jun 1, 2030 | | |
| ☐ | E20 | Not reviewed, then firm rule | H9; firm adds a reviewed 1065 rule for Mar 10 | Open the task before and after | "Pending legal review" and source; then Mar 10, no badge | | |
| ☐ | E21 | Reminder | H9 | Daily job Feb 14, 2028 (30 days), twice | One reminder | | |
| ☐ | E22 | Reopened | H11 | Withdraw Lena's K-1 | K-1 task open again | | |

## Error Cases

| ☐ | ID | What to check | Before you start | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Before release | H1 | Lena opens her tab and the direct link | Not listed; refused | | |
| ☐ | X2 | Not a PDF | `K1_F-0002.pdf` is really a Word file, plus one good PDF | Upload | First refused with reason; second matched | | |
| ☐ | X3 | Path outside the ZIP | Index names `../../secret.pdf` | Upload | Refused; nothing read | | |
| ☐ | X4 | Duplicate | H3 | Upload and release another for Lena, not as a correction | "Lena Ortiz already has a K-1 for 2027. Upload it as a correction." | | |
| ☐ | X5 | Another investor | H3 | Omar requests Lena's file; support signed in as Omar tries to consent | Both refused | | |
| ☐ | X6 | No edit right | H2 | Sam, then the Rival user, post Release directly | Refused; nothing released | | |
| ☐ | X7 | Not a US SPV | An ordinary fund | Open the tab, upload directly | No tab; refused | | |
| ☐ | X8 | No reason | H3 | Withdraw without a reason | Refused; still released | | |
| ☐ | X9 | Late extension | H9 | Record filed Mar 16 | Refused; date unchanged | | |
| ☐ | X10 | Investor or other firm | H9 | Lena, then the Rival user, open a task by link | Refused | | |

## UI Journeys

| ☐ | ID | Step | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | J1.1 | Pick the tax year | That year's files and cards | | |
| ☐ | J1.2 | Upload, then click Release | Cards show files, emails and paper copies before you confirm | | |
| ☐ | J1.3 | Compare cards with rows | Counts are equal | | |
| ☐ | J1.4 | Open a file, change its investor | The row updates without a page reload | | |

## Role Sweep

| ☐ | ID | Role | See unreleased | See released | Release | Consent | Tax tasks |
|---|---|---|---|---|---|---|---|
| ☐ | R1 | Staff, edit | yes | yes | yes | view | act |
| ☐ | R2 | Staff, view only | yes | yes | no | view | view |
| ☐ | R3 | Investor contact | no | own | no | yes | no |
| ☐ | R4 | Investor's advisor | no | own | no | no | no |
| ☐ | R5 | Other investor, other firm | no | no | no | no | no |

## Cross-cutting Checks

| ☐ | ID | What to check | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Investor email | Subject "IMPORTANT TAX RETURN DOCUMENT AVAILABLE"; dates like Mar 10, 2028; no attachment, no tax ID | | |
| ☐ | C2 | Dates on screen | Follow the site's date format | | |
| ☐ | C3 | Phone width | Tab and modals usable | | |
| ☐ | C4 | Form D and state filings | Unchanged list, dates and reminders | | |
| ☐ | C5 | A fund that is not a US SPV | No new tab, no tax tasks | | |
| ☐ | C6 | File name containing HTML | Shown as text | | |
| ☐ | C7 | Search, zip download and share link for an unreleased file, as an investor | Not found or refused | | |

## Sign-off

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
