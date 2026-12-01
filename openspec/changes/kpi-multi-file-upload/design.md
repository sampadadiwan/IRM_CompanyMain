# Multi-File KPI Upload — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Explain the design with mermaid diagrams and tables. Do NOT paste Ruby/JS
> class bodies, migrations, route blocks or policy code. Put real class, method, table and path
> names inside the diagrams and tables instead.

> **Zoom one picture.** The whole design hangs off ONE numbered picture. Part 1 draws it in plain
> words. Part 2 redraws the SAME picture, same shape and same numbers, with real names. Part 3 has
> one card per box, in the same order. Part 4 is reference material that spans several boxes. The
> numbers ①②③ mean the same box everywhere, so a reader always knows where they are.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Upload widget](#①-upload-widget)
  - [② File list](#②-file-list)
  - [③ Per-file validation](#③-per-file-validation)
  - [④ Cross-file dedup](#④-cross-file-dedup)
  - [⑤ Aggregate verdict panel](#⑤-aggregate-verdict-panel)
  - [⑥ Import job](#⑥-import-job)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- A multi-file upload widget on the KPI report wizard (Step 3) that lets users attach up to 10 Excel/CSV files instead of one
- Each file is validated independently through the existing `KpiWorkbookReader`, with a cross-file dedup summary aggregated from individual verdicts
- On import, the job iterates files in list order; duplicates resolve by last-file-wins
- Follows the existing KPI upload pattern: Uppy upload → server-side dry-run validation → Turbo Stream panel update → background import job

### The idea in one picture

```mermaid
flowchart LR
    W["① Upload widget<br/>multi-file Uppy,<br/>add/remove/reorder"]
    FL["② File list<br/>ordered Documents<br/>on the report"]
    PV["③ Per-file validation<br/>one reader per file,<br/>independent verdicts"]
    DD["④ Cross-file dedup<br/>finds same KPI in<br/>multiple files"]
    AP["⑤ Aggregate panel<br/>merges verdicts,<br/>gates submit"]
    IJ["⑥ Import job<br/>iterates files in order,<br/>last-file-wins dedup"]
    W -- "file uploaded" --> FL
    FL -- "each file" --> PV
    PV -- "per-file verdicts" --> DD
    DD -- "dedup warnings" --> AP
    FL -- "all files on save" --> IJ
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph UPLOAD["Upload phase (request path)"]
        UW["Upload widget"] --> FL["File list<br/>(ordered Documents)"]
        FL --> PFV["Per-file validation"]
        PFV --> CFD["Cross-file dedup"]
        CFD --> VP["Aggregate verdict panel"]
    end
    subgraph IMPORT["Import phase (background)"]
        IJ["Import job"] --> R1["Reader: File 1"]
        IJ --> R2["Reader: File 2"]
        IJ --> RN["Reader: File N"]
        R1 --> DEDUP["Last-file-wins<br/>dedup"]
        R2 --> DEDUP
        RN --> DEDUP
        DEDUP --> KPI["Unapproved KPIs"]
    end
    VP -- "submit" --> IJ
```

- Top: the upload phase runs in the browser + controller; each file gets a dry-run verdict; the aggregate gates submit
- Bottom: the import phase runs in Sidekiq; each file is parsed in order; duplicates resolve at write time

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| File list | The ordered set of KPI documents attached to one report | 3 Documents named "KPIs" on a KpiReport | `documents` table (polymorphic `owner`) |
| File position | The order a file appears in the list (1-based) — determines dedup precedence | File 3 = Cash Flow, position 3 | `documents.position` (new column) |
| Per-file verdict | The dry-run result from parsing one file against the portco's mappings | `{ ok: true, kpis_found: 12, errors: [], ... }` | `kpi_report.validation_result` (JSON, keyed by document id) |
| Cross-file dedup | A warning raised when the same KPI+period+tag appears in more than one file | "Revenue (Apr-26, Actual) in File 1 and File 3" | Computed at display time, not stored |
| Aggregate verdict | The merged verdict across all files — submit is blocked if any file has errors | `{ files: [...], dedup_warnings: [...], ok: false }` | `kpi_report.validation_result` (JSON) |
| Last-file-wins | When two files carry the same KPI+period+tag, the file with the higher position overwrites | File 3's Revenue replaces File 1's Revenue | At import time — the later reader overwrites the earlier Kpi row |

#### File position — ordering that controls precedence

- **What:** Each Document attached to a KPI report as a "KPIs" file has a position (1, 2, 3, ...) that determines its place in the list and its dedup precedence
- **Why:** Without a stable order, the user cannot control which file's value wins when duplicates exist

| Trigger | What it does | Example |
|---|---|---|
| Upload a file | New file gets position = max(existing) + 1 | 3rd file uploaded → position 3 |
| Drag to reorder | Positions re-numbered sequentially | File 3 dragged above File 2 → positions swap |
| Remove a file | Remaining positions re-numbered | File 2 removed → File 3 becomes position 2 |

**What it does NOT cover:** File position is local to one KpiReport — it has no meaning across reports or entities.

```mermaid
sequenceDiagram
    actor U as Portco user
    participant W as Upload widget
    participant S as Server
    U->>W: Upload "Cash_Flow.xlsx"
    W->>S: POST file to S3 cache
    S-->>W: Document created, position=3
    U->>W: Drag Cash_Flow above Balance_Sheet
    W->>S: PATCH reorder [1→IS, 2→CF, 3→BS]
    S-->>W: Positions updated
```

**Rules:**
- Position is 1-based, contiguous, unique within the report's KPI documents
- Reordering is a lightweight PATCH — does not re-validate files
- On import, files are processed in position order (1 first, N last)

### Walkthrough: one example, start to finish

**Setup:** Fund "Evergreen Capital" has a portco "Healthify" with 20 KPI mappings (Revenue, EBITDA, Net Profit, Total Assets, Total Liabilities, ... across Income Statement, Balance Sheet, and Cash Flow categories). A KPI report for Q1 FY27 (Apr-Jun 2026) is created and the upload link is sent.

**Legend:** ✓ = done, ● = we are here (waiting on this, not done yet), ○ = not started

#### Phase 1 — Upload files

> **Note:** This walkthrough shows the edit-page flow (persisted report). On the New page, file collection happens client-side — files are uploaded to S3 cache and their references are stored in hidden fields. Documents are created when the form is saved. The user experience is identical: file rows appear in the list, validation runs, dedup warnings show.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Portco CFO opens magic link | KPI report form loads at Step 1 | — | Step&nbsp;1:&nbsp;What&nbsp;to&nbsp;Expect |
| 2 | Navigates to Step 3 | Upload area shown with "Add file" prompt | — | ●&nbsp;Upload&nbsp;area:&nbsp;empty |
| 3 | Uploads Income_Statement_Q3.xlsx | Uppy uploads to S3 cache; upload widget (①) adds file to list (②); triggers validation (③) | `KpiUploadValidate.call` runs `KpiWorkbookReader#validate` for this file | ✓&nbsp;File&nbsp;1:&nbsp;IS<br/>●&nbsp;Validating... |
| 4 | Validation completes | Turbo Stream replaces the panel (⑤) with the per-file result | Verdict stored keyed by document id | ✓&nbsp;File&nbsp;1:&nbsp;12&nbsp;KPIs,&nbsp;0&nbsp;errors |
| 5 | Uploads Balance_Sheet_Q3.xlsx | Same: upload → list → validate | Second call to `KpiUploadValidate` | ✓&nbsp;File&nbsp;1:&nbsp;12&nbsp;KPIs<br/>✓&nbsp;File&nbsp;2:&nbsp;8&nbsp;KPIs |
| 6 | Uploads Cash_Flow_Q3.xlsx | Same: upload → list → validate | Third call | ✓&nbsp;File&nbsp;1:&nbsp;12&nbsp;KPIs<br/>✓&nbsp;File&nbsp;2:&nbsp;8&nbsp;KPIs<br/>✓&nbsp;File&nbsp;3:&nbsp;5&nbsp;KPIs |
| 7 | Cross-file dedup runs (④) | "Revenue (Apr-26, Actual) found in File 1 and File 3 — File 3 value used" | Client-side comparison of per-file verdict cells arrays | ⚠&nbsp;1&nbsp;dedup&nbsp;warning |

#### Phase 2 — Submit and import

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 8 | Portco clicks Submit | Submit gate re-validates all 3 files | `KpiUploadValidate.call` for each file; all pass | ●&nbsp;Submitting... |
| 9 | Import job starts (⑥) | Processes File 1, then File 2, then File 3 | `ImportKpiWorkbookJob` calls `KpiWorkbookReader#extract_kpis` per file; KPIs from File 3 overwrite File 1's Revenue | ✓&nbsp;25&nbsp;KPIs&nbsp;staged |
| 10 | Cumulation + percentage change | Quarter/YTD/Year derived; MoM/YoY computed | `KpiCumulateJob`, `KpiPercentageChangeJob` (same as today) | ✓&nbsp;Post-import&nbsp;done |
| 11 | Fund notified | Fund admin sees "KPIs submitted for Healthify Q1 FY27" | `notify_fund_of_submission!` (same as today) | ✓&nbsp;Fund&nbsp;notified |

#### Mistake: File 2 has an error

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 12 | Balance_Sheet_Q3.xlsx has #REF! in row 5 | Validation shows red badge on File 2; Submit disabled | Per-file verdict has errors | ✓&nbsp;File&nbsp;1:&nbsp;clean<br/>🔴&nbsp;File&nbsp;2:&nbsp;1&nbsp;error<br/>✓&nbsp;File&nbsp;3:&nbsp;clean<br/>⛔&nbsp;Submit&nbsp;blocked |
| 13 | Portco removes File 2 | File removed from list; positions renumbered | Document destroyed, `validation_result` key removed | ✓&nbsp;File&nbsp;1:&nbsp;clean<br/>✓&nbsp;File&nbsp;2&nbsp;(was&nbsp;3):&nbsp;clean<br/>✓&nbsp;Submit&nbsp;enabled |
| 14 | Portco re-uploads fixed BS | New file added at position 3 | New Document, re-validated | Same as row 6 |

**What the user sees at step 7:**

```
┌─ KPI workbook check ──────────────────── [Re-check all] ┐
│                                                          │
│  ▸ Income_Statement_Q3.xlsx          12 KPIs · 0 errors  │
│  ▸ Balance_Sheet_Q3.xlsx              8 KPIs · 0 errors  │
│  ▸ Cash_Flow_Q3.xlsx                  5 KPIs · 0 errors  │
│                                                          │
│  ── Cross-file summary ──                                │
│  Total: 25 KPIs across 3 files                           │
│  ⚠ Revenue (Apr-26, Actual): in File 1 and File 3       │
│    → File 3 value (₹12.5 Cr) will be used               │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

**What to notice:**
- Each file is validated independently — File 2's error does not affect File 1 or File 3
- Cross-file dedup is a display-time summary, not stored — it recalculates when files change
- The import job reuses `KpiWorkbookReader` unchanged — one call per file
- Last-file-wins dedup happens at write time: the later reader's `extract_kpis` overwrites the earlier Kpi row (same mapping + period + tag = same DB record)
- Post-import processing (cumulation, percentage change, journey) runs once after all files

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Loop, don't merge | Each file is processed independently by the same reader; no parser changes | [⑥ Import job](#⑥-import-job) |
| 2 | Last-file-wins | Dedup at write time — later file's KPI row overwrites earlier one for same mapping+period+tag | [④ Cross-file dedup](#④-cross-file-dedup) |
| 3 | Per-file verdict | Each file gets its own validation card; aggregate verdict gates submit | [③ Per-file validation](#③-per-file-validation) |
| 4 | Position column | Document position controls order and precedence; persisted on save | [② File list](#②-file-list) |
| 5 | Progressive disclosure | First file looks identical to today; "Add another file" appears only after | [① Upload widget](#①-upload-widget) |

**FAQ**

| Question | Answer |
|---|---|
| Why not merge at the parser level? | The parser is already 1,634 lines with complex state (parent tracking, tag detection, segment blocks). Adding cross-file merge state would be fragile. Loop-and-overwrite is simpler and testable. |
| Why last-file-wins and not first-file-wins? | Users see the bottom of the list as "most recent"; drag-to-reorder is intuitive when the most authoritative file goes last. Matches how layered CSS or env vars work. |
| Does this change KpiWorkbookReader at all? | No. The reader processes one file; the job calls it N times. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    W["① kpi_multi_upload_controller.js<br/><i>Uppy multi-file widget,<br/>drag/reorder/remove</i>"]:::new
    FL["② Document (position)<br/><i>ordered KPI files<br/>on the report</i>"]:::mod
    PV["③ KpiUploadValidate<br/>(loop per file)<br/><i>one reader per document</i>"]:::mod
    DD["④ kpi_multi_upload_controller.js<br/><i>client-side dedup<br/>from verdict cells</i>"]:::new
    AP["⑤ _multi_validation_panel.html.erb<br/><i>accordion per file,<br/>aggregate summary</i>"]:::new
    IJ["⑥ ImportKpiWorkbookJob<br/>(loop per file)<br/><i>iterate files, last wins</i>"]:::mod
    W -- "Shrine cache JSON" --> FL
    FL -- "document ids" --> PV
    PV -- "verdict per file" --> DD
    DD -- "dedup warnings" --> AP
    FL -- "ordered documents" --> IJ
    click W "#①-upload-widget"
    click FL "#②-file-list"
    click PV "#③-per-file-validation"
    click DD "#④-cross-file-dedup"
    click AP "#⑤-aggregate-verdict-panel"
    click IJ "#⑥-import-job"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Upload widget | `kpi_multi_upload_controller.js` (new Stimulus) | Multi-file Uppy: upload, reorder, remove | On user interaction (Step 3) | Nothing — passes files to server | [card ①](#①-upload-widget) |
| ② | File list | `Document` model, `position` column (new) | Stores ordered KPI files on the report | On upload/reorder/remove | File order = dedup precedence | [card ②](#②-file-list) |
| ③ | Per-file validation | `KpiUploadValidate` (modified), `KpiWorkbookReader` (reused) | Runs dry-run for each file | On upload, re-check, submit gate | Per-file ok/errors/warnings | [card ③](#③-per-file-validation) |
| ④ | Cross-file dedup | `kpi_multi_upload_controller.js` (client-side) | Compares per-file verdict cells for same KPI+period+tag | After all files validated | Which file's value wins | [card ④](#④-cross-file-dedup) |
| ⑤ | Aggregate panel | `_multi_validation_panel.html.erb` (new partial) | Accordion per file + cross-file summary | On validation complete | Submit button enabled/disabled | [card ⑤](#⑤-aggregate-verdict-panel) |
| ⑥ | Import job | `ImportKpiWorkbookJob` (modified) | Iterates files in position order, calls reader per file | Background (Sidekiq) on submit | Last-file-wins overwrites | [card ⑥](#⑥-import-job) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Portco user
    participant W as ① Widget
    participant S as Server
    participant V as ③ Validate
    participant P as ⑤ Panel
    participant J as ⑥ Import Job
    U->>W: Upload File 1
    W->>S: POST to S3 cache
    S-->>W: Document id + position
    W->>S: POST validate_upload(file_data)
    S->>V: KpiUploadValidate.call(file 1)
    V-->>S: verdict_1
    S-->>P: Turbo Stream: replace panel
    U->>W: Upload File 2
    W->>S: POST to S3 cache
    S-->>W: Document id + position
    W->>S: POST validate_upload(file_data)
    S->>V: KpiUploadValidate.call(file 2)
    V-->>S: verdict_2
    S-->>P: Turbo Stream: replace panel
    Note over P: Client-side dedup ④ runs
    U->>S: Submit
    S->>V: Gate: validate all files
    V-->>S: all pass
    S->>J: ImportKpiWorkbookJob.perform_later
    J->>J: File 1 → extract_kpis
    J->>J: File 2 → extract_kpis (overwrites dupes)
    J-->>S: KPIs staged
```

**New page variant (report not yet saved):**

```mermaid
sequenceDiagram
    actor U as Portco user
    participant W as ① Widget
    participant S3 as S3 Cache
    participant S as Server
    participant V as ③ Validate
    participant P as ⑤ Panel
    U->>W: Upload File 1
    W->>S3: Uppy direct upload
    S3-->>W: Shrine cache JSON
    W->>W: Add to hidden fields array + render file row
    W->>S: POST validate_upload(file_data)
    S->>V: KpiUploadValidate.call(file_data)
    V-->>S: verdict_1
    S-->>P: Turbo Stream: replace panel
    U->>W: Upload File 2
    W->>S3: Uppy direct upload
    S3-->>W: Shrine cache JSON
    W->>W: Add to hidden fields array + render file row
    W->>S: POST validate_upload(file_data)
    S->>V: KpiUploadValidate.call(file_data)
    V-->>S: verdict_2
    S-->>P: Turbo Stream: replace panel
    U->>S: Save (form submit)
    S->>S: Create report + Documents from cache JSON array
```

### Lifecycles

N/A — no new status columns or lifecycles introduced. The existing `KpiReport.status` and `import_status` lifecycles are unchanged.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| KPI Report › Step 3 › Upload area | Single file upload widget | Multi-file list with add/remove/reorder | Portco user, fund admin |
| KPI Report › Step 3 › Validation panel | One verdict card | Accordion: one card per file + cross-file summary | Portco user, fund admin |
| KPI Report › Step 3 › XLSX preview | One file's sheet tabs | Currently-expanded file's sheet tabs | Portco user, fund admin |

**Main journey — upload 3 files and submit:**

```
┌────────────────────────────────────────────────────────────────┐
│  3. Upload & Validate KPIs                                      │
│                                                                  │
│  ┌─ Files ①② ──────────────────────────────────────────────────┐│
│  │  ≡  Income_Statement_Q3.xlsx  (45 KB)            ✓  ✕       ││
│  │  ≡  Balance_Sheet_Q3.xlsx     (32 KB)            ✓  ✕       ││
│  │  ≡  Cash_Flow_Q3.xlsx         (28 KB)            ✓  ✕       ││
│  │                                                              ││
│  │  [+ Add another file]                                        ││
│  └──────────────────────────────────────────────────────────────┘│
│                                                                  │
│  ┌─ KPI workbook check ③⑤ ─────────────── [Re-check all] ─────┐│
│  │  ▸ Income_Statement_Q3.xlsx            12 KPIs · 0 errors    ││
│  │  ▸ Balance_Sheet_Q3.xlsx                8 KPIs · 0 errors    ││
│  │  ▸ Cash_Flow_Q3.xlsx                    5 KPIs · 0 errors    ││
│  │                                                              ││
│  │  ── Cross-file summary ④ ──                                  ││
│  │  Total: 25 KPIs across 3 files                               ││
│  │  ⚠ Revenue (Apr-26, Actual): in Files 1 & 3                 ││
│  │    → File 3 value (₹12.5 Cr) will be used                   ││
│  └──────────────────────────────────────────────────────────────┘│
└──────────────────────────────────────────────────────────────────┘
```

| Step | The user... | They see |
|---|---|---|
| 1 | Drags Income_Statement.xlsx onto the upload area | File appears in list with spinner → green check after validation |
| 2 | Clicks "Add another file", selects Balance_Sheet.xlsx | Second file added below first, validated independently |
| 3 | Repeats for Cash_Flow.xlsx | Third file added; cross-file summary appears |
| 4 | Sees dedup warning for Revenue | Warning in summary section — info only, not blocking |
| 5 | Clicks Submit | All files re-validated at gate; import starts in background |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams) | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KPI Report form Step 3 | form step | Existing `_form.html.erb` Step 3 | Same as today | N/A (wizard steps) | Per-file validation: Turbo Stream replaces `#kpi_validation_panel`; file list: Stimulus-managed DOM | N/A | N/A | Add file, Remove file, Re-check all | Tooltip on "Add another file": "Upload separate Excel files for each financial statement" | Same as today |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Multiple Document records with name "KPIs" on the same KpiReport | Reuses existing polymorphic Document; no new join table |
| D2 | Add `position` column to `documents` table | Deterministic file order needed for dedup precedence and import sequence |
| D3 | Per-file validation, aggregate for submit gate | Keeps KpiWorkbookReader stateless per file; existing validation service needs minimal changes |
| D4 | Cross-file dedup computed client-side from per-file verdicts | Avoids a server round-trip and keeps verdicts independent and cacheable |
| D5 | Last-file-wins dedup at import time via overwrite | KpiWorkbookReader already overwrites existing unapproved KPIs for the same mapping+period — just call it in order |
| D6 | Max 10 files per report | Covers typical reporting sets; prevents S3/job abuse |

#### D1. Multiple Documents with name "KPIs"

- **Problem:** How to store multiple KPI files on one report? A new join table adds schema and policy complexity; a single Document with multiple attachments loses per-file identity.
- **Decision:** Allow multiple `Document` records with `name: "KPIs"` and `owner: KpiReport`. Each file is its own Document.
- **Why:**
  - `KpiReport.has_many :import_uploads` already allows multiple Documents — the `.first` call in the job is the only single-file assumption
  - Each Document has its own `id`, `file` (Shrine), `created_at` — per-file validation can key on `document.id`
  - No new tables, no new policies — `DocumentPolicy` already scopes by entity
- **Not chosen:** A new `KpiReportFile` join model — because Document already serves this role; adding a parallel track would duplicate file management, Shrine plumbing, and access control.
- **Where:** `Document` model, `ImportKpiWorkbookJob`, `KpiUploadValidate`

#### D2. Position column on documents

- **Problem:** File order must be deterministic (for dedup precedence and import sequence) and must survive page reloads and draft saves. `created_at` ordering is fragile (same-second uploads) and can't be reordered.
- **Decision:** Add a nullable `position` integer column to `documents`. KPI file documents use it; other documents ignore it (nullable, no `acts_as_list` globally).
- **Why:**
  - A position column is the standard Rails pattern for ordered lists (`acts_as_list` or manual)
  - Nullable: existing documents get `nil` and behave exactly as before
  - Only KPI file management code reads/writes `position` — no impact on other document workflows
- **Not chosen:** Store order as a JSON array on `kpi_report.validation_result` — because the import job also needs the order, and reading order from a JSON blob on a different record is fragile.
- **Where:** `documents` table (migration), `Document` model (scope), `kpi_multi_upload_controller.js` (reorder PATCH)

#### D3. Per-file validation, aggregate at display

- **Problem:** Should the validator merge all files into one verdict, or produce one verdict per file?
- **Decision:** One `KpiUploadValidate.call` per file. The aggregate verdict (for the submit gate) is the intersection: blocked if any file has errors.
- **Why:**
  - Keeps `KpiWorkbookReader` unchanged — no cross-file state
  - Per-file verdicts let the UI show which file has errors (proposal requirement)
  - The submit gate calls `KpiUploadValidate` for each file and checks `errors?` on each — same pattern as today, just in a loop
- **Not chosen:** Merge at the reader level — because adding cross-file state to a 1,634-line parser is risky and hard to test.
- **Where:** `KpiUploadValidate` (loop), `KpiReportsController#validate_upload` (loop)

#### D4. Client-side cross-file dedup

- **Problem:** Cross-file dedup warnings require comparing per-file verdicts. Where does this comparison run?
- **Decision:** Client-side in the Stimulus controller, after all per-file verdicts are received.
- **Why:**
  - Per-file verdicts already include a `cells` array with `standard_kpi`, `parsed_period`, `tag` — the client can group by these keys
  - Avoids a separate server endpoint for "validate across files"
  - Dedup warnings are display-only (not stored) — they recalculate whenever the file list changes
- **Not chosen:** Server-side aggregation endpoint — because it would need to load all file verdicts, which are already on the client after per-file validation.
- **Where:** `kpi_multi_upload_controller.js`

#### D5. Last-file-wins at import time

- **Problem:** When File 1 and File 3 both have Revenue for Apr-26 Actual, which value is stored?
- **Decision:** File 3 wins because it has a higher position. The import job processes files in position order; `KpiWorkbookReader#extract_kpis` already overwrites unapproved KPIs for the same mapping+period+tag.
- **Why:**
  - No new dedup logic needed in the reader or job — the existing overwrite behavior does the right thing when files are processed in order
  - Users see this in the cross-file summary before submitting, so there's no surprise
  - Reorder to change precedence — intuitive and reversible
- **Not chosen:** Refuse import when duplicates exist — because duplicates are common (Revenue in both IS and CF) and not always wrong; forcing users to remove them adds friction.
- **Where:** `ImportKpiWorkbookJob` (file loop order)

#### D6. Maximum 10 files

- **Problem:** How many files can be attached?
- **Decision:** 10 files per KPI report.
- **Why:**
  - Covers Income Statement, Balance Sheet, Cash Flow, plus segment breakdowns, budget sheets, and spares
  - Prevents S3 storage abuse and import job overload
  - The widget hides "Add another file" at the limit
- **Not chosen:** Unlimited — because a runaway upload (macro, bot) could create hundreds of Documents and a multi-hour import job.
- **Where:** `kpi_multi_upload_controller.js` (client-side cap), `KpiReportsController` (server-side cap)

#### D7. Client-side file collection on the New page

- **Problem:** On the New KPI Report page, the report has no id — the server can't create Documents for a report that doesn't exist yet. But users need to attach multiple files before saving.
- **Decision:** The Stimulus controller collects Shrine cache JSON references client-side in hidden fields (`kpi_report[kpi_file_data][]`). On form submission (create action), the controller creates Documents from the array in position order.
- **Why:**
  - Uppy already uploads to S3 cache before the form is saved — the cached-file JSON is the reference
  - The same pattern already works for single-file upload: `file_fields` stores cache JSON in a nested attribute, the model's `after_commit` picks it up
  - On the edit page (persisted report), `add_kpi_file` creates Documents immediately — both paths produce the same result
- **Not chosen:** Auto-save the report on first upload (creates a shell record) — because it would change the report lifecycle and could leave orphan reports if the user abandons the page.
- **Where:** `kpi_multi_upload_controller.js` (client-side state), `KpiReportsController#create` (Document creation from array)

**FAQ**

| Question | Answer |
|---|---|
| Why a position column on Document and not a separate ordering table? | Position is a single integer on an existing row; a separate table adds a join to every query and a new model to maintain. |
| Why not use `acts_as_list`? | We only need position for KPI file documents, not all documents. Manual management (set on create, renumber on reorder/remove) is simpler than adding a gem concern to Document globally. |

---

## 3. One card per box

### ① Upload widget

The Stimulus controller that manages multi-file upload: Uppy instances per file, the file list DOM, drag-to-reorder, and remove.

| Owns | Reads / receives | Produces |
|---|---|---|
| Uppy upload instances, file list DOM, drag handle events | Shrine cache JSON from Uppy, file metadata | Document creation requests (POST), reorder requests (PATCH), remove requests (DELETE) |

**Routes and build notes:**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/kpi_reports/:id/kpi_files` | `KpiReportsController#add_kpi_file` | Creates Document with name "KPIs", assigns position | Turbo Stream: append file row to list |
| PATCH `/kpi_reports/:id/reorder_kpi_files` | `KpiReportsController#reorder_kpi_files` | Updates positions from submitted order array | Turbo Stream: replace file list |
| DELETE `/kpi_reports/:id/kpi_files/:document_id` | `KpiReportsController#remove_kpi_file` | Destroys Document, renumbers remaining | Turbo Stream: remove file row, replace panel |

**Build notes:**
- Replaces the existing `file_fields("KPIs", ...)` call in `_form.html.erb` Step 3 with a new partial `_kpi_file_list.html.erb`
- Uses the same Uppy configuration as `single_upload_controller.js` (S3 cache, file type restrictions) — extended for multiple instances
- Drag-to-reorder via Stimulus `sortable` (SortableJS, already used in the app for mapping reorder)
- "Add another file" is hidden when file count reaches 10
- When zero files are attached, the UI shows the original single-file upload prompt (progressive disclosure)

**Two modes:**
- **New page (unpersisted report):** Files upload to S3 cache; Stimulus controller adds Shrine cache JSON to hidden fields array; file rows rendered client-side; Documents created on form save (create action)
- **Edit page (persisted report):** Files upload to S3 cache; `add_kpi_file` creates Documents immediately; file rows appended via Turbo Stream; validation triggered per-file

**Worked examples:** H1, H2, H3, E1, E2, X1

**FAQ**

| Question | Answer |
|---|---|
| Why a new Stimulus controller instead of extending single_upload_controller? | The single-file controller manages one Uppy instance and one hidden field. Multi-file needs a list, ordering, and per-file state — a different concern. The old controller stays for other upload widgets in the app. |
| Can a user upload the same file twice? | Yes — the system treats them as separate Documents. Dedup warnings will fire if both contain the same KPIs. |

---

### ② File list

The ordered collection of Document records attached to a KPI report as "KPIs" files.

| Owns | Reads / receives | Produces |
|---|---|---|
| Document records (name: "KPIs", owner: KpiReport), position values | Upload/reorder/remove events from ① | Ordered document ids for ③ validation and ⑥ import |

**Key query:**
- `kpi_report.documents.where(name: "KPIs").order(:position)` — the single source of truth for file order
- Existing code that did `.where(name: "KPIs").first` will continue to get the first file (position 1) for single-file reports

**Reorder logic:**
- Controller receives `document_ids: [5, 3, 7]` (new order)
- Updates each Document's position in a single transaction: `Document.transaction { ids.each_with_index { |id, i| Document.where(id:).update_all(position: i + 1) } }`

**Worked examples:** H1, H4, E3

**FAQ**

| Question | Answer |
|---|---|
| What happens to existing reports with one "KPIs" document and no position? | The position is nullable. Existing documents have `position: nil`. The import job falls back to `order(:position, :created_at)` — nil sorts first (or only), so the existing single file is processed as before. |

---

### ③ Per-file validation

The validation loop: one `KpiUploadValidate.call` per file, producing independent verdicts.

| Owns | Reads / receives | Produces |
|---|---|---|
| Validation loop, per-file verdict storage | Ordered document ids from ②, file data from Uppy cache | Per-file verdicts (Hash per document id) |

**How it changes:**
- `KpiUploadValidate` gains an optional `document_id:` parameter to validate a specific document
- `KpiReportsController#validate_upload` gains a `validate_all` mode: loops over all KPI documents, calls `KpiUploadValidate` per file, stores merged verdict
- `kpi_report.validation_result` changes shape from one verdict Hash to `{ files: { doc_id => verdict, ... }, aggregate: { ok:, errors_count:, ... }, dedup_warnings: [...] }`
- The submit gate checks `aggregate.ok` instead of `verdict['ok']`

**Backward compatibility:**
- A single-file report with the old-format `validation_result` (a flat verdict Hash) is still valid — the panel checks for the `files` key; if absent, renders the old single-file panel
- New uploads always write the new format

**Worked examples:** H1, H2, H5, E4, X2

**Cross-file period downgrade:**

In single multi-tab file mode, `KpiWorkbookReader` finds the requested period across all sheets in one pass. In multi-file mode, each file is validated independently — a Balance Sheet with only yearly columns would get a hard `requested_period_missing` error even when the Income Statement file has the requested quarterly column.

After all per-file validations complete, `KpiUploadValidate#downgrade_cross_file_period_errors` runs a cross-file pass:
- If **any** file has the requested period (no `requested_period_missing` error), the error is downgraded to an acknowledgeable **warning** in files that don't have it. The warning message is appended with "(another uploaded file covers this period)."
- If **no** file has the requested period, all errors remain — the portco must upload a file with the correct period.

This ensures multi-file behaves the same as multi-tab for period coverage: the portco IS providing the requested data, just spread across files.

**FAQ**

| Question | Answer |
|---|---|
| Does validation run in parallel for multiple files? | No — sequential per file. Each validation is 1-3 seconds; 10 files = 10-30 seconds worst case, which is acceptable for a background re-check. The initial upload validates one file at a time as the user adds them. |
| Why downgrade period errors across files? | A single multi-tab file finds the requested period across all sheets. Multi-file should behave the same — the portco provides the data spread across files. The Balance Sheet may only have yearly data, but the Income Statement covers the requested quarter. |
| Does this affect single-file validation? | No. The downgrade only runs when `file_verdicts.size >= 2`. Single-file validation is unchanged. |

---

### ④ Cross-file dedup

Client-side logic that compares per-file verdict cells to find duplicates across files.

| Owns | Reads / receives | Produces |
|---|---|---|
| Dedup comparison logic | Per-file verdict cells arrays from ③ | Dedup warnings (displayed in ⑤) |

**How it works:**
- After each per-file validation completes, the Stimulus controller collects `cells` arrays from all file verdicts
- Groups by `(standard_kpi, parsed_period, tag)` — any group with cells from 2+ files is a duplicate
- For each duplicate, the file with the highest position wins — the warning names both files and the winning value
- Dedup warnings are injected into the aggregate panel DOM — not sent to or stored on the server

**Worked examples:** H3, E5, E6

**FAQ**

| Question | Answer |
|---|---|
| Why not compute dedup server-side? | The per-file verdicts are already on the client (from Turbo Stream responses). Computing dedup there avoids an extra request and keeps the server stateless per file. |
| What if the user reorders files after dedup? | Dedup warnings recalculate — only the "winning file" label changes, not the per-file verdicts. |

---

### ⑤ Aggregate verdict panel

The UI that shows per-file validation cards and the cross-file summary.

| Owns | Reads / receives | Produces |
|---|---|---|
| Panel DOM, accordion state, submit gate | Per-file verdicts from ③, dedup warnings from ④ | Submit button enabled/disabled |

**How it changes:**
- New partial `_multi_validation_panel.html.erb` replaces `_validation_panel.html.erb` when multiple files are attached
- Renders an accordion: one collapsible card per file (collapsed by default; expanded if errors)
- Each card reuses the existing `_validation_panel.html.erb` content (cell table, errors, warnings) — extracted into a sub-partial `_file_verdict.html.erb`
- Cross-file summary section at the bottom (total KPIs, dedup warnings)
- Submit button disabled when any file has errors, with message naming the blocking file(s)

**Worked examples:** H1, H5, E7, X3

**FAQ**

| Question | Answer |
|---|---|
| Does the XLSX preview show all files at once? | No — it shows the currently-expanded file's sheets. Expanding a different file's accordion card switches the preview. |
| What happens when a file is removed? | Its accordion card is removed via Turbo Stream; dedup warnings recalculate; submit gate re-checks. |

---

### ⑥ Import job

The background job that iterates files in position order and calls the reader per file.

| Owns | Reads / receives | Produces |
|---|---|---|
| File iteration loop, aggregate error handling | Ordered documents from ②, mappings, user, portfolio company | Unapproved KPIs (via KpiWorkbookReader), import verdict |

**How it changes:**
- `ImportKpiWorkbookJob#run_import` changes from `kpi_report.documents.where(name: "KPIs").first` to `.where(name: "KPIs").order(:position, :created_at)`
- Iterates each document, calling `KpiWorkbookReader.new(...).extract_kpis` per file
- Accumulates errors/warnings across all files
- `KpiWorkbookReader#extract_kpis` already handles the overwrite: for the same mapping+period+tag, the later call's KPI row replaces the earlier one (unapproved KPIs are looked up by `investor_kpi_mapping_id` + `kpi_report_id`)
- Post-import processing (cumulation, percentage change, journey) runs ONCE after all files are processed
- The aggregate verdict stored on the report is the merged result keyed by document id

**Error handling:**
- If File 2 of 3 fails with errors, Files 1's KPIs are already written (extract_kpis writes as it goes)
- The job continues to File 3 — partial import is better than losing all data
- The aggregate verdict marks the report as having errors; the fund sees which file failed
- The existing `rescue StandardError => e` with `reopen_after_failed_import!` still applies — a crash (not a parser error) reopens the report

**Worked examples:** H1, H6, E8, X4

**FAQ**

| Question | Answer |
|---|---|
| Why process files sequentially and not in parallel? | Sequential ensures deterministic overwrite order (last-file-wins). Parallel would race on the same KPI rows. The job runs in Sidekiq — 10 files takes seconds, not minutes. |
| What if one file crashes (exception, not parser error)? | The existing rescue block catches it, reopens the report. KPIs from earlier files are already committed (each extract_kpis runs in its own implicit transaction). |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace startups_kpis {
        class KpiReport {
            <<Model>>
            +documents() Document[]
            +kpi_files() Document[]
            +validation_result JSON
        }
        class ImportKpiWorkbookJob {
            <<Job>>
            +perform(kpi_report_id, user_id)
            -run_import(kpi_report_id, user_id, update_existing_kpis)
            -import_file(kpi_report, document, kpi_mappings, user, portfolio_company)
        }
        class KpiUploadValidate {
            <<Service>>
            +call(kpi_report:, user:, file_data:, document_id:)
            -resolve_source()
            -run_reader()
            -persist_verdict()
        }
        class KpiWorkbookReader {
            <<Service>>
            +validate() Hash
            +extract_kpis()
        }
    }
    namespace core_documents {
        class Document {
            <<Model>>
            +position Integer?
            +name String
            +owner_type String
            +owner_id Integer
        }
    }
    namespace javascript {
        class KpiMultiUploadController {
            <<Stimulus>>
            +addFile()
            +removeFile()
            +reorderFiles()
            -computeDedup()
        }
    }
    KpiReport "1" --> "*" Document : has_many import_uploads
    KpiReport "1" --> "1" ImportKpiWorkbookJob : after_commit
    ImportKpiWorkbookJob --> KpiWorkbookReader : calls per file
    KpiUploadValidate --> KpiWorkbookReader : calls per file
    KpiMultiUploadController --> KpiUploadValidate : triggers via controller
```

### Data model and schema changes

```mermaid
erDiagram
    kpi_reports ||--o{ documents : "owner (polymorphic)"
    documents {
        bigint id PK
        bigint entity_id FK
        string name "e.g. KPIs"
        string owner_type "KpiReport"
        bigint owner_id FK
        integer position "NEW — nullable"
        bigint user_id FK
        datetime created_at
    }
```

**Indexes:** `index_documents_on_owner_type_and_owner_id` (existing) — no new index needed; position queries always also filter by owner + name, which the existing index covers.

**Schema changes**

**`documents`** (modified): adds an ordering column for KPI multi-file upload.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `position` | Added: integer, nullable, default nil | Determines file order and dedup precedence for KPI files. Nullable so existing documents are unaffected. |

**Changes to existing models:**
- `Document` gains a scope: `scope :kpi_files, -> { where(name: "KPIs").order(:position, :created_at) }`
- `KpiReport` gains a convenience method: `def kpi_files; documents.kpi_files; end`

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① Widget → ② File list | POST with Shrine cache JSON → Document created with position | Widget calls server on each upload |
| ① Widget → ③ Validation | POST validate_upload with file_data → Turbo Stream verdict | Widget triggers after upload completes |
| ② File list → ⑥ Import job | `kpi_report.kpi_files` (ordered) → iterate | Job reads on perform |
| ③ Validation → ④ Dedup | Per-file verdict cells → client-side grouping | Stimulus controller reads from DOM data attributes |
| ④ Dedup → ⑤ Panel | Dedup warnings → injected into panel DOM | Same Stimulus controller |
| ⑤ Panel → submit button | `aggregate.ok` → enabled/disabled | Panel data attribute read by wizard step JS |

### Notifications

No new notifications. The existing `notify_fund_of_submission!` fires once after all files are imported — same as today. The `EntityMailer.send_report` email already includes a summary of errors/warnings — it now includes errors from all files, keyed by filename.

**Backward-compat: submitted_notification mailer.** The `KpiReportsMailer#submitted_notification` template reads `validation_result.dig('summary', 'cells_ok')` to show "Staged for your review: N values across M KPIs." The multi-file verdict structure moves per-file summaries under `files[doc_id]['summary']` — the top-level `summary` key no longer exists. `ImportKpiWorkbookJob#build_merged_verdict` must aggregate `cells_ok` and `kpis_found` across all per-file summaries and expose them at a top-level `summary` key so the mailer (and the fund show page, which reads the same path) continue working without template changes.

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Import errors/warnings email | `ImportKpiWorkbookJob` completes with errors | Uploading user | Email | No | On | Yes — per job run |
| Fund submission notification | `notify_fund_of_submission!` | Fund's KPI-tagged employees | Email + in-app | Yes (CustomNotification) | On | Yes — per report submission |

### Cross-cutting concerns

#### Transactions and queries

- **Upload:** Each `Document.create` is its own transaction — no batch write needed
- **Reorder:** `Document.transaction { ... update_all ... }` — one transaction for all position updates (max 10 rows)
- **Validation:** Each `KpiUploadValidate.call` is independent — no cross-file transaction
- **Import:** Each `KpiWorkbookReader#extract_kpis` writes within its own implicit transaction (each KPI upsert is `find_or_initialize_by` + save). No wrapping transaction across files — partial import is acceptable and preferable to all-or-nothing

#### Exception handling and monitoring

| Failure mode | Who is alerted | Channel | Detail |
|---|---|---|---|
| Upload fails (S3 error) | User sees Uppy error | UI toast | Uppy's built-in error handling |
| Validation fails (Roo can't open file) | User sees per-file error in panel | UI panel | KpiWorkbookReader catches and reports as verdict error |
| Import job crashes | User gets error notification; report reopened | Email + in-app toast | Existing `rescue StandardError` in ImportKpiWorkbookJob |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `app/packs/startups/kpis/` — views, controller actions, Stimulus | Existing KPI pack | kpis pack |
| 2 | Thin controllers, skinny models | Controller actions (add/remove/reorder) are thin CRUD; validation stays in `KpiUploadValidate` (Trailblazer) | `validate_upload` action pattern | KpiReportsController |
| 3 | Single responsibility | Widget ① manages upload; validation ③ parses; dedup ④ compares; panel ⑤ displays | Existing separation of KpiWorkbookReader from controller | Each box |
| 4 | Reuse before you add | `KpiWorkbookReader` unchanged; `Document` model reused; `KpiUploadValidate` extended, not replaced; SortableJS reused for drag | `InvestorKpiMapping` uses SortableJS for reorder | ①②③ |
| 5 | Configuration as data | Max file count (10) is a constant on the controller, not a DB config | `KpiReport::WORKBOOK_FILE_TYPES` pattern | KpiReportsController |
| 6 | Explicit state machines | Not needed — no new statuses | — | — |
| 7 | Append-only audit | Not needed — file upload/remove is tracked by Document `created_at` / `destroyed_at` | — | — |
| 8 | Background work | Import stays in `ImportKpiWorkbookJob` (Sidekiq, queue: low, idempotent) | Existing job | ⑥ |
| 9 | Notifications | Existing `notify_fund_of_submission!` and `EntityMailer.send_report` unchanged | — | ⑥ |
| 10 | UI | New Stimulus controller for multi-file; Turbo Streams for panel updates; accordion uses Bootstrap collapse | Existing `kpi-xlsx-report` Stimulus pattern | ①⑤ |
| 11 | Queries and data | `kpi_report.kpi_files` is one query (WHERE + ORDER); no N+1 in validation loop (each file validated separately) | — | ②③ |
| 12 | AI | Not needed — no AI involvement | — | — |
| 13 | Rollout | Not needed — no per-entity flag; multi-file is universally available | — | — |
| 14 | YAGNI / DRY | No file-type classification, no mapping-to-file scoping, no cross-file merge in parser | — | All |

#### Performance

- **Upload:** One S3 PUT per file (Uppy direct upload) — same as today per file
- **Validation:** One `KpiUploadValidate.call` per file, sequential — 1-3 seconds each. For 10 files: ~30 seconds worst case. The initial upload validates files one at a time as the user adds them (no blocking wait)
- **Import:** `ImportKpiWorkbookJob` processes files sequentially — each `extract_kpis` is O(rows × columns × mappings). 10 files with 20 KPIs each ≈ 200 KPIs — well within the existing job's capacity
- **Reorder:** One UPDATE per file (max 10) in a transaction — negligible

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Step 3 file list | 1-10 files | ≤ 3 (documents WHERE + ORDER, kpi_report, portfolio_company) | `documents.where(name: "KPIs")` | None — simple list |
| Validate one file | 1 file | Same as today (≤ 15 per KpiUploadValidate call) | Existing preloads in KpiWorkbookReader | Same as today |
| Import job (all files) | 1-10 files × N KPIs | ≤ 15 per file + 2 for post-import | Existing: mappings loaded once, reused across files | Mappings loaded once outside the file loop |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | New controller actions (`add_kpi_file`, `remove_kpi_file`, `reorder_kpi_files`) call `authorize @kpi_report` — same `KpiReportPolicy` | KpiReportsController | H1 (upload), features/security scenario |
| 2 | Tenant isolation | Documents scoped by `kpi_report.entity_id`; `Document.entity_id` is readonly | Document model | E9 |
| 3 | Mass assignment | New actions accept only `file_data` (Shrine JSON), `document_id` (for remove), `document_ids` (for reorder) — no entity_id or status in params | KpiReportsController strong params | — |
| 4 | No code from data | N/A — no eval, send, or constantize on user input | — | — |
| 5 | Injection | N/A — no raw SQL; Shrine cache JSON validated for `storage: "cache"` only (existing check in KpiUploadValidate) | KpiUploadValidate | — |
| 6 | Background jobs | `ImportKpiWorkbookJob` takes `kpi_report_id` and `user_id`; reloads via `.find`; re-checks entity scope | ImportKpiWorkbookJob | — |
| 7 | Files and documents | Each uploaded file validated for type (`.xlsx/.xls/.csv` via Uppy + server-side Roo check); served via existing authorized Shrine URLs; max 10 files enforced server-side | KpiReportsController, KpiWorkbookReader | H1, E2 |
| 8 | AI / LLM | N/A — no AI involvement | — | — |
| 9 | Webhooks, tokens, links | N/A — no new tokens or links; magic link signing unchanged | — | — |
| 10 | Rate limiting and cost | Max 10 files per report (server-side check); existing rack-attack covers upload endpoint | KpiReportsController | E2 |
| 11 | Audit and logging | Document creation/deletion tracked by `Trackable` concern on Document; file count logged in import job | Document, ImportKpiWorkbookJob | — |
| 12 | Verification | Brakeman + bundler-audit clean; security scenario for direct request to add_kpi_file on another entity's report | features/security/ | New scenario |
| 13 | Stored paths and merge fields | N/A — no stored paths or merge fields | — | — |
| 14 | File names from data | Filenames from Shrine metadata used only for display (panel labels); never used as paths or executed | _multi_validation_panel | — |
| 15 | Hosts and URLs | N/A — no server-side URL fetching | — | — |
| 16 | Enforce at endpoint | 10-file cap and file-type check enforced at controller, not just in JS | KpiReportsController | E2 |
| 17 | Impersonation | N/A — no credential or token creation | — | — |
| 18 | Second person on money | N/A — KPIs are informational, not money transfers | — | — |
| 19 | Verification flags | N/A — no verification flags | — | — |
| 20 | Security events | N/A — file upload is not a security-sensitive action | — | — |
| 21 | PII and secrets | N/A — KPI files contain financial data, not PII; no new PII columns | — | — |
| 22 | Emails that carry access | N/A — no new emails with links | — | — |
| 23 | Front end | Filenames rendered via `textContent`, not `innerHTML`; no CDN scripts added (SortableJS already in app) | kpi_multi_upload_controller.js | — |
| 24 | Inbound and switch-on | N/A — no inbound webhooks or feature flags | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Evergreen Capital | Fund entity with KPI access |
| Investor (portco) | Healthify | 20 KPI mappings (Revenue, EBITDA, Net Profit, Total Assets, Total Liabilities, Cash from Ops, ...) |
| KpiReport | Q1 FY27 | as_of: 2026-06-30, period: Quarter, tag_list: Actual, status: link_sent |
| User (fund) | Fund Admin | entity: Evergreen Capital, enable_kpis: true |
| User (portco) | Portco CFO | Signed-id magic link user |
| File 1 | Income_Statement_Q3.xlsx | Revenue, EBITDA, Net Profit for Apr/May/Jun |
| File 2 | Balance_Sheet_Q3.xlsx | Total Assets, Total Liabilities, Net Worth for Apr/May/Jun |
| File 3 | Cash_Flow_Q3.xlsx | Cash from Ops, Cash from Investing, Cash from Financing for Apr/May/Jun; also has Revenue for Apr (duplicate) |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Upload single file | Report with no files | Portco uploads Income_Statement_Q3.xlsx | File appears in list, validated, 12 KPIs found, no errors | Single file upload and validation | kpi_multi_file_upload.feature |
| H2 | Upload second file | Report with 1 file | Portco clicks "Add another file", uploads Balance_Sheet_Q3.xlsx | Second file added at position 2, validated independently, 8 KPIs found | Add second file | kpi_multi_file_upload.feature |
| H3 | Cross-file dedup warning | Report with 3 files, Revenue in File 1 and File 3 | All 3 files validated | Dedup warning: "Revenue (Apr-26, Actual) in File 1 and File 3 — File 3 value used" | Cross-file dedup detection | kpi_multi_file_upload.feature |
| H4 | Reorder files | Report with 3 files | Portco drags File 3 to position 1 | Positions renumbered; dedup warning updates to show File 1 (new last) wins | File reorder changes precedence | kpi_multi_file_upload.feature |
| H5 | Submit with multiple files | Report with 3 files, all pass validation | Portco clicks Submit | Gate re-validates all; import job processes files 1→2→3; 25 KPIs staged; fund notified | Submit multi-file report | kpi_multi_file_upload.feature |
| H6 | Import dedup overwrites | File 1 has Revenue=12.5Cr, File 3 has Revenue=13.1Cr for same period+tag | Import job runs files in order | File 3's Revenue (13.1Cr) overwrites File 1's; final KPI value = 13.1Cr | Last-file-wins on import | kpi_multi_file_upload.feature |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Single file (backward compat) | Existing report with 1 file, position nil | Fund admin opens edit page | File shown in list; validation panel shows single-file format; no "Cross-file summary" | Single file backward compatibility | kpi_multi_file_upload.feature |
| E2 | Upload 11th file | Report with 10 files | Portco tries to upload another | "Add another file" hidden; server rejects with "Maximum 10 files" | Max file limit enforced | kpi_multi_file_upload.feature |
| E3 | Remove middle file | Report with 3 files at positions 1,2,3 | Portco removes File 2 | Remaining files renumbered to 1,2; dedup recalculates; validation panel updates | Remove file renumbers positions | kpi_multi_file_upload.feature |
| E4 | Same KPI in 2 files, different tags | File 1 has Revenue (Actual), File 2 has Revenue (Budget) | Both files validated | No dedup warning — different tags are separate KPIs | Different tags are not duplicates | kpi_multi_file_upload.feature |
| E5 | Same KPI in 2 files, different periods | File 1 has Revenue (Apr), File 2 has Revenue (May) | Both files validated | No dedup warning — different periods are separate entries | Different periods are not duplicates | kpi_multi_file_upload.feature |
| E6 | All files have same KPI | 3 files all have Revenue (Apr, Actual) | All validated | Dedup warning names all 3 files; last file (position 3) wins | Multi-way dedup resolution | kpi_multi_file_upload.feature |
| E7 | Remove last remaining file | Report with 1 file | Portco removes it | File list clears; original upload prompt appears; validation panel clears | Remove last file resets UI | kpi_multi_file_upload.feature |
| E8 | Draft save preserves files | Report with 3 files | Portco saves draft | All 3 documents persisted with positions; validation results preserved | Draft save with multiple files | kpi_multi_file_upload.feature |
| E9 | Fund admin uploads on behalf | Fund admin editing report | Admin uploads 2 files | Same multi-file widget; files validated and importable | Fund admin multi-file upload | kpi_multi_file_upload.feature |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | One file has errors, others clean | File 2 has #REF! error; Files 1 and 3 are clean | All validated | File 2 shows red badge; Submit disabled "1 file has errors"; user removes or fixes File 2 | Blocking error in one file | kpi_multi_file_upload.feature |
| X2 | Validation fails (corrupt file) | File 2 is a corrupt .xlsx Roo can't open | Validated | File 2 verdict: "Could not read workbook"; red badge; other files unaffected | Corrupt file handled per-file | kpi_multi_file_upload.feature |
| X3 | Import job crashes on file 2 | File 2 causes an unexpected exception during import | Import runs | File 1 KPIs already committed; job error caught; report reopened for portco; fund sees partial import warning | Import crash after partial import | kpi_multi_file_upload.feature |
| X4 | Upload to another entity's report | Attacker sends POST add_kpi_file to report they don't own | Server receives request | 403 Forbidden — `authorize @kpi_report` refuses | Unauthorized file upload refused | features/security/kpi_multi_file_security.feature |

### Testing

- **Cucumber only** — no RSpec tier for this change
- **Shared setup:** Factory for `KpiReport` with `portfolio_company` having 20 mappings; fixture Excel files for IS, BS, CF with known KPI values; a CF file with a duplicate Revenue row
- **Step files:** New `kpi_multi_file_upload_steps.rb` for upload/reorder/remove/dedup steps; reuse existing `kpi_onboarding_agent_steps.rb` for validation panel assertions
- **Feature files:** `kpi_multi_file_upload.feature` (H1-H6, E1-E9, X1-X3), `features/security/kpi_multi_file_security.feature` (X4)
- **Traceability:** Every scenario carries a comment naming its H/E/X ID

### Risks and open questions

- **Risk: validation_result format change** — existing code that reads `kpi_report.validation_result` as a flat Hash will break if it encounters the new `{ files: ... }` format → **Mitigation:** Check for `files` key; fall back to flat format for old data. Migration not needed — old verdicts are overwritten on next validation.
- **Risk: file ordering race condition** — two concurrent uploads could get the same position → **Mitigation:** Position assigned server-side in a transaction after checking max existing position. The window is small (one user uploading files sequentially) and the worst case is two files at the same position, which the import job handles by falling back to `created_at` order.
- **Risk: S3 cache expiry before save** — Shrine cache entries expire (typically 24 hours). If a user uploads files on the New page but doesn't save for a long time, the cache references become stale → **Mitigation:** Shrine's default cache expiry is well beyond a form session. The existing single-file upload has the same risk and it's never been an issue.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Should "Re-check all" validate files in parallel (Sidekiq jobs) for speed? | No — keep it sequential for simplicity. Revisit if 10-file validation takes too long in practice. | Deferred |

### Post-deploy steps

None — no env flags, rake tasks, or per-entity switches. Multi-file upload is universally available after deploy. Existing single-file reports continue to work without migration.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Start with the import job changes (⑥) — that's where last-file-wins happens. Then the validation loop (③). The UI (①⑤) is straightforward Stimulus + Turbo. |
| What's the riskiest part? | The `validation_result` format change — make sure all readers handle both old and new format. |
| What happens on the New page (before save)? | Files upload to S3 cache; the Stimulus controller tracks cache JSON in hidden fields; on save, the create action creates Documents from the array. The UI looks the same — file rows, validation, dedup all work. |
