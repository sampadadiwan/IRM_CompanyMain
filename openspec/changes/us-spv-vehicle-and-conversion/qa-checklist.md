# US SPV vehicle and conversion — Manual QA Checklist

> **Audience:** Testers. **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)
> Work top to bottom. ☐ → ☑, then Pass or Fail.

**ID legend:** H happy · E edge · X error · J UI journey · R role · C cross-cutting

## Contents
- [Test Setup](#test-setup) · [Happy Path](#happy-path) · [Edge Cases](#edge-cases) · [Error Cases](#error-cases) · [UI Journeys](#ui-journeys) · [Role Sweep](#role-sweep) · [Cross-cutting Checks](#cross-cutting-checks) · [Sign-off](#sign-off)

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging |
| Accounts | company admin, employee, investor, other-firm admin |
| Seed data | [shared setup](business-rules.md#shared-setup) |
| Background work | wait for the status page; ask a developer if it stays pending |
| Developer help | rows that run a job twice, delete an SPV as support, or forge a request |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Save a template | Feature on | Priya saves "US co-invest" | Listed | | |
| ☐ | H2 | New SPV from template | Template | Priya creates "Northstar SPV I, LLC" | SPV fund, unit "Member", carry 20, prefix F-, one copied document template, 0 commitments | | |
| ☐ | H3 | Lists | H2 | Priya opens Funds and SPVs | SPV in both | | |
| ☐ | H4 | Details card | SPV with EIN 12-3454471 | Priya opens it | Facts shown; EIN "•••••4471" | | |
| ☐ | H5 | Preview | Shared IO | Priya previews | 3 rows, 396,153.84 total, F-0001 to F-0003 | | |
| ☐ | H6 | Create | H5 | Confirm, run job | SPV, 3 commitments, F-0001 to 3, unit Member, date chosen, access rights, alert | | |
| ☐ | H7 | Reuse | Lena has KYC; RM EOI repointed KYC | Create | Same investor and KYC ids; counts unchanged | | |
| ☐ | H8 | Undo | H6 | Undo | SPV and commitments gone; investors, KYCs kept; EOIs editable | | |
| ☐ | H9 | Create again | H8 | Create | New SPV, same investors | | |
| ☐ | H10 | Edit date later | H6 | Edit F-0001 date | Saved | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Ordinary fund | "Flagship I" | Open it | No SPV card or wording; not in SPVs list | | |
| ☐ | E2 | Edit template after use | H2 | Carry changed to 15 | SPV still 20 | | |
| ☐ | E3 | No source fund | Template without one | Create SPV | No document templates | | |
| ☐ | E4 | Blank cap | Template 3(c)(7), cap blank | Create SPV | Card shows "No cap" | | |
| ☐ | E5 | Preview twice | H5 | Open again | No records created | | |
| ☐ | E6 | Unapproved EOI | 4th EOI unapproved | Preview | Listed as excluded | | |
| ☐ | E7 | Zero allocation | Approved, 0 | Preview | Listed as excluded | | |
| ☐ | E8 | Cap exactly met | Cap 3, 3 investors | Preview | No blocker | | |
| ☐ | E9 | Same investor twice | Two EOIs for Harbor, cap 3, 3 distinct investors | Preview | 4 rows, warning, no blocker | | |
| ☐ | E10 | Total above raise | Allocation hand-raised | Preview | Warning only | | |
| ☐ | E11 | KYC states | None; unverified; two KYCs and none on EOI | Preview | "Missing"; "Not verified"; latest verified used with warning | | |
| ☐ | E12 | Double confirm | H5 | Submit twice | One SPV | | |
| ☐ | E13 | Job runs twice | Completed | Run job again | Nothing new | | |
| ☐ | E14 | No KYC | Cedar has none | Create | Commitment without KYC; no KYC row, no email | | |
| ☐ | E15 | No investor emails | H5 | Create | No mail delivered to investors | | |
| ☐ | E16 | SPV deleted by support | H6 | Fund deleted | IO unfrozen; preview works | | |
| ☐ | E17 | Undo with unpaid call | Call raised, nothing paid | Undo | Allowed; call and remittances removed | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Invalid template | — | Name blank, unit blank, carry 120 | Errors; not saved | | |
| ☐ | X2 | Duplicate template name | "US co-invest" exists | Save the same name | Error | | |
| ☐ | X3 | SPV name taken | "Flagship I" | Create SPV with that name | "A fund called Flagship I already exists." | | |
| ☐ | X4 | Foreign source fund | Orion fund id | Post template with it | Refused | | |
| ☐ | X5 | Type by request | Fund form | Post vehicle_type, market | Ignored | | |
| ☐ | X6 | Feature off | Firm without feature | Open /spvs, /spv_templates, preview URL | Refused; no menu or button | | |
| ☐ | X7 | Other firm | Orion admin | Open Priya's template, SPV, preview; post create and undo | Refused; unchanged | | |
| ☐ | X8 | Investor | Lena signed in | Open SPVs, templates, preview | Refused | | |
| ☐ | X9 | Employee | Sam | Post new SPV, create, undo | Refused | | |
| ☐ | X10 | Unlocked | Allocations unlocked | Preview | Lock message; button disabled | | |
| ☐ | X11 | Nothing allocated | All zero | Preview | "No approved expression of interest has an allocation." | | |
| ☐ | X12 | Over cap | Cap 2 | Preview | Names Cedar | | |
| ☐ | X13 | RM EOI, no investor | RM EOI, investor record removed | Preview | "Approve this expression of interest again…" | | |
| ☐ | X14 | Stale preview | Preview open, then unlock | Confirm | Refused; nothing saved | | |
| ☐ | X15 | A commitment fails | Fund custom rule rejects one row | Run job | No SPV; status failed; alert names investor | | |
| ☐ | X16 | Frozen EOI actions | H6 | Add, edit, approve, unapprove, delete, allocate an EOI | Refused with message | | |
| ☐ | X17 | Frozen IO actions | H6 | Run allocation, unlock allocations, delete IO | Refused | | |
| ☐ | X18 | Undo after payment | One payment recorded | Undo | "Money has been received…" | | |
| ☐ | X19 | Undo with other records | Hand-added commitment, or units, entries, distribution | Undo | Refused | | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Preview | Open | Four cards equal to the table totals | | |
| ☐ | J1.2 | Preview | Change template, name or date | Table updates without a full reload | | |
| ☐ | J1.3 | Preview | Read rows | Blockers in a red alert above; button disabled | | |
| ☐ | J1.4 | Preview | Click Create SPV | Popup with 3-4 cards, then status page | | |
| ☐ | J2.1 | SPV page | Click Undo creation | Popup naming what is removed and kept | | |

## Role Sweep

| ID | Screen / action | Company admin | Employee | Investor | Other firm |
|---|---|---|---|---|---|
| R1 | SPVs list | | | | |
| R2 | Templates | | | | |
| R3 | New SPV | | | | |
| R4 | Preview and create | | | | |
| R5 | Undo | | | | |
| R6 | SPV details card | | | | |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Alerts | Only the creating user is told; no investor email | | |
| ☐ | C2 | Dates | Follow the locale | | |
| ☐ | C3 | Narrow width | Buttons reachable | | |
| ☐ | C4 | Tenant isolation | Other firm refused by direct URL | | |
| ☐ | C5 | Regression | IO page, EOI list, allocation, fund page unchanged for non-SPVs | | |
| ☐ | C6 | Empty states | SPVs and templates say what to do next | | |
| ☐ | C7 | Looks like CapHive | Matches design Screen standards | | |
| ☐ | C8 | Direct link without role | Refused | | |
| ☐ | C9 | Support signed in as client | Actions recorded against the support person | | |
| ☐ | C11 | Names with HTML | SPV and investor names show as text | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
