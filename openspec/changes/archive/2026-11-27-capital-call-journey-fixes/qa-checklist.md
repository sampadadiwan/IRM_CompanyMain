# Capital Call Journey Fixes — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put
> the defect link in Notes. Row IDs match [business-rules.md](business-rules.md), so a failure maps
> straight to its automated test.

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
| Environment | staging (IN) |
| Accounts | Priya (approver, creates the calls) · Arjun (approver) · Meera (editor, no Approver role) · Vikram (view only) · Lata (investor user of Rohan Capital) — all at Northwind Capital |
| Second entity | Dev at Southbank Partners (approver) |
| Seed data | Growth Fund I, Close 1 with 12 commitments of ₹10,00,000 (incl. Rohan Capital – Folio 12, Asha Holdings – Folio 7). Calls: Drawdown 3 (10%, generated, Full journey, created by Priya); Drawdown 2U (Upload); Drawdown 5 (imported, Light journey). Distribution 2 at its approve step. |
| Settings | Company settings › "Require a second person to approve capital calls and distributions": **on**, unless a row says off |
| Background work | Remittance generation and Recompute run in the background: wait for the "Generating remittances…" / completion notice, then reload. The journey also refreshes on every page reload. |
| Reset between rows | Re-create Drawdown 3 when a row needs a fresh 11 of 12 state (create, then delete Rohan Capital's remittance) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Accept a shortfall | Drawdown 3; Rohan's remittance deleted | 1. Open Drawdown 3 as Meera 2. Click Mark reviewed 3. Type "Rohan Capital not in this call" 4. Save | Step 1 ticked; hover reads "Reviewed by Meera: 11 of 12 remittances created — Rohan Capital not in this call"; next step is current | | |
| ☐ | H2 | Re-review after a late investor | H1 done | 1. Add commitment Kiran Ventures – Folio 13 to Close 1 2. Wait for its remittance 3. Reload Drawdown 3 4. Mark reviewed again with a reason | After step 3: step 1 current "12 of 13 remittances created" with Mark reviewed. After step 4: step 1 ticked | | |
| ☐ | H3 | Missing remittance created later | H1 done | 1. As Arjun: Actions › Generate Remittances › confirm 2. Wait, reload | Step 1 ticked "12 remittances created" (no "Reviewed by") | | |
| ☐ | H4 | Step 1 buttons when missing | Drawdown 3 at 11 of 12 | 1. Open the call 2. Click the panel's Generate Remittances | Panel shows Mark reviewed and Generate Remittances; the confirmation reads "This will create 1 missing remittance" | | |
| ☐ | H5 | Stale step offers Recompute | Drawdown 3 at 12 of 12, step 1 ticked | 1. Edit the call amount, save 2. Open the call 3. Click the panel's Recompute Call, confirm 4. Wait, reload | After step 2: "Remittances were calculated before the call figures changed — recompute" and Recompute Call. After step 4: step 1 ticked | | |
| ☐ | H6 | Step 1 help popup | Any call with a journey | Click the "Create remittances" pill | Says Generate Remittances creates missing remittances and Recompute Call recalculates existing ones; never "Recompute Call creates" | | |
| ☐ | H7 | Generate the missing remittance | Drawdown 3 at 11 of 12 | 1. Actions › Generate Remittances 2. Confirm 3. Wait, reload | Confirmation said "This will create 1 missing remittance"; Rohan's remittance exists (₹1,00,000); the other 11 amounts are unchanged; step 1 ticked | | |
| ☐ | H8 | Several missing | Drawdown 3 with 3 remittances deleted | Actions › Generate Remittances | "This will create 3 missing remittances" | | |
| ☐ | H9 | Approver approves from the panel | Drawdown 3 on "Approve call" | As Arjun click the panel's Approve | The Actions menu's approve confirmation opens | | |
| ☐ | H10 | Same on a distribution | Distribution 2 on its approve step | As Arjun click the panel's Approve | The approve confirmation opens | | |
| ☐ | H11 | Request approval from the panel | Drawdown 3 on "Approve call" | As Meera click the panel's Request approval, confirm | No Approve in the panel; flash "Approval requested from Arjun."; Arjun gets the email and bell alert | | |
| ☐ | H12 | Notification Sent column | Drawdown 3; 4 remittances notified | 1. Remittances tab › column settings 2. Add "Notification Sent" | The column shows Yes on 4 rows and No on 8 | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Deletion keeps the review | H1 done | Delete Asha Holdings' remittance; reload | Step 1 stays ticked "Reviewed by Meera" | | |
| ☐ | E2 | Figures edit ends the review | H1 done | As Priya edit the call to 12%; reload | Step 1 current with ↺, the recompute message and Recompute Call; no Mark reviewed. Rohan's remittance is recreated by the edit, so no "Mark reviewed is available" note | | |
| ☐ | E3 | Still missing after recompute | E2 done | 1. Delete Rohan's remittance again 2. Recompute Call 3. Wait, reload | Step 1 current "11 of 12 remittances created" with Mark reviewed and Generate Remittances | | |
| ☐ | E4 | Nothing created yet | A call whose generation produced 0 remittances | Open it | "0 of 12 remittances created", Generate Remittances, no Mark reviewed | | |
| ☐ | E5 | Upload call | Drawdown 2U | Open it | "No remittances uploaded yet", Upload Remittances, no Mark reviewed | | |
| ☐ | E6 | 250-character reason | Drawdown 3 at 11 of 12 | Paste exactly 250 characters as the reason, Save | Accepted; full reason on hover | | |
| ☐ | E7 | Light journey | Drawdown 5, one remittance deleted | Mark reviewed with a reason | Step 1 ticked; "Collect payments" current | | |
| ☐ | E8 | Call stuck before the release | A call stuck at step 1 since before deploy | Open it | Mark reviewed is offered; reviewing passes step 1 | | |
| ☐ | E9 | Same-second tie | — | Automated only (needs frozen time) | Covered by the Cucumber scenario | N/A | |
| ☐ | E10 | Deletion after a data pass | Drawdown 3 at 12 of 12, ticked, never reviewed | Delete Rohan's remittance; reload | Step 1 current ↺ "11 of 12" with Mark reviewed | | |
| ☐ | E11 | Review survives refreshes | H1 done | Reload the call 3 times over 20 minutes | Step 1 stays ticked; the journey history has no new rows | | |
| ☐ | E24 | Late joiner without a remittance | H1 done | 1. Add a commitment for a new investor in the call's close 2. Delete its remittance on Drawdown 3 3. Reload | Step 1 current "11 of 13" with Mark reviewed | | |
| ☐ | E25 | Edit to a called investor | H1 done | Edit Asha Holdings' commitment (e.g. its notes); reload | Step 1 stays ticked "Reviewed by Meera" | | |
| ☐ | E26 | Figures edit, remittance still missing | E2 done | Delete Rohan's recreated remittance again (before Recompute Call); reload | Step 1 current with ↺, Recompute Call and "Mark reviewed is available after Recompute Call"; no Mark reviewed | | |
| ☐ | E12 | Other stale steps unchanged | Drawdown 3 past Generate notices | Edit the %, Recompute | Generate notices shows its own invalidation message (no button, as before); no review note | | |
| ☐ | E13 | Recompute with errors | E2 state; a remittance that fails to recompute | Recompute Call | Step 1 stays on the recompute message with Recompute Call | | |
| ☐ | E14 | Upload call made stale | Drawdown 2U with 12 uploaded remittances | Edit the call date | Step 1 current with the recompute message and Recompute Call; no "Mark reviewed is available" note | | |
| ☐ | E15 | Distribution steps unchanged | Distribution 2 approved, on "Mark payments completed" | Open it | Same message and Mark Payments Completed button as before this release | | |
| ☐ | E16 | Nothing missing | Drawdown 3 at 12 of 12 | Actions › Generate Remittances, confirm | "No remittances are missing"; still 12 remittances | | |
| ☐ | E17 | Clicked twice | Drawdown 3 at 11 of 12 | Confirm Generate Remittances twice quickly | Rohan's remittance appears once; 12 total | | |
| ☐ | E18 | Excluded investor | A call created with Rohan excluded | Actions › Generate Remittances | "No remittances are missing"; no remittance for Rohan | | |
| ☐ | E19 | Preparer sees greyed Approve | Drawdown 3 on "Approve call" | Open as Priya | Greyed Approve with the same reason as the Actions menu, plus Request approval | | |
| ☐ | E20 | Same on a distribution | Distribution 2 | Open as Priya | Greyed Approve with the reason, plus Request approval | | |
| ☐ | E21 | Non-approver, setting off | Setting off; Drawdown 3 on "Approve call" | Open as Meera; hover the greyed Approve | Tooltip "Needs the Approver role"; no Request approval | | |
| ☐ | E22 | Same on a distribution | Setting off; Distribution 2 | Open as Meera | Greyed Approve, "Needs the Approver role" | | |
| ☐ | E23 | Sort by Notification Sent | H12 done | Click the column header | No rows before Yes rows | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Empty reason | Drawdown 3 at 11 of 12 | Mark reviewed, leave the reason empty, Save | "A reason is required (max 250 characters)."; step 1 still current | | |
| ☐ | X2 | Too long | Drawdown 3 at 11 of 12 | Ask a developer to submit 251 characters | Same message; nothing recorded | | |
| ☐ | X3 | Review 0 of 12 by direct request | A call at 0 of 12 | Ask a developer to post a review for step 1 | "This step is not waiting for a review." | | |
| ☐ | X4 | Markup in the reason | Drawdown 3 at 11 of 12 | Reason `<b>Rohan</b> <script>x</script>`, Save | Hover shows the tags as plain text; no script runs | | |
| ☐ | X5 | Double Save | Drawdown 3 at 11 of 12 | Double-click Save | Step 1 ticked once; a second message "This step is not waiting for a review." may appear | | |
| ☐ | X6 | No Generate on upload calls | Drawdown 2U | Open Actions | No Generate Remittances item | | |
| ☐ | X7 | Upload call direct request | Drawdown 2U | Ask a developer to send the Generate request | Refused; no remittances created | | |
| ☐ | X8 | Generate fails partway | 2 missing, one with folio amount 0 | Generate, wait | One created; the completion notice reports 1 failed; a second Generate creates nothing more | | |
| ☐ | X9 | View-only user | Drawdown 3 on "Approve call" | Open as Vikram | Status line; no approve control | | |
| ☐ | X10 | Greyed Approve inert | E19 state | Priya clicks the greyed Approve | Nothing happens; the call stays unapproved | | |
| ☐ | X11 | Request throttled | H11 done under an hour ago | Meera clicks Request approval again | "Approvers were already asked at …"; Arjun gets no second email | | |
| ☐ | X12 | View-only user reviews | Drawdown 3 at 11 of 12 | Vikram sends a review by direct link (developer helps) | Refused; nothing recorded | | |
| ☐ | X13 | View-only user generates | Drawdown 3 at 11 of 12 | Vikram sends Generate by direct link | Refused; nothing created | | |
| ☐ | X14 | Other firm reviews | Drawdown 3 at 11 of 12 | Dev sends a review by direct link | Refused | | |
| ☐ | X15 | Other firm generates | Drawdown 3 at 11 of 12 | Dev sends Generate by direct link | Refused | | |
| ☐ | X16 | Investor reviews | Drawdown 3 at 11 of 12 | Lata sends a review by direct link | Refused | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Call page › journey | Open Drawdown 3 at 11 of 12 | (1) "Create remittances: 11 of 12 remittances created" | | |
| ☐ | J1.2 | Call page › journey | Click Mark reviewed | (2) the reason field opens in place, with no page reload | | |
| ☐ | J1.3 | Call page › journey | Click Generate Remittances instead | (3) the Actions item's confirmation "This will create 1 missing remittance" | | |
| ☐ | J1.4 | Call page › journey | Type a reason, Save | (4) the panel reloads in place: step 1 ticked, next step current | | |
| ☐ | J2.1 | Call page › journey on "Approve call" | Open as Arjun, Priya, Meera, Vikram in turn | Approve / greyed + Request / Request only / nothing (as the Role sweep) | | |
| ☐ | J2.2 | Same | Priya hovers the greyed Approve | The same reason text as the greyed Approve in the Actions menu | | |
| ☐ | J3.1 | Call page › Actions | Choose Generate Remittances, confirm | Redirect to the call; "Generating remittances" progress line; completion notice; the journey updates without a reload | | |

---

## Role Sweep

✓ = allowed and works · ✗ = correctly blocked · ! = wrong

| ID | Screen / action | Arjun (approver) | Priya (approver, preparer) | Meera (editor) | Vikram (view only) | Lata (investor) | Dev (other firm) |
|---|---|---|---|---|---|---|---|
| R1 | Mark reviewed on step 1 | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R2 | Actions › Generate Remittances | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| R3 | Panel Approve on "Approve call" (setting on) | ✓ Approve | greyed + Request | Request only | none | ✗ | ✗ |
| R4 | Panel Approve on "Approve call" (setting off) | ✓ Approve | ✓ Approve | greyed "Needs the Approver role" | none | ✗ | ✗ |
| R5 | Notification Sent column | ✓ | ✓ | ✓ | ✓ (view) | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | Request approval email/bell to Arjun as today; Generate completion notice to the clicker; no new emails; no investor emails | | |
| ☐ | C2 | Dates on changed screens | "N days here" and history dates unchanged in format | | |
| ☐ | C3 | Narrow / mobile width | The reason field and the two buttons fit; no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Dev can't open Drawdown 3 or its journey, even with a direct URL | | |
| ☐ | C5 | Regression on modified screens | Call page Actions (Approve, Recompute, Generate Documents), the KYC and KPI journey panels, the remittance grid: all as before | | |
| ☐ | C6 | Empty states | A call with no journey shows no panel (as before) | | |
| ☐ | C7 | Looks like the rest of CapHive | The reason form and buttons match the panel's existing buttons; the Actions item matches its neighbours | | |
| ☐ | C8 | Direct link without the role | X12–X16 pass | | |
| ☐ | C9 | Support signed in as a client | Support acting as Priya still can't approve Drawdown 3 (preparer rule unchanged) | | |
| ☐ | C10 | Maker can't approve their own change | Priya (preparer) sees a greyed Approve in both the panel and the Actions menu | | |
| ☐ | C11 | Names with HTML | X4 passes; an investor named `<b>Test</b>` shows as text in the confirmation and panel | | |
| ☐ | C12 | Security events | N/A — no privileged action added | | |
| ☐ | C13 | No full page reloads for small actions | Mark reviewed updates only the panel | | |
| ☐ | C14 | Speed on a large call | A 2,000-remittance call opens in under ~2 s with the panel shown | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
