# US SPV vehicle and conversion — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row is exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

## Contents
- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Vehicle and templates — Phase 1](#1-vehicle-and-templates--phase-1)
- [2. Preview — Phase 2](#2-preview--phase-2)
- [3. Create, freeze and undo — Phase 3](#3-create-freeze-and-undo--phase-3)
- [Coverage](#coverage)

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Vehicle<br/>and templates"]
    end
    subgraph P2["Phase 2"]
        G2["2 Preview"]
    end
    subgraph P3["Phase 3"]
        G3["3 Create, freeze,<br/>undo"]
    end
    G1 --> S1["spv-vehicle (V)<br/>spv-template (T)"]
    G2 --> S2["io-to-spv (C)"]
    G3 --> S2
```

- **H** happy · **E** edge · **X** error. **Spec scenario** prefixes: V, T, C.
- Features: `V` = features/funds/spv/spv_vehicle.feature, `P` = spv_preview.feature, `C` = spv_conversion.feature, `S` = features/security/spv_tenant_isolation.feature.
- Money in USD, cents rounded down as the allocation job does today.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Priya Ventures | SPV feature on, currency USD |
| Admin | Priya | company_admin |
| Employee | Sam | not admin |
| Other firm | Orion Capital | SPV feature on |
| Template | US co-invest | 506(b), 3(c)(1), cap 100, unit "Member", carry 20, prefix F-, source fund "Flagship I" with one Commitment Template |
| IO | Northstar Robotics | raise 2,000,000; min 25,000; allocations locked |
| EOIs | Harbor 130,000; Lena 260,000; Cedar 125,000 | approved; allocated 100,000 / 200,000 / 96,153.84 |
| SPV | Northstar SPV I, LLC | created from the above |

## 1. Vehicle and templates — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Save a template | Feature on | Priya saves "US co-invest" | Listed | T: Template saved | V |
| H2 | New SPV from template | Template | Priya creates "Northstar SPV I, LLC" | SPV fund, unit "Member", carry 20, prefix F-, one copied document template, 0 commitments | T: New SPV from template | V |
| H3 | Lists | H2 | Priya opens Funds and SPVs | SPV in both | V: SPV appears as a fund and as an SPV | V |
| H4 | Details card | SPV with EIN 12-3454471 | Priya opens it | Facts shown; EIN "•••••4471" | V: SPV details are shown | V |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Ordinary fund | "Flagship I" | Open it | No SPV card or wording; not in SPVs list | V: Ordinary fund shows nothing new | V |
| E2 | Edit template after use | H2 | Carry changed to 15 | SPV still 20 | T: Template edited later | V |
| E3 | No source fund | Template without one | Create SPV | No document templates | T: No source fund | V |
| E4 | Blank cap | Template 3(c)(7), cap blank | Create SPV | Card shows "No cap" | V: SPV details are shown | V |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Invalid template | — | Name blank, unit blank, carry 120 | Errors; not saved | T: Invalid template | V |
| X2 | Duplicate template name | "US co-invest" exists | Save the same name | Error | T: Invalid template | V |
| X3 | SPV name taken | "Flagship I" | Create SPV with that name | "A fund called Flagship I already exists." | T: Name already used | V |
| X4 | Foreign source fund | Orion fund id | Post template with it | Refused | T: Source fund of another firm | S |
| X5 | Type by request | Fund form | Post vehicle_type, market | Ignored | V: Vehicle type cannot be set by request | S |
| X6 | Feature off | Firm without feature | Open /spvs, /spv_templates, preview URL | Refused; no menu or button | V: Feature off | S |
| X7 | Other firm | Orion admin | Open Priya's template, SPV, preview; post create and undo | Refused; unchanged | V: Other firm is refused | S |
| X8 | Investor | Lena signed in | Open SPVs, templates, preview | Refused | V: Investor is refused the SPV screens | S |
| X9 | Employee | Sam | Post new SPV, create, undo | Refused | V: Employee cannot create | S |

## 2. Preview — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H5 | Preview | Shared IO | Priya previews | 3 rows, 396,153.84 total, F-0001 to F-0003 | C: Preview lists allocations | P |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E5 | Preview twice | H5 | Open again | No records created | C: Preview writes nothing | P |
| E6 | Unapproved EOI | 4th EOI unapproved | Preview | Listed as excluded | C: Excluded expressions of interest | P |
| E7 | Zero allocation | Approved, 0 | Preview | Listed as excluded | C: Excluded expressions of interest | P |
| E8 | Cap exactly met | Cap 3, 3 investors | Preview | No blocker | C: Investor cap exceeded | P |
| E9 | Same investor twice | Two EOIs for Harbor, cap 3, 3 distinct investors | Preview | 4 rows, warning, no blocker | C: Warnings do not block | P |
| E10 | Total above raise | Allocation hand-raised | Preview | Warning only | C: Warnings do not block | P |
| E11 | KYC states | None; unverified; two KYCs and none on EOI | Preview | "Missing"; "Not verified"; latest verified used with warning | C: No KYC yet | P |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | Unlocked | Allocations unlocked | Preview | Lock message; button disabled | C: Allocations not locked | P |
| X11 | Nothing allocated | All zero | Preview | "No approved expression of interest has an allocation." | C: Nothing allocated | P |
| X12 | Over cap | Cap 2 | Preview | Names Cedar | C: Investor cap exceeded | P |
| X13 | RM EOI, no investor | RM EOI, investor record removed | Preview | "Approve this expression of interest again…" | C: Investor cannot be identified | P |

## 3. Create, freeze and undo — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Create | H5 | Confirm, run job | SPV, 3 commitments, F-0001 to 3, unit Member, date chosen, access rights, alert | C: Successful creation | C |
| H7 | Reuse | Lena has KYC; RM EOI repointed KYC | Create | Same investor and KYC ids; counts unchanged | C: Existing investor and KYC reused | C |
| H8 | Undo | H6 | Undo | SPV and commitments gone; investors, KYCs kept; EOIs editable | C: Undo | C |
| H9 | Create again | H8 | Create | New SPV, same investors | C: Create again after undo | C |
| H10 | Edit date later | H6 | Edit F-0001 date | Saved | C: Commitment date editable later | C |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E12 | Double confirm | H5 | Submit twice | One SPV | C: Repeated confirm | C |
| E13 | Job runs twice | Completed | Run job again | Nothing new | C: Repeated confirm | C |
| E14 | No KYC | Cedar has none | Create | Commitment without KYC; no KYC row, no email | C: No KYC yet | C |
| E15 | No investor emails | H5 | Create | No mail delivered to investors | C: No investor emails | C |
| E16 | SPV deleted by support | H6 | Fund deleted | IO unfrozen; preview works | C: Deleted SPV unfreezes | C |
| E17 | Undo with unpaid call | Call raised, nothing paid | Undo | Allowed; call and remittances removed | C: Undo | C |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X14 | Stale preview | Preview open, then unlock | Confirm | Refused; nothing saved | C: Blocker appears after preview | C |
| X15 | A commitment fails | Fund custom rule rejects one row | Run job | No SPV; status failed; alert names investor | C: Failure saves nothing | C |
| X16 | Frozen EOI actions | H6 | Add, edit, approve, unapprove, delete, allocate an EOI | Refused with message | C: Frozen actions are refused | C |
| X17 | Frozen IO actions | H6 | Run allocation, unlock allocations, delete IO | Refused | C: Frozen actions are refused | C |
| X18 | Undo after payment | One payment recorded | Undo | "Money has been received…" | C: Undo refused after money | C |
| X19 | Undo with other records | Hand-added commitment, or units, entries, distribution | Undo | Refused | C: Undo refused for other records | C |
| X20 | Undo after signature | One SPV commitment document signed | Undo | "A document has been signed, so this SPV cannot be undone." | C: Undo refused after signature | C |

## Coverage

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Vehicle and templates | 4 | 4 | 9 | 17 |
| 2 Preview | 1 | 7 | 4 | 12 |
| 3 Create, freeze, undo | 5 | 6 | 7 | 18 |
| **Total** | 10 | 17 | 20 | 47 |
