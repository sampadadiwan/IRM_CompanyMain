# Longer "Docs to append" lists on templates — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys (J).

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
| Accounts | A fund admin who can edit documents; an employee with view-only access to the fund |
| Second entity | A user in another entity |
| Seed data | Template document "Commitment Agreement" in "Alpha Growth Fund I", Template ticked, Docs to append `PAN`; an investor KYC with documents named `PAN` and `Cancelled Cheque` and a capital commitment |
| Long lists | Ready-made text: **310 chars** = 12 names (`PAN, Aadhaar Front, Aadhaar Back, Passport, Address Proof, Cancelled Cheque, Bank Statement, FATCA Declaration, ...`) padded to 310; **2000 chars** and **2001 chars** — use an online character counter to build them |
| Background work | None |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | A list over 255 characters saves and shows in full | Template "Commitment Agreement" | 1. Open the template › Edit 2. Paste the 310-char list into "Template: Docs to append" 3. Save | Template page shows the whole list under "Documents to Append" | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Exactly 2000 characters saves | Template | 1. Edit 2. Paste the 2000-char list 3. Save | Saved; page shows the whole list (count it ends with the last name) | | |
| ☐ | E2 | Blank list allowed | Template with list `PAN` | 1. Edit 2. Clear the box 3. Save | Saved; "Documents to Append" no longer shown | | |
| ☐ | E3 | Box stops at 2000 | Template | 1. Edit 2. Paste the 2001-char list | Box holds only the first 2000 characters | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Over 2000 is refused with a message | Template with list `PAN`; a developer to send the save with 2001 characters (the box won't take it) | 1. Ask a developer to save the template with the 2001-char list (e.g. browser dev tools: remove the box's character limit, paste, Save) | Form shows "Template docs to append is too long (maximum is 2000 characters)"; reopening the template still shows `PAN`; no error page | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Document form | Tick Template | "Template: Docs to append" box appears | | |
| ☐ | J1.2 | Document form | Untick Template | Box hides | | |
| ☐ | J1.3 | Commitment › Generate | Set list to `Cancelled Cheque, PAN`; generate the commitment agreement | Generated PDF ends with the Cancelled Cheque document, then PAN | | |

---

## Role Sweep

| ID | Screen / action | Fund admin | Employee (view-only) | Investor | Other-entity user |
|---|---|---|---|---|---|
| R1 | Edit template's Docs to append | ✓ | ✗ (as today) | ✗ | ✗ |
| R2 | See "Documents to Append" on template page | ✓ | ✓ (as today) | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — none sent | | |
| ☐ | C2 | Dates | N/A — no dates | | |
| ☐ | C3 | Narrow / mobile width | Long list on the template page wraps; no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Other-entity user can't open the template by direct URL (as today) | | |
| ☐ | C5 | Regression | Existing templates' lists unchanged; generating a commitment agreement and a KYC document with an existing short list still appends the docs | | |
| ☐ | C6 | Empty states | N/A — no new list | | |
| ☐ | C7 | Looks like the rest of CapHive | Document form unchanged apart from the box's limit | | |
| ☐ | C8 | Direct save without the limit | Covered by X1: the server refuses, not just the box | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged action | | |
| ☐ | C10 | Maker can't approve own change | N/A — no money | | |
| ☐ | C11 | Names with HTML | List `<b>PAN</b>` shows the tags as text on the template page | | |
| ☐ | C12 | Security events | N/A — none | | |
| ☐ | C13 | Release didn't pause saves | During the deploy, uploading a document still works (ask the deployer) | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
