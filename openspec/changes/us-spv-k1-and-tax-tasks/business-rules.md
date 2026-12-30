# US SPV K-1 Delivery and Tax Tasks — Business Rules (worked examples)

> Companion to [design.md](design.md). H = happy path, E = edge case, X = error case. One row = one Cucumber scenario.
> Features: **D** = `features/funds/spv_tax/tax_documents.feature`, **T** = `features/funds/spv_filings/tax_tasks.feature`, **S** = `features/security/spv_tax.feature`.
> Dates are test data, not legal advice.

## Contents

- [Shared setup](#shared-setup) · [1. Upload and match](#1-upload-and-match--phase-1) · [2. Release, consent and opens](#2-release-consent-and-opens--phase-2) · [3. Correction and withdrawal](#3-correction-and-withdrawal--phase-3) · [4. Yearly tax tasks](#4-yearly-tax-tasks--phase-4) · [Coverage](#coverage)

## Shared setup

```mermaid
flowchart LR
    F["Priya Ventures"] --> S["Northstar SPV I<br/>Delaware LLC"]
    S --> L["Lena F-0002<br/>consented"]
    S --> O["Omar F-0018<br/>no consent"]
    S --> B["Ben F-0003 and F-0004<br/>one KYC, consented"]
```

| Record | Key data |
|---|---|
| SPV | US SPV, formation state DE, first sale confirmed Mar 1, 2027 |
| Investors | Lena, Omar, Ben: US; each has an approved contact unless said |
| Users | Priya (edit), Sam (view only), Rival Ventures user (other firm) |
| Rules | 1065 and K-1: Mar 15, 6-month extension, rolls. Delaware: Jun 1, no roll |
| Tax year | 2027 unless said. Expected investors: 3 |

## 1. Upload and match — Phase 1

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Matched by folio | ZIP: `K1_F-0002.pdf`, `K1_F-0003.pdf`, `K1_scan_17.pdf` | Upload | Lena and Ben matched by file name; one needs an investor | Files matched by folio | D |
| H2 | Person chooses | H1 | Choose Omar for the scan | Matched, "by Priya" | Unclear file | D |
| E1 | Index sheet | `index.xlsx` maps `scan.pdf` to F-0018 | Upload | Omar, matched by index | Files matched by folio | D |
| E2 | Two investors in one name | `F-0002_F-0018.pdf` | Upload | Needs an investor | Unclear file | D |
| E3 | Similar folios | Folios F-1 and F-10; file `K1_F-10.pdf` | Upload | Matches F-10 only | Files matched by folio | D |
| E4 | Two folios, one KYC | `K1_F-0003_F-0004.pdf` | Upload | Ben, one row; Expected stays 3 | Files matched by folio | D |
| E5 | Uploaded again before release | H1 | Upload `K1_F-0002.pdf` again | Lena has one held file, the new one | Files matched by folio | D |
| X2 | Not a PDF | `K1_F-0002.pdf` is really a Word file, plus one good PDF | Upload | First refused with reason; second matched | Unusable file | D |
| X3 | Path outside the ZIP | Index names `../../secret.pdf` | Upload | Refused; nothing read | Unusable file | S |

## 2. Release, consent and opens — Phase 2

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H3 | Release | H2 | Release on Mar 10, 2028 | 3 released; each investor sees own; one email per contact, fixed subject, no attachment | Released | D |
| H4 | With consent | H3 | Look at Lena | Delivered Mar 10 | With consent | D |
| H5 | Opened | H3 | Lena's contact opens it Mar 11 | Opened Mar 11, by name | Investor opens | D |
| H6 | Paper copy | E6 | Record posted Mar 12 | Delivered Mar 12, paper | Without consent | D |
| E6 | No consent | H3 | Look at Omar | "Paper copy needed"; Omar can open it | Without consent | D |
| E7 | No contact | Omar has no approved contact | Release | "No one to notify"; not delivered | Without consent | D |
| E8 | Consent after release | E6 | Omar agrees Mar 14 | Emailed; delivered Mar 14 | Consent changes | D |
| E9 | Consent withdrawn later | H4 | Lena withdraws consent | Still delivered; next year asks for paper | Consent changes | D |
| E10 | Double click | H2 | Release twice | One email each | Released | D |
| E11 | Staff preview | H3 | Priya opens Lena's K-1 | Still "Not opened" | Staff preview | D |
| X1 | Before release | H1 | Lena opens her tab and the direct link | Not listed; refused | Hidden until released | S |
| X4 | Duplicate | H3 | Upload and release another for Lena, not as a correction | "Lena Ortiz already has a K-1 for 2027. Upload it as a correction." | Duplicate | D |
| X5 | Another investor | H3 | Omar requests Lena's file; support signed in as Omar tries to consent | Both refused | Another investor | S |
| X6 | No edit right | H2 | Sam, then the Rival user, post Release directly | Refused; nothing released | Released | S |
| X7 | Not a US SPV | An ordinary fund | Open the tab, upload directly | No tab; refused | Files matched by folio | S |

## 3. Correction and withdrawal — Phase 3

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Corrected K-1 | H4 | Upload correction, release | New one current; old "Replaced" for Lena too; emailed | Corrected document | D |
| H8 | Withdrawn | H5 | Withdraw, "Wrong investor" | Lena refused; staff see she opened it Mar 11; reason, person and time kept | Withdrawn | D |
| X8 | No reason | H3 | Withdraw without a reason | Refused; still released | Withdrawn | D |

## 4. Yearly tax tasks — Phase 4

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Tasks appear | Jan 1, 2028 | Nightly run | Form 1065 and K-1s due Mar 15, 2028; Delaware tax due Jun 1, 2028 | Tasks for the ended year | T |
| H10 | Extension | H9 | Record Form 7004 filed Mar 10 | Both due Sep 15, 2028; original Mar 15 shown | Extension recorded | T |
| H11 | K-1 task closes | H9, two of three delivered | Third recorded as posted Mar 12 | Closed, Mar 12 | All delivered | T |
| H12 | Added task | H9 | Add "California return", 2027, with a date | Listed, on the calendar | State return added | T |
| E12 | Second run | H9 | Run again | No new rows | Tasks for the ended year | T |
| E13 | Old SPV | First sale 2023; today Jan 2, 2028 | Nightly run | Only 2027 rows | No past backlog | T |
| E14 | First sale not confirmed | Proposed date only | Nightly run | No tax rows | Tasks for the ended year | T |
| E15 | Foreign member | Devi, Singapore | Nightly run | 8804/8805 and 1042/1042-S added, "Accountant decides" | Foreign member | T |
| E16 | Last tax year | Last tax year 2027 | Jan 1, 2029 run | No 2028 rows | Last tax year | T |
| E17 | Securities refresh | H9 | Refresh filings, then close the offering | Tax rows still open | Securities refresh | T |
| E18 | Weekend, rolls | Tax year 2030 | Run in Jan 2031 | Mar 15, 2031 is a Saturday → Mon Mar 17 | Weekend | T |
| E19 | Weekend, does not roll | Tax year 2029 | Run in Jan 2030 | Delaware stays Sat Jun 1, 2030 | Weekend | T |
| E20 | Not reviewed, then firm rule | H9; firm adds a reviewed 1065 rule for Mar 10 | Open the task before and after | "Pending legal review" and source; then Mar 10, no badge | Unreviewed rule | T |
| E21 | Reminder | H9 | Daily job Feb 14, 2028 (30 days), twice | One reminder | Tasks for the ended year | T |
| E22 | Reopened | H11 | Withdraw Lena's K-1 | K-1 task open again | Reopened | T |
| X9 | Late extension | H9 | Record filed Mar 16 | Refused; date unchanged | Late extension | T |
| X10 | Investor or other firm | H9 | Lena, then the Rival user, open a task by link | Refused | Another investor | S |

## Coverage

| Group | H | E | X |
|---|---|---|---|
| 1 | 2 | 5 | 2 |
| 2 | 4 | 6 | 5 |
| 3 | 2 | 0 | 1 |
| 4 | 4 | 11 | 2 |
| Total | 12 | 22 | 10 |
