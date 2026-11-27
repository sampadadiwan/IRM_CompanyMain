# Capital Call Journey Fixes — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Review on Create remittances — Phase 1](#1-review-on-create-remittances--phase-1)
- [2. Step 1 buttons and help — Phase 1](#2-step-1-buttons-and-help--phase-1)
- [3. Generate Remittances — Phase 1](#3-generate-remittances--phase-1)
- [4. Approve step per viewer — Phase 2](#4-approve-step-per-viewer--phase-2)
- [5. Notification Sent column — Phase 2](#5-notification-sent-column--phase-2)
- [6. Security — Phase 1](#6-security--phase-1)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Review"]
        G2["2 Step 1 buttons"]
        G3["3 Generate Remittances"]
        G6["6 Security"]
    end
    subgraph P2["Phase 2"]
        G4["4 Approve step"]
        G5["5 Notification Sent"]
    end
    G1 --> EW["EW evaluated-<br/>workflow-steps"]
    G1 --> CJ["CJ capital-call-<br/>journey"]
    G2 --> EW
    G2 --> CJ
    G3 --> CJ
    G6 --> EW
    G6 --> CJ
    G4 --> CJ
    G4 --> DJ["DJ capital-distribution-<br/>journey"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the whole file.
- **Spec scenario** column: `<short name>: <scenario>`. Short names: **EW** = workflows/evaluated-workflow-steps, **CJ** = funds/capital-call-journey, **DJ** = funds/capital-distribution-journey.
- **Feature** column: the planned Cucumber file. Refusals go in `features/security/`.
- Every scenario carries a comment above it: `# E12 — Edge case: …`.
- Amounts are in ₹, shown as on screen. "Step 1" = "Create remittances".

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Northwind Capital | Second approver required: **on** (unless a row says off) |
| Other firm | Southbank Partners | Its own fund and users |
| Fund | Growth Fund I | Close 1: 12 commitments of ₹10,00,000 each |
| Commitment | Rohan Capital – Folio 12 | One of the 12 |
| Commitment | Asha Holdings – Folio 7 | One of the 12 |
| Late commitment | Kiran Ventures – Folio 13 | Joins Close 1 after the call |
| Call | Drawdown 3 | Generated, 10%, Full journey, 12 remittances, created by Priya |
| Call | Drawdown 4 | Generated, 10%, generation failed: 0 remittances |
| Call | Drawdown 2U | Upload call, no remittances yet |
| Call | Drawdown 5 | Light journey (imported), 12 remittances |
| Distribution | Distribution 2 | On its approve step, created by Priya |
| User | Priya | Employee, update + Approver role; preparer of Drawdown 3 and Distribution 2 |
| User | Arjun | Employee, update + Approver role; not a preparer |
| User | Meera | Employee, update; no Approver role |
| User | Vikram | Employee, view only (no update) |
| User | Dev | Southbank Partners, update + Approver |
| User | Lata | Investor user of Rohan Capital |

- **Names in the feature files.** `capital_call_journey_review.feature` and `capital_call_generate_remittances.feature` act as one
  logged-in company admin and approver ("I"), with 4 investors (investor 1 = Rohan Capital), so "11 of 12" reads "3 of 4" there.
  `journey_approve_step.feature` and the security feature use the maker-checker cast (Nilgiri Capital):
  Ravi = Arjun (approver, not a preparer) · Meera = Priya (approver who prepared) · Anil = Meera (editor, no Approver role) ·
  Vikram = Vikram (view only) · Kiran (Kaveri Partners) = Dev (other firm) · Arun = Lata (investor).

---

## 1. Review on Create remittances — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Accept a shortfall | Drawdown 3, Rohan's remittance deleted; step 1 current "11 of 12 remittances created" | Meera clicks Mark reviewed, reason "Rohan Capital not in this call", Save | Step 1 ✓; hover "Reviewed by Meera: 11 of 12 remittances created — Rohan Capital not in this call"; next step current; history "passed" row names Meera | CJ: Accept a deliberate shortfall; EW: Review a failing step; EW: Reviewed failing system step | features/fund/capital_call_journey_review.feature |
| H2 | Re-review after a lapse | H1 done | Kiran Ventures joins Close 1 and its remittance is created; Meera reviews again | After the join: step 1 current "12 of 13 remittances created" with Mark reviewed. After the review: step 1 ✓; the first review is archived | CJ: New remittance ends the review; EW: Review lapses on changed evidence | features/fund/capital_call_journey_review.feature |
| H3 | Missing remittance created later | H1 done | Arjun confirms Generate Remittances | Step 1 ✓ "12 remittances created" (no "Reviewed by") | CJ: Missing remittances created later | features/fund/capital_call_journey_review.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Deletion keeps the review | H1 done | Asha Holdings' remittance is deleted (10 of 12) | Step 1 stays ✓ "Reviewed by Meera" | CJ: Deleting another remittance keeps the review | features/fund/capital_call_journey_review.feature |
| E2 | Figures edit lapses the review | H1 done | Priya edits Drawdown 3 to 12% | Step 1 current ↺ "Remittances were calculated before the call figures changed — recompute"; Recompute Call button; no Mark reviewed. "Mark reviewed is available after Recompute Call" shows only if a remittance is still missing (the edit recreates Rohan's, so normally it doesn't) | CJ: Figures edit ends the review; EW: Review lapses on invalidation; EW: Waiting for a refresh | features/fund/capital_call_journey_review.feature |
| E3 | Still missing after recompute | E2 done, then Rohan's regenerated remittance deleted again | Priya runs Recompute Call, which finishes | Step 1 current "11 of 12 remittances created" with Mark reviewed and Generate Remittances; the old review doesn't count | EW: Review lapses on invalidation | features/fund/capital_call_journey_review.feature |
| E4 | Nothing created yet | Drawdown 4 (0 of 12) | Meera opens it | "0 of 12 remittances created", Generate Remittances, no Mark reviewed | CJ: Nothing created yet; EW: Review not offered for a non-reviewable failure | features/fund/capital_call_journey_review.feature |
| E5 | Upload call | Drawdown 2U | Meera opens it | "No remittances uploaded yet", Upload Remittances, no Mark reviewed | CJ: Upload call | features/fund/capital_call_journey_review.feature |
| E6 | Reason of exactly 250 characters | Drawdown 3 at 11 of 12 | Meera saves a 250-character reason | Step 1 ✓; the full reason shows on hover | EW: Reason required | features/fund/capital_call_journey_review.feature |
| E7 | Light journey | Drawdown 5, one remittance deleted (11 of 12) | Meera marks reviewed with a reason | Step 1 ✓ "Reviewed by Meera"; Collect payments current | CJ: Accept a deliberate shortfall | features/fund/capital_call_journey_review.feature |
| E8 | Call stuck before the release | Drawdown 3's journey last evaluated before the release (stored result has no `reviewable`), 11 of 12 | Meera opens the call | Step 1 shows Mark reviewed; reviewing passes it | CJ: Accept a deliberate shortfall | features/fund/capital_call_journey_review.feature |
| E9 | Tie on the same second | Drawdown 3 at 11 of 12, time frozen | Meera reviews; Kiran's remittance is created in the same second | Step 1 current "12 of 13" (a tie counts as a change) | EW: Review lapses on changed evidence | features/fund/capital_call_journey_review.feature |
| E10 | Passed by data, then a deletion | Drawdown 3 at 12 of 12, step 1 ✓, no review | Rohan's remittance is deleted | Step 1 current ↺ "11 of 12" with Mark reviewed | CJ: Missing remittances | features/fund/capital_call_journey_review.feature |
| E11 | Tick keeps a valid review | H1 done | The 15-minute evaluation runs twice | Step 1 stays ✓; no new history row | EW: Reviewed failing system step | features/fund/capital_call_journey_review.feature |
| E24 | Late commitment without a remittance | H1 done | Kiran joins the fund and her remittance is never created (11 of 13) | Step 1 current "11 of 13" with Mark reviewed; the old review doesn't count | EW: Review lapses on changed evidence | features/fund/capital_call_journey_review.feature |
| E25 | Edit to a called investor's commitment | H1 done | Asha Holdings' commitment is edited | Step 1 stays ✓ "Reviewed by Meera" (only a missing investor's commitment counts) | EW: Review lapses on changed evidence | features/fund/capital_call_journey_review.feature |
| E26 | Figures edit with a remittance still missing | H1 done | Priya edits Drawdown 3 to 12%; Rohan's recreated remittance is deleted again before Recompute Call | Step 1 current ↺ with the recompute message, Recompute Call and "Mark reviewed is available after Recompute Call"; no Mark reviewed | EW: Waiting for a refresh | features/fund/capital_call_journey_review.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Empty reason | Drawdown 3 at 11 of 12 | Meera saves an empty reason | "A reason is required (max 250 characters)."; step 1 still current; nothing recorded | EW: Reason required | features/fund/capital_call_journey_review.feature |
| X2 | Reason too long | Drawdown 3 at 11 of 12 | Meera submits 251 characters (bypassing `maxlength`) | Same message; nothing recorded | EW: Reason required | features/fund/capital_call_journey_review.feature |
| X3 | Review a non-reviewable failure directly | Drawdown 4 (0 of 12) | Meera POSTs acknowledge for step 1 | "This step is not waiting for a review."; nothing recorded | EW: Review not offered for a non-reviewable failure | features/fund/capital_call_journey_review.feature |
| X4 | Markup in the reason | Drawdown 3 at 11 of 12 | Meera saves `<b>Rohan</b> <script>x</script>` | Step 1 ✓; the hover shows the text literally (escaped); no script runs | EW: Review a failing step | features/fund/capital_call_journey_review.feature |
| X5 | Double submit | Drawdown 3 at 11 of 12 | Meera's Save is sent twice | First passes step 1; second gets "This step is not waiting for a review."; one active review | EW: Review a failing step | features/fund/capital_call_journey_review.feature |
| X17 | Second review before the first one's evaluation | Drawdown 3 at 11 of 12 | Meera's review is recorded; Priya's arrives before Meera's evaluation has run | Priya gets "This step is not waiting for a review."; Meera's review is the only one, none archived | EW: Review a failing step | features/fund/capital_call_journey_review.feature |

---

## 2. Step 1 buttons and help — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H4 | Buttons when remittances are missing | Drawdown 3 at 11 of 12 | Meera clicks the panel's Generate Remittances | The Actions item's confirmation opens: "This will create 1 missing remittance" | CJ: Missing remittances | features/fund/capital_call_journey_review.feature |
| H5 | Stale with nothing missing | Drawdown 3 at 12 of 12, step 1 ✓ | Priya edits the amount; then clicks the panel's Recompute Call; the job finishes | Before: step 1 current with the recompute message and Recompute Call. After: step 1 ✓ | CJ: Waiting for a recompute with nothing missing; EW: Invalidated step offers its refresh | features/fund/capital_call_journey_review.feature |
| H6 | Help popup | Drawdown 3 | Meera opens step 1's popup | It says Generate Remittances creates missing remittances and Recompute Call recalculates existing ones; no "Recompute Call creates" | CJ: Help popup | features/fund/capital_call_journey_review.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E12 | Other stale step unchanged | Drawdown 3 past Generate notices | Priya edits the % and Recompute runs; Generate notices becomes stale | Generate notices shows its invalidation message, with the same (absent) button as before; no review note, no Mark reviewed | EW: Check without a refresh action | features/fund/capital_call_journey_review.feature |
| E13 | Recompute with row errors | E2 state; one remittance fails to recompute | Recompute Call finishes with errors | Step 1 stays stale with Recompute Call (no "recomputed" marker) | EW: Invalidated step offers its refresh | features/fund/capital_call_journey_review.feature |
| E14 | Upload call made stale | Drawdown 2U with 12 uploaded remittances, step 1 ✓ | Priya edits the call date | Step 1 current with the recompute message and Recompute Call; no "Mark reviewed is available" note (upload calls are never reviewable) | EW: Invalidated step offers its refresh | features/fund/capital_call_journey_review.feature |
| E15 | Distribution's other steps unchanged | Distribution 2 approved, on "Mark payments completed" | Arjun opens it | The same message and "Mark Payments Completed" button as before this change | EW: Check without a refresh action | features/fund/journey_approve_step.feature |

### Error cases

None beyond § 1 and § 6: the buttons only click existing controls, whose own refusals apply.

---

## 3. Generate Remittances — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Create the missing remittance | Drawdown 3 at 11 of 12 | Meera chooses Actions › Generate Remittances and confirms | Confirmation said "This will create 1 missing remittance"; Rohan's remittance is created (₹1,00,000); the other 11 amounts are unchanged; step 1 ✓ live | CJ: Create the missing remittance | features/fund/capital_call_generate_remittances.feature |
| H8 | Several missing | Drawdown 3 with 3 remittances deleted | Meera opens the confirmation | "This will create 3 missing remittances" | CJ: Create the missing remittance | features/fund/capital_call_generate_remittances.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E16 | Nothing missing | Drawdown 3 at 12 of 12 | Meera opens and confirms Generate Remittances | "No remittances are missing"; still 12 remittances | CJ: Nothing missing | features/fund/capital_call_generate_remittances.feature |
| E17 | Clicked twice | Drawdown 3 at 11 of 12 | Two Generate requests are queued before either runs | Rohan's remittance exists once; 12 in total | CJ: Clicked twice | features/fund/capital_call_generate_remittances.feature |
| E18 | Excluded investor isn't missing | A call created with Rohan excluded, 11 remittances | Meera opens the confirmation | "No remittances are missing"; confirming creates none for Rohan | CJ: Nothing missing | features/fund/capital_call_generate_remittances.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | No item on upload calls | Drawdown 2U | Meera opens Actions | No Generate Remittances item | CJ: Upload call | features/fund/capital_call_generate_remittances.feature |
| X7 | Upload call direct request | Drawdown 2U | Meera PATCHes generate_remittances | Refused (not authorised); nothing created | CJ: Upload call | features/fund/capital_call_generate_remittances.feature |
| X8 | Job fails partway | Drawdown 3 with 2 missing; one of them can't be saved (folio amount 0) | Meera confirms Generate | One remittance created; the finish notice reports 1 failed; a second Generate creates nothing extra | CJ: Clicked twice | features/fund/capital_call_generate_remittances.feature |

---

## 4. Approve step per viewer — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | Approver may approve (call) | Drawdown 3 on "Approve call" | Arjun opens it and clicks the panel's Approve | The Actions menu's approve confirmation opens | CJ: Approver who may approve | features/fund/journey_approve_step.feature |
| H10 | Approver may approve (distribution) | Distribution 2 on its approve step | Arjun opens it and clicks Approve | The Actions menu's approve confirmation opens | DJ: Approver who may approve | features/fund/journey_approve_step.feature |
| H11 | Request approval from the panel | Drawdown 3 on "Approve call" | Meera clicks the panel's Request approval and confirms | No Approve in the panel; flash "Approval requested from Arjun." | CJ: Non-approver with a second approver required | features/fund/journey_approve_step.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E19 | Preparer (call) | Drawdown 3 on "Approve call" | Priya opens it | Greyed Approve with the Actions menu's reason, and Request approval | CJ: Preparer with a second approver required | features/fund/journey_approve_step.feature |
| E20 | Preparer (distribution) | Distribution 2 on its approve step | Priya opens it | Greyed Approve with the reason, and Request approval | DJ: Preparer with a second approver required | features/fund/journey_approve_step.feature |
| E21 | Non-approver, setting off (call) | Northwind setting off; Drawdown 3 on "Approve call" | Meera opens it | Greyed Approve, tooltip "Needs the Approver role"; no Request approval | CJ: Non-approver without a second approver required | features/fund/journey_approve_step.feature |
| E22 | Non-approver, setting off (distribution) | Northwind setting off; Distribution 2 on its approve step | Meera opens it | Greyed Approve, tooltip "Needs the Approver role" | DJ: Non-approver without a second approver required | features/fund/journey_approve_step.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X9 | Read-only viewer | Drawdown 3 on "Approve call" | Vikram opens it | The status line; no approve control | CJ: Read-only viewer | features/fund/journey_approve_step.feature |
| X10 | Greyed Approve does nothing | E19 state | Priya clicks the greyed Approve | Nothing is submitted; the call stays unapproved | CJ: Preparer with a second approver required | features/fund/journey_approve_step.feature |
| X11 | Request approval throttled | H11 done less than an hour ago | Meera clicks Request approval again | "Approvers were already asked at …"; no second email | CJ: Non-approver with a second approver required | features/fund/journey_approve_step.feature |

---

## 5. Notification Sent column — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H12 | Add the column | Drawdown 3; 4 remittances notified | Meera adds "Notification Sent" from the Remittances tab's column picker | The column shows Yes for 4 rows and No for 8 | — (proposal US-6) | features/fund/capital_remittance_notification_sent_column.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E23 | Sort by the column | H12 done | Meera sorts by Notification Sent | The No rows come before the Yes rows | — (proposal US-6) | features/fund/capital_remittance_notification_sent_column.feature |

### Error cases

None: the column is read-only and offered through the existing allowlist.

---

## 6. Security — Phase 1

### Happy path

None: the allowed paths are covered in §§ 1–4.

### Edge cases

None.

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X12 | View-only user reviews | Drawdown 3 at 11 of 12 | Vikram POSTs acknowledge with a reason | Refused (not authorised); nothing recorded | EW: User without update rights | features/security/capital_call_journey_fixes_security.feature |
| X13 | View-only user generates | Drawdown 3 at 11 of 12 | Vikram PATCHes generate_remittances | Refused; nothing created | CJ: Read-only user | features/security/capital_call_journey_fixes_security.feature |
| X14 | Other firm reviews | Drawdown 3 at 11 of 12 | Dev POSTs acknowledge on its journey | Refused; nothing recorded | EW: User without update rights | features/security/capital_call_journey_fixes_security.feature |
| X15 | Other firm generates | Drawdown 3 at 11 of 12 | Dev PATCHes generate_remittances | Refused; nothing created | CJ: Read-only user | features/security/capital_call_journey_fixes_security.feature |
| X16 | Investor reviews | Drawdown 3 at 11 of 12 | Lata POSTs acknowledge | Refused; nothing recorded | EW: User without update rights | features/security/capital_call_journey_fixes_security.feature |

---

## Coverage

```mermaid
flowchart LR
    S["41 spec scenarios<br/>(3 specs)"] --> R["Every scenario named in<br/>at least 1 Spec scenario cell"]
    R --> F["Every row is 1 Cucumber scenario<br/>with an ID comment"]
```

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Review on Create remittances | 3 | 14 | 6 | 23 |
| 2 Step 1 buttons and help | 3 | 4 | 0 | 7 |
| 3 Generate Remittances | 2 | 3 | 3 | 8 |
| 4 Approve step per viewer | 3 | 4 | 3 | 10 |
| 5 Notification Sent column | 1 | 1 | 0 | 2 |
| 6 Security | 0 | 0 | 5 | 5 |
| **Total** | **12** | **26** | **17** | **55** |

- `features/security/capital_call_journey_fixes_security.feature` gathers the cross-role and cross-firm refusals (X12–X16).
- The MODIFIED requirement's unchanged scenarios (EW: Several system steps pass at once, Skipped step does not block, All steps passed, Human step after system steps) stay covered by the existing `features/core/workflow_evaluated_steps.feature` and `features/fund/capital_call_journey.feature`. They must keep passing.
- An edge case found during apply gets a new row here **and** a scenario, never a scenario alone.
