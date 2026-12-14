# Excluded Investors in a Capital Call — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Exclusions and spreading — Phase 1](#1-exclusions-and-spreading--phase-1)
- [2. Cap at undrawn commitment — Phase 1](#2-cap-at-undrawn-commitment--phase-1)
- [3. Breakdown and stored figures — Phase 1](#3-breakdown-and-stored-figures--phase-1)
- [4. Screens — Phase 2](#4-screens--phase-2)
- [5. Journey, notices and later changes — Phase 3](#5-journey-notices-and-later-changes--phase-3)
- [6. Security — Phase 3](#6-security--phase-3)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Exclusions and spreading"]
        G2["2 Cap"]
        G3["3 Breakdown stored"]
    end
    subgraph P2["Phase 2"]
        G4["4 Screens"]
    end
    subgraph P3["Phase 3"]
        G5["5 Journey and later changes"]
        G6["6 Security"]
    end
    G1 --> S1["EX spec"]
    G2 --> S1
    G3 --> S1
    G4 --> S1
    G5 --> S2["JR spec"]
    G5 --> S1
    G6 --> S1
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error case. IDs run across
  the whole file.
- **Spec scenario** column: `EX: <scenario>` = `funds/capital-call-excluded-investors`;
  `JR: <scenario>` = `funds/capital-call-journey`.
- **Feature** column, short names:
  - **F1** `features/fund/capital_call_exclusions.feature` (phase 1; model + job level)
  - **F2** `features/fund/capital_call_exclusions_ui.feature` (phase 2; browser)
  - **F3** `features/fund/capital_call_exclusions_journey.feature` (phase 3)
  - **FS** `features/security/capital_call_exclusions_security.feature` (phase 3)
- Amounts are ₹ crore (cr) unless stated, compared as displayed to 2 decimals of a crore in
  tables; the stored values are exact to the paisa. "10%" calls are Percentage of
  Commitment; "ICP" calls are Investable Capital Percentage.
- "On" / "off" = the call's "Other investors make up any shortfall".
- "Earlier called" = capital called from that commitment in other calls before this one.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Tenant | Acme Capital (entity) | INR, funds enabled |
| Second tenant | Beacon Partners | its own fund "Beacon Fund I" with commitment Z (₹5 cr) |
| Users | Meera (fund admin, create/update on calls), Ravi (approver), Sunil (Acme employee, read-only on the fund), Priya (Beacon admin) | |
| Fund | Acme Growth Fund | INR; closes First Close, Second Close |
| Commitment A | Asha Investments, folio F-001 | ₹40 cr, First Close |
| Commitment B | Bharat Holdings, folio F-002 | ₹30 cr, First Close |
| Commitment C | Chitra Family Trust, folio F-003 | ₹20 cr, Second Close |
| Commitment D | Dev Ventures, folio F-004 | ₹10 cr, Second Close |
| ICP entries | "Investable Capital Percentage", 30 Sep 2026 | A 40, B 30, C 20, D 10 |
| Call dates | every new call | call date 15 Nov 2026, due 30 Nov 2026 |
| Earlier called | default | none (each commitment's room = its commitment) unless a row says otherwise |

---

## 1. Exclusions and spreading — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Excluded, off, 10% | 10% call, closes All, C excluded, off | remittances generated | A 4.00, B 3.00, D 1.00; no remittance for C; shortfall excluded 2.00 | EX: Excluded investor gets no remittance | F1 |
| H2 | Excluded, on, 10% | as H1 but on | generated | A 5.00, B 3.75, D 1.25 (each 12.5% of commitment); total 10.00 | EX: Excluded share spread | F1 |
| H3 | Excluded, on, ICP | ICP call ₹10 cr, All, C excluded, on | generated | A 5.00 (50%), B 3.75 (37.5%), D 1.25 (12.5%); total 10.00 | EX: Excluded share spread | F1 |
| H4 | Excluded, off, ICP | as H3 but off | generated | A 4.00 (40%), B 3.00 (30%), D 1.00 (10%); shortfall excluded 2.00 (C) | EX: Excluded share not spread | F1 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Different close % keep ratio | First Close 10%, Second Close 5%, D excluded, on | generated | bases A 4.00, B 3.00, C 1.00, D 0.50; A 4.25, B 3.1875, C 1.0625 (own % 10.625, 10.625, 5.3125); total 8.50 | EX: Different close percentages keep their ratio | F1 |
| E2 | Rounding residual | "Equal Fund" with P, Q, R, S each ₹10 cr and ICP 25; ICP call ₹1,000.00; S excluded; on | generated | P ₹333.34 (rounding +₹0.01), Q ₹333.33, R ₹333.33; total ₹1,000.00 | EX: Rounding | F1 |
| E3 | One investor left | 10% call, B, C and D excluded, on | generated | A 10.00 (25% of commitment); only one remittance | EX: Excluded share spread | F1 |
| E4 | Ordinary new call unchanged | 10% call, nothing excluded, nobody over room | generated | A 4.00, B 3.00, C 2.00, D 1.00, percentages 10; no breakdown on any remittance | EX: Ordinary new call unchanged | F1 |
| E5 | Close-limited ICP unchanged | ICP ₹10 cr, Second Close only, nothing excluded | generated | C 2.00 (20%), D 1.00 (10%); total 3.00, as today; no breakdown | EX: Ordinary new call unchanged | F1 |
| E6 | Close-limited ICP with exclusion | ICP ₹10 cr, Second Close only, D excluded, on | generated | C 3.00 (30%); target 3.00 | EX: Excluded share spread | F1 |
| E7 | Folio in another currency | D's folio in USD: $1,250,000 (= ₹10 cr at ₹80/$, rate dated 1 Nov 2026); 10% call, C excluded, on | generated | D ₹1.25 cr = folio $156,250; A 5.00, B 3.75 | EX: Excluded share spread | F1 |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Everyone excluded | 10% call, All | A, B, C, D excluded and saved | not saved: "At least one investor must remain in the call" | EX: Everyone excluded refused | F1 |
| X2 | Commitment of another fund | 10% call on Acme Growth Fund | excluded ids include a commitment of "Acme Venture Fund" (same firm) | not saved: "Excluded investors must be commitments of this fund" | EX: Commitment of another fund refused | F1 |
| X3 | Outside the call's closes | call for First Close only | D (Second Close) excluded | not saved: "Excluded investors must be in the closes this call applies to" | EX: Excluded investor outside the call's closes refused | F1 |
| X4 | Upload call | Upload call | C excluded | not saved: "Excluded investors can't be used with Upload calls — the upload decides who pays" | EX: Upload call refused | F1 |

---

## 2. Cap at undrawn commitment — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H5 | Excluded + cap, on | earlier called: A 20.00, B 15.00, D 9.45 (room 0.55); 10% call, C excluded, on | generated | A 5.40, B 4.05, D 0.55; own % 13.5, 13.5, 5.5; total 10.00 | EX: Cap with spread over two passes | F1 |
| H6 | Excluded + cap, off | as H5 but off | generated | A 4.00, B 3.00, D 0.55; called 7.55; shortfall excluded 2.00 (C), capped 0.45 (D) | EX: Cap without spread | F1 |
| H7 | Two passes, on | earlier called: C 17.97 (room 2.03), D 9.45 (room 0.55); ICP ₹10 cr, nothing excluded, on | generated | pass 1: D −0.45; A +0.20, B +0.15, C +0.10; pass 2: C −0.07; A +0.04, B +0.03; A 4.24, B 3.18, C 2.03, D 0.55; total 10.00 | EX: Cap with spread over two passes | F1 |
| H8 | Cap, off | as H7 but off | generated | A 4.00, B 3.00, C 2.00, D 0.55; called 9.55; shortfall capped 0.45 (D) | EX: Cap without spread | F1 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E8 | Exactly at room | earlier called D 8.75 (room 1.25); 10% call, C excluded, on | generated | D 1.25, not capped; A 5.00, B 3.75 | EX: Cap with spread over two passes | F1 |
| E9 | Fully drawn | earlier called D 10.00 (room 0); ICP ₹9 cr, nothing excluded, on | generated | D 0.00 (capped −0.90); A 4.00, B 3.00, C 2.00 | EX: Cap with spread over two passes | F1 |
| E10 | Nobody has room | earlier called A 36.00, B 27.00, D 9.00; 10% call, C excluded, on | generated | A 4.00, B 3.00, D 1.00; shortfall no room 2.00, shown "no investor has undrawn commitment left" | EX: Nobody has room left | F1 |
| E11 | Call from before release | a call created before release (cap flag off), 10% All, earlier called D 9.45 | Recompute Call | D 1.00 as before; no breakdown | EX: Existing call keeps today's amounts | F1 |
| E12 | Recompute does not count itself | the H5 call | Recompute Call twice | amounts stay A 5.40, B 4.05, D 0.55 (D's own remittance is not counted as earlier called) | EX: Cap with spread over two passes | F1 |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | none | Capping never refuses; it caps and reports a shortfall (E10) | — | — | — | — |

---

## 3. Breakdown and stored figures — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Stored lines add up | the H5 call | read B's and D's remittances | B: base 3.00 (10% of 30.00), excluded share +0.75 (C), capped share pass 1 +0.30 (D), capital 4.05. D: base 1.00, excluded share +0.25, cap cut −0.70 (room 0.55), capital 0.55 | EX: Remittance breakdown adds up | F1 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E13 | Call summary | the H6 call | read the call's summary | target 10.00, called 7.55, passes 1, excluded C base 2.00, shortfall excluded 2.00, capped 0.45, no room 0 | EX: Allocation tab | F1 |
| E14 | No ICP entry | ICP ₹10 cr, All, D has no ICP entry, C excluded, on | generated | D 0.00 (base 0, receives no spread); target 9.00 (D's base is 0); A 5.14 (₹5,14,28,571.43), B 3.86 (₹3,85,71,428.57) — C's 2.00 spread 40 : 30; total 9.00 | EX: Excluded share spread | F1 |
| E27 | Commitment with no folio amount (found on dev data) | D's folio commitment is 0 though its fund-currency commitment isn't; ICP ₹10 cr, C excluded, on | generated | D is not a participant and gets no remittance (none can be saved); A 5.14, B 3.86; 2 remittances | EX: Excluded share spread | F1 |
| E28 | Cap at a room with fractions of a paisa (found on dev data) | earlier called D ₹9.449999999925 cr (room ₹0.550000000075 cr); 10% call, C excluded, on | generated | D ₹0.55 cr; D's breakdown lines add up exactly to its capital called | EX: Remittance breakdown adds up | F1 |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | none | Storage has no refusal path | — | — | — | — |

---

## 4. Screens — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Live preview | Meera on New Call › Classic Form, step 3, 10% All | picks "Chitra Family Trust – F-003" | preview: C "Excluded"; checkbox shown unticked; "Total drops to ₹8.00 cr. Shortfall ₹2.00 cr: ₹2.00 cr excluded (Chitra Family Trust)"; the preview frame runs at most 12 queries with 60 commitments | EX: Preview updates | F2 |
| H11 | Allocation tab | the H5 call | Ravi opens the call › Allocation | rows A, B, C (Excluded), D with ① ② ④ ⑤ ⑥ and Own %; totals 10.00 / 0.00 / −0.70 / +0.70 / 10.00; the frame runs at most 8 queries with 60 remittances | EX: Allocation tab | F2 |
| H12 | Remittance card | the H5 call | Meera opens B's remittance | card "How this amount was worked out": "Base: 10% of ₹30.00 cr commitment ₹3.00 cr", "+ Share of excluded investors (Chitra Family Trust) ₹0.75 cr", "+ Share of capped investors (Dev Ventures) ₹0.30 cr", "= Capital called ₹4.05 cr (13.5% of commitment)" | EX: Remittance breakdown adds up | F2 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E15 | Defaults | new call with C excluded | basis ICP; second form: basis 10% | checkbox ticked for ICP; unticked for 10% | EX: Defaults | F2 |
| E16 | Hand choice kept | ICP call, C excluded | untick, switch to 10%, switch back to ICP | still unticked | EX: Hand choice kept | F2 |
| E17 | No shortfall, no checkbox | 10% All, nothing excluded, nobody over room | preview loads | no checkbox; "No shortfall — every investor pays their base share" | EX: Ordinary new call unchanged | F2 |
| E18 | Locked on edit | the H2 call | Meera opens Edit; then a direct PATCH with excluded ids [A] | step 3 summary shows "Excluded investors: Chitra Family Trust – F-003"; after the PATCH the list is still [C] | EX: Exclusions locked on edit | F2 |
| E19 | More than 50 investors | fund with 60 commitments, 10% All, one excluded | preview loads | 50 rows + "Showing 50 of 59 investors — totals cover all" + excluded row; totals equal the sum of all 59 | EX: Preview updates | F2 |
| E20 | Upload hides it | New Call | basis Upload | no Excluded investors field, no preview | EX: Upload call refused | F2 |
| E21 | Ordinary call shows nothing new | the E4 call | open the call and A's remittance | no Allocation tab; no breakdown card | EX: No Allocation tab for an ordinary call | F2 |
| E22 | Name with HTML | commitment named `<b>Evil</b> LLP` excluded | preview and Allocation tab | the name shows as the literal text `<b>Evil</b> LLP` | EX: Preview updates | F2 |
| E23 | Unticked text names both sources | H6 set-up on the form | preview | "Total drops to ₹7.55 cr. Shortfall ₹2.45 cr: ₹2.00 cr excluded (Chitra Family Trust), ₹0.45 cr capped (Dev Ventures)" | EX: Cap without spread | F2 |
| E29 | Exclusions visible on edit (user feedback) | the H2 call | Meera opens Edit (wizard step 1, then step 3) | step 1 says "This call excludes 1 investor (Chitra Family Trust – F-003), also shown read-only in step 3."; step 3 shows "Excluded investors: Chitra Family Trust – F-003" and "Others make up shortfall: Yes" | EX: Exclusions locked on edit | F2 |
| E30 | Exclusions visible on the call page (user feedback) | the H2 call; and the E4 call | open each call | H2: a line above the tabs reads "Excludes 1 investor: Chitra Family Trust – F-003. Other investors make up the shortfall. See the Allocation tab" (the link opens the tab), and the collapsed call card lists "Excluded Investors" and "Others Make Up Shortfall"; E4: none of these | EX: Allocation tab | F2 |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X5 | Everyone excluded on the form | 10% All | Meera picks all four, then Save | preview shows "At least one investor must remain in the call"; Save re-renders the form with the same message | EX: Everyone excluded refused | F2 |

---

## 5. Journey, notices and later changes — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H13 | Journey not waiting for C | the H2 call with the Full journey | journey evaluated | "Create remittances" passes with "3 remittances created" | JR: Excluded investors are not waited for | F3 |
| H14 | Commitment added later | the H2 call; then commitment E (Esha Capital, F-005, ₹20 cr, First Close) is added | commitment remittance job runs | E gets ₹2.40 cr (base 2.00 + 0.40 of C's share); A, B, D unchanged; C still none | EX: Excluded share spread | F3 |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E24 | Recompute after a new commitment | the H14 state | Recompute Call | A 4.80, B 3.60, D 1.20, E 2.40; total 12.00; C still none | EX: Excluded share spread | F3 |
| E25 | No notice or reminder for C | the H2 call approved, notices on | Send Notification, then Capital Call Reminder | A, B, D contacts get the notice and the reminder; C's contacts get neither | EX: Excluded investor gets no remittance | F3 |
| E26 | LP view of the card | the H5 call; B's investor user signs in | opens B's remittance | card shows "+ Share of excluded investors (other investors) ₹0.75 cr" — no other investor's name | EX: Remittance breakdown adds up | F3 |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | none | refusals are in §6 | — | — | — | — |

---

## 6. Security — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | Owner allowed is H10 | — | — | — | — | — |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | none | — | — | — | — | — |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | Preview by another firm | Priya (Beacon) | GET allocation_preview with Acme Growth Fund's id | refused (not authorised); no figures in the response | EX: Preview refused to outsiders | FS |
| X7 | Preview without create rights | Sunil (read-only) | GET allocation_preview for Acme Growth Fund | refused; no figures | EX: Preview refused to outsiders | FS |
| X8 | Allocation tab by another firm | Priya | GET the H5 call's allocation | refused | EX: Preview refused to outsiders | FS |
| X9 | Protected fields not assignable | Meera | POST create with `cap_at_undrawn=false` and `allocation_summary` | call saved with `cap_at_undrawn` true and its own summary | EX: Existing call keeps today's amounts | FS |
| X10 | Other firm's commitment, direct request | Meera | POST create excluding Beacon's commitment Z | not saved: "Excluded investors must be commitments of this fund" | EX: Commitment of another fund refused | FS |

---

## Coverage

```mermaid
flowchart LR
    S["23 spec scenarios<br/>(2 specs)"] --> R["Every scenario named in<br/>≥ 1 Spec scenario cell"]
    R --> F["Every row → 1 Cucumber scenario<br/>with '# ID — path' comment"]
```

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Exclusions and spreading | 4 | 7 | 4 | 15 |
| 2 Cap | 4 | 5 | 0 | 9 |
| 3 Breakdown stored | 1 | 4 | 0 | 5 |
| 4 Screens | 3 | 11 | 1 | 15 |
| 5 Journey and later changes | 2 | 3 | 0 | 5 |
| 6 Security | 0 | 0 | 5 | 5 |
| **Total** | **14** | **30** | **10** | **54** |

Spec scenarios covered: EX — Excluded investor gets no remittance (H1, E25), Commitment of
another fund refused (X2, X10), Outside closes (X3), Everyone excluded (X1, X5), Upload (X4,
E20), Locked on edit (E18), Excluded share spread (H2, H3, …), not spread (H4), Defaults
(E15), Close ratio (E1), Cap two passes (H5, H7, …), Cap without spread (H6, H8, E23),
Nobody has room (E10), Existing call (E11, X9), Ordinary new call (E4, E5, E17), Remittance
breakdown (H9, H12, E26), Allocation tab (H11, E13), No tab ordinary (E21), Rounding (E2),
Preview updates (H10, E19, E22), Hand choice kept (E16), Preview refused (X6–X8). JR —
Excluded investors are not waited for (H13).

- `features/security/capital_call_exclusions_security.feature` gathers every refusal row
  for the preview and tab endpoints and the direct requests.
- An edge case found during apply gets a new row here **and** a scenario, never a scenario alone.
