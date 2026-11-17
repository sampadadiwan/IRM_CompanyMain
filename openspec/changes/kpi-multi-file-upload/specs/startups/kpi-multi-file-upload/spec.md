# Spec Delta

## Purpose

Allows multiple Excel or CSV files to be attached to a single KPI report, each validated independently, with cross-file duplicate detection and ordered precedence on import — so users no longer need to combine separate financial statements into one workbook before uploading.

## ADDED Requirements

### Requirement: Multiple files per KPI report

A KPI report SHALL accept between 1 and 10 Excel or CSV files (`.xlsx`, `.xls`, `.csv`) in its upload section. Each file SHALL be stored as a separate document on the report with a persisted position that determines its order. The upload area SHALL show an "Add another file" control after the first file is attached. When 10 files are attached the control SHALL be hidden and a tooltip SHALL say "Maximum 10 files per report".

#### Scenario: Upload three files to one report
- **WHEN** a user uploads "Income_Statement.xlsx", "Balance_Sheet.xlsx", and "Cash_Flow.xlsx" to a KPI report
- **THEN** all three files appear in the file list in upload order, each with its name, size, and validation status

#### Scenario: Attempt to upload an 11th file
- **WHEN** a user has 10 files attached to a KPI report
- **THEN** the "Add another file" control is not available and a tooltip says "Maximum 10 files per report"

#### Scenario: Single file upload unchanged
- **WHEN** a user uploads exactly one file to a KPI report
- **THEN** the experience is identical to the pre-existing single-file upload — no visible multi-file affordances appear until "Add another file" is used

### Requirement: Per-file validation

Each uploaded file SHALL be validated independently using the same parser rules as a single-file upload. The validation panel SHALL show one expandable section per file with its own verdict: KPIs found, errors, warnings, and the cell-level detail table. A file with blocking errors SHALL show a red badge; a file with only warnings SHALL show a yellow badge; a clean file SHALL show a green check. A "Re-check all" button SHALL re-validate every attached file.

#### Scenario: Two files, one clean and one with errors
- **WHEN** a user uploads "Income_Statement.xlsx" (valid) and "Balance_Sheet.xlsx" (containing an Excel error cell `#REF!`)
- **THEN** the validation panel shows Income_Statement with a green check and Balance_Sheet with a red badge listing the error

#### Scenario: Re-check all files
- **WHEN** a user clicks "Re-check all" on a report with three attached files
- **THEN** all three files are re-validated server-side and the validation panel refreshes with updated results for each

#### Scenario: Validation of one file does not depend on other files
- **WHEN** a user uploads File A (valid) and File B (valid), then removes File A
- **THEN** File B's validation result is unchanged — no re-validation is triggered for it

### Requirement: Cross-file duplicate detection

After per-file validation is complete, the system SHALL compute a cross-file summary. When the same KPI (matched by mapping name + period + tag) appears in two or more files, the system SHALL show a warning naming the duplicate, the files it appears in, and which file's value will be used. Cross-file duplicates SHALL be warnings, not blocking errors — they SHALL NOT prevent submission.

#### Scenario: Same KPI in two files for the same period and tag
- **WHEN** "Revenue" for Apr-26 Actual appears in both File 1 and File 3
- **THEN** the cross-file summary shows a warning: "Revenue (Apr-26, Actual): found in File 1 and File 3 — File 3 value will be used"

#### Scenario: Same KPI in two files but different tags
- **WHEN** "Revenue" for Apr-26 appears as Actual in File 1 and as Budget in File 2
- **THEN** no duplicate warning is shown — these are different KPIs (different tags)

#### Scenario: Same KPI in two files but different periods
- **WHEN** "Revenue" appears for Apr-26 in File 1 and for May-26 in File 2
- **THEN** no duplicate warning is shown — these are different periods

#### Scenario: Cross-file summary with no duplicates
- **WHEN** three files are uploaded with no overlapping KPI+period+tag combinations
- **THEN** the cross-file summary shows the total KPI count across all files and no warnings

### Requirement: File precedence by list order

When the same KPI (mapping name + period + tag) appears in multiple files, the value from the file with the highest position (last in the list, bottom) SHALL be used during import. Users SHALL be able to reorder files in the list by dragging. Reordering SHALL update the cross-file dedup warnings to reflect the new precedence. File order SHALL be persisted across draft saves and page reloads.

#### Scenario: Reorder files to change which value wins
- **WHEN** Revenue (Apr-26, Actual) is in File 1 (₹12.5 Cr) and File 3 (₹11.0 Cr), and File 1 is at position 1 and File 3 at position 3
- **THEN** the warning says File 3's value (₹11.0 Cr) will be used
- **WHEN** the user drags File 1 to position 3 (below File 3)
- **THEN** the warning updates to say File 1's value (₹12.5 Cr) will be used

#### Scenario: File order persists on draft save
- **WHEN** a user reorders files and saves as draft
- **THEN** reopening the report shows the files in the saved order

### Requirement: File removal

A user SHALL be able to remove any attached file from the report. Removing a file SHALL delete it from storage, remove its section from the validation panel, and update the cross-file dedup summary. Removing the last file SHALL restore the original single-file upload prompt. Removing a file SHALL NOT trigger re-validation of the remaining files.

#### Scenario: Remove one of three files
- **WHEN** a user removes File 2 from a report with three files
- **THEN** File 2 disappears from the list and validation panel; Files 1 and 3 retain their validation results; the cross-file summary recalculates without File 2

#### Scenario: Remove the only file
- **WHEN** a user removes the only attached file from a report
- **THEN** the file list clears and the original upload prompt reappears; the validation panel clears

### Requirement: Submit gate with multiple files

Submission SHALL be blocked when any attached file has blocking validation errors. The Submit button SHALL be disabled with a message naming the file(s) that have errors. At submit time, the gate SHALL re-validate all attached files. If all files pass, all files SHALL be imported in list order (position 1 first, position N last). If any file fails the gate re-validation, submission SHALL be refused and the user SHALL see which file failed.

#### Scenario: Submit with all files clean
- **WHEN** a user submits a report with three attached files and all pass re-validation
- **THEN** all three files are imported in order, KPIs are staged, and the submission succeeds

#### Scenario: Submit blocked by one file with errors
- **WHEN** a user has three files attached and File 2 has blocking errors
- **THEN** the Submit button is disabled with "1 file has errors — fix or remove it to submit"

#### Scenario: File fails gate re-validation at submit time
- **WHEN** a user submits and File 2 fails the gate re-validation (e.g. the file was corrupted on storage)
- **THEN** submission is refused, the report stays as a draft, and the validation panel shows the failure on File 2

### Requirement: Import processes all files in order

The import job SHALL process each attached file sequentially in list-position order using the existing workbook parser. KPIs extracted from each file SHALL be staged as unapproved. When a later file contains a KPI already staged by an earlier file (same mapping + period + tag), the later file's value SHALL overwrite the earlier one. After all files are processed, the existing post-import pipeline (cumulation, percentage change, journey progress) SHALL run once.

#### Scenario: Three files imported in order
- **WHEN** a report with File 1 (12 KPIs), File 2 (8 KPIs), and File 3 (5 KPIs) is imported
- **THEN** all 25 KPIs are staged as unapproved (minus any duplicates where later files overwrote earlier ones)
- **THEN** cumulation and percentage change jobs run once after all files are processed

#### Scenario: Later file overwrites earlier file's KPI
- **WHEN** File 1 has Revenue Apr-26 Actual = ₹12.5 Cr and File 3 has Revenue Apr-26 Actual = ₹11.0 Cr
- **THEN** after import, the staged KPI for Revenue Apr-26 Actual has the value ₹11.0 Cr (from File 3)

#### Scenario: Import error in one file does not prevent others
- **WHEN** File 1 and File 3 parse successfully but File 2 encounters a parser error on one sheet
- **THEN** File 1 and File 3's KPIs are staged; File 2's errors are reported; the import completes with warnings

### Requirement: Portco magic-link multi-file support

The multi-file upload SHALL be available to portco users accessing the KPI report via a magic link (signed-id URL). The same file list, per-file validation, dedup warnings, and submit gate SHALL apply. The portco user SHALL be able to draft-save with multiple files and return later to add more or submit.

#### Scenario: Portco user uploads multiple files via magic link
- **WHEN** a portco user opens a KPI report via their magic link and uploads two files
- **THEN** both files appear in the file list, are validated independently, and the user can submit when both pass

#### Scenario: Portco user saves draft with files and returns
- **WHEN** a portco user uploads two files, saves as draft, and returns via the same link later
- **THEN** both files are shown in the file list in the saved order with their previous validation results

### Requirement: Backward compatibility

Existing KPI reports with a single uploaded file SHALL continue to work without any changes. The import job, validation service, and all downstream processing SHALL behave identically for single-file reports. No data migration SHALL be required.

#### Scenario: Existing single-file report re-imported
- **WHEN** a fund admin triggers re-import on an existing KPI report that has one file
- **THEN** the import runs exactly as before, producing the same KPIs

#### Scenario: New report with one file
- **WHEN** a user creates a new KPI report and uploads exactly one file
- **THEN** the validation and import behave identically to the pre-existing single-file flow
