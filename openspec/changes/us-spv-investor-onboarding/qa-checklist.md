# US SPV investor onboarding — Manual QA Checklist

> **Audience:** Testers on a deployed US staging build. **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

**IDs:** H happy, E edge, X error, J journey, R role, C cross-cutting.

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
| Environment | US build. No US staging exists, so a local server with `CURRENT_SITE=US`; India checks on staging.in |
| Accounts | KYC approver, compliance-tagged employee, plain employee, investor (Maya), second investor (Wei), other-firm user |
| Seed data | as [shared setup](business-rules.md#shared-setup); PDFs for evidence and W-9 |
| Background work | nightly check: ask a developer to run it |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Investor submits | Maya, US site | she submits country, state, income basis and evidence | declaration pending; card says 'Sent to the fund for review' | | |
| ☐ | H2 | US residence saved | Maya's KYC | state New York saved | member list shows New York | | |
| ☐ | H3 | Approver accepts | pending declaration, 1 Mar 2027 | Priya clicks Accept | valid until 01 Mar 2028 | | |
| ☐ | H4 | Staff records for investor | Cedar Ridge, no declaration | Priya records and accepts | shows entered by and accepted by Priya | | |
| ☐ | H5 | Reused on a second SPV | Maya accepted | she commits to Juniper SPV III | Eligible, nothing asked | | |
| ☐ | H6 | W-9 added | Maya, SSN 123456789 on her KYC | adds W-9 with PDF | card shows W-9 •••••6789 | | |
| ☐ | H7 | W-8BEN expiry | Wei | signed 10 Mar 2026 | expires 31 Dec 2029 | | |
| ☐ | H8 | US label | US site | opens the KYC form and saves an SSN | field reads "SSN / EIN / Tax ID", no PAN field; the page shows the SSN | | |
| ☐ | H9 | Eligible member sent | Maya eligible | Priya clicks Send for eSign | envelope queued | | |
| ☐ | H10 | Company type used | company type configured | Cedar Ridge screened | request names it | | |
| ☐ | H11 | Company result recorded | Cedar Ridge in review | Priya records No Match with reason | gate opens | | |
| ☐ | H12 | Counts | 15 eligible, 2 review, 1 blocked | open tab | cards total 18 | | |
| ☐ | H13 | Near count limit | 89 counted | a 90th is added, job runs | warning and one alert | | |
| ☐ | H14 | Near ERISA | $400,000 of $2,000,000 | open tab | 20.0%, near limit | | |
| ☐ | H15 | Import | US site, sheet with SSN, country, state | upload the KYC sheet | KYC has all three | | |
| ☐ | H16 | Move SSNs | US KYC with 123-45-6789 in PAN | a developer previews, runs, runs again | tax ID moved, PAN blank; second run moves 0 | | |
| ☐ | H18 | Firm's own words | SPV with a statement, own words for Income, 24 months | Maya answers, Priya accepts | meaning income, valid 24 months, exact words kept | | |
| ☐ | H19 | Statements | 1 required, 1 optional added | Maya ticks the required one | Blocked before, ready after; words, who and when kept | | |
| ☐ | H20 | Copied from template | template statement 'Template words' | SPV made, then the template changed | SPV keeps 'Template words' | | |
| ☐ | H21 | Reused, ticked again | two SPVs, identical own words and one checkbox | Maya ticks in the first | second asks only for the tick | | |
| ☐ | H22 | Call held | required statement not ticked | payment recorded | refused with the reason | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Non-US has no state | Wei | country Singapore | saves without state | | |
| ☐ | E2 | India unchanged | India site | KYC edited and saved | no new fields | | |
| ☐ | E3 | Last valid day | valid until = today | open members | Eligible | | |
| ☐ | E4 | Day after | valid until = yesterday | open members | Blocked: "Eligibility evidence expired on {date}" | | |
| ☐ | E5 | Alert once | expires in 20 days | job runs twice | one alert | | |
| ☐ | E6 | Newer rejected | accepted, then a new one | Priya rejects the new one | Blocked: "Declaration rejected: {note}" | | |
| ☐ | E7 | New screens mask | Maya's W-9 | open card and tax form | only last 4 of the SSN | | |
| ☐ | E8 | Company screened as person | no company type configured | Cedar Ridge screened | Needs review: "Company screened as a person: screen it and record the result" | | |
| ☐ | E9 | Indian screening unchanged | India company KYC | screened | same request as today | | |
| ☐ | E10 | No tax form | Wei accepted, no W-8 | send | sent, warning shown | | |
| ☐ | E11 | Expires after send | envelope out | date passes | envelope stays, Blocked | | |
| ☐ | E12 | 3(c)(7) no QP | SPV is 3(c)(7) | open members | Blocked: "This SPV needs a qualified purchaser" | | |
| ☐ | E13 | No basis | 'none of these' accepted | open members | Blocked: "Does not qualify as an accredited investor" | | |
| ☐ | E14 | New disclosure pending | accepted + new disclosing event | open members | Needs review: "Declaration waiting for review" | | |
| ☐ | E15 | AML match | potential match | open document | No send button. Reason: "Possible AML match not cleared" | | |
| ☐ | E16 | Indian fund | commitment, no declaration | send | sent as today | | |
| ☐ | E17 | 100 then 101 | count 100 | add one | near limit, then over limit | | |
| ☐ | E18 | Two commitments | Maya twice | open tab | counts once | | |
| ☐ | E19 | Look-through | Cedar Ridge = 5 | open tab | counts 5 | | |
| ☐ | E20 | Exactly 25% | $500,000 of $2,000,000 | open tab | over limit | | |
| ☐ | E21 | Affiliate | GP commits $100,000 more | open tab | share unchanged | | |
| ☐ | E22 | Zero money | all zero | open tab | 0.0% | | |
| ☐ | E23 | Encrypted | US site | save an SSN on a KYC; ask a developer to read the database row and history | no readable SSN | | |
| ☐ | E24 | Duplicate | 123456789 on Maya's KYC | give the onboarding wizard 123-45-6789 | warns that it is already on a KYC | | |
| ☐ | E25 | India unchanged | India site | KYC form, page and Excel | PAN as before, no US field | | |
| ☐ | E29 | Older declarations | accepted before words were kept | members opened; settings saved unchanged | Eligible both times | | |
| ☐ | E30 | Different words | Maya accepted, in two SPVs | one SPV's words changed | Blocked there, Eligible in the other | | |
| ☐ | E31 | Months differ | accepted 7 months ago | SPV set to 6, then 8 months | expired, then valid; one alert for that SPV | | |
| ☐ | E32 | Statement changed | ticked, then reworded | members opened | asked again; old answer kept | | |
| ☐ | E33 | Event told elsewhere | event in a newer declaration on another SPV's words | members opened; then accepted | Needs review, then Blocked | | |
| ☐ | E34 | Limits | 5 owners here, 1 on another SPV's words | members opened | counts 5 | | |
| ☐ | E35 | No commitment yet | every SPV has its own words | KYC opened | no declaration offered until there is a commitment | | |
| ☐ | E36 | Changed while open | form open | words change, Maya saves | nothing saved; new words shown | | |
| ☐ | E37 | Reuse off | accepted, identical words | reuse switched off | own declaration needed | | |
| ☐ | E38 | Hidden and added | Income hidden, own choice meaning None | Maya picks it, Priya accepts | Income never shown; Blocked | | |
| ☐ | E39 | India site | US SPV on the India site | SPV opened | no declaration settings | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Invalid state | forged request | state 'ZZ' | refused | | |
| ☐ | X2 | Investor accepts own | Maya | posts accept | refused | | |
| ☐ | X3 | Other firm | user of another firm | opens the declaration URL | refused | | |
| ☐ | X4 | Short SSN | Maya's KYC has 8 digits | adds W-9 | refused with message | | |
| ☐ | X5 | Another LP | Wei | opens Maya's tax form URL | refused | | |
| ☐ | X6 | Button hidden | Romero Blocked | open document | No button; "Cannot send for e-signature: {member} — {reason}" | | |
| ☐ | X7 | Forged send | Romero | post send, resend, force-send | nothing queued | | |
| ☐ | X8 | Folder send | Maya + Romero documents | send folder | Maya sent, Romero named as skipped | | |
| ☐ | X11 | Bad choices | — | every choice hidden; None left out | refused | | |
| ☐ | X12 | 61 months | — | settings posted | refused | | |
| ☐ | X13 | Not ticked | required statement | sent unticked | refused by the server | | |
| ☐ | X14 | Hidden choice posted | Income hidden | forged request | refused | | |
| ☐ | X15 | Another's SPV | Maya is not in it | opens its declaration and statements | refused | | |
| ☐ | X16 | Not an admin | employee, investor, other firm | open and post the settings | refused | | |
| ☐ | X17 | Fund ticks | Priya | posts the statement ticked | refused | | |

Also check once: a member with no declaration reads "No eligibility declaration yet"; a submitted one reads "Declaration waiting for review"; a disclosed event reads "Disclosed a disqualifying event".

## UI Journeys

| ☐ | ID | Screen | Do | Expect | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | SPV › Members eligibility | open the tab | ① three counts adding to the commitments | | |
| ☐ | J1.2 | same | hover ⓘ on limits | ② how each figure is worked out | | |
| ☐ | J1.3 | same | click Review on a row | ③ KYC page card with Accept / Reject | | |
| ☐ | J2.1 | SPV › SPV details › Edit declaration | read a choice | words, meaning and effect side by side | | |
| ☐ | J2.2 | same | Save | popup says who must answer again | | |
| ☐ | J2.3 | KYC › What each SPV needs (as investor) | read What to do | one step per SPV, no mention of AML | | |

## Role Sweep

| ID | Screen / action | KYC approver | Employee (KYC access) | Investor (own) | Other investor | Other firm |
|---|---|---|---|---|---|---|
| R1 | Submit declaration / tax form | | | | | |
| R2 | Accept / reject | | | | | |
| R3 | See a tax form | | | | | |
| R4 | Members eligibility tab | | | | | |
| R5 | Send documents of a Blocked member | | | | | |
| R6 | Edit declaration settings (company admins only) | | | | | |
| R7 | Tick statements | | | | | |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | In-app alerts | reach only the named roles, once | | |
| ☐ | C2 | Dates | US format on screen | | |
| ☐ | C3 | Narrow width | no horizontal page scroll | | |
| ☐ | C4 | Tenant isolation | other firm refused on every URL | | |
| ☐ | C5 | Regression | India KYC form, KYC submit, eSign send, AML report unchanged | | |
| ☐ | C6 | Empty states | SPV with no members says so | | |
| ☐ | C7 | Looks like CapHive | matches Screen standards | | |
| ☐ | C9 | Support signed in as client | cannot accept a declaration | | |
| ☐ | C11 | Names with HTML | shown as text | | |
| ☐ | C12 | Security events | accept / reject listed | | |
| ☐ | C13 | Go-live: SSN at rest | ask ops: `us_tax_ids:move` reports 0 left to move (else old SSNs are still plain text in PAN: Fail) | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
