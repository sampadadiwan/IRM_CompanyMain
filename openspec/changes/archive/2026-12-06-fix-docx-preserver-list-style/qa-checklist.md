# Doc generation fails on lists that take their levels from a list style — Manual QA Checklist

> **Audience:** Testers running the fix by hand on a deployed build. No code knowledge needed.
> **Companion document:** [Report](report.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the report's Verification table (H/E/X), so a
> failure maps straight to the automated scenario that should have caught it.

**ID legend:** **B** = the original bug, reproduced · **H** = Happy path · **E** = Edge case ·
**X** = Error case · **R** = Regression (from Blast Radius) · **C** = Cross-cutting check ·
**(dev)** = needs a developer or a config change

**The template used throughout:** `Consent (3).docx`, the client's consent document. It has two
numbered sections whose numbering was pasted in from another document: the **conflicts of
interest** list ("In managing the aforesaid conflicted transactions…") and the **lock-in** list
("minimum promoters' contribution…"). Ask the developer for the file.

---

## Contents

- [Test Setup](#test-setup)
- [The Original Bug](#the-original-bug)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [Regression](#regression)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging (IN) |
| Accounts | One fund user with company admin role |
| Seed data | A fund with one commitment whose investor KYC is **verified**; `Consent (3).docx` uploaded on the fund's Documents tab as a template tagged **Commitment Template**, named "Consent" |
| Background work | Generation runs in the background; wait for the "Document generated" toast (under a minute) |
| Developer-assisted rows | E1–E4, X2 (dev): need hand-built Word files, covered by automated scenarios; ask the developer for the green run. X1 (dev): needs the server log. |

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | Generating "Consent" no longer fails | 1. Open the commitment. 2. Actions › Generate › Consent. 3. Wait for the toast. | Toast "Document generated: Consent - <investor> - <folio>". No red toast, no "Document generation completed with 1 errors" email. The document is listed on the commitment's Documents tab. | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | The generated Consent keeps the two numbered sections' layout | B1 passed | 1. Open the generated Consent PDF. 2. Find the conflicts of interest list. 3. Find the lock-in list. 4. Open `Consent (3).docx` in Word side by side. | Each item's number sits to the left of its text, with the text aligned in a column (about 2 cm in for conflicts, about 1.5 cm in for lock-in). No number overlaps its text. | | |
| ☐ | H2 | Generation works across the fund | Two or more commitments with verified KYCs | 1. Fund › Documents › Consent › Generate for all commitments. | One "Document generated" toast per commitment; no error email | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | **(dev)** A list item with no indent of its own, in a pasted list | — | Developer runs `features/documents/docx_formatting_preserver.feature` | E1 scenario green | | |
| ☐ | E2 | **(dev)** Ordinary numbered lists behave as before | — | Same run | E2 scenario green | | |
| ☐ | E3 | **(dev)** The pasted list's shared numbering is left untouched | — | Same run | E3 scenario green | | |
| ☐ | E4 | **(dev)** A list level with no indent at all | — | Same run | E4 scenario green | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | **(dev)** A failed generation is traceable from the log | A template known to fail, e.g. one referencing a missing merge field method | 1. Generate it. 2. Developer searches the staging log for "Error generating". | The red toast and email read the same as before. The log has an ERROR line with the error's type and file/line references below it. | | |
| ☐ | X2 | **(dev)** A pasted list whose numbering style is missing from the file | — | Developer runs the feature | X2 scenario green | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | An ordinary commitment agreement | Upload `Commitment Agreement Template.docx` (from sample uploads) as a Commitment Template; Generate it for the commitment | Generated; numbered clauses look the same as before this build (compare with one generated on the previous build, if available) | | |
| ☐ | R2 | Call notices | Generate a capital call notice for one remittance | Generated; layout as before | | |
| ☐ | R3 | Investor statements (SOA) | Generate an SOA for one commitment | Generated; layout as before | | |
| ☐ | R4 | KYC documents | Generate a KYC template for one KYC | Generated; layout as before | | |
| ☐ | R5 | "Document generated" toast | During B1, stay on the commitment's Documents tab | The new document appears at the top of the list without a refresh | | |
| ☐ | R6 | **(dev)** Template fix agent | Developer runs `features/ai/support_agents/template_fix_agent.feature` | Green | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on any screen the fix touched | N/A: no screen changes | | |
| ☐ | C2 | Dates in any email the fix touched | N/A: email text unchanged | | |
| ☐ | C3 | Narrow / mobile width | N/A: no screen changes | | |
| ☐ | C4 | Tenant isolation | N/A: no new access path; generation runs under the same checks as before | | |
| ☐ | C5 | Screens the fix touched | Commitment page Actions › Generate and the Documents tab work as before (B1, R5) | | |
| ☐ | C6 | Screens the fix touched still look like CapHive | N/A: no screen changes | | |
| ☐ | C7 | Speed | Generating one Consent takes about as long as an ordinary commitment agreement of similar length | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
