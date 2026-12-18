# Multi-File KPI Upload — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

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
| Environment | Staging URL |
| Fund admin account | A fund user with KPI access on an entity that has at least one portco with 10+ KPI mappings |
| Portco user account | A portco user (or magic-link URL) for the same portco, with an open KPI report (status: link_sent) |
| Second entity | A fund user on a DIFFERENT entity — used for isolation checks (R3, C5) |
| Seed data | A KPI report for Q1 FY27 (as_of: 2026-06-30, period: Quarter) with upload enabled, linked to a portco with mappings for Revenue, EBITDA, Net Profit, Total Assets, Total Liabilities |
| Test files | 3 Excel files: (1) Income_Statement.xlsx with Revenue + EBITDA + Net Profit for Apr/May/Jun, (2) Balance_Sheet.xlsx with Total Assets + Total Liabilities for Apr/May/Jun, (3) Cash_Flow.xlsx with Cash from Ops for Apr/May/Jun PLUS a duplicate Revenue for Apr (same period+tag as file 1). Also: one intentionally corrupt .xlsx file (rename a .txt to .xlsx) |
| Background work | The import job runs automatically on submit. If it doesn't fire, ask a developer to run `ImportKpiWorkbookJob.perform_now(kpi_report_id, user_id)` in the Rails console |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Upload single file | Report with no files | 1. Open KPI report edit (Step 3) 2. Upload Income_Statement.xlsx | File appears in list with name, size, and a green check after validation. Validation panel shows KPIs found (e.g. "12 KPIs · 0 errors"). No "Add another file" prompt yet — just the file and the button below it | | |
| ☐ | H2 | Upload second file | Report with 1 file (H1 done) | 1. Click "Add another file" 2. Upload Balance_Sheet.xlsx | Second file added below first. Validated independently. Panel shows two expandable sections — one per file with separate KPI counts | | |
| ☐ | H3 | Cross-file dedup warning | Report with 3 files (IS, BS, CF — CF has duplicate Revenue) | 1. Upload Cash_Flow.xlsx as third file 2. Wait for validation to complete | Cross-file summary section appears below per-file results: "Revenue (Apr-26, Actual): found in File 1 and File 3 — File 3 value will be used". Warning is yellow/info, NOT blocking | | |
| ☐ | H4 | Reorder files to change precedence | Report with 3 files, dedup warning showing File 3 wins | 1. Drag File 3 above File 1 (position 1) 2. Observe dedup warning | Dedup warning updates — now says "File 1 value will be used" (File 1 is now last). File list shows new order | | |
| ☐ | H5 | Submit with multiple files | Report with 3 files, all pass validation | 1. Click Submit | All files re-validated (brief loading state). Import starts in background. Success notification: "KPIs imported for [as_of]" or similar. KPIs visible in the KPI data grid | | |
| ☐ | H6 | Import dedup overwrites | File 1 has Revenue=12.5Cr, File 3 has Revenue=13.1Cr for Apr Actual | 1. Submit report (H5) 2. Open KPI data grid for the portco | Revenue for Apr Actual shows the value from the LAST file in list order (File 3's value: 13.1Cr), not File 1's | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Single file backward compat | Existing report with 1 file (uploaded before this feature) | 1. Open the existing report's edit page (Step 3) | File shown in list. Validation panel shows single-file format. No "Cross-file summary" section. Everything looks the same as before | | |
| ☐ | E2 | Max 10 files enforced | Report with 10 files already attached | 1. Try to upload an 11th file | "Add another file" button is hidden or disabled. If you try to upload directly, server rejects with "Maximum 10 files per report" | | |
| ☐ | E3 | Remove middle file, positions renumber | Report with 3 files at positions 1, 2, 3 | 1. Click remove (✕) on File 2 2. Confirm removal if prompted | File 2 disappears. Files 1 and 3 (now renumbered as 1 and 2) retain their validation results. Cross-file summary updates without File 2's data | | |
| ☐ | E4 | Different tags are not duplicates | File 1 has Revenue (Actual), File 2 has Revenue (Budget) | 1. Upload both files 2. Check cross-file summary | No dedup warning — different tags (Actual vs Budget) are separate KPIs | | |
| ☐ | E5 | Different periods are not duplicates | File 1 has Revenue (Apr), File 2 has Revenue (May) | 1. Upload both files 2. Check cross-file summary | No dedup warning — different periods are separate entries | | |
| ☐ | E6 | All files have same KPI | 3 files all have Revenue (Apr, Actual) | 1. Upload all 3 files 2. Check cross-file summary | Dedup warning names all 3 files. The last file's value will be used | | |
| ☐ | E7 | Remove last remaining file | Report with 1 file | 1. Click remove (✕) on the only file | File list clears. Original single-file upload prompt reappears. Validation panel clears | | |
| ☐ | E8 | Draft save preserves files and order | Report with 3 files in custom order | 1. Save as draft 2. Close the page 3. Reopen the report | All 3 files shown in the saved order with their previous validation results | | |
| ☐ | E9 | Fund admin uploads on behalf | Fund admin editing a portco's KPI report | 1. Navigate to the portco's KPI report as fund admin 2. Upload 2 files | Same multi-file widget. Files validated and importable. No permission errors | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | One file has errors, others clean | 3 files uploaded; File 2 has an Excel error (#REF!) | 1. Upload all 3 files 2. Wait for validation | File 2 shows red badge. Files 1 and 3 show green checks. Submit button disabled with "1 file has errors — fix or remove it to submit" | | |
| ☐ | X2 | Corrupt file handled per-file | Upload a corrupt .xlsx (renamed .txt) alongside a valid file | 1. Upload valid file (green check) 2. Upload corrupt file | Corrupt file shows red badge: "Could not read workbook" or similar. Valid file's result is unchanged. Submit blocked | | |
| ☐ | X3 | Import crash after partial import | Simulate: File 2 causes unexpected error during import (developer-assisted) | 1. Submit report with 3 files 2. Developer injects error in File 2 processing | File 1's KPIs are saved. Report is reopened for portco. Error notification sent to user. Fund sees partial import warning | | |
| ☐ | X4 | Unauthorized file upload refused | User from a different entity | 1. Copy the add_kpi_file URL from your entity's report 2. Log in as a user from a DIFFERENT entity 3. Try to POST to that URL | 403 Forbidden or redirect to unauthorized page. No file is attached to the other entity's report | | |

---

## UI Journeys

### Journey 1 — Portco uploads 3 files and submits

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | KPI report Step 3 (empty) | Open the report via magic link, navigate to Step 3 | Upload area with "Drop file here or click to browse" prompt. No file list visible | | |
| ☐ | J1.2 | Step 3 after first upload | Upload Income_Statement.xlsx | File appears in list: drag handle (≡), filename, size, green check (after validation). "Add another file" link appears below | | |
| ☐ | J1.3 | Step 3 after second upload | Click "Add another file", upload Balance_Sheet.xlsx | Second file row added below first. Per-file validation panel shows accordion with two sections | | |
| ☐ | J1.4 | Step 3 after third upload | Upload Cash_Flow.xlsx | Third file added. Cross-file summary section appears: total KPI count, dedup warnings if any | | |
| ☐ | J1.5 | Step 3 — expand file verdict | Click on a file's accordion header in the validation panel | Card expands showing: KPIs found, errors, warnings, cell-level detail table. Other cards collapse | | |
| ☐ | J1.6 | Step 3 — XLSX preview | With a file's card expanded, check the XLSX preview area | Shows the currently-expanded file's sheet tabs (not all files at once) | | |
| ☐ | J1.7 | Step 3 — submit | Click Submit | Brief loading state. All files re-validated. Import runs in background. Success notification appears | | |

### Journey 2 — Portco fixes an error

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J2.1 | Step 3 — error state | Upload a file with errors (e.g. corrupt file) | File shows red badge. Submit button disabled | | |
| ☐ | J2.2 | Step 3 — remove bad file | Click ✕ on the bad file | File removed. Remaining files keep their verdicts. Submit button re-enabled (if remaining files are clean) | | |
| ☐ | J2.3 | Step 3 — re-upload fixed file | Upload a corrected version of the removed file | New file added, validated, shows green check. Submit enabled | | |

---

## Role Sweep

| ID | Screen / action | Fund admin | Portco user (magic link) | Employee (view-only) | Other-entity fund admin |
|---|---|---|---|---|---|
| R1 | Open Step 3 (file list) | ✓ sees file list and upload widget | ✓ sees file list and upload widget | ✓ can view but cannot upload (widget disabled or hidden) | ✗ cannot access the report at all |
| R2 | Upload a file | ✓ file attached, validated | ✓ file attached, validated | ✗ action refused | ✗ action refused |
| R3 | Remove a file | ✓ file removed | ✓ file removed | ✗ action refused | ✗ action refused |
| R4 | Reorder files | ✓ positions updated | ✓ positions updated | ✗ no drag handles | ✗ action refused |
| R5 | Submit | ✓ import starts | ✓ import starts | ✗ submit button hidden | ✗ action refused |

---

## Cross-cutting Checks

| ☐ | ID | Category | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | C1 | Email | Import errors email | 1. Upload a file with warnings 2. Submit 3. Check email for the uploading user | Email received with per-file error/warning details. Format matches existing KPI import emails | | |
| ☐ | C2 | Email | Fund submission notification | 1. Submit as portco user 2. Check email for fund admin | "KPIs submitted for [portco] [period]" notification received. Same format as single-file submissions | | |
| ☐ | C3 | Responsive | Mobile width | 1. Open Step 3 on a narrow screen (375px width) or mobile device | File list is usable: filenames truncate, drag handles work, remove buttons accessible. Accordion cards stack vertically | | |
| ☐ | C4 | Dates | Locale format | 1. Check dates in the validation panel (period columns) | Dates display in the user's locale format (consistent with the rest of the app) | | |
| ☐ | C5 | Tenant isolation | Second entity's user cannot see files | 1. As Entity B's fund admin, try to access Entity A's KPI report edit page | Redirected or 403. Cannot see, add, or remove Entity A's KPI files | | |
| ☐ | C6 | Regression — single file | Existing single-file upload still works | 1. Create a new KPI report 2. Upload exactly one file 3. Validate and submit | Experience is identical to before: no multi-file UI elements visible until "Add another file" is used. Validation and import work normally | | |
| ☐ | C7 | Regression — validation panel | Existing validation panel format for single file | 1. Upload one file, check validation panel | Panel looks the same as before — not the accordion format. Single-file reports use the original panel layout | | |
| ☐ | C8 | Regression — XLSX preview | XLSX preview for single file | 1. Upload one file, check XLSX preview | Shows the file's sheet tabs, same as before. No "which file" selector needed | | |
| ☐ | C9 | Security — direct URL | Direct POST to add_kpi_file without auth | 1. Copy the add_kpi_file URL 2. Try to POST using curl without auth cookie | Redirected to login or 401. No file created | | |
| ☐ | C10 | Security — XSS in filename | Upload a file named `<script>alert(1)</script>.xlsx` | 1. Upload the file 2. Check the file list | Filename shown as text, not executed. The script tag is visible as literal text, no alert box | | |
| ☐ | C11 | Re-check all | Re-check all files at once | 1. With 3 files uploaded, click "Re-check all" | All 3 files re-validated. Panel refreshes with updated results. Brief loading state visible | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
