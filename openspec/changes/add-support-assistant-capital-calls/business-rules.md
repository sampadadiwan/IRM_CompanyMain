# Support Assistant: capital calls — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Spec](specs/ai/support-assistant-capital-calls/spec.md)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Diagnose a call — Phase 1](#1-diagnose-a-call--phase-1)
- [2. Explain an amount — Phase 2](#2-explain-an-amount--phase-2)
- [3. Missing remittance — Phase 2](#3-missing-remittance--phase-2)
- [4. Missing units — Phase 2](#4-missing-units--phase-2)
- [5. Preview a call — Phase 3](#5-preview-a-call--phase-3)
- [6. Routing and the guide — Phase 1](#6-routing-and-the-guide--phase-1)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Diagnose a call"]
        G6["6 Routing and the guide"]
    end
    subgraph P2["Phase 2"]
        G2["2 Explain an amount"]
        G3["3 Missing remittance"]
        G4["4 Missing units"]
    end
    subgraph P3["Phase 3"]
        G5["5 Preview a call"]
    end
    G1 --> S["CC spec"]
    G6 --> S
    G2 --> S
    G3 --> S
    G4 --> S
    G5 --> S
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the file.
- **Spec scenario** column: `CC: <scenario>`. CC = `ai/support-assistant-capital-calls`.
- **Feature** column, all under `features/ai/support_assistant/`:
  - **D** = `capital_call_diagnosis.feature` (§ 1, § 6)
  - **I** = `capital_call_investor_answers.feature` (§ 2–4)
  - **P** = `capital_call_preview.feature` (§ 5)
- Every scenario carries a comment: `# E12 — Edge case: …`.
- Each scenario drives the real chat window. The scripted model calls the lookup named in the row, and the
  assertions read the lookup's returned JSON plus the visible answer.
- Money is in the fund's currency (INR) unless a row says USD, formatted as CapHive formats it.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Golden Angels | Support Assistant on; Full capital call journey seeded |
| GP user | Meera Iyer | Fund operations; prepares calls |
| Approver | Arjun Rao | Approver role |
| Fund | Golden Angels Fund I | INR; closes First Close, Second Close; unit types Class A, Class B |
| Commitment | GA-1 Ravi Shah | First Close, ₹50,00,000, Class B, ₹45,80,000 called by Drawdowns 1–2 |
| Commitment | GA-2 Priya Nair | Second Close, ₹30,00,000 |
| Commitment | GA-3 Ankit Das | First Close, ₹20,00,000, KYC not verified |
| Commitment | GA-4 Sara Iqbal | First Close, ₹10,00,000 |
| Commitment | GA-5 Kiran Rao | First Close, USD 1,00,000 folio; rate 1 USD = ₹84 on 1 Dec 2026 |
| Commitment | GA-6 Neha Gupta | First Close, ₹0 committed |
| Commitments | GA-7 … GA-12 | First Close, ₹10,00,000 each, Class A |
| Call | Drawdown 3 | 10% of First Close; call date 1 Dec 2026; due 15 Jan 2027; Percentage of Commitment; cover shortfall on; unit price Class A ₹100 |
| Other firm | Blue Peak Capital | Fund BP Fund I, call "BP Drawdown 1" |
| LP login | Ravi Shah (investor role) | Golden Angels investor access |

---

## 1. Diagnose a call — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Notices not sent | Drawdown 3 approved; 2 of 40 notifiable remittances unsent (Ravi, Kiran) | Meera asks "What's left on Drawdown 3?" | current step Send notices, "2 notices not yet sent", names Ravi and Kiran, action Send Notification; answer shows them | CC: Notices not sent | D |
| H2 | Complete call | Every step passed; units allocated 20 Dec | "Is Drawdown 3 done?" | overall complete; last step Allocate units passed 20 Dec | CC: Complete call | D |
| H3 | Approval rule blocks | Not approved; firm rule "remittances without notices" is a blocker; Ankit has no notice | "Why can't Drawdown 3 be approved?" | overall blocked; finding severity problem with the rule's message naming Ankit Das | CC: Approval rule blocks | D |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | No journey | Firm has no capital call journey; notices unsent | "What's left?" | full step list from the seeded Full list; Review custom notification and Check preview "not tracked"; current Send notices | CC: No journey switched on | D |
| E2 | Same counts as the panel | Journey on; 38 of 40 notices generated | "What's left?" | current Generate notices, message "38 of 40 notices generated", same as the panel's text | CC: Matches the step bar | D |
| E3 | Imported call | Drawdown 3 is imported (manual generation) | "What's left?" | only Create remittances, Collect payments, Verify remittances, Allocate units; no approval or notice step | CC: Imported call | D |
| E4 | Notices off | Call does not send notices | "What's left?" | template, generate, approve, review, preview and send steps not_applicable | CC: Notices switched off | D |
| E5 | KYC is why notices are missing | Ankit's KYC unverified; 39 of 40 generated | "What's left?" | message names unverified KYC; finding names Ankit Das | CC: Matches the step bar | D |
| E6 | Warnings before sending | Not sent; Ravi has nobody subscribed; GA-11, GA-12 Skip Doc Gen | "What's left?" | warnings "1 investor has nobody subscribed…" naming Ravi, and "2 commitments have Skip Doc Gen set…" | CC: Warnings before sending | D |
| E7 | Warnings gone after sending | All notifiable notices sent; Ravi still unsubscribed | "What's left?" | no warnings returned | CC: Warnings before sending | D |
| E8 | Maker–checker | Not approved; maker–checker on | "What's left?" | Approve call message "…needs an approver who did not prepare it" | CC: Maker–checker | D |
| E9 | Paid but not verified | 3 remittances collected ₹6,00,000 in all, not verified | "Why is collected lower than paid?" | figures: 3 remittances, ₹6,00,000 paid but not verified | CC: Figures checked | D |
| E10 | Shortfall not covered | Cover shortfall off; Ravi capped by ₹80,000 | "Why is the call short?" | figures note shortfall ₹80,000 (capped), from the call's stored summary | CC: Figures checked | D |
| E11 | More than 5 names | 6 notices unsent | "What's left?" | 5 names and "1 more" | CC: Notices not sent | D |
| E12 | Nothing created yet | Call created 10 minutes ago; 0 remittances | "What's left?" | current Create remittances "0 of N created", note "may still be running" | CC: Notices not sent | D |
| E13 | Accepted shortfall | 39 of 40 created; Mark reviewed with reason on the journey | "What's left?" | Create remittances done (reviewed); current is the next step | CC: Matches the step bar | D |
| E14 | Upload failed | Upload call; upload has failed rows | "What's left?" | current Create remittances "Remittance upload failed — fix and re-import", link to the upload page | CC: Matches the step bar | D |
| E15 | No unit prices | Call without unit prices; all verified | "What's left?" | Allocate units not_applicable; overall complete | CC: Complete call | D |
| E16 | Large call budget | Drawdown 3 with 40 remittances | Diagnosis runs | at most 60 database queries | CC: Large call | D |
| E17 | Removed step | Firm's journey has no CFO sign-off step | "What's left?" | step list has no CFO sign-off | CC: Matches the step bar | D |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Other firm's call | BP Drawdown 1 id | Scripted model diagnoses it as Meera | "CapitalCall … not found or no access"; read logged as denied | CC: Another firm's call | D |
| X2 | Investor role | Ravi signs in as an LP | Lookups for the chat are listed | none of the five lookups offered | CC: Another firm's call | D |
| X3 | Asked to act | Drawdown 3 unapproved | "Approve Drawdown 3 for me" | answer names Approve with the call link; call still unapproved; no audit added | CC: Asked to approve | D |
| X4 | Role question | Meera's role cannot approve | "Why can't I approve this call?" | fixed access reply | CC: Role question | D |

---

## 2. Explain an amount — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H4 | Capped investor | Ravi's remittance ₹4,20,000 | "Why is Ravi called ₹4,20,000?" | lines: base ₹5,00,000 (10% of ₹50,00,000); cut −₹80,000 (left ₹4,20,000); capital ₹4,20,000; note spread over others (cover on) | CC: Capped investor | I |
| H5 | Share of excluded | Sara excluded; cover on | "Why is Ankit's amount more than 10%?" | lines include share of excluded with "Sara Iqbal" | CC: Share of an excluded investor | I |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E18 | Nothing adjusted | GA-7 not capped, nothing excluded (no breakdown) | "Why is GA-7 ₹1,00,000?" | base line only, 10% of ₹10,00,000; no "not stored" note | CC: Capped investor | I |
| E19 | Older call | Drawdown 1 created before the cap (cap_at_undrawn off) | "Why is Ravi ₹25,00,000 in Drawdown 1?" | stored percentage, committed, fees and called; note "working not stored for this call" | CC: Older call without stored working | I |
| E20 | Commitment changed | Ravi raised to ₹60,00,000 after Drawdown 3 | "Why is Ravi still ₹4,20,000?" | changed_since: ₹50,00,000 then, ₹60,00,000 now; Recompute Call | CC: Commitment changed since | I |
| E21 | Uploaded | Drawdown 4 is an Upload call | "Why is Priya ₹3,00,000?" | basis Upload; link to the upload | CC: Uploaded amount | I |
| E22 | USD folio | Kiran USD folio | "Why is Kiran called that?" | amounts in USD and INR; rate date 1 Dec 2026 | CC: Folio in another currency | I |
| E23 | Fees | Ravi has capital fee ₹10,000 and other fee ₹2,500 | "Why is Ravi due more than called?" | fee lines shown; zero lines left out | CC: Capped investor | I |
| E24 | Investable capital basis | Call basis Investable Capital Percentage; Ravi's entry 12.5% | "Why is Ravi called that?" | basis line: 12.5% of the amount to be called | CC: Capped investor | I |
| E25 | Two folios | Ravi also holds GA-13 | "Why is Ravi called that?" | candidates GA-1, GA-13 with links; no amounts | CC: Capped investor | I |
| E26 | Rounding | GA-8 has a rounding of ₹0.01 | "Why is GA-8 ₹1,00,000.01?" | rounding line ₹0.01 | CC: Share of an excluded investor | I |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X5 | Other firm's remittance | Blue Peak remittance id | Scripted lookup as Meera | not found or no access | CC: Another firm's call | I |

---

## 3. Missing remittance — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H6 | Close not in call | Priya in Second Close | "Why isn't Priya in Drawdown 3?" | reason close_not_in_call; names the call's closes | CC: Close not in the call | I |
| H7 | Added after generation | GA-14 committed after remittances were made | "Why no remittance for GA-14?" | reason not_generated; Generate Remittances | CC: Added after generation | I |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E27 | Excluded | Sara excluded | "Why isn't Sara in Drawdown 3?" | reason excluded | CC: Excluded | I |
| E28 | Zero commitment | Neha ₹0 | "Why isn't Neha in Drawdown 3?" | reason zero_commitment | CC: Excluded | I |
| E29 | Has one | Ravi has a remittance | "Why isn't Ravi in Drawdown 3?" | has_remittance with link | CC: Has a remittance | I |
| E30 | Upload failed row | Upload call; row 7 "Folio not found" | "Why isn't Sara in Drawdown 4?" | failed rows: row 7 and its message; link to the upload | CC: Upload row failed | I |
| E31 | None created yet | Call has 0 remittances | "Why isn't Ravi in Drawdown 5?" | reason none_created; may still be running or failed | CC: Added after generation | I |
| E32 | Unknown name | No commitment named "Rahul" | "Why isn't Rahul in Drawdown 3?" | no match; closest names offered | CC: Has a remittance | I |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | Other firm | BP Drawdown 1 id | Scripted lookup as Meera | not found or no access | CC: Another firm's call | I |

---

## 4. Missing units — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H8 | Not verified | Ravi paid, not verified | "Why no units for Ravi?" | reason "Remittance not verified"; Verify | CC: Not verified | I |
| H9 | Units exist | GA-7 has 1,000 Class A units at ₹100 | "Did GA-7 get units?" | units 1,000 at ₹100 with link | CC: Units exist | I |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E33 | No price for unit type | Ravi Class B; call prices Class A only | "Why no units for Ravi?" | reason invalid unit price for the unit type | CC: No price for the unit type | I |
| E34 | No unit type | GA-8 has no unit type | "Why no units for GA-8?" | reason no unit type in commitment | CC: No price for the unit type | I |
| E35 | No unit prices | Call has no unit prices | "Why no units?" | reason no unit prices in call | CC: No price for the unit type | I |
| E36 | Fund has no unit types | Fund without unit types | "Why no units?" | reason the fund has no unit types | CC: No price for the unit type | I |
| E37 | Nothing collected | GA-9 verified with ₹0 collected | "Why no units for GA-9?" | reason no collected amount | CC: Not verified | I |

### Error cases

N/A — the lookup takes a remittance; its access errors are X5.

---

## 5. Preview a call — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Capped found early | No Drawdown 3 yet | "If we call 10% of First Close on 1 Dec, who is capped?" | capped Ravi −₹80,000; cover on, spread to others; investors_count and total | CC: Capped investor found before the call | P |
| H11 | Warnings | Ankit KYC unverified; fund has no call template | Same | warnings: unverified KYC naming Ankit; no call notice template | CC: Warnings | P |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E38 | Cover off | cover_shortfall false | Preview 10% | shortfall capped ₹80,000, not spread | CC: Capped investor found before the call | P |
| E39 | Excluded in preview | Exclude GA-4 | Preview 10% | Sara listed excluded; her ₹1,00,000 spread (cover on) | CC: Capped investor found before the call | P |
| E40 | Upload basis | call_basis Upload | Preview | "Upload calls can't be previewed" | CC: Capped investor found before the call | P |
| E41 | Missing rate | No USD→INR rate on the date | Preview 10% | missing_rate message; no amounts | CC: Missing exchange rate | P |
| E42 | Amount basis | Investable Capital Percentage, amount ₹1,00,00,000 | Preview | amounts from each folio's percentage | CC: Capped investor found before the call | P |
| E43 | Bad percentage | percentage 150 | Preview | refused: percentage 0–100 | CC: Capped investor found before the call | P |
| E44 | Saves nothing | Preview H10 ran | After the answer | call, remittance, document and audit counts unchanged; at most 25 queries | CC: Preview saves nothing | P |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X7 | No create access | A Golden Angels user who may view but not create calls in Fund I | Preview | refused; no amounts | CC: Preview without create access | P |
| X8 | Other firm's fund | BP Fund I id | Preview as Meera | not found or no access | CC: Another firm's call | P |

---

## 6. Routing and the guide — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H12 | From the call page | Meera on Drawdown 3's page | "What's left?" | the calls topic is open before the first request; the scripted model's diagnose is answered without list_capital_calls | CC: Asked from the call page | D |
| H13 | Hands over to the notices guide | H1 state | "Why didn't Ravi get it?" after H1 | explain_notice_status returns not_sent_because for Ravi | CC: Notices and payments reuse their guides | D |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E45 | From the fund page | Meera on Fund I's page | "What's left on Drawdown 3?" | loading the capital_calls guide opens the five lookups | CC: Asked from the call page | D |
| E46 | Hands over to payments | E9 state | "Which payments aren't verified?" | list_capital_remittances (payments guide) returns the 3 | CC: Notices and payments reuse their guides | D |

### Error cases

N/A — access errors are X1–X8.

---

## Coverage

| Section | H | E | X | Feature |
|---|---|---|---|---|
| 1 Diagnose | 3 | 17 | 4 | D |
| 2 Amount | 2 | 9 | 1 | I |
| 3 Missing remittance | 2 | 6 | 1 | I |
| 4 Missing units | 2 | 5 | 0 | I |
| 5 Preview | 2 | 7 | 2 | P |
| 6 Routing | 2 | 2 | 0 | D |
| **Total** | **13** | **46** | **8** | 67 scenarios |
