# Multi-File KPI Upload — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Portfolio companies report KPIs across multiple financial statements — Income Statement, Balance Sheet, Cash Flow — that often come as **separate Excel files** from their finance teams
- Today the KPI upload section only accepts **one file at a time**; users must manually combine all statements into a single workbook before uploading
- Combining files is error-prone (copy-paste misalignment, lost formulas, wrong sheet names) and time-consuming, especially when files arrive at different times during the reporting window
- Product has flagged this as a usability gap — fund teams and portco users both report it as friction in the quarterly reporting cycle

---

## What Changes

- The KPI upload section (Step 3 of the report wizard) accepts **multiple Excel/CSV files** instead of one
- Each file is validated independently — errors in one file do not block the others from showing results
- On import, the system reads all uploaded files in order and merges the extracted KPI values into a single set per period
- If the same KPI appears in two files for the same period, the **last-uploaded file wins** — this is visible in the validation panel so users can reorder or remove files to control precedence
- No changes to how KPI mappings are configured — the same mappings match across all files
- No changes to approval, cumulation, RAG, or any post-import processing

### Key concepts

```mermaid
flowchart LR
    R["KPI Report"] -->|"has many"| F1["File 1\n(Income Statement)"]
    R -->|"has many"| F2["File 2\n(Balance Sheet)"]
    R -->|"has many"| F3["File 3\n(Cash Flow)"]
    F1 -->|"parsed into"| K["Merged KPI Values"]
    F2 -->|"parsed into"| K
    F3 -->|"parsed into"| K
    K -->|"staged as"| U["Unapproved KPIs"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Multi-file upload | You can attach several Excel files to one KPI report instead of combining them first | Upload "Income_Statement_Q3.xlsx" and "Balance_Sheet_Q3.xlsx" separately |
| Per-file validation | Each file is checked on its own — you see which file has errors and which is clean | File 1 passes with 12 KPIs found; File 2 has a date-format warning |
| File precedence | When two files contain the same KPI for the same period, the file added last takes priority | Revenue appears in both files — the second file's value is used |
| Cross-file dedup warning | The system warns you when the same KPI appears in more than one file so you can verify which value you want | "Revenue (Apr-26, Actual) found in File 1 and File 2 — File 2 value will be used" |

**File precedence** (detail):
- Files are ordered by their position in the upload list (top = first, bottom = last)
- Users can reorder files by dragging, or remove a file entirely
- The last file's value wins only when both files have a value for the **exact same KPI name + period + tag** combination
- This does NOT merge partial data across files — each file's parser runs independently

### Flow Diagram

**Before — single file upload:**

```mermaid
flowchart LR
    A["User has 3 Excel files\n(IS, BS, CF)"] --> B["Combine into\none workbook"]
    B --> C["Upload single file"]
    C --> D["Validate"]
    D --> E["Submit"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

**After — multi-file upload:**

```mermaid
flowchart LR
    A["User has 3 Excel files\n(IS, BS, CF)"] --> C1["Upload File 1"]
    A --> C2["Upload File 2"]
    A --> C3["Upload File 3"]
    C1 --> D["Validate all files"]
    C2 --> D
    C3 --> D
    D --> E["Submit"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C1,C2,C3,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| The fund admin | Fund employee with KPI access | Creates the KPI report, reviews imported values |
| The portco CFO | Portfolio company user with upload access | Uploads the Excel files and submits |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["KPI mappings configured\nfor the portfolio company"]
        Z2["KPI report created\nand upload link sent"]
    end
    subgraph PA["Part A — once per reporting period"]
        A1["A1: Open KPI report\n(via magic link or dashboard)"]
        A2["A2: Upload first file\n(e.g. Income Statement)"]
        A3{"A3: More files\nto upload?"}
        A4["A4: Upload next file"]
        A5["A5: Review per-file\nvalidation results"]
        A6{"A6: Any blocking\nerrors?"}
        A7["A7: Fix file and\nre-upload"]
        A8["A8: Check cross-file\ndedup warnings"]
        A9["A9: Submit"]
    end
    subgraph PB["Part B — fund reviews (exists today)"]
        B1["B1: Fund reviews\nstaged KPIs"]
        B2["B2: Approve / reject"]
        B3["B3: Close report"]
    end
    Z1 --> Z2 --> A1
    A1 --> A2 --> A3
    A3 -- "yes" --> A4 --> A3
    A3 -- "no" --> A5 --> A6
    A6 -- "yes" --> A7 --> A5
    A6 -- "no" --> A8 --> A9
    A9 --> B1 --> B2 --> B3
    classDef pre fill:#f5f5f5,stroke:#9e9e9e,color:#000
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class Z1,Z2 pre
    class A1,A2,A3,A4,A5,A6,A7,A8,A9 once
    class B1,B2,B3 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| KPI mappings for the portco | The parser matches file rows to these mappings | Fund admin configures in Portfolio Company › KPI Mappings |
| KPI report with upload link sent | The portco needs the magic link to access the form | Fund admin creates via KPI Reports › New |
| Separate Excel files (IS, BS, CF, etc.) | The data to upload | Portco's finance team |

### Part A — once per reporting period (upload and submit)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Portco CFO | Magic link or KPI Reports dashboard | Opens the KPI report form | Loads the 4-step wizard | Step 1: "What to Expect" |
| A2 | Portco CFO | Step 3 › Upload area | Drags or selects the first Excel file | Uploads to storage, adds to file list | File appears in the list with name, size, and a spinner while validating |
| A3 | Portco CFO | Step 3 › Upload area | Decides whether to add more files | — | "Add another file" button visible below the list |
| A4 | Portco CFO | Step 3 › "Add another file" | Drags or selects the next file | Uploads and validates independently | Second file appears below the first with its own status |
| A5 | Portco CFO | Step 3 › Validation panel | Reviews per-file results | Each file shows its own verdict (KPIs found, errors, warnings) | Expandable cards per file: "Income_Statement.xlsx — 12 KPIs, 0 errors" |
| A6 | Portco CFO | Step 3 › Validation panel | Checks for red error badges | Blocking errors prevent submit | Red badge on the file with errors; Submit button disabled with reason |
| A7 | Portco CFO | Step 3 › File row › Remove + re-upload | Removes the bad file, uploads a corrected version | Old file deleted, new file validated | File list updates; validation re-runs for the new file |
| A8 | Portco CFO | Step 3 › Cross-file summary | Reviews any dedup warnings | Lists KPIs found in multiple files with which file's value will be used | "Revenue (Apr-26, Actual): found in File 1 and File 2 — File 2 value used" |
| A9 | Portco CFO | Step 4 › Submit | Clicks Submit | Gate re-validates all files; if all pass, imports all files in order and stages KPIs | "KPIs submitted successfully" confirmation |

### What you see

**Step 3 — Upload & Validate (after uploading 3 files):**

```
┌─────────────────────────────────────────────────────────────┐
│  3. Upload & Validate KPIs                                  │
│                                                             │
│  ┌─ Files ─────────────────────────────────────────────────┐│
│  │                                                         ││
│  │  ☑ Income_Statement_Q3.xlsx  (45 KB)        ✓  ✕       ││
│  │  ☑ Balance_Sheet_Q3.xlsx     (32 KB)        ✓  ✕       ││
│  │  ☑ Cash_Flow_Q3.xlsx         (28 KB)        ✓  ✕       ││
│  │                                                         ││
│  │  [+ Add another file]                                   ││
│  │                                                         ││
│  └─────────────────────────────────────────────────────────┘│
│                                                             │
│  Please upload KPIs as Excel or CSV (.xlsx, .xls, .csv).   │
│  📥 Download KPI template                                   │
│                                                             │
│  ┌─ KPI workbook check ──────────────────── [Re-check all] ┐│
│  │                                                         ││
│  │  ▸ Income_Statement_Q3.xlsx          12 KPIs · 0 errors ││
│  │  ▸ Balance_Sheet_Q3.xlsx              8 KPIs · 0 errors ││
│  │  ▸ Cash_Flow_Q3.xlsx                  5 KPIs · 0 errors ││
│  │                                                         ││
│  │  ── Cross-file summary ──                               ││
│  │  Total: 25 KPIs across 3 files                          ││
│  │  ⚠ Revenue (Apr-26, Actual): in File 1 and File 3      ││
│  │    → File 3 value (₹12.5 Cr) will be used              ││
│  │                                                         ││
│  └─────────────────────────────────────────────────────────┘│
│                                                             │
│  [← Back]                                        [Next →]  │
└─────────────────────────────────────────────────────────────┘
```

**Step 3 — with one file having errors:**

```
┌─────────────────────────────────────────────────────────────┐
│  ┌─ KPI workbook check ──────────────────── [Re-check all] ┐│
│  │                                                         ││
│  │  ▸ Income_Statement_Q3.xlsx          12 KPIs · 0 errors ││
│  │  ▸ Balance_Sheet_Q3.xlsx    🔴 2 errors · 6 KPIs found ││
│  │    ▾ Errors:                                            ││
│  │      • Row 5: "Total Assets" — value "#REF!" is an     ││
│  │        Excel error                                      ││
│  │      • Row 12: no date columns detected in sheet        ││
│  │        "Notes" — skipped                                ││
│  │  ▸ Cash_Flow_Q3.xlsx                  5 KPIs · 0 errors ││
│  │                                                         ││
│  │  ⛔ 1 file has errors — fix or remove it to submit      ││
│  └─────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
```

### What goes wrong

**Scenario: A file has blocking errors**
- The portco CFO uploads three files. The Balance Sheet file has an Excel error cell (`#REF!`) in one row
- The validation panel shows a red badge on that file and expands its errors automatically
- The Submit button is disabled with the message "1 file has errors — fix or remove it to submit"
- **Fix:** The CFO clicks ✕ on the bad file to remove it, fixes the spreadsheet locally, and re-uploads it. The new file validates clean, and Submit is enabled

**Scenario: Same KPI in two files**
- Revenue appears in both the Income Statement and the Cash Flow file for Apr-26
- The cross-file summary shows a warning: "Revenue (Apr-26, Actual): found in File 1 and File 3 — File 3 value (₹12.5 Cr) will be used"
- **Fix:** If the CFO wants File 1's value instead, they drag File 1 below File 3 in the list (or remove the duplicate from File 3's spreadsheet)

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Open KPI report | Portco CFO | Once per period |
| 2 | Upload each Excel file | Portco CFO | Once per file per period |
| 3 | Review validation and fix errors | Portco CFO | Once per period (if errors) |
| 4 | Submit | Portco CFO | Once per period |

---

## User Stories

### US-1: Upload multiple KPI files

**As a** portfolio company user,
**I want** to upload separate Excel files for Income Statement, Balance Sheet, and Cash Flow to the same KPI report,
**So that** I don't have to manually combine them into one workbook.

**Acceptance criteria:**
- The upload area on Step 3 shows an "Add another file" button after the first file is added
- Each file appears in a list with its name, size, status (validating / passed / errors), and a remove (✕) button
- Up to 10 files can be attached to a single KPI report
- Supported types: `.xlsx`, `.xls`, `.csv` (same as today)
- Removing a file removes it from storage and the validation panel immediately

### US-2: Per-file validation

**As a** portfolio company user,
**I want** each uploaded file to be validated independently,
**So that** I can see which specific file has issues without re-checking everything.

**Acceptance criteria:**
- Each file gets its own expandable validation card showing: KPIs found, errors, warnings, and the cell-level detail table
- A file with blocking errors shows a red badge; a file with only warnings shows a yellow badge; a clean file shows a green check
- The "Re-check all" button re-validates every attached file
- The Submit button is disabled when any file has blocking errors, with a message naming which file(s) are blocking

### US-3: Cross-file dedup detection

**As a** fund admin or portfolio company user,
**I want** the system to warn me when the same KPI appears in multiple files for the same period,
**So that** I know which file's value will be used and can adjust if needed.

**Acceptance criteria:**
- After all files are validated, a "Cross-file summary" section appears below the per-file cards
- It shows the total KPI count across all files and lists any duplicates with the file that will win
- The winning file is the last one in the list (bottom of the file list = highest precedence)
- Duplicates are warnings, not errors — they do not block submission

### US-4: File reordering

**As a** portfolio company user,
**I want** to reorder the uploaded files by dragging,
**So that** I can control which file takes precedence when duplicates exist.

**Acceptance criteria:**
- Files can be reordered by drag-and-drop within the file list
- Reordering triggers a re-validation of the cross-file dedup warnings (but not per-file validation)
- The file list order is preserved on save / draft save

### US-5: Fund-side multi-file upload

**As a** fund admin,
**I want** to upload multiple KPI files on behalf of a portfolio company,
**So that** I can process separate statements the portco sent me without combining them.

**Acceptance criteria:**
- The fund admin's KPI report edit page has the same multi-file upload widget as the portco wizard
- The "Upload new KPIs" checkbox (visible to fund admins on existing reports) triggers re-import of all attached files
- Existing behavior for single-file reports is unchanged — a report with one file works exactly as before

---

## UI Behavior

### Step 3 — Upload & Validate KPIs

**File list area:**

```
┌─ Files ───────────────────────────────────────────────────┐
│                                                           │
│  ≡  Income_Statement_Q3.xlsx  (45 KB)         ✓  ✕       │
│  ≡  Balance_Sheet_Q3.xlsx     (32 KB)         ✓  ✕       │
│  ≡  Cash_Flow_Q3.xlsx         (28 KB)   ⏳ Checking…     │
│                                                           │
│  [+ Add another file]                                     │
│                                                           │
│  Allowed: .xlsx, .xls, .csv · Max 10 files                │
└───────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- `≡` is a drag handle for reordering
- `✓` = validation passed, `🔴` = has errors, `⚠` = has warnings, `⏳` = validating
- `✕` removes the file (with confirmation if the file already passed validation)
- "Add another file" is hidden when 10 files are attached
- When no files are attached, the area shows the original single-file upload prompt
- The first file upload looks identical to today's single-file experience — multi-file is progressive disclosure

**Validation panel (expanded for one file):**

```
┌─ KPI workbook check ──────────────────────── [Re-check all] ┐
│                                                              │
│  ▾ Income_Statement_Q3.xlsx                12 KPIs · 0 errors│
│    ┌──────────────────────────────────────────────────────┐  │
│    │ KPI            │ Apr-26  │ May-26  │ Jun-26  │ Tag   │  │
│    │ Revenue        │ ₹12.5Cr │ ₹13.1Cr│ ₹14.0Cr│ Actual│  │
│    │ EBITDA         │ ₹2.1Cr  │ ₹2.3Cr │ ₹2.5Cr │ Actual│  │
│    │ ...            │         │         │         │       │  │
│    └──────────────────────────────────────────────────────┘  │
│  ▸ Balance_Sheet_Q3.xlsx                  8 KPIs · 0 errors  │
│  ▸ Cash_Flow_Q3.xlsx                      5 KPIs · 0 errors  │
│                                                              │
│  ── Cross-file summary ──                                    │
│  Total: 25 KPIs across 3 files for Q1 FY27                  │
│  ⚠ 1 duplicate: Revenue (Apr-26, Actual) in Files 1 & 3     │
│                                                              │
└──────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Each file is an expandable accordion section — collapsed by default after validation, expanded if errors
- The raw XLSX preview (sheet tabs) shows the **currently expanded file**, not all files at once
- The cross-file summary appears only when 2+ files are attached
- "Re-check all" re-validates every file server-side and refreshes the entire panel

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Assigning specific mappings to specific file types (e.g. "Revenue only from Income Statement") | Future enhancement — mapping-level file scoping |
| Automatic detection of file type (Income Statement vs Balance Sheet vs Cash Flow) | Future enhancement — AI classification |
| Combining uploaded files into a single download/export | Not planned |
| Changes to the KPI template download (stays single-file with all KPI names) | Existing behavior |
| Merged date headers in Excel (dates spanning Actual/Budget columns) | Separate change: `kpi-merged-date-headers` |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Number of files | 1–10 files per KPI report | — |
| File types | `.xlsx`, `.xls`, `.csv` only | — |
| File size | Per existing Shrine/S3 limits | — |
| Per-file validation | Same rules as today (header detection, mapping match, value normalization, date parsing) | — |
| Cross-file dedup | Warning (not error) when same KPI+period+tag in multiple files | Last file wins |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Upload a single file | Identical to today — no visible change until "Add another file" is clicked |
| Upload 11th file | "Add another file" button disabled; tooltip says "Maximum 10 files per report" |
| Remove last remaining file | File list clears; original upload prompt reappears; validation panel clears |
| Same KPI in 2 files, same period and tag | Warning in cross-file summary; last file's value shown as the one that will be used |
| Same KPI in 2 files, different tags (Actual vs Budget) | No conflict — both values imported as separate KPIs |
| Same KPI in 2 files, different periods | No conflict — both values imported for their respective periods |
| File has blocking errors + other files are clean | Only the errored file is flagged; Submit disabled with "1 file has errors" |
| Portco submits with 3 files | Gate re-validates all 3 files; if all pass, imports File 1, then File 2, then File 3 in list order |
| Draft save with files | All attached files are saved on the report; validation results are preserved |
| Re-upload after removing a file | Validation re-runs for the new file; cross-file summary recalculates |
| Fund admin edits report with existing multi-file | Sees all files in the list; can add, remove, or reorder |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | How to handle duplicate KPIs across files? | Last file in the list wins (order = position in file list, top to bottom). Shown as a warning, not an error. Users can reorder to change precedence. |
| 2 | Should cross-file merging happen during validation (dry run)? | No — each file is validated independently. Cross-file dedup is a summary computed client-side from per-file results. This keeps the parser stateless per file. |
| 3 | Maximum number of files? | 10 — covers the typical reporting set (IS, BS, CF, segment breakdowns, budget sheets) without opening the door to bulk-upload abuse. |
| 4 | Should existing single-file reports change? | No — a report with one file behaves exactly as today. Multi-file is additive. |
| 5 | What about the portco magic-link experience? | Same multi-file widget — portco users benefit most from this since they receive files from their finance team. |
| 6 | Should file order be persisted? | Yes — file order determines dedup precedence and must survive draft saves and page reloads. |

---

## Capabilities

### New Capabilities

- `startups/kpi-multi-file-upload`: Multiple Excel/CSV files can be attached to a single KPI report, each validated independently, with cross-file dedup warnings and ordered precedence on import

### Modified Capabilities

_(none — existing specs are unaffected; the KPI report journey's "Import workbook" step already passes when "the report has at least one KPI", which works regardless of file count)_

---

## Impact

- **KPI upload wizard** (Step 3 of the report form) — file upload area, validation panel, preview panel
- **KPI import pipeline** — the background job that reads the workbook and stages KPIs
- **KPI validation service** — the dry-run checker invoked on upload and at the submit gate
- **File storage** — more documents per report (up to 10 vs 1), slightly higher S3 usage
- **Existing KPI reports** — no migration needed; existing single-file reports continue to work unchanged

---

## Benefits

1. **Eliminates manual file merging** — portco users no longer need to combine Income Statement, Balance Sheet, and Cash Flow into one workbook
2. **Faster quarterly reporting** — files can be uploaded as they arrive, not held until all are ready for combining
3. **Fewer upload errors** — no copy-paste mistakes from manual merging; each source file is validated in isolation
4. **Clear conflict resolution** — when the same KPI appears in multiple files, the system shows exactly which value will be used

---

## FAQ

| Question | Answer |
|---|---|
| Does this change how KPI mappings work? | No. The same mappings match across all files — no per-file mapping configuration is needed. |
| What happens to existing KPI reports with one file? | Nothing changes — single-file reports work exactly as before. |
| Can a portco user upload files at different times (e.g. IS now, BS tomorrow)? | Yes — draft-save preserves attached files. The portco can come back and add more files before submitting. |
| Is there a file size limit? | Same as today — per the existing Shrine/S3 upload limits. The 10-file cap prevents abuse. |
| Does this affect the KPI template download? | No — the template still generates one file with all KPI names. |
| What if I upload the same file twice? | The system validates both copies. If they contain the same KPIs, dedup warnings appear. Remove the duplicate to clear them. |
| Does the fund admin see which file each KPI came from? | In the validation panel, yes — each file's card shows which KPIs it contributed. After import, KPIs are stored the same way as today (no file-of-origin marker on the KPI record). |
| Will this slow down the import? | Marginally — each file is parsed sequentially. For typical reporting sets (3–5 files, ~20 KPIs each), the difference is under a second. |

---

## Design Principle for the Next Phase

- **Reuse `KpiWorkbookReader` as-is** — the parser already processes one workbook at a time; the job should loop over files rather than merging at the parser level. No parser refactoring.
- **Reuse the existing Document model** — `KpiReport` already has `has_many :documents`; the upload widget change is in the view/JS layer, not the data model.
- **Cross-file dedup should be a lightweight post-validation summary**, not embedded in the parser — keep the parser stateless per file.
- **Risk: validation panel complexity** — going from one verdict to N verdicts per report. The design must keep the panel clean (accordion pattern, collapsed by default) and avoid N server round-trips (batch validation endpoint or Turbo Streams).
- **Risk: import ordering** — file precedence during import must match the list order the user saw during validation. The design must ensure document order is deterministic and persisted.
