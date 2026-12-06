# Stop "stale object" failures on commitments — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

> **About timing.** The bug needs two things to happen to the same commitment at nearly the same time.
> The rows below create that overlap by hand (double click, uploading during a run). Where a row cannot
> be timed reliably by hand it says so; the automated test with the same ID is then the authority.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J2.3 = journey 2, step 3) · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | Staging India (dev.altconnects.com), then Staging US |
| Accounts | Tester A and Tester B: company_admin in the test fund manager (two browsers / one incognito) |
| Second entity | Any user of a different fund manager |
| Seed data | Fund "QA AFF I" with two commitments, both with verified KYC: **C1** folio "QA/D2/21", **C2** folio "QA/D1/26". A Commitment Template "PPM" (docx) on the fund. C2 already has an unapproved generated "PPM - … - QA/D1/26". C1 holds 1,000 fund units. Entity settings › eSign provider = Zoho, with the staging Zoho webhook configured |
| Background work | Generation, eSign sending and Zoho notices run on their own within seconds. Fund ratios: Fund › Ratios › Calculate |
| Before the fix (optional) | To confirm the reproduction, run H1 on a build without the fix: it should show "Attempted to touch a stale object" |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Generating the same document twice in a row succeeds both times | C1 has no PPM, or only an unapproved one | 1. Open C1. 2. Actions › Generate PPM › Proceed. 3. Within 10 seconds, do step 2 again. 4. Wait for both runs to finish (about a minute). | Two notifications "1: Generated PPM for <investor> - QA/D2/21" and two "CapitalCommitmentDocGenerator 1 document generated successfully."; **no** "Error generating PPM … Attempted to touch a stale object: CapitalCommitment."; no "completed with 1 errors" email; C1's Documents tab has exactly **one** "PPM - <investor> - QA/D2/21" | | |
| ☐ | H2 | Cancel eSignatures shows success | A PPM on C1 sent for eSignature to two signers (status Requested / In progress) | 1. Open the document. 2. Signatures tab › Cancel eSignatures. 3. Repeat on 3 more freshly sent documents (the overlap with Zoho's notice is not under the tester's control) | Every time: "Document's eSignature(s) was cancelled"; document eSign status Cancelled; every signer Cancelled; no error page; no exception email to support | | |
| ☐ | H3 | Transfer works after other activity on the folio | C1 holds 1,000 units | 1. Open C1 › Transfer Fund Units. 2. In another tab, upload any PDF to C1's Documents tab. 3. Back in the first tab, transfer 100 units to folio QA/D1/26 and submit. | "Units transferred successfully"; C1 shows 900 units and C2 100 more; "Another transfer is in progress for this commitment. Please try again." does **not** appear | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Fund-wide generation while a commitment is being worked on | C1 and C2 as in setup | 1. From the fund, use the fund-level document generation action to generate PPM for all commitments. 2. Immediately, as Tester B, upload a PDF to C2's Documents tab. 3. Wait for the run to finish. | "CapitalCommitmentDocGenerator 2 documents generated successfully."; no error email; C2 has one new "PPM - … - QA/D1/26" (the old unapproved one replaced) | | |
| ☐ | E2 | An approved document is still never replaced | C1 has an **approved** PPM | Actions › Generate PPM › Proceed | Refused as today with "Approved document already exists for  <commitment> with template PPM"; the approved PPM is untouched | | |
| ☐ | E3 | Two saves of the same commitment at the same instant | — | Automated only (needs millisecond timing) — confirm scenario E3 passed in CI | E3 green in the CI run for this build | | |
| ☐ | E4 | Upload while generation is running | C1 | 1. Generate PPM on C1. 2. While it runs, upload a PDF to C1. 3. Wait. | Generation succeeds ("1 document generated successfully."); upload is listed; no error email | | |
| ☐ | E5 | Fund ratios for one commitment while it is being worked on | Fund has ratio inputs | 1. On C1, start the ratio calculation for the commitment. 2. While it runs, upload a PDF to C1. 3. Wait. | Completion notification for the ratios; no error notification | | |
| ☐ | E6 | Investing Entity investor statement while the commitment is being worked on | C1's KYC is verified; the fund has an investor statement template (e.g. "ILPA NAV") | 1. On C1, Actions › Generate Investor Statement. 2. Pick the template, a start and end date, For = "Investing Entity", submit. 3. Immediately upload a PDF to C1. 4. Wait. Repeat 3 times (the overlap is not under the tester's control). | Every time: success notification; the statement is in C1's Investor Statements folder; no "completed with 1 errors" email | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | A recall Zoho refuses still shows an error | A document whose Zoho request was already completed or deleted in Zoho | Signatures tab › Cancel eSignatures | "Error cancelling eSignature(s)"; statuses unchanged (same as before this change) | | |
| ☐ | X2 | A real template problem is still reported | Upload a corrupted "PPM Footer" document to C1 | Actions › Generate PPM › Proceed | Error notification and the "CapitalCommitmentDocGenerator Document generation completed with 1 errors." email naming the footer problem (same as before) | | |
| ☐ | X3 | A transfer bigger than the units left is refused | C1 has 400 units left (after transferring 600) | Transfer 600 units from C1 | The existing "not enough units" validation message; no units move | | |

---

## UI Journeys

From design.md [What users see](design.md#what-users-see).

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Commitment › Actions | Generate PPM › Proceed | "Documentation generation started" | | |
| ☐ | J1.2 | Notifications | Wait for the run | "1: Generated PPM for …" then "… 1 document generated successfully." | | |
| ☐ | J1.3 | Email inbox | — | No error email for this run | | |
| ☐ | J2.1 | Document › Signatures tab | Cancel eSignatures | "Document's eSignature(s) was cancelled" | | |
| ☐ | J2.2 | Same tab after refresh | — | Document and signers show Cancelled; "Send for eSignature" available again | | |
| ☐ | J3.1 | Commitment › Transfer Fund Units | Submit a valid transfer | "Units transferred successfully", lands on the Fund Units tab | | |

---

## Role Sweep

No access rules change. One spot check that nothing was opened up or closed off:

| ID | Screen / action | Company admin | Employee without fund access | Investor | Other-entity user |
|---|---|---|---|---|---|
| R1 | Generate PPM on C1 | ✓ | ✗ | ✗ | ✗ |
| R2 | Cancel eSignatures on C1's PPM | ✓ | ✗ | ✗ | ✗ |
| R3 | Transfer Fund Units from C1 | ✓ | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | Only success notifications for H1, E1, E4, E6; error email still arrives for X2, dated like `Nov 04, 2026` | | |
| ☐ | C2 | Dates on changed screens | N/A — no screen changes | | |
| ☐ | C3 | Narrow / mobile width | N/A — no screen changes | | |
| ☐ | C4 | Tenant isolation | Other-entity user cannot open C1, its documents or its transfer page by direct URL | | |
| ☐ | C5 | Regression on modified screens | Commitment page, Transfer Fund Units, Document › Signatures work as before; commitment totals (committed, called, collected, units) unchanged by H1-E5 except for the units moved in H3 | | |
| ☐ | C6 | Empty states | N/A | | |
| ☐ | C7 | Support inbox after the QA run | No "ActiveRecord::StaleObjectError … CapitalCommitment" exception emails for this environment | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
