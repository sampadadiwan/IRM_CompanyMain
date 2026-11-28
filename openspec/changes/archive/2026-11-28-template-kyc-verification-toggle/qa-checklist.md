# Template setting: generate without verified KYC — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect
> link in Notes.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step ·
**R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in |
| Accounts | Meera (company_admin, Horizon Capital); Sam (employee without commitment update); an investor login for Farah Ali |
| Second entity | Any user of a different entity |
| Seed data | Fund "Horizon Growth Fund II"; Commitment Templates "PPM — Horizon Growth Fund II" and "Contribution Agreement"; statement templates "Quarterly Statement" and "Annual Statement"; a Call Template and a Distribution Template; commitments for Farah Ali (KYC not verified), Omar Khan (KYC verified), Lee Wong (no KYC) |
| Background work | Generation runs by itself in a minute; watch the bell alerts |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Untick saves | PPM template | 1. Open the PPM document › Edit 2. Untick "Generate only when KYC is verified" 3. Save | Document page shows "KYC verification required: No" | | |
| ☐ | H2 | PPM for unverified KYC | H1 done | 1. Open Farah's commitment 2. Actions › Generate PPM — Horizon Growth Fund II › Proceed | Alert links "PPM — Horizon Growth Fund II for Farah Ali"; the PPM is on the commitment's documents | | |
| ☐ | H3 | Generate All, mixed | H1 done | 1. Farah's commitment › Actions › Generate All Documents › Proceed | PPM generated; alert "Farah Ali is not verified" for the agreement | | |
| ☐ | H4 | Menu lists unticked only | H1 done | 1. Open Farah's commitment › Actions | Shows "Generate All Documents" and "Generate PPM — Horizon Growth Fund II"; no "Generate Contribution Agreement" | | |
| ☐ | H5 | Call notices for unverified investors | Call Template unticked; call with Farah and Omar | 1. Capital call › Generate Documents 2. Open the journey panel | Both remittances have notices; "Generate notices" shows "2 notices generated" | | |
| ☐ | H6 | KYC template | A KYC template unticked | 1. Farah's KYC › Generate Documents › pick it | Document on Farah's KYC | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Existing templates ticked | Template created before the release | 1. Open it | "KYC verification required: Yes" | | |
| ☐ | E2 | Hidden for non-templates | A document with Template off | 1. Edit it | No "Generate only when KYC is verified" | | |
| ☐ | E3 | Verified KYC unchanged | Agreement ticked | 1. Omar's commitment › Generate All Documents | Both documents generated | | |
| ☐ | E4 | Override uses its own setting | Farah's commitment has its own ticked "PPM — Horizon Growth Fund II"; the fund's PPM is unticked | 1. Farah's commitment › Generate All Documents | PPM skipped: "Farah Ali is not verified" | | |
| ☐ | E5 | Nothing unticked | All templates ticked | 1. Farah's commitment › Actions | No generate entries | | |
| ☐ | E6 | Statement form filter | Quarterly unticked, Annual ticked | 1. Farah's commitment › Generate Investor Statement | Template list shows only "Quarterly Statement"; generating works | | |
| ☐ | E7 | Distribution notice ticked | Distribution Template ticked | 1. Distribution › Generate Documents | Farah's payment has no notice; alert "Investor Kyc not verified" | | |
| ☐ | E9 | Verified, no templates | A fund with no commitment templates; Omar's KYC verified | 1. Omar's commitment › Actions › Generate All Documents › Proceed | Entry shown; alert "No templates found" | | |
| ☐ | E8 | Investing-entity statements | Quarterly unticked | 1. Run the fund's allocation with "generate statements" per investing entity (ask a developer if unsure) | Farah gets a statement | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | No KYC refused | PPM unticked | 1. Lee Wong's commitment › Generate All Documents (ask a developer to start it if the menu is hidden) | Alert "No Investor KYC found"; nothing generated | | |
| ☐ | X2 | Direct request for a ticked template | Agreement ticked | 1. Ask a developer to send the generate request for the Agreement on Farah's commitment | Nothing generated; alert "Farah Ali is not verified" | | |
| ☐ | X3 | Other firm's template | A template of another entity | 1. Ask a developer to run a statement run with that template id | "No templates found"; nothing generated | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Document › Edit | Turn Template on | Template card shows the KYC toggle, ticked | | |
| ☐ | J1.2 | Same | Hover the ⓘ | Tooltip text as in the proposal | | |
| ☐ | J1.3 | Same | Turn Template off | KYC toggle hides | | |
| ☐ | J2.1 | Commitment (unverified) › Actions | Open | Only unticked templates listed | | |

---

## Role Sweep

| ID | Screen / action | Meera (company_admin) | Sam (no commitment update) | Investor Farah | Other-entity user |
|---|---|---|---|---|---|
| R1 | Edit the KYC toggle on a template | ✓ | ✗ (as today for documents) | ✗ | ✗ |
| R2 | See generate entries on Farah's commitment | ✓ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails | N/A — no new email; the existing error email still lists skips | | |
| ☐ | C2 | Dates | N/A — no dates added | | |
| ☐ | C3 | Narrow width | Template card toggles wrap cleanly | | |
| ☐ | C4 | Tenant isolation | Other-entity user cannot open the templates or commitments | | |
| ☐ | C5 | Regression | Verified commitments: Actions menu and generation unchanged; call and distribution notices unchanged with ticked templates | | |
| ☐ | C6 | Empty states | N/A | | |
| ☐ | C7 | Looks like the rest of CapHive | The toggle matches the other Template card toggles | | |
| ☐ | C8 | Direct link without the role | Sam's direct generate request is refused | | |
| ☐ | C11 | Names with HTML | A template named `<b>PPM</b>` shows as text in the Actions menu | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
