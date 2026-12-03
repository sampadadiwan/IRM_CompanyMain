# Multi-File Import Fix — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Parent change:** [kpi-multi-file-upload](../kpi-multi-file-upload/proposal.md)
> **Companion document:** [Design](design.md)

> **Planning phase — no code changes.**

---

## Why

- When a portfolio company uploads **multiple KPI files** (e.g., Income Statement, Balance Sheet, Cash Flow as separate files), the import sometimes **fails with an error** even though the same data in a single consolidated multi-tab file imports successfully
- The root cause: each file is processed independently during import — they don't share context, so they collide when creating records for the same period
- Additionally, the **period mismatch check** we fixed for the validation step doesn't apply during import — so the import re-flags errors that validation already downgraded
- This breaks the promise that uploading 3 separate files behaves the same as uploading 1 file with 3 tabs

```mermaid
flowchart TD
    A["Portco uploads 3 files:<br/>Income Statement (quarterly)<br/>Balance Sheet (yearly only)<br/>Cash Flow (yearly only)"]
    B{"Same data, different packaging"}
    C["1 file with 3 tabs<br/>✅ Works fine"]
    D["3 separate files<br/>❌ Import fails"]
    A --> B
    B --> C
    B --> D
```

---

## What Changes

- **No user-facing changes** — the upload UI, validation panel, file management (add/remove/reorder) all stay the same
- The import job is fixed internally so multi-file uploads produce the same result as a consolidated multi-tab file
- Files that only have yearly data no longer cause import failures when another file covers the requested quarterly period

### Key concepts

| Concept | What it means for you | Example |
|---|---|---|
| Shared report cache | When importing multiple files, the system remembers reports it already created from earlier files — no duplicates | Cash Flow creates a yearly report; Balance Sheet reuses it instead of crashing |
| Cross-file period downgrade (import) | Same rule as validation: if any file has the requested period, other files' "wrong period" errors become warnings | Income Statement has Q4 FY26 → Balance Sheet's "yearly only" becomes a warning, not an error |
| Resilient record creation | If a record already exists, the system finds it instead of failing | Belt-and-suspenders: catches edge cases the cache alone might miss |
| Single import job per submit | Portco submit now fires exactly one import job instead of two | Eliminates duplicate KPI reports caused by two parallel jobs racing on the same period |

### Flow Diagram

**Before (broken):**

```mermaid
flowchart LR
    F1["File 1: Cash Flow<br/>(FY 2026 only)"]
    F2["File 2: Balance Sheet<br/>(FY 2026 only)"]
    F3["File 3: Income Statement<br/>(Q1-Q4 FY26)"]
    R1["Reader 1<br/>(own context)"]
    R2["Reader 2<br/>(own context)"]
    R3["Reader 3<br/>(own context)"]
    F1 --> R1
    F2 --> R2
    F3 --> R3
    R1 -- "creates yearly report" --> DB["Database"]
    R2 -- "tries to create<br/>same yearly report" --> FAIL["❌ Collision"]
    R3 --> DB
    classDef broken fill:#fdecea,stroke:#c62828,color:#000
    class FAIL broken
```

**After (fixed):**

```mermaid
flowchart LR
    F1["File 1: Cash Flow<br/>(FY 2026 only)"]
    F2["File 2: Balance Sheet<br/>(FY 2026 only)"]
    F3["File 3: Income Statement<br/>(Q1-Q4 FY26)"]
    R1["Reader 1"]
    R2["Reader 2"]
    R3["Reader 3"]
    SC["Shared report cache"]
    F1 --> R1
    F2 --> R2
    F3 --> R3
    R1 -- "creates yearly report" --> SC
    R2 -- "reuses from cache" --> SC
    R3 --> SC
    SC --> DB["Database<br/>✅ No collision"]
    classDef fixed fill:#d4edda,stroke:#2e7d32,color:#000
    class SC,DB fixed
```

---

## Workflow Journey

This is a **bug fix**, not a new workflow. The existing multi-file upload journey (see [parent proposal](../kpi-multi-file-upload/proposal.md)) is unchanged. The only difference is that **step 9 (import)** no longer fails when multiple files contain data for the same non-requested period.

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Portco CFO | Portfolio company user | Uploads multiple KPI files and submits |
| Fund Admin | Fund manager | Reviews imported KPIs |

### Before and after

| Step | Before (broken) | After (fixed) |
|---|---|---|
| Portco uploads 3 files | ✅ Works | ✅ Works |
| Validation runs | ✅ Period warnings downgraded | ✅ Period warnings downgraded |
| Portco submits | ❌ Fires 2 parallel import jobs | ✅ Fires exactly 1 import job |
| Import job runs | ❌ Cash Flow fails: "report already exists" | ✅ All 3 files imported |
| Import verdict | ❌ "Import failed — reopened for portco" | ✅ "25 KPIs staged" |
| KPI reports created | ❌ Duplicate reports from parallel jobs | ✅ One report per period — no duplicates |
| Fund sees results | ❌ Error notification, portco must resubmit | ✅ KPIs ready for review |

### What goes wrong (before the fix)

**Problem A — Duplicate reports from double-enqueue:**

1. Portco uploads 3 files and submits
2. The system accidentally fires **two** parallel import jobs (one from the submit action, one from an edit-page "files changed" hook that shouldn't fire during submit)
3. Both jobs try to create the same KPI reports at the same time → **duplicate reports** appear
4. Downstream: rejection notifications, report lookups, and approvals pick the wrong report

**Problem B — Report collisions within a single job:**

1. Portco uploads Income Statement (quarterly), Balance Sheet (yearly), Cash Flow (yearly)
2. Validation passes — cross-file period downgrade makes yearly-only files show warnings, not errors
3. Portco submits
4. Import job processes File 1 (Cash Flow) → creates a yearly KPI report for FY 2026
5. Import job processes File 2 (Balance Sheet) → tries to create the same yearly report → **collision: "A KPI Report for this period already exists"**
6. Cash Flow sheet marked as `sheet_failed` — import fails
7. Report reopened, portco gets "import failed" email, must resubmit
8. **Resubmitting doesn't help** — same collision happens again

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| — | No new user actions required | — | This is an internal fix |

---

## User Stories

### US-1: Multi-file import parity with multi-tab

**As a** portfolio company user,
**I want** uploading 3 separate KPI files to produce the same result as uploading 1 file with 3 tabs,
**So that** I don't get mysterious import errors when my accounting system exports separate files per statement.

**Acceptance criteria:**
- Upload 3 files (Income Statement with quarterly data, Balance Sheet with yearly only, Cash Flow with yearly only) for a quarterly report
- Import completes without errors
- All KPIs from all 3 files are staged for the fund to approve
- The validation verdict and import verdict agree (no errors that validation cleared reappearing at import time)

### US-2: Period downgrade consistency

**As a** fund admin,
**I want** the import step to respect the same period downgrade rules as validation,
**So that** I don't see "import failed" for a report that passed validation.

**Acceptance criteria:**
- If validation shows period mismatch as a warning (because another file covers it), import should not re-flag it as an error
- The import verdict's per-file errors/warnings match what validation showed

---

## UI Behavior

No UI changes — this is an internal import job fix. The validation panel, file tabs, and error display all remain the same.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Merging files into a single virtual workbook | Considered but rejected — too complex for the fix needed |
| Parallel file import | Sequential import is correct for last-file-wins dedup |
| New validation rules | Only fixing existing rules to work consistently across validation and import |

---

## Validation Rules

No changes to validation rules. Existing period mismatch and uniqueness rules are unchanged — only made consistent between validation and import steps.

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Multi-file upload with mixed periods (some quarterly, some yearly) | Same as today's validation — yearly-only files show period warning, not error. Now also consistent at import time. |
| Two files with data for the same non-requested period | Both succeed — the shared cache prevents collisions. Last-file-wins dedup still applies for KPI values. |
| Single-file upload | No change — shared cache is a no-op with one file |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Share state across readers vs. merge files into one reader | Share state (report cache) — minimal change, same reader logic, per-file verdicts preserved |
| 2 | Where to run cross-file period downgrade for import | In ImportKpiWorkbookJob after all files processed — same logic as KpiUploadValidate, extracted to shared method |
| 3 | How to handle uniqueness collisions | Rescue `RecordInvalid`/`RecordNotUnique` and retry with `find` — belt and suspenders alongside the cache |
| 4 | How to prevent duplicate import jobs | Guard the edit-page "files changed" hook so it skips when the submit action already enqueued an import — one flag check, no refactoring |

---

## Capabilities

### New Capabilities

None — this is a bug fix within the existing multi-file upload capability.

### Modified Capabilities

None — no spec-level behavior changes. The expected behavior (multi-file = multi-tab) was already specified; the implementation just didn't deliver it.

---

## Impact

- **KPI reports controller** — guarded the edit-page "files changed" hook to skip when the submit action already enqueued an import, preventing double-enqueue
- **Import job** — modified to share report cache across file readers and run period downgrade post-pass
- **Workbook reader** — modified to accept an optional shared report cache
- **Validation service** — period downgrade logic extracted to a shared location (used by both validation and import)
- No database changes, no API changes, no UI changes

---

## Benefits

1. Portfolio companies can upload separate files per financial statement without mysterious import failures
2. Fund admins stop receiving false "import failed" notifications for reports that passed validation
3. Consistent behavior between single multi-tab file and multiple single-sheet files

---

## FAQ

| Question | Answer |
|---|---|
| Does this change how validation works? | No — validation already has the cross-file period downgrade. This makes import match it. |
| Will existing reports be affected? | No — this only changes how new imports are processed. Already-imported reports are unchanged. |
| Does this affect single-file uploads? | No — the shared cache and period downgrade are no-ops with one file. The double-enqueue guard is also a no-op (single file uploads don't set `files_changed`). |
| Can this cause data loss? | No — it only prevents false import failures and duplicate reports. The actual KPI extraction logic is unchanged. |
| Why were duplicate reports created? | Portco submit accidentally fired two parallel import jobs — one from the submit callback, one from the edit-page "files changed" hook. Both jobs raced to create the same reports. The fix ensures only one job runs. |

---

## Design Principle for the Next Phase

- **Reuse, don't duplicate:** Extract the cross-file period downgrade into a shared concern rather than copying it into the import job
- **Minimal reader changes:** The `KpiWorkbookReader` change is a single optional parameter — no refactoring of the reader's internal state machine
- **Belt and suspenders:** The `find_or_create_kpi_report` resilience fix catches edge cases beyond what the cache solves (race conditions, stale data)
