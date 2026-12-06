# Excluded Investors in a Capital Call — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)
> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | staging (IN) |
| Accounts | Meera (fund admin), Ravi (approver), Sunil (employee, read-only on the fund), an investor user for Bharat Holdings |
| Second entity | Priya, admin of "Beacon Partners" with "Beacon Fund I" |
| Seed data | Fund "Acme Growth Fund" (INR) with closes First and Second; commitments A Asha Investments F-001 ₹40 cr (First), B Bharat Holdings F-002 ₹30 cr (First), C Chitra Family Trust F-003 ₹20 cr (Second), D Dev Ventures F-004 ₹10 cr (Second); "Investable Capital Percentage" account entries dated 30/09/2026: A 40, B 30, C 20, D 10 |
| Earlier calls | For cap rows, create an earlier 100%-Upload call with the amounts the row lists, and verify it |
| Background work | Remittances generate on save (watch "Generating remittances…"); Recompute Call button; commitment-added remittances appear within a minute |
| Dates | every new call: call date 15/11/2026, due 30/11/2026 |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Excluded, box off, 10% | seed | 1. New Call › Classic Form 2. Percentage of Commitment, All, 10% 3. Exclude Chitra 4. Untick the box 5. Save | Remittances A ₹4.00 cr, B ₹3.00 cr, D ₹1.00 cr; none for Chitra; Allocation tab shows shortfall ₹2.00 cr excluded | | |
| ☐ | H2 | Excluded, box on, 10% | seed | as H1, box ticked | A ₹5.00 cr, B ₹3.75 cr, D ₹1.25 cr; total ₹10.00 cr | | |
| ☐ | H3 | Excluded, box on, ICP | seed | ICP, All, amount ₹10 cr, exclude Chitra, box ticked, Save | A ₹5.00 cr (50%), B ₹3.75 cr (37.5%), D ₹1.25 cr (12.5%) | | |
| ☐ | H4 | Excluded, box off, ICP | seed | as H3, untick | A ₹4.00 cr, B ₹3.00 cr, D ₹1.00 cr; shortfall ₹2.00 cr excluded (Chitra Family Trust) | | |
| ☐ | H5 | Exclusion + cap, on | earlier called A ₹20 cr, B ₹15 cr, D ₹9.45 cr | 10% All, exclude Chitra, ticked, Save | A ₹5.40 cr, B ₹4.05 cr, D ₹0.55 cr; total ₹10.00 cr | | |
| ☐ | H6 | Exclusion + cap, off | as H5 | untick | A ₹4.00, B ₹3.00, D ₹0.55; "Total drops to ₹7.55 cr" | | |
| ☐ | H7 | Two passes | earlier called C ₹17.97 cr, D ₹9.45 cr | ICP ₹10 cr, All, nothing excluded, ticked | A ₹4.24, B ₹3.18, C ₹2.03, D ₹0.55; tab has Pass 1 and Pass 2 columns | | |
| ☐ | H8 | Cap, off | as H7 | untick | A ₹4.00, B ₹3.00, C ₹2.00, D ₹0.55; shortfall ₹0.45 cr capped (Dev Ventures) | | |
| ☐ | H9 | Stored lines add up | H5 call | open B's and D's remittances | B: base ₹3.00 + excluded ₹0.75 + capped ₹0.30 = ₹4.05; D: base ₹1.00 + excluded ₹0.25 − capped ₹0.70 = ₹0.55 | | |
| ☐ | H10 | Live preview | seed | step 3, 10% All, pick Chitra | Within a second: Chitra "Excluded"; "Total drops to ₹8.00 cr. Shortfall ₹2.00 cr: ₹2.00 cr excluded (Chitra Family Trust)" | | |
| ☐ | H11 | Allocation tab | H5 call | Call › Allocation | Rows A, B, Chitra (Excluded), D; totals ₹10.00 / ₹0.00 / −₹0.70 / +₹0.70 / ₹10.00 | | |
| ☐ | H12 | Remittance card | H5 call | B's remittance | "How this amount was worked out" with the four lines from H9 and "(13.5% of commitment)" | | |
| ☐ | H13 | Journey | H2 call | open the call's journey panel | "Create remittances" ✓ "3 remittances created" | | |
| ☐ | H14 | Commitment added later | H2 call | add commitment Esha Capital F-005 ₹20 cr First Close; wait a minute | Esha gets ₹2.40 cr in the H2 call; A, B, D unchanged; Chitra still none | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Close ratios kept | seed | First 10%, Second 5%, exclude Dev, ticked | A ₹4.25 cr, B ₹3.1875 cr, C ₹1.0625 cr; own % 10.625 / 10.625 / 5.3125 | | |
| ☐ | E2 | Rounding | fund "Equal Fund" P, Q, R, S ₹10 cr each, ICP 25 each | ICP ₹1,000.00, exclude S, ticked | P ₹333.34 (Rounding +₹0.01), Q ₹333.33, R ₹333.33 | | |
| ☐ | E3 | One investor left | seed | 10%, exclude B, C, D, ticked | A ₹10.00 cr only | | |
| ☐ | E4 | Ordinary call | seed | 10% All, no exclusions | A 4, B 3, C 2, D 1; no breakdown card; no Allocation tab | | |
| ☐ | E5 | Close-limited ICP unchanged | seed | ICP ₹10 cr, Second Close only | C ₹2.00 cr, D ₹1.00 cr; no breakdown | | |
| ☐ | E6 | Close-limited ICP with exclusion | seed | ICP ₹10 cr, Second Close, exclude Dev, ticked | C ₹3.00 cr (30%) | | |
| ☐ | E7 | Another currency | D's folio in USD $1,250,000; USD→INR 80 on 01/11/2026 | 10% All, exclude Chitra, ticked | D ₹1.25 cr, folio amount $156,250 | | |
| ☐ | E8 | Exactly at room | earlier called D ₹8.75 cr | 10%, exclude Chitra, ticked | D ₹1.25 cr, no cap line | | |
| ☐ | E9 | Fully drawn | earlier called D ₹10 cr | ICP ₹9 cr, All, ticked | D ₹0.00 (capped −₹0.90 cr); A ₹4.00, B ₹3.00, C ₹2.00 | | |
| ☐ | E10 | Nobody has room | earlier called A ₹36, B ₹27, D ₹9 cr | 10%, exclude Chitra, ticked | A ₹4.00, B ₹3.00, D ₹1.00; "no investor has undrawn commitment left" ₹2.00 cr | | |
| ☐ | E11 | Old call unchanged | a call created before the release, earlier called D ₹9.45 cr | Recompute Call | D still ₹1.00 cr; no breakdown | | |
| ☐ | E12 | Recompute stable | H5 call | Recompute Call twice | amounts unchanged | | |
| ☐ | E13 | Call summary | H6 call | Allocation tab totals | target ₹10.00, called ₹7.55, shortfall ₹2.00 excluded + ₹0.45 capped | | |
| ☐ | E14 | No ICP entry | delete D's ICP entry | ICP ₹10 cr, exclude Chitra, ticked | D ₹0.00; A ₹5.14 cr, B ₹3.86 cr; total ₹9.00 cr | | |
| ☐ | E15 | Defaults | seed, Chitra excluded | choose ICP; new form, choose 10% | ticked for ICP; unticked for 10% | | |
| ☐ | E16 | Hand choice kept | ICP, Chitra excluded | untick, switch to 10%, back to ICP | still unticked | | |
| ☐ | E17 | No shortfall | 10% All, nothing excluded | look at step 3 | no checkbox; "No shortfall — every investor pays their base share" | | |
| ☐ | E18 | Locked on edit | H2 call | Edit › step 3 | "Excluded investors: Chitra Family Trust – F-003" read-only; no picker | | |
| ☐ | E19 | More than 50 | fund with 60 commitments | 10% All, exclude one | "Showing 50 of 59 investors — totals cover all" | | |
| ☐ | E20 | Upload | seed | choose Upload | no Excluded investors field, no preview | | |
| ☐ | E21 | Ordinary call screens | E4 call | open call and A's remittance | no Allocation tab; no card | | |
| ☐ | E22 | HTML in a name | commitment named `<b>Evil</b> LLP` | exclude it; preview and tab | shows `<b>Evil</b> LLP` as text | | |
| ☐ | E23 | Unticked text, two sources | H6 set-up on the form | look at the line | "Total drops to ₹7.55 cr. Shortfall ₹2.45 cr: ₹2.00 cr excluded (Chitra Family Trust), ₹0.45 cr capped (Dev Ventures)" | | |
| ☐ | E24 | Recompute after new commitment | H14 state | Recompute Call | A ₹4.80, B ₹3.60, D ₹1.20, Esha ₹2.40 | | |
| ☐ | E25 | No notice for Chitra | H2 call approved | Send Notification, then Capital Call Reminder | A, B, D contacts get both; Chitra's contacts get neither | | |
| ☐ | E26 | LP view of the card | H5 call | sign in as Bharat's investor user; open the remittance | "(other investors)" in place of names | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Everyone excluded (saved) | seed | exclude all four, Save | "At least one investor must remain in the call" | | |
| ☐ | X2 | Other fund's commitment | ask a developer to send the request | — | "Excluded investors must be commitments of this fund" | | |
| ☐ | X3 | Outside closes | seed | First Close only, exclude Dev Ventures | "Excluded investors must be in the closes this call applies to" | | |
| ☐ | X4 | Upload | ask a developer to send an Upload call with exclusions | — | "Excluded investors can't be used with Upload calls — the upload decides who pays" | | |
| ☐ | X5 | Everyone excluded (preview) | seed | pick all four | preview shows "At least one investor must remain in the call" | | |
| ☐ | X6 | Preview, other firm | Priya signed in | paste Acme's preview URL | refused; no figures | | |
| ☐ | X7 | Preview, no create rights | Sunil signed in | paste the preview URL | refused | | |
| ☐ | X8 | Tab, other firm | Priya | paste the H5 call's allocation URL | refused | | |
| ☐ | X9 | Protected fields | ask a developer to send `cap_at_undrawn=false` on create | — | call still capped | | |
| ☐ | X10 | Other firm's commitment | ask a developer to exclude Beacon's commitment Z | — | "Excluded investors must be commitments of this fund" | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | New Call › step 3 ① | choose a basis | checkbox default follows the basis (until touched) | | |
| ☐ | J1.2 | step 3 ② | pick an excluded investor | preview reloads within ~0.5 s; rest of the form unchanged | | |
| ☐ | J1.3 | step 3 ③ | tick / untick | line flips between "Total stays …" and "Total drops to … Shortfall …" | | |
| ☐ | J1.4 | step 3 ④ | read the preview | top 50 rows, totals for all, ⓘ tooltips on picker and checkbox | | |
| ☐ | J2.1 | Call page | open Allocation | tab loads lazily, pages of 50 | | |
| ☐ | J2.2 | Remittance page | open an adjusted remittance | card under Remittance Details; fees below "Capital called" | | |

---

## Role Sweep

| ID | Screen / action | Fund admin | Employee (read-only) | Investor | Other-entity user |
|---|---|---|---|---|---|
| R1 | Preview on New Call | ✓ | ✗ | ✗ | ✗ |
| R2 | Create a call with exclusions | ✓ | ✗ | ✗ | ✗ |
| R3 | Allocation tab | ✓ | ✓ (can view the call) | ✗ | ✗ |
| R4 | Remittance card | ✓ | ✓ | ✓ own remittance, names masked | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails | Call notices to A, B, D carry their own amounts; none to excluded investors; dates `Nov 30, 2026` | | |
| ☐ | C2 | Dates on changed screens | Locale format (e.g. `15/11/2026` for en) | | |
| ☐ | C3 | Narrow width | Preview and tab scroll inside their card, no page scroll | | |
| ☐ | C4 | Tenant isolation | X6, X8 | | |
| ☐ | C5 | Regression | Ordinary Percentage of Commitment and ICP calls (E4, E5) and Upload calls behave as before | | |
| ☐ | C6 | Empty states | E17 message | | |
| ☐ | C7 | Looks like CapHive | Tab and card match design.md Screen standards | | |
| ☐ | C8 | Direct link without the role | X7 | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged action added | | |
| ☐ | C10 | Maker can't approve own change | unchanged maker–checker on these calls | | |
| ☐ | C11 | Names with HTML | E22 | | |
| ☐ | C12 | Security events | N/A — none added | | |
| ☐ | C13 | Speed | Preview on a 1,000-commitment fund updates in under ~2 s | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
