# US SPV investor onboarding — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Residency and declaration — Phase 1](#1-residency-and-declaration--phase-1)
- [2. Tax forms — Phase 2](#2-tax-forms--phase-2)
- [3. Screening and gate — Phase 3](#3-screening-and-gate--phase-3)
- [4. Members and limits — Phase 4](#4-members-and-limits--phase-4)
- [5. Declaration settings — Phase 6](#5-declaration-settings--phase-6)
- [Coverage](#coverage)

## How to read this

```mermaid
flowchart LR
    G1["1 Declaration"] --> G2["2 Tax forms"] --> G3["3 Gate"] --> G4["4 Limits"] --> G5["5 Settings"]
```

- **H** happy path, **E** edge case, **X** error case. IDs run across the file.
- Spec scenario prefixes: RES residency, DEC declaration, TAX tax forms, AML screening, GATE countersignature gate, LIM member limits, SET declaration settings.

## Shared setup

| Item | Value |
|---|---|
| Firm | Juniper Ventures, US site |
| SPV | Northstar SPV I, vehicle type spv, market us, 3(c)(1), limit 100 |
| Staff | Priya (KYC approver), Dana (compliance tag) |
| Investors | Maya Chen (NY, individual), Cedar Ridge LLC (company), Wei Tan (Singapore), J. Romero (expired evidence) |
| Control | An India-site firm with an ordinary fund |

## 1. Residency and declaration — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Investor submits | Maya, US site | she submits country, state, income basis and evidence | declaration pending; card says 'Sent to the fund for review' | DEC: Investor submits | `features/kyc/us_eligibility.feature` |
| H2 | US residence saved | Maya's KYC | state New York saved | member list shows New York | RES: Save a US residence | `features/kyc/us_eligibility.feature` |
| H3 | Approver accepts | pending declaration, 1 Mar 2027 | Priya clicks Accept | valid until 01 Mar 2028 | DEC: Accept | `features/kyc/us_eligibility.feature` |
| H4 | Staff records for investor | Cedar Ridge, no declaration | Priya records and accepts | shows entered by and accepted by Priya | DEC: Staff records for an investor | `features/kyc/us_eligibility.feature` |
| H5 | Reused on a second SPV | Maya accepted | she commits to Juniper SPV III | Eligible, nothing asked | DEC: Reuse across SPVs | `features/kyc/us_eligibility.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Non-US has no state | Wei | country Singapore | saves without state | RES: Non-US investor | `features/kyc/us_eligibility.feature` |
| E2 | India unchanged | India site | KYC edited and saved | no new fields | RES: Ordinary funds unchanged | `features/kyc/us_eligibility.feature` |
| E3 | Last valid day | valid until = today | open members | Eligible | DEC: Valid on the last day | `features/kyc/us_eligibility.feature` |
| E4 | Day after | valid until = yesterday | open members | Blocked, expiry date shown | DEC: Expired | `features/kyc/us_eligibility.feature` |
| E5 | Alert once | expires in 20 days | job runs twice | one alert | DEC: One expiry alert | `features/kyc/us_eligibility.feature` |
| E26 | India-site member | member of a US SPV on the India site | KYC form | country and state asked, never the tax ID | RES: Ordinary funds unchanged | `features/kyc/us_eligibility.feature` |
| E27 | Firm without SPVs | US site, no SPV | KYC page | no eligibility card | DEC: Investor submits | `features/kyc/us_eligibility.feature` |
| E40 | US investor in an ordinary fund | US site, firm also runs an SPV | KYC form, page, Excel | tax ID as before; country and state asked only of US SPV members; Excel and blank sheet have them only if the firm runs a US SPV | RES: Ordinary funds unchanged | `features/kyc/us_eligibility.feature` |
| E6 | Newer rejected | accepted, then a new one | Priya rejects the new one | Blocked with note | DEC: Reject after acceptance | `features/kyc/us_eligibility.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Invalid state | forged request | state 'ZZ' | refused | RES: Invalid state | `features/kyc/us_eligibility.feature` |
| X2 | Investor accepts own | Maya | posts accept | refused | DEC: Investor cannot accept | `features/kyc/us_eligibility.feature` |
| X3 | Other firm | user of another firm | opens the declaration URL | refused | DEC: Other firm refused | `features/kyc/us_eligibility.feature` |

## 2. Tax forms — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | W-9 added | Maya, SSN 123456789 on her KYC | adds W-9 with PDF | card shows W-9 123456789 | TAX: Add a W-9 | `features/kyc/us_tax_forms.feature` |
| H7 | W-8BEN expiry | Wei | signed 10 Mar 2026 | expires 31 Dec 2029 | TAX: W-8 expiry | `features/kyc/us_tax_forms.feature` |
| H8 | US label | US site | opens the KYC form and saves an SSN | field reads "SSN / EIN / Tax ID", no PAN field; the page shows the SSN | TAX: US label | `features/kyc/us_tax_forms.feature` |
| H15 | Import | US site, sheet with SSN, country, state | uploads the KYC sheet | KYC has all three | TAX: Imported tax ID | `features/kyc/us_tax_forms.feature` |
| H16 | Move SSNs | US KYC with SSN 123-45-6789 in PAN | task previews, runs, runs again | tax ID moved, PAN blank, history cleared; second run moves 0 | TAX: Move existing tax IDs | `features/kyc/us_tax_forms.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E7 | No masking | Maya's W-9 | open card and tax form | the SSN in full | TAX: New screens show the number in full | `features/kyc/us_tax_forms.feature` |
| E23 | JSON unchanged | US site | KYC saved with an SSN | JSON has the full number as `PAN`, as before (decided 30 Dec 2026) | TAX: JSON unchanged | `features/kyc/us_tax_forms.feature` |
| E24 | Duplicate | 123456789 on Maya's KYC | the wizard is given 123-45-6789 | warns that it is already on a KYC | TAX: Duplicate found | `features/kyc/us_tax_forms.feature` |
| E25 | India unchanged | India site | KYC form, page and Excel | PAN as before, no US field | TAX: No trace elsewhere | `features/kyc/us_tax_forms.feature` |
| E41 | Old field name | US site | a client's system saves a KYC with `PAN` | number saved, as before | TAX: JSON unchanged | `features/kyc/us_tax_forms.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X4 | Short SSN | Maya's KYC has 8 digits | adds W-9 | refused with message | TAX: Bad tax ID | `features/kyc/us_tax_forms.feature` |
| X5 | Another LP | Wei | opens Maya's tax form URL | refused | TAX: Another investor refused | `features/kyc/us_tax_forms.feature` |

## 3. Screening and gate — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Eligible member sent | Maya eligible | Priya clicks Send for eSign | envelope queued | GATE: Eligible member | `features/funds/spv_countersignature_gate.feature` |
| H17 | Call held back | Romero Blocked | notices and reminders sent | others emailed, sender told; Romero once eligible | GATE: Eligible member | `features/funds/spv_blocked_calls.feature` |
| H10 | Company type used | company type configured | Cedar Ridge screened | request names it | AML: Company type configured | `features/funds/spv_countersignature_gate.feature` |
| H11 | Company result recorded | Cedar Ridge in review | Priya records No Match with reason | gate opens | AML: Result recorded | `features/funds/spv_countersignature_gate.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E28 | Call on the India site | India site, J. Romero has no declaration | send a call | J. Romero held back | GATE: Every deployment | `features/funds/spv_blocked_calls.feature` |
| E44 | Switch off | firm's SPV switch off, no declaration | send and pay a call | as before | GATE: Other funds unchanged | `features/funds/spv_blocked_calls.feature` |
| E8 | Company screened as person | no company type configured | Cedar Ridge screened | Needs review, no send button | AML: Company needs review | `features/funds/spv_countersignature_gate.feature` |
| E9 | Indian screening unchanged | India company KYC | screened | same request as today | AML: Indian screening unchanged | `features/funds/spv_countersignature_gate.feature` |
| E10 | No tax form | Wei accepted, no W-8 | send | sent, warning shown | GATE: Missing tax form warns only | `features/funds/spv_countersignature_gate.feature` |
| E11 | Expires after send | envelope out | date passes | envelope stays, Blocked | GATE: Expiry after sending | `features/funds/spv_countersignature_gate.feature` |
| E12 | 3(c)(7) no QP | SPV is 3(c)(7) | open members | Blocked | GATE: QP required | `features/funds/spv_countersignature_gate.feature` |
| E13 | No basis | 'none of these' accepted | open members | Blocked | GATE: No accredited basis | `features/funds/spv_countersignature_gate.feature` |
| E14 | New disclosure pending | accepted + new disclosing event | open members | Needs review | GATE: Disqualifying event pending | `features/funds/spv_countersignature_gate.feature` |
| E15 | AML match | potential match | open document | no send button | GATE: AML match | `features/funds/spv_countersignature_gate.feature` |
| E16 | Indian fund | commitment, no declaration | send | sent as today | GATE: Other funds unchanged | `features/funds/spv_countersignature_gate.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | Button hidden | Romero Blocked | open document | no button, reason shown | GATE: Button hidden | `features/funds/spv_countersignature_gate.feature` |
| X7 | Forged send | Romero | post send, resend, force-send | nothing queued | GATE: Direct request refused | `features/funds/spv_countersignature_gate.feature` |
| X9 | Payment refused | Romero Blocked | payment recorded | refused with the reason | GATE: Direct request refused | `features/funds/spv_blocked_calls.feature` |
| X10 | Call created as paid | Romero Blocked | remittances generated | his stays Pending, no payment | GATE: Direct request refused | `features/funds/spv_blocked_calls.feature` |
| X8 | Folder send | Maya + Romero documents | send folder | Maya sent, Romero named as skipped | GATE: Bulk send skips | `features/funds/spv_countersignature_gate.feature` |

## 4. Members and limits — Phase 4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H12 | Counts | 15 eligible, 2 review, 1 blocked | open tab | cards total 18 | LIM: Counts | `features/funds/spv_member_limits.feature` |
| H13 | Near count limit | 89 counted | a 90th is added, job runs | warning and one alert | LIM: Near the limit | `features/funds/spv_member_limits.feature` |
| H14 | Near ERISA | $400,000 of $2,000,000 | open tab | 20.0%, near limit | LIM: Near ERISA limit | `features/funds/spv_member_limits.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E17 | 100 then 101 | count 100 | add one | near limit, then over limit | LIM: At and over | `features/funds/spv_member_limits.feature` |
| E18 | Two commitments | Maya twice | open tab | counts once | LIM: One investor twice | `features/funds/spv_member_limits.feature` |
| E19 | Look-through | Cedar Ridge = 5 | open tab | counts 5 | LIM: Look-through | `features/funds/spv_member_limits.feature` |
| E20 | Exactly 25% | $500,000 of $2,000,000 | open tab | over limit | LIM: At 25 percent | `features/funds/spv_member_limits.feature` |
| E21 | Affiliate | GP commits $100,000 more | open tab | share unchanged | LIM: Affiliates excluded | `features/funds/spv_member_limits.feature` |
| E22 | Zero money | all zero | open tab | 0.0% | LIM: No money yet | `features/funds/spv_member_limits.feature` |

### Error cases

N/A — limits only warn, so there is no refusal in this group.

## 5. Declaration settings — Phase 6

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H18 | Firm's own words | SPV with a statement, own words for Income, 24 months | Maya answers, Priya accepts | meaning income, valid 24 months, exact words kept | SET: Own wording | `features/kyc/spv_declaration_settings.feature` |
| H19 | Statements | 1 required, 1 optional added | Maya ticks the required one | Blocked before, ready after; words, who and when kept | SET: Required statement | `features/kyc/spv_declaration_settings.feature` |
| H20 | Copied from template | template statement 'Template words' | SPV made, then the template changed | SPV keeps 'Template words' | SET: Copied to a new SPV | `features/kyc/spv_declaration_settings.feature` |
| H21 | Reused, ticked again | two SPVs, identical own words and one checkbox | Maya ticks in the first | second asks only for the tick | SET: Identical wording reused | `features/kyc/spv_declaration_settings.feature` |
| H22 | Call held | required statement not ticked | payment recorded | refused with the reason | SET: Required statement holds money | `features/kyc/spv_declaration_settings.feature` |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E29 | Older declarations | accepted before words were kept | members opened; settings saved unchanged | Eligible both times | SET: Existing declarations stay valid | `features/kyc/spv_declaration_settings.feature` |
| E30 | Different words | Maya accepted, in two SPVs | one SPV's words changed | Blocked there, Eligible in the other | SET: Different wording | `features/kyc/spv_declaration_settings.feature` |
| E31 | Months differ | accepted 7 months ago | SPV set to 6, then 8 months | expired, then valid; one alert for that SPV | SET: Validity per SPV | `features/kyc/spv_declaration_settings.feature` |
| E32 | Statement changed | ticked, then reworded | members opened | asked again; old answer kept | SET: Changed statement | `features/kyc/spv_declaration_settings.feature` |
| E33 | Event told elsewhere | event in a newer declaration on another SPV's words | members opened; then accepted | Needs review, then Blocked | SET: Event disclosed elsewhere | `features/kyc/spv_declaration_settings.feature` |
| E34 | Limits | 5 owners here, 1 on another SPV's words | members opened | counts 5 | SET: Limits use this SPV's declaration | `features/kyc/spv_declaration_settings.feature` |
| E35 | No commitment yet | every SPV has its own words | KYC opened | no declaration offered until there is a commitment | SET: Before a commitment | `features/kyc/spv_declaration_settings.feature` |
| E36 | Changed while open | form open | words change, Maya saves | nothing saved; new words shown | SET: Wording changed while answering | `features/kyc/spv_declaration_settings.feature` |
| E37 | Reuse off | accepted, identical words | reuse switched off | own declaration needed | SET: Reuse off | `features/kyc/spv_declaration_settings.feature` |
| E38 | Hidden and added | Income hidden, own choice meaning None | Maya picks it, Priya accepts | Income never shown; Blocked | SET: Hidden and added choices | `features/kyc/spv_declaration_settings.feature` |
| E39 | India site | US SPV on the India site, SPV switch on | SPV opened | declaration settings as on the US site | SET: Every deployment | `features/kyc/spv_declaration_settings.feature` |
| E43 | Switch off | firm's SPV switch off | SPV opened | no declaration settings | SET: Switch off | `features/kyc/spv_declaration_settings.feature` |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X11 | Bad choices | — | every choice hidden; None left out | refused | SET: Choices refused | `features/kyc/spv_declaration_settings.feature` |
| X12 | 61 months | — | settings posted | refused | SET: Months out of range | `features/kyc/spv_declaration_settings.feature` |
| X13 | Not ticked | required statement | sent unticked | refused by the server | SET: Required statement missing | `features/kyc/spv_declaration_settings.feature` |
| X14 | Hidden choice posted | Income hidden | forged request | refused | SET: Hidden choice refused | `features/kyc/spv_declaration_settings.feature` |
| X15 | Another's SPV | Maya is not in it | opens its declaration and statements | refused | SET: SPV of somebody else | `features/security/us_spv_eligibility.feature` |
| X16 | Not an admin | employee, investor, other firm | open and post the settings | refused | SET: Only company admins | `features/security/us_spv_eligibility.feature` |
| X17 | Fund ticks | Priya | posts the statement ticked | refused | SET: Only the investor ticks | `features/security/us_spv_eligibility.feature` |

## Coverage

| Group | Rows |
|---|---|
| 1. Residency and declaration — Phase 1 | 16 |
| 2. Tax forms — Phase 2 | 11 |
| 3. Screening and gate — Phase 3 | 19 |
| 4. Members and limits — Phase 4 | 9 |
| 5. Declaration settings — Phase 6 | 23 |
| Total | 78 |
