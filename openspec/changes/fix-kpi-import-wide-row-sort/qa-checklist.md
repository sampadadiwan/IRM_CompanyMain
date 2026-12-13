# KPI import stages nothing when a report carries a large check result — Manual QA Checklist

> **Audience:** Testers running the fix by hand on a deployed build. No code knowledge needed.
> **Companion document:** [Report](report.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the report's Verification table (H/E/X), so a
> failure maps straight to the automated scenario that should have caught it.

**ID legend:** **B** = the original bug, reproduced · **H** = Happy path · **E** = Edge case ·
**X** = Error case · **R** = Regression (from Blast Radius) · **C** = Cross-cutting check ·
**(dev)** = needs a developer or a config change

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
| Environment | Staging IN (dev.altconnects.com), on the release that contains this fix |
| Accounts | A fund admin of a fund with KPI mappings set up for at least one portfolio company ("Company A"); a user of a **different** fund (for C4) |
| Seed data | Company A has at least 3 KPI reports. **(dev)** One of them gets a stored workbook check larger than 256 KB (a developer pads it, as in tasks 1.2) |
| Test workbook | On a Company A report, open Edit → KPIs file → download the template. Fill **two** KPIs for all periods with values that differ from what is approved. Save as "QA-2KPI.xlsx" |
| Background work | The import runs in the background — wait about 30 seconds after saving, then reload |
| Developer-assisted rows | B1 and seed (large check result); E1 (reads the server log); X1–X4 (make one import fail on purpose) |

- **Values staged** = KPI values waiting for the fund's approval. See them in the KPI grid → Actions → "View Including Staged".

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | An upload for a company with a large stored check result stages its values **(dev)** | 1. Developer confirms Company A has a report with a stored check result > 256 KB. 2. Create a new KPI report for Company A. 3. Attach QA-2KPI.xlsx and save. 4. Wait 30 s, reload the report page. 5. Open the KPI grid for Company A → Actions → "View Including Staged" | Report page "Workbook import": "0 errors" and "N values staged" (N = values that differ from approved). The grid shows those N values as unapproved | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Import stages values beside a large stored check result | B1 seed in place | Same as B1 | Every changed value appears as unapproved in "View Including Staged" | | |
| ☐ | H2 | The report page counts what was written | H1 done | Open the report page, "Workbook import" row | "N values staged" equals the number of unapproved values from H1 | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | The import does not ask the database to sort whole reports **(dev)** | H1 done | Developer reads the server log for H1's import | No query on KPI reports with "SELECT … ORDER BY" during the import | | |
| ☐ | E2 | Re-checking the same workbook keeps the import's result | H1 done | 1. Open the report's Edit page (it re-checks the workbook). 2. Click "Re-check". 3. Open the report page | "Workbook import" row unchanged from H2: still "N values staged" | | |
| ☐ | E3 | A new workbook's check replaces the old result | H1 done | 1. On Edit, attach a different workbook (change one value). 2. Wait for the check panel. 3. Open the report page before the import finishes, or after | The row describes the new workbook (new counts), not the old import | | |
| ☐ | E4 | A check without an import is not called staged | A report with a workbook that was checked but not yet imported (open Edit right after attaching, before saving finishes) | Open the report page | "N values checked — not imported yet"; the words "values staged" do not appear | | |
| ☐ | E5 | A value equal to the approved one is not counted | An approved value exists for Revenue, Jun 2026 = 120 | Upload a workbook with Revenue May 2026 = 105 and Jun 2026 = 120; wait; open the report page | "1 value staged" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | A failed sheet is shown, not hidden **(dev)** | Developer makes the next import of Company A fail on its sheet | 1. Upload QA-2KPI.xlsx on a new report. 2. Wait; open the report page | "1 error" badge; "0 values staged"; "Workbook check details" names the sheet and "Out of sort memory"; no new unapproved values; the uploader gets the "Errors in extracting KPIs" email | | |
| ☐ | X2 | Re-checking does not hide the failure **(dev)** | X1 done | 1. Open the report's Edit page (it re-checks). 2. Open the report page | Still "1 error" and "0 values staged" | | |
| ☐ | X3 | The journey reports the failed import **(dev)** | X1 done, on a requested report with a journey | Open the report page, journey panel | "Import workbook" is current with "Import had blocking errors — fix the workbook and upload it again" | | |
| ☐ | X4 | A file checked but never saved does not hide the failure **(dev)** | X1 done | 1. Open the report's Edit page and pick a corrected workbook in the uploader (it is checked). 2. Leave without saving. 3. Open the report page | Still "1 error" and "0 values staged"; the journey still says "Import had blocking errors — fix the workbook and upload it again" | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Values land on existing period reports | Upload a workbook covering periods that already have reports | Values appear on the existing reports; no duplicate report for the same period | | |
| ☐ | R2 | Touching a reviewed period still warns | Upload a workbook that includes a period whose report is closed (reviewed) | Check panel warns that a reviewed period is updated | | |
| ☐ | R3 | The check panel appears right after picking a file | On Edit, pick a workbook with a "#REF!" cell | Panel shows the error before saving; save is refused | | |
| ☐ | R4 | Portco submission still gates and notifies | As a portco (magic link), submit a clean workbook | Report "Imported"; the fund gets "Staged for your review: N values" with the right N | | |
| ☐ | R5 | Journey "Import workbook" passes after a clean import | On a requested report, upload a clean workbook | "Import workbook" step passes with "Workbook imported" | | |
| ☐ | R6 | The full check details still render | Report page → expand "Workbook check details" | Cell table, warnings and KPI list shown as before | | |
| ☐ | R7 | Other report lists still open for Company A | Open Company A's KPI grid and its KPI report list | Pages open; no error page | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on the report page "Workbook import" row | "checked" date in the locale format, as before | | |
| ☐ | C2 | Dates in the "submitted" email (R4) | `Aug 19, 2026` style, whatever the locale | | |
| ☐ | C3 | Narrow / mobile width on the report page | The "Workbook import" row wraps; no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | The other fund's user opening Company A's report URL is refused | | |
| ☐ | C5 | Screens the fix touched (report page, Edit page panel) | Each still does everything it did before | | |
| ☐ | C6 | Screens still look like CapHive | Badges and wording match the rest of the report page | | |
| ☐ | C7 | Speed | Upload of QA-2KPI.xlsx finishes importing in about the same time as before | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
