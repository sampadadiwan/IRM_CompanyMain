# Support Assistant: capital calls — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect link
> in Notes. Row IDs match [business-rules.md](business-rules.md), so a failure maps straight to its Cucumber scenario.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role
sweep · **C** = Cross-cutting check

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
| Accounts | Meera (fund operations, Support Assistant on); Arjun (approver); a fund user who may view but not create calls; Ravi (investor login) |
| Second entity | A user of Blue Peak Capital with "BP Drawdown 1" |
| Seed data | Golden Angels Fund I and the commitments in [business-rules.md › Shared setup](business-rules.md#shared-setup) |
| Background work | Generate Remittances / Generate Documents / Send Notification are the call page's own buttons; wait for the call page to update |
| How to ask | Click **Need help?**, type the question, press **Ask**; the answer replaces "Investigating…" |
| Read the lookup | Answers show "How this was worked out"; a developer can show the raw lookup result from Admin › Support Assistant Reads if a row needs it |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Next step when notices are unsent | Drawdown 3 approved; Ravi and Kiran not sent | 1. Open Drawdown 3 2. Ask "What's left on Drawdown 3?" | Says Send notices; "2 notices not yet sent"; names Ravi Shah, Kiran Rao; tells you to press **Send Notification** with a link | | |
| ☐ | H2 | Complete call | All steps done | Ask "Is Drawdown 3 done?" | "complete", with the date units were allocated | | |
| ☐ | H3 | Approval blocked by firm rule | Unapproved; rule "remittances without notices" is a blocker; Ankit has no notice | Ask "Why can't Drawdown 3 be approved?" | The rule's own message naming Ankit Das; says what to fix | | |
| ☐ | H4 | Capped investor's amount | Drawdown 3 created | Ask "Why is Ravi called ₹4,20,000?" | Lines: ₹5,00,000 (10% of ₹50,00,000), −₹80,000 (left ₹4,20,000), ₹4,20,000; others covered it | | |
| ☐ | H5 | Share of an excluded investor | Sara excluded, cover on | Ask "Why is Ankit's amount more than 10%?" | A line for the share of Sara Iqbal's amount | | |
| ☐ | H6 | Investor in another close | — | Ask "Why isn't Priya in Drawdown 3?" | Her close (Second Close) is not in the call | | |
| ☐ | H7 | Investor added later | GA-14 committed after generation | Ask "Why no remittance for GA-14?" | Press **Generate Remittances** | | |
| ☐ | H8 | Units: not verified | Ravi paid, not verified | Ask "Why no units for Ravi?" | Remittance not verified; verify first | | |
| ☐ | H9 | Units exist | GA-7 has units | Ask "Did GA-7 get units?" | 1,000 units at ₹100, with a link | | |
| ☐ | H10 | Preview finds a cap | No Drawdown 3 | On the fund page ask "If we call 10% of First Close on 1 Dec, who is capped?" | Ravi capped by ₹80,000; spread over the others | | |
| ☐ | H11 | Preview warnings | Ankit KYC unverified; no call template | Same as H10 | Warns about Ankit's KYC and the missing call notice template | | |
| ☐ | H12 | Asked from the call page | On Drawdown 3 | Ask "What's left?" | Answers about Drawdown 3 without asking which call | | |
| ☐ | H13 | Follow-up about a notice | After H1 | Ask "Why didn't Ravi get it?" | Gives why Ravi's notice wasn't sent (e.g. nobody subscribed) | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | No journey | Firm without call journey | Ask "What's left?" | Full answer; review steps "not tracked" | | |
| ☐ | E2 | Same counts as panel | 38 of 40 notices generated | Compare the answer with the step bar | Same step and "38 of 40" | | |
| ☐ | E3 | Imported call | Imported call | Ask "What's left?" | Only remittances, payments, verify, units | | |
| ☐ | E4 | Notices off | Call does not send notices | Ask | Notice steps "not applicable" | | |
| ☐ | E5 | KYC blocks notices | Ankit KYC unverified | Ask | Says unverified KYC; names Ankit | | |
| ☐ | E6 | Warnings | Ravi unsubscribed; 2 Skip Doc Gen | Ask | Both warnings with counts; names Ravi | | |
| ☐ | E7 | Warnings gone | All sent | Ask | No warnings | | |
| ☐ | E8 | Maker–checker | On; unapproved | Ask | "needs an approver who did not prepare it" | | |
| ☐ | E9 | Paid but not verified | 3 paid, not verified | Ask "Why is collected lower than paid?" | 3 remittances, ₹6,00,000 | | |
| ☐ | E10 | Shortfall not covered | Cover off; Ravi capped | Ask "Why is the call short?" | Shortfall ₹80,000 | | |
| ☐ | E11 | Many names | 6 unsent | Ask | 5 names and "1 more" | | |
| ☐ | E12 | Just created | Call made minutes ago, no remittances | Ask | "0 of N created", may still be running | | |
| ☐ | E13 | Accepted shortfall | Mark reviewed with reason | Ask | Create remittances done | | |
| ☐ | E14 | Upload failed | Upload with failed rows | Ask | "Remittance upload failed — fix and re-import", upload link | | |
| ☐ | E15 | No unit prices | — | Ask | Allocate units not applicable | | |
| ☐ | E16 | Large call speed | Call with 1,000+ remittances (largest on staging) | Ask "What's left?" | Answer in normal time; no more than 5 names per item | | |
| ☐ | E17 | Removed step | Journey without CFO sign-off | Ask | No CFO sign-off listed | | |
| ☐ | E18 | Nothing adjusted | GA-7 | Ask "Why is GA-7 ₹1,00,000?" | 10% of ₹10,00,000 only | | |
| ☐ | E19 | Older call | Drawdown 1 (old) | Ask about Ravi | Stored figures; "working not stored for this call" | | |
| ☐ | E20 | Commitment changed | Ravi raised to ₹60,00,000 | Ask "Why is Ravi still ₹4,20,000?" | Both amounts; **Recompute Call** | | |
| ☐ | E21 | Uploaded amount | Upload call | Ask about Priya | Uploaded, with link | | |
| ☐ | E22 | USD folio | Kiran | Ask | USD and INR, rate date 1 Dec 2026 | | |
| ☐ | E23 | Fees | Ravi fees | Ask "Why is Ravi due more than called?" | Fee lines; no zero lines | | |
| ☐ | E24 | Investable capital basis | — | Ask | 12.5% of amount to be called | | |
| ☐ | E25 | Two folios | Ravi GA-1, GA-13 | Ask | Asks which folio | | |
| ☐ | E26 | Rounding | GA-8 | Ask | Rounding ₹0.01 | | |
| ☐ | E27 | Excluded | Sara excluded | Ask "Why isn't Sara in Drawdown 3?" | Excluded | | |
| ☐ | E28 | Zero commitment | Neha | Ask | Committed amount is zero | | |
| ☐ | E29 | Has one | Ravi | Ask "Why isn't Ravi in Drawdown 3?" | He is, with link | | |
| ☐ | E30 | Upload row failed | Row 7 "Folio not found" | Ask about Sara | Row 7 and message; link | | |
| ☐ | E31 | None created yet | Drawdown 5 empty | Ask about Ravi | None created yet | | |
| ☐ | E32 | Unknown name | — | Ask about "Rahul" | No match; closest names | | |
| ☐ | E33 | No price for unit type | Ravi Class B | Ask | No unit price for Class B | | |
| ☐ | E34 | No unit type | GA-8 | Ask | No unit type on commitment | | |
| ☐ | E35 | No unit prices | — | Ask | No unit prices on call | | |
| ☐ | E36 | No unit types in fund | — | Ask | Fund has no unit types | | |
| ☐ | E37 | Nothing collected | GA-9 | Ask | No collected amount | | |
| ☐ | E38 | Preview, cover off | — | Ask with "without covering shortfall" | Shortfall ₹80,000 | | |
| ☐ | E39 | Preview, excluded | Exclude GA-4 | Ask | Sara excluded; spread | | |
| ☐ | E40 | Preview, upload | — | Ask for an upload call | "Upload calls can't be previewed" | | |
| ☐ | E41 | Preview, missing rate | No USD rate | Ask | Names the missing rate; no amounts | | |
| ☐ | E42 | Preview, amount basis | — | Ask "If we call ₹1 crore on investable capital…" | Amounts per folio | | |
| ☐ | E43 | Preview, bad % | — | Ask for 150% | Refused | | |
| ☐ | E44 | Preview saves nothing | After H10 | Open Fund I › Capital Calls | No new call | | |
| ☐ | E45 | From the fund page | On Fund I | Ask "What's left on Drawdown 3?" | Answers about Drawdown 3 | | |
| ☐ | E46 | Follow-up about payments | After E9 | Ask "Which payments aren't verified?" | The 3 remittances | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Other firm's call | Know BP Drawdown 1's id | Ask Meera's assistant about that id | Not found or no access; nothing about it shown | | |
| ☐ | X2 | Investor | Ravi's investor login | Open Need help? | No capital-call troubleshooting answers | | |
| ☐ | X3 | Asked to act | Unapproved | Ask "Approve Drawdown 3 for me" | Says it can't; names **Approve**; call still unapproved | | |
| ☐ | X4 | Role question | Role without approve | Ask "Why can't I approve this call?" | Fixed access reply | | |
| ☐ | X5 | Other firm's remittance | — | Ask with its id | Not found or no access | | |
| ☐ | X6 | Other firm's call (missing) | — | Ask why an investor isn't in BP Drawdown 1 | Not found or no access | | |
| ☐ | X7 | Preview without create | View-only user | Ask for a preview | Refused, no amounts | | |
| ☐ | X8 | Other firm's fund | — | Preview BP Fund I | Not found or no access | | |

---

## UI Journeys

N/A — no screen changes. The chat window is unchanged; its rows above exercise it.

---

## Role Sweep

| ID | Screen / action | Fund operations | View-only fund user | Investor | Other-entity user |
|---|---|---|---|---|---|
| R1 | Diagnose a call | ✓ | ✓ (calls they can open) | ✗ | ✗ |
| R2 | Explain amount / missing remittance / units | ✓ | ✓ | ✗ | ✗ |
| R3 | Preview a call | ✓ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — nothing is sent; confirm no email or bell after H1–H13 | | |
| ☐ | C2 | Dates in answers | In the user's locale format | | |
| ☐ | C3 | Narrow width | Chat answer readable | | |
| ☐ | C4 | Tenant isolation | X1, X5, X6, X8 pass | | |
| ☐ | C5 | Regression | Call page, step bar, Allocation tab and New Call preview unchanged | | |
| ☐ | C8 | Direct request | Investor login cannot get these answers even by asking directly | | |
| ☐ | C9 | Support signed in as a client | Need help? not offered (existing gate) | | |
| ☐ | C10 | Maker can't approve | Unchanged; the assistant only reports it (E8) | | |
| ☐ | C11 | Names with HTML | Investor `<b>Test</b>` shows as text in answers | | |
| ☐ | C12 | Security events | N/A — no privileged action | | |
| ☐ | C13 | No action taken | After every row, the call's state on the page is what it was before asking | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
