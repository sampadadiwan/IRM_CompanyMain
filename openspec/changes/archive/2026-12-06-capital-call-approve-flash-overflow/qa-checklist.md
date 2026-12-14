# Capital Call Approve — No Error Page on Long Warnings — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples.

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
| Environment | Staging (IN) |
| Accounts | Fund admin with the approver role; a fund admin without the approver role |
| Second entity | Any user in a different entity |
| Seed data | Fund "QA Long Warnings". Upload capital calls (Upload / Download › capital calls) with remittances: **Call A** 3 investors; **Call B** 24 investors, 9 with two commitments (33+ remittances); **Call C** 13 investors; **Call D** exactly 10 investors. No documents generated on any of them. |
| Entity wording | Entity admin › Validation Rule Overrides, for "capital_call_notices_not_generated" |
| Background work | None |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Short warning shown in full | Call A, unapproved | 1. Open Call A 2. Actions › Approve 3. Confirm & Save | Dialog names all 3 investors. Call page: "Capital call was successfully approved. Warning: Call notices have not been generated for: …" with all 3 names; call Approved | | |
| ☐ | H2 | Long warnings, approve works | Call B, unapproved | 1. Open Call B 2. Approve 3. Confirm & Save | Call page (no error page); green bar starts "Capital call was successfully approved." and is no longer than ~5 lines, ending "..."; call Approved | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Investor with two commitments named once | Call B | 1. Approve (do not confirm) | Each investor name appears once in the dialog | | |
| ☐ | E2 | More than 10 investors | Call C | 1. Approve (do not confirm) | First 10 names in A–Z order, then "and 3 more" | | |
| ☐ | E3 | Exactly 10 investors | Call D | 1. Approve (do not confirm) | All 10 names; no "more" | | |
| ☐ | E4 | 11 investors | Add one investor to Call D | 1. Approve (do not confirm) | 10 names, then "and 1 more" | | |
| ☐ | E5 | Subscribers warning unchanged | Call C (nobody subscribed) | 1. Approve (do not confirm) | "nobody subscribed" warning still shows max 10 names + "and N more" as before | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | No error page on long warnings | Call B (a fresh copy, unapproved) | 1. Approve 2. Confirm & Save | Never "We're sorry, but something went wrong"; no error email to the support inbox | | |
| ☐ | X2 | Entity wording very long | Override message for "capital_call_notices_not_generated" set to ~5,000 characters; Call A unapproved | 1. Approve 2. Confirm & Save | Call Approved; green bar cut, ending "..." | | |
| ☐ | X3 | Warning turned into a blocker after the dialog opened | Call B unapproved | 1. Open Call B › Approve (dialog shows warnings) 2. In another tab, set the override severity to Blocker 3. Back in tab 1, Confirm & Save | Red bar (cut, ending "..." if long); call stays Unapproved; no error page | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Call page | Actions › Approve | Review Before Approving dialog | | |
| ☐ | J1.2 | Dialog | Read warnings | Max 10 names per warning | | |
| ☐ | J1.3 | Dialog | Confirm & Save | Dialog closes, page reloads | | |
| ☐ | J1.4 | Call page | — | Green bar; status Approved | | |

---

## Role Sweep

| ID | Screen / action | Approver | Fund admin without approver role | Other-entity user |
|---|---|---|---|---|
| R1 | Approve on Call A | ✓ | ✗ (Approve not offered / refused) | ✗ (call not found) |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — Approve sends no email | | |
| ☐ | C2 | Dates | N/A — no dates changed | | |
| ☐ | C3 | Narrow / mobile width | Dialog and green bar readable, no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Other-entity user can't open the call by URL | | |
| ☐ | C5 | Regression | Unapprove, Send Notification, bulk Approve still work as before | | |
| ☐ | C8 | Direct link without the role | A non-approver posting Approve is refused | | |
| ☐ | C11 | Names with HTML | An investor named `<b>Test</b>` shows the tags as text in the dialog and green bar | | |
| ☐ | C10 | Speed | Approve on Call B completes in under ~2 s | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
