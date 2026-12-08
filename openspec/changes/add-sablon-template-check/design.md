# Template Check — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Real class, method, table and path names live in the diagrams and tables.

> **Zoom one picture.** Part 1 draws the idea as one numbered picture. Part 2 redraws the same picture
> with real names. Part 3 has one card per box, in the same order. Part 4 is reference material.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Template file](#-template-file)
  - [② Field reader](#-field-reader)
  - [③ Rules](#-rules)
  - [④ Stored result](#-stored-result)
  - [⑤ Where people meet it](#-where-people-meet-it)
  - [⑥ Automatic fix](#-automatic-fix)
  - [⑦ Record check](#-record-check)
  - [⑧ Support Assistant](#-support-assistant)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A **rule-based checker** for Word templates that reads merge fields with the merge engine's (Sablon
  0.4.3) own field parser, so it agrees with what generation will actually do.
- Its result is **stored per template file** and shown at four places: the upload form, a card on the
  template page, document generation, and the Support Assistant.
- A **rule-based fixer** the Support Assistant may run after an overwrite warning; it follows the
  "Fix Me" precedent (a document derived from a template, a content gate) without reusing its AI loop.

### The idea in one picture

```mermaid
flowchart LR
    T["① Template file<br/>Word file with «fields»"]
    R["② Field reader<br/>finds every field like<br/>the merge engine does"]
    C["③ Rules<br/>10 checks → problems<br/>with where + fix"]
    S["④ Stored result<br/>one result per file"]
    W["⑤ Where people meet it<br/>upload · card ·<br/>generation · Fix Me"]
    F["⑥ Automatic fix<br/>rule-based, words<br/>never change"]
    K["⑦ Record check<br/>conditions for one<br/>commitment / KYC / fund"]
    A["⑧ Support Assistant<br/>explains; fixes after<br/>an overwrite warning"]
    T -- "the file" --> R
    R -- "fields + lines" --> C
    C -- "problems" --> S
    S -- "latest result" --> W
    R -- "conditions" --> K
    K -- "Yes / No per<br/>condition" --> A
    S -- "problems" --> A
    A -- "preview /<br/>apply" --> F
    C -- "fixable ones" --> F
    F -- "fixed file" --> T
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph FILE["One template file"]
        MF["Merge field"] --> VF["Value field «=x»"]
        MF --> BF["Block field «x:if» …"]
        BF --> SEC["Section"]
        BF --> CL["Control line"]
    end
    subgraph CHECK["The check"]
        RU["Rule (1–10)"] --> PR["Problem"]
        PR --> SEV["Stops generation / warning"]
        PR --> AF["Auto-fixable?"]
    end
    subgraph STORE["What is kept"]
        TC["Template check<br/>(one per file)"]
    end
    subgraph FIX["Fixing"]
        PV["Fix preview<br/>+ overwrite warning"] --> AP["Fix apply"]
        AP --> BC["Before-fix copy"]
    end
    FILE --> CHECK --> STORE
    STORE --> FIX
```

- **One template file** holds merge fields; block fields make sections and live on control lines.
- **The check** applies the rules and produces problems, each with a severity and a fixable flag.
- **What is kept** is one append-only row per checked file; **fixing** is a two-step preview/apply
  that keeps the old file.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Template | A `Document` with `template = true` whose file is merged by Sablon | "FATCA check" (doc 14380) | `documents` |
| Merge field | A Word field whose code is `MERGEFIELD <expr> \* MERGEFORMAT` | `=capital_commitment.investor_name` | The .docx |
| Expression | The text Sablon reads from a merge field (no spaces) | `investor_kyc.custom_fields.compare_ubo_no_gteq_3:if` | The .docx |
| Value field | An expression starting `=`; Sablon prints its value | `=fund.name` | The .docx |
| Block field | An expression ending in a keyword that opens/closes a section | `x:if`, `x:endIf`, `x:each(r)` | The .docx |
| Keyword | One of Sablon 0.4.3's operations | `:if :elsif :elsIf :else :endIf :each(x) :endEach @x:start @x:end comment endComment` | Not stored |
| Section | The content between a block start and its end | UBO 3 page | Not stored |
| Multi-line section | Start and end fields in different paragraphs (or table rows) | `gteq_3:if` … `gteq_3:endIf` | Not stored |
| Control line | The paragraph (or table row) holding a block field of a multi-line section; Sablon deletes it | "Date: Place: «…:endIf»" | Not stored |
| Rule | One of the 10 checks (proposal › Validation Rules) | Rule 1 — `=` on a block field | `SablonTemplateCheck::RULES` |
| Problem | One rule broken by one field: rule, field, where, fix, stops?, fixable? | "Rule 1, `=…gteq_3:if`, after 'Entity 2', delete '='" | `template_checks.result` |
| Stop problem | A problem that makes Sablon fail or lose a section (rules 6, 8, 9) | Section with no end | `template_checks.stop_count` |
| Warning problem | Any other problem; generation continues | Rule 3 `investor_kyc.PAN` | `template_checks.problem_count` |
| Template check | One stored result for one template file | status `problems`, 7 problems | `template_checks` |
| Record check | Evaluating a template's expressions against one record's merge data | `gteq_3` → No for D1234 | Not stored |
| Merge data | The context hash a generator passes to Sablon | `{capital_commitment:, investor_kyc:, fund:, …}` | Not stored |
| Fix preview | The fix worked out on a scratch copy + an app-written overwrite warning + a signed reference | "6 changes, 12 generated, 2 e-sign" | Not stored (signed token) |
| Fix apply | Running the previewed fix on the live template after "yes, overwrite" | Template 14380 file replaced | `template_checks` (`source: fix`) |
| Before-fix copy | A non-template `Document` holding the old file | "FATCA check (before fix 08/12/2026 14:35)" | `documents` |
| Words outside fields | The document's text with every field's display text and every literal «…» token removed, as a word list | 1,378 words | Not stored |

#### Control line — why text near a block field disappears

- **What:** for a multi-line section Sablon's `ParagraphBlock`/`RowBlock` removes the start and end
  paragraph (or row) after processing, whatever else they hold.
- **Why it matters:** text there never prints; a second block field there is detached from the
  document, so its section loses its start — Sablon then either crashes (`next_element` on nil) or
  keeps the section regardless of its condition.

| Kind | Where the fields are | What Sablon removes | Example |
|---|---|---|---|
| Inline section | start and end in the same paragraph | only the two fields | "Dear «x:if»Mr «x:endIf»Rao" |
| Paragraph section | different paragraphs | both whole paragraphs | «x:if» on its own line … «x:endIf» |
| Row section | different table rows | both whole rows | loop over remittances |

**What it does NOT cover:** value fields (`=x`) — Sablon replaces only the field, never its line.

```mermaid
sequenceDiagram
    participant D as document.xml
    participant S2 as Section gteq_2
    participant S3 as Section gteq_3
    D->>S2: start para 116, end para 199
    D->>S3: start para 199 (same), end para 279
    S2->>D: evaluate true, keep body, remove paras 116 and 199
    Note over S3: its start field went with para 199
    S3->>D: evaluate false, body empty, remove only para 279
    D-->>D: UBO 3 content (paras 200–278) stays
```

**Rules**
- A block field of a multi-line section must be alone on its line (rule 9 for another block field,
  rule 10 for text).
- Inline sections are exempt.

#### Fix preview and apply — the overwrite warning

- **What:** the Support Assistant's fix is two calls of one chat tool: `preview` (scratch copy only,
  returns the warning and a signed reference) and `apply` (needs that reference).
- **Why:** the user asked for a warning before the live template is overwritten, and the warning must
  not depend on the AI choosing to show it.

| Step | Trigger | What happens | Example |
|---|---|---|---|
| Preview | User asks to fix | Fixes worked out on a scratch copy; nothing saved; warning + reference returned | "6 changes · 12 generated · 2 e-sign" |
| Apply | User replies "yes, overwrite" | Reference verified; fix rerun on the live file; copy + replace | 14380 replaced, copy 14390 |
| Refused | Old/used/other-user/other-chat reference, or file changed | Nothing saved; assistant previews again | "Preview expired — here is a fresh one" |

**What it does NOT cover:** fixes that need a person (rules 6, 7, 8, `:unless`, unreadable names,
table-row control lines) — explained only.

```mermaid
sequenceDiagram
    actor M as Meera
    participant A as Support Assistant
    participant T as Fix tool
    participant X as SablonTemplateFixer
    M->>A: fix the FATCA check template
    A->>T: preview(document_id 14380)
    T->>X: fix scratch copy
    X-->>T: 6 changes, words 1378=1378
    T-->>A: warning text + reference (15 min)
    A-->>M: overwrite warning (verbatim)
    M->>A: yes, overwrite
    A->>T: apply(reference)
    T->>X: fix live file again
    T-->>A: replaced, copy 14390, 0 problems left
    A-->>M: what changed + links
```

**Rules**
- Reference = signed (purpose `:template_fix`), expires 15 min, bound to user id, chat session id,
  document id and file id; used once (unique `fix_nonce`).
- Apply re-authorizes `DocumentPolicy#update?` and re-runs the fixer on the current file; if the
  current file id differs from the reference's, it is refused.
- Decline = the assistant simply doesn't call apply; the reference expires.

### Walkthrough: one example, start to finish

**Setup:** Golden Angels (entity 18), Fund "Alpha AIF I", template "FATCA check" (Word, 64 fields,
7 problems: 4 `=`-on-condition fields, 1 shared control line, 2 lines with text beside a block field), commitment D1234 Delta LLP (KYC `ubo_no` "2"),
12 documents already generated from the template, 2 of them out for e-signature. Meera = fund manager
(may edit the template).

Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not started · ✗ refused.

```mermaid
timeline
    title FATCA check, 08/12/2026
    14:00 : Meera uploads FATCA check (refused, 7 problems)
    14:05 : Backfill already flagged the old copy on Fund 2
    14:10 : Generation for Fund 2's copy warns once
    14:30 : Meera asks the Support Assistant why page 4 printed
    14:33 : Preview shows the overwrite warning
    14:35 : Meera says yes, overwrite and template fixed
    14:40 : Regenerate D1234 gives 5 pages
```

**Phase A — upload**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 14:00 | Meera saves the new template | the field reader (②) reads 64 fields; the rules (③) find 7 problems | Upload&nbsp;✗<br>Card&nbsp;○ |
| 2 | 14:00 | Form shows 7 rows | `Document#template_fields_check` adds the error; nothing saved (④ untouched) | Same as row 1 |

**Phase B — generation of an old copy (Fund 2, uploaded before release)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 3 | 14:05 | Backfill (run at release) had stored a result | stored result (④): `problems`, 6 warnings, 0 stops (the Fund II copy has no shared line) | Card&nbsp;⚠&nbsp;6 |
| 4 | 14:10 | Fund 2 run for 10 commitments | generation (⑤) reads ④ once; warns once | 10&nbsp;generated<br>**1&nbsp;warning** |

**Phase C — Support Assistant**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 5 | 14:30 | "Why did page 4 print for Delta LLP?" | the assistant (⑧) loads the guide, calls the check lookup with D1234; record check (⑦) evaluates `gteq_2` Yes, `gteq_3` No | Answer:&nbsp;explains<br>offers&nbsp;fix |
| 6 | 14:33 | "Fix it" | ⑧ calls preview; automatic fix (⑥) on a scratch copy: 6 changes, 1,378 = 1,378 words | **Warning&nbsp;shown**<br>Template&nbsp;unchanged |
| 7 | 14:34 | Priya uploads a new file to the same template (mistake) | file id changes | Same as row 6 |
| 8 | 14:35 | "yes, overwrite" | apply refused: file id differs → ⑧ previews again for Priya's file | Apply&nbsp;✗<br>**Fresh&nbsp;warning** |
| 9 | 14:36 | "yes, overwrite" | apply: `update?` ✓, ⑥ fixes the live file, copy 14390 saved, file replaced, ④ new row `source: fix`, Priya notified | Template&nbsp;✓<br>Card&nbsp;✓&nbsp;0&nbsp;problems |

**Phase D — regenerate**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 10 | 14:40 | Generate for D1234 | ⑤ reads ④: clean; Sablon removes the UBO 3 section | 5&nbsp;pages&nbsp;✓ |

**Snapshot — row 6 (what Meera sees):** the overwrite warning box from the proposal
([C6a](proposal.md#what-you-see)).

**What to notice**
- One reader and one rule set serve upload, card, generation, fixer and assistant.
- Generation reads a stored result — it never parses the file per record.
- The overwrite warning is app-written and the apply is bound to the exact file previewed.
- The fixer re-runs on the live file at apply; the preview's scratch output is never saved.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Read fields like Sablon | Reuse `Sablon::Parser::MailMerge#parse_fields` + its `KEY_PATTERN` | [②](#-field-reader) |
| 2 | One rule set | `SablonTemplateCheck` is the only place the 10 rules live | [③](#-rules) |
| 3 | Store, don't recompute | One append-only `template_checks` row per checked file | [④](#-stored-result) |
| 4 | Stop only what breaks | Rules 6, 8, 9 skip the template; others warn once per run | [⑤](#-where-people-meet-it) |
| 5 | Words never change | The fixer's gate compares words outside fields | [⑥](#-automatic-fix) |
| 6 | Warning can't be skipped | Apply needs a signed, bound, single-use preview reference | [⑧](#-support-assistant) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users that worked before? | Only a new upload/replace of a template with problems. Stored templates keep generating except those with stop problems, which already failed or lost sections |
| Why not run the check on every generation? | It needs the file downloaded and parsed; the stored result is keyed by file id, so a new file is checked once |
| Why not let the AI edit the XML? | Non-deterministic and hard to test; the AI only decides when to call a rule-based fixer |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    T["① Document (template) + Shrine file<br/><i>the uploaded .docx</i>"]:::mod
    R["② SablonFieldReader<br/><i>fields, lines, sections</i>"]:::new
    C["③ SablonTemplateCheck<br/><i>applies RULES 1–10</i>"]:::new
    S["④ TemplateCheck (template_checks)<br/><i>one row per checked file</i>"]:::new
    W["⑤ Document validation · _template_check card<br/>TemplateCheckJob · DocGenJob gate<br/>DocxWorkspace<br/><i>where results are used</i>"]:::mod
    F["⑥ SablonTemplateFixer + DocxFieldBuilder<br/><i>rule-based fixes, word gate</i>"]:::new
    K["⑦ TemplateRecordCheck + TemplateContextRegistry<br/><i>evaluates for one record</i>"]:::new
    A["⑧ CheckDocumentTemplateTool · SupportAssistantFixTemplateTool<br/>FmCsChatProvider · LoadSkillTool · AnswerFilter<br/><i>explains and fixes</i>"]:::mod
    T -- "file.open" --> R
    R -- "FieldReading" --> C
    C -- "TemplateCheckResult" --> S
    S -- "Document#current_template_check" --> W
    R -- "block expressions" --> K
    K -- "RecordCheckResult" --> A
    S -- "result json" --> A
    A -- "preview / apply(ref)" --> F
    C -- "fixable problems" --> F
    F -- "fixed .docx" --> T
    click T "#-template-file" "Open card ①"
    click R "#-field-reader" "Open card ②"
    click C "#-rules" "Open card ③"
    click S "#-stored-result" "Open card ④"
    click W "#-where-people-meet-it" "Open card ⑤"
    click F "#-automatic-fix" "Open card ⑥"
    click K "#-record-check" "Open card ⑦"
    click A "#-support-assistant" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Template file | `Document` (`template`, `file_data`), Shrine `FileUploader` | Holds the .docx; gains `has_many :template_checks`, a validation and `current_template_check` | Upload, replace | Whether a save changes the file | [card ①](#-template-file) |
| ② | Field reader | `SablonFieldReader` | Opens document/header/footer parts; lists every field (valid or not), its paragraph/row, text before it, and literal «…» text | Called by ③, ⑦ | Which fields Sablon will see | [card ②](#-field-reader) |
| ③ | Rules | `SablonTemplateCheck`, `TemplateCheckResult`, `Problem` | Applies rules 1–10; counts values/conditions/loops | Upload, card, generation, backfill, assistant, fixer, Fix Me | Each problem's severity and fixability | [card ③](#-rules) |
| ④ | Stored result | `TemplateCheck` model, `template_checks` table | Append-only result per file id | After ③ runs (except preview) | Which result is current (file id match) | [card ④](#-stored-result) |
| ⑤ | Where people meet it | `Document#template_fields_check`, `documents/_template_check`, `TemplateChecksController#create`, `TemplateCheckJob`, `DocGenJob#template_check_gate`, `DocumentGeneratorBase#convert`, `DocxWorkspace#validate_sablon_expression!` | Refuse upload; show card; Check now; warn/skip at generation; Fix Me rules | Request, job | Refuse / warn / skip | [card ⑤](#-where-people-meet-it) |
| ⑥ | Automatic fix | `SablonTemplateFixer`, `DocxFieldBuilder` (moved out of `DocxWorkspace`) | Applies fixable rules to a copy, checks words, re-checks | Fix preview and apply | Accept or discard the fixed file | [card ⑥](#-automatic-fix) |
| ⑦ | Record check | `TemplateRecordCheck`, `TemplateContextRegistry`, `CapitalCommitmentDocGenerator.context_for`, `KycDocGenerator.context_for`, `FundDocGenerator.context_for` | Builds the merge data, evaluates each expression read-only | Check lookup with a record | Yes/No per condition; missing fields | [card ⑦](#-record-check) |
| ⑧ | Support Assistant | `CheckDocumentTemplateTool` (+ `document.yml` ontology), `SupportAssistantFixTemplateTool`, `FmCsChatProvider`, `LoadSkillTool(skills_dir:)`, `customer_support_agent/skills/document_templates.md`, `SupportAssistantAnswerFilter(keep_terms:)`, `TemplateFixedNotifier` | Lookup, guide, preview/apply, answer filter carve-out, uploader alert | Chat turn (Sidekiq `SupportAssistantTurnJob`) | When to offer/fix (AI); whether apply is allowed (app) | [card ⑧](#-support-assistant) |

### One run, end to end

The main path: upload refused → fixed through the assistant → generation clean.

```mermaid
sequenceDiagram
    actor M as Meera
    participant DC as DocumentsController
    participant D as Document
    participant CK as SablonTemplateCheck
    participant TC as TemplateCheck
    participant CS as FmCsChatProvider
    participant FT as SupportAssistantFixTemplateTool
    participant FX as SablonTemplateFixer
    participant J as CapitalCommitmentDocJob
    M->>DC: POST /documents (template, broken file)
    DC->>D: save
    D->>CK: call(file)
    CK-->>D: 7 problems
    D-->>DC: invalid (errors + result)
    DC-->>M: form with 7 rows
    Note over M: later, template stored before release
    M->>CS: why did page 4 print? fix it
    CS->>FT: preview(14380)
    FT->>FX: fix(scratch)
    FX-->>FT: 6 changes, words equal
    FT-->>CS: warning + ref
    M->>CS: yes, overwrite
    CS->>FT: apply(ref)
    FT->>FX: fix(live file)
    FT->>D: copy old file, attach new file
    FT->>TC: create(source fix, status clean)
    M->>J: Generate D1234
    J->>TC: current check for 14380
    TC-->>J: clean
    J-->>M: 5-page PDF
```

### Lifecycles

**Template check status of one template** (derived from the latest `template_checks` row whose
`file_id` equals the document's current file id):

```mermaid
stateDiagram-v2
    [*] --> NotChecked
    NotChecked --> Clean: check finds<br/>none
    NotChecked --> Problems: check finds<br/>some
    NotChecked --> Unreadable: file won't<br/>open
    Clean --> NotChecked: file replaced<br/>(no row yet)
    Problems --> NotChecked: file replaced<br/>(no row yet)
    Problems --> Clean: fix applied
    Unreadable --> NotChecked: file replaced
```

- Stored: each row's `status` (`clean | problems | unreadable`). Derived: `NotChecked` = no row for the
  current file id. A refused upload never creates a row.

**Fix reference** (not stored except the final apply row):

```mermaid
stateDiagram-v2
    [*] --> Previewed: preview
    Previewed --> Applied: apply within<br/>15 min, same file
    Previewed --> Expired: 15 min pass
    Previewed --> Stale: file replaced
    Previewed --> Used: apply twice
    Applied --> [*]
    Expired --> [*]
    Stale --> [*]
    Used --> [*]
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Documents › New / Edit (template, Word) | Saves any file | Refuses a file with problems; lists them | Uploader |
| Document page (Word template) | Fix Me card for some users | + Template check card, Check now | Anyone who may open it; Check now for editors |
| Generation toasts + error email | "Generated" even when wrong | + one warning per template; stop message | User who ran it |
| Need help? chat | Can't see templates | Check, explain, fix with overwrite warning | GP users with the Support Assistant |
| Bell | — | "Template fixed by Meera" | Template's uploader (if someone else) |

**Main journey — Template check card**

```
┌ Document: FATCA check ──────────────────────────────────────────────── [Fix Me] [Edit] ┐
│ ...existing document details card...                                                   │
└────────────────────────────────────────────────────────────────────────────────────────┘
┌ Template check ⓘ ────────────────────────────────────────── checked 08/12/2026 14:05 ①┐
│ ⚠ 6 problems found — documents from this template may contain wrong or placeholder ②  │
│   text.                                                                                │
│  #  Where ⓘ                        Field ⓘ                         Fix ⓘ          ③   │
│  1  "…Controlling Persons 2"       =investor_kyc.custom_fields…:if  Delete the "="     │
│  …                                                                                     │
│                                                                      [ Check now ] ④   │
└────────────────────────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the template page | when it was last checked (or "Not checked yet") |
| ② | reads the summary | ✓ green / ⚠ amber (`bg-warning-subtle`), counts |
| ③ | scans the rows | where, field, fix; tooltips explain each column |
| ④ | clicks Check now (editors) | card shows "Checking…", then the new result (Turbo stream) |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Template check card | show-page card | `documents/_fix_me` card on `documents/show` (`card shadow-sm border-0`) | unchanged (document page) | none | `turbo_stream_from [document, :template_check]`; Check now = stream replace of `#document_template_check` | none — counts in the summary line equal the rows | none | Check now button in the card footer (editors) | ⓘ on title + each column; "Not checked yet" empty state; What's next = "Fix in Word and replace the file, or ask the Support Assistant to fix it" | inherits page |
| Upload form error box | form error | `documents/_form` existing error area (`alert alert-danger`) | unchanged | none | full form re-render (422) as today | none | none | none | the summary line + "Alt+F9 shows field codes" | inherits FormCard |
| Chat answer | chat | `ai_chat/_answer` layout | n/a | n/a | existing session stream | n/a | n/a | n/a | warning box is a fenced block, rendered as-is | n/a |

- Check now answers `format.turbo_stream` (replace `#document_template_check` with "Checking…") with an
  HTML redirect fallback; the job broadcasts the final card.
- Badges: `bg-success-subtle text-success` (clean), `bg-warning-subtle text-warning` (problems),
  `bg-secondary-subtle text-secondary` (not checked).

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Read fields with Sablon's own parser | The check must agree with generation, not with our regex |
| D2 | One checker in `core/documents` | Every caller (core and ai packs) can reach it; rules live once |
| D3 | Append-only `template_checks` keyed by file id | Results are cheap to read, history kept, stale detection free |
| D4 | Refuse via a `Document` validation on file change | Covers form, API and imports; renames never re-checked |
| D5 | Generation gate once per template per run; stop only rules 6, 8, 9 | No live run halts for warning-only templates |
| D6 | Rule-based fixer with a words-outside-fields gate | Deterministic; splits change paragraph counts by design |
| D7 | Record check via a per-pack context registry | Reuses each generator's merge data without core → funds dependency |
| D8 | Check lookup on MCP; fix chat-only and web-only | Read is safe to share; the only write stays in the GP's own chat |
| D9 | Signed, bound, single-use preview reference | The overwrite warning cannot be skipped by the AI |
| D10 | Before-fix copy as a non-template Document; replace in place | Old file kept; generation never picks the copy |
| D11 | Generalise `LoadSkillTool` with `skills_dir:` | One skill loader for both assistants |
| D12 | Answer filter keeps only field names returned this turn | Field names must show; nothing else loosens |
| D13 | Keyword set = Sablon 0.4.3; fix `DocxWorkspace` | `:elseIf` is not a Sablon keyword |
| D14 | Backfill rake with dry run + `EXECUTE=1` | Ops pattern; per environment |
| D15 | Upload refusal always on — no switch | Required for every template (user, 2026-12-08) |

#### D1. Read fields with Sablon's own parser

- **Problem:** "is this a field?" has subtle answers — a field without `\* MERGEFORMAT` is skipped,
  `"=collected amount"` is skipped, split `instrText` runs are joined.
- **Decision:** `SablonFieldReader` calls `Sablon::Parser::MailMerge#parse_fields` for valid fields and
  uses `MergeField::KEY_PATTERN` to classify every other `MERGEFIELD` instruction as rule 4.
- **Why:**
  - Same answers as generation by construction.
  - A Sablon upgrade changes both together; the drift feature (Testing) catches behaviour changes.
- **Not chosen:** our own regex over `w:instrText` — it already disagreed in the staging prototype on
  split runs.
- **Where:** `SablonFieldReader`.

#### D2. One checker in core/documents

- **Problem:** five callers live in two packs (`core`, `ai`); `core` may not depend on `ai`.
- **Decision:** `SablonFieldReader`, `SablonTemplateCheck`, `SablonTemplateFixer`, `TemplateCheck` live
  in `app/packs/core/documents`; `ai` calls them.
- **Why:** rules in one place (proposal's design principle); Packwerk direction respected.
- **Not chosen:** a checker inside `DocxWorkspace` — `core` (validation, generation) could not use it.
- **Where:** `app/packs/core/documents/services`, `models`.

#### D3. Append-only template_checks keyed by file id

- **Problem:** the card, generation and the assistant all need "the current result" without
  re-downloading the file.
- **Decision:** new table `template_checks`; a row per check; current = latest row whose `file_id`
  equals `document.file.id` (Shrine storage id, new on every upload).
- **Why:**
  - Reading is one indexed query; a replaced file is automatically "Not checked".
  - History of checks and fixes for support.
- **Not chosen:** `documents.json_fields` (custom-field data, audited, shown in forms); computing on
  page load (download + parse per view).
- **Where:** `TemplateCheck`, `Document#current_template_check`.

#### D4. Refuse via a Document validation on file change

- **Problem:** templates are saved from the form, the JSON API, imports and onboarding.
- **Decision:** `validate :template_fields_check, if: :template_file_check_needed?` (template, .docx,
  `will_save_change_to_file_data?`); result memoised on the record, stored by `after_create_commit` /
  `after_update_commit`. **Changes an existing model — needs approval** (see Risks).
- **Why:** one hook covers every path; renames don't trigger it.
- **Not chosen:** controller-only check — API and imports would bypass it.
- **Where:** `Document`, `documents/_form` error partial.

#### D5. Generation gate once per template per run

- **Problem:** 8% of staging templates have warning problems; halting them would stop live call-notice
  runs; stop problems already fail or silently lose sections.
- **Decision:** `DocGenJob#template_check_gate(template)` memoised per template id: stop problems →
  skip that template for all records with one message; warnings → one warning at the end of the run;
  `DocumentGeneratorBase#convert` raises `TemplateCheck::Stopped` for generators outside `DocGenJob`
  when given `doc_template:`.
- **Why:** one message per template, not per record; no new failure for warning-only templates.
- **Not chosen:** stop on every problem (the original suggestion) — rejected by the user on 2026-12-08
  for live-run risk.
- **Where:** `DocGenJob`, `DocumentGeneratorBase`.

#### D6. Rule-based fixer with a words-outside-fields gate

- **Problem:** fixes must never change the agreement's words; splitting a control line changes the
  paragraph count, so `DocxWorkspace#validate_content_unchanged!` (paragraph and word counts) would
  reject every rule-9/10 fix.
- **Decision:** `SablonTemplateFixer` edits a copy (instruction text, keyword spelling, switch, field
  runs, paragraph splits), then compares `SablonFieldReader#words_outside_fields` before/after — equal
  list, in order — and re-runs the check.
- **Why:** deterministic and testable; the gate ignores field display text (which a fix legitimately
  changes, e.g. «=x:if» → «x:if») and paragraph breaks (which a split adds).
- **Not chosen:** the Fix Me agent loop — AI-edited XML; reuse of `DocxWorkspace`'s gate — wrong gate.
- **Where:** `SablonTemplateFixer`, `DocxFieldBuilder`.

#### D7. Record check via a per-pack context registry

- **Problem:** merge data is built inside generators in `funds` and `core`; the check lives in `core`.
- **Decision:** `TemplateContextRegistry.register(record_type) { |record| context }` — `funds` registers
  `CapitalCommitment` and `Fund`, `core` registers `InvestorKyc`; each block calls a class method
  extracted from the generator (`CapitalCommitmentDocGenerator.context_for`, `FundDocGenerator.context_for`,
  `KycDocGenerator.context_for`) which the generator itself now calls. Images are left out.
- **Why:** the generator and the check share one builder; no `core → funds` dependency.
- **Not chosen:** rebuilding merge data in the tool (drifts); `allocate.send(:prepare_context)` (private API).
- **Where:** `TemplateContextRegistry`, the three generators, `config/initializers` of each pack.

#### D8. Check lookup on MCP; fix chat-only and web-only

- **Problem:** the Support Assistant's data tools are MCP tools (shared with external AI clients); the fix
  is the first write.
- **Decision:** `check_document_template` is an ontology-generated MCP tool (`document.yml`); the fix is
  `SupportAssistantFixTemplateTool`, added only in `FmCsChatProvider#tools` when `channel == "web"`.
- **Why:** a read lookup helps external clients too; a write stays inside the GP's own session, never a
  long-lived MCP token or WhatsApp.
- **Not chosen:** fix as an MCP tool — any connected AI client could overwrite templates.
- **Where:** `CheckDocumentTemplateTool`, `McpToolRegistry`, `FmCsChatProvider`.

#### D9. Signed, bound, single-use preview reference

- **Problem:** the warning must precede every overwrite, even if the model is manipulated.
- **Decision:** preview returns `Rails.application.message_verifier(:template_fix)` token
  `{document_id, user_id, chat_session_id, file_id, nonce}` expiring in 15 min; apply verifies it,
  compares ids with the turn's user/session and the document's current file id, and — in the same
  transaction as the copy and the replace — inserts the `template_checks` row with `fix_nonce`
  (unique index); a second apply raises on the index and rolls back.
- **Why:** no new table; the DB enforces single use.
- **Not chosen:** an "Apply fix" button (the user chose direct replace); trusting the model to show the
  warning (soft control).
- **Where:** `SupportAssistantFixTemplateTool`, `template_checks.fix_nonce`.

#### D10. Before-fix copy and replace in place

- **Problem:** documents keep no file history.
- **Decision:** in one transaction: create `Document` (same entity, folder, owner, `template: false`,
  `owner_tag: nil`, `from_template: original`, name "<name> (before fix <l(time)>)", old file), attach
  the fixed file to the original (`file_attacher.attach`), save with an audit comment
  ("Fixed by <user> via the Support Assistant"), insert the `template_checks` row.
- **Why:** `template: false` + no owner tag keeps it out of every generation's template lists.
- **Not chosen:** a file-version table — new subsystem for one caller.
- **Where:** `SupportAssistantFixTemplateTool#apply`, `Document` (Trackable audit).
- **Built (2026-12-08):** the copy is created **without** `from_template` — with it, the copy would read as a
  generated document (`Document.generated`, `subject_to_approval?`, the template's `generated_documents` and
  the warning's own count). It is linked by `template_checks.before_fix_document_id` instead. Both files are
  uploaded straight to permanent storage, so the check row's `file_id` is final; on failure they are deleted.

#### D11. Generalise LoadSkillTool with skills_dir

- **Problem:** the LP assistant already loads markdown skills; the Support Assistant needs one.
- **Decision:** `LoadSkillTool.new(skills_dir:)` (default unchanged for LP); Support Assistant gets
  `LoadSkillTool.new(skills_dir: customer_support_agent/skills)`; the prompt names the one skill, so no
  `ListSkillsTool`.
- **Why:** one loader; LP behaviour unchanged.
- **Not chosen:** prompt text — every turn would pay for it.
- **Where:** `LoadSkillTool`, `FmCsChatProvider#system_prompt`.

#### D12. Answer filter keeps checked field names

- **Problem:** rule 5 of `SupportAssistantAnswerFilter` removes snake_case and backticked identifiers,
  i.e. every field name.
- **Decision:** `SupportAssistantAnswerFilter.new(..., keep_terms: -> { turn_field_names })`; exact
  occurrences are set aside like links (`KEEP_MARK`) before rules 4–5 and restored after. Terms come
  only from the two template tools' results in this turn.
- **Why:** narrowest possible carve-out.
- **Not chosen:** a general "allow «…»" rule — the model could wrap anything in guillemets.
- **Where:** `SupportAssistantAnswerFilter`, `FmCsChatProvider#answer_filter`.

#### D13. Keyword set = Sablon 0.4.3; fix DocxWorkspace

- **Problem:** `DocxWorkspace::VALID_SABLON_TAIL` and two tool descriptions list `:elseIf`, which Sablon
  (`els[iI]f`) does not accept, and accept `=` on block fields.
- **Decision:** `DocxWorkspace#validate_sablon_expression!` delegates to
  `SablonTemplateCheck.expression_problem(expression)`; descriptions say `:elsif`.
- **Why:** one keyword list.
- **Where:** `DocxWorkspace`, `DocxInsertMergeFieldTool`.

#### D14. Backfill rake

- **Decision:** `template_checks:backfill` (`ENTITY_ID=` optional) — dry run prints per-rule counts and
  template ids; `EXECUTE=1` stores rows (`source: backfill`). Read-only on files.
- **Why:** ops-as-rake-tasks pattern; per environment.
- **Where:** `lib/tasks/template_checks.rake`, `TemplateCheckBackfill`.

#### D15. Upload refusal always on

- **Problem:** should a switch let a region save templates with problems if the checker misjudges one?
- **Decision:** no switch — the check is required for every template upload and replace (user decision,
  2026-12-08). A checker bug is fixed in code.
- **Why:** a template with problems produces wrong documents; there is no valid reason to store one.
- **Not chosen:** an env kill switch (`warn` mode) — dropped by the user.
- **Where:** `Document#template_fields_check`.

**FAQ**

| Question | Answer |
|---|---|
| Why a new table rather than a column on documents? | History (checks and fixes), file-id keyed staleness, and no change to the audited documents row |
| Why is `file_id` enough to detect a changed file? | Shrine stores each upload under a new id; replacing the file always changes it |
| What if Sablon is upgraded? | The drift feature renders fixtures with Sablon and asserts the effects each rule predicts; it fails if behaviour changes |
| Why not stop generation on rule 10 (text lost)? | The document is still usable; the user is warned once per run |

---

## 3. One card per box

### ① Template file

The `Document` row and its Shrine file; gains the validation and the association.

| Owns | Reads / receives | Produces |
|---|---|---|
| `documents` row, file | Upload params, fixed file from ⑥ | Valid/invalid save; `current_template_check` |

- `template_file_check_needed?` = `template? && docx? && will_save_change_to_file_data?`.
- `docx?` = original filename ends `.docx` (case-insensitive) or mime type is Word OOXML.
- Validation opens the cached upload (`file.open`), calls ③, memoises `@template_check_result`, adds
  `errors.add(:file, …)` when there are problems.
- `after_save_commit :store_template_check` writes ④ with `source: upload`.

**Worked examples:** H1, H2, E1–E8, X1–X3 ([business-rules § 1](business-rules.md#1-upload-and-card--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Does an import of 200 documents get slower? | Only template .docx files are checked (~0.2–1 s each); imports rarely carry templates |
| What if the file can't be opened as a zip? | Status `unreadable`, one problem "The file is not a readable Word document"; refused |

### ② Field reader

Reads a .docx the way Sablon does and exposes what the rules need.

| Owns | Reads / receives | Produces |
|---|---|---|
| Parsing of `word/document.xml`, `header*.xml`, `footer*.xml` | File path or IO | `FieldReading`: fields (expression, part, paragraph index, row?, text before, valid?), invalid instructions, literal «…» runs, paragraphs, `words_outside_fields` |

```mermaid
flowchart TD
    A["open zip"] --> B["for each part:<br/>Nokogiri XML"]
    B --> C["MailMerge#parse_fields<br/>(valid fields)"]
    B --> D["walk fldChar begin…end<br/>+ fldSimple: join instrText"]
    D --> E{"matches<br/>KEY_PATTERN?"}
    E -- "no" --> F["invalid instruction<br/>(rule 4)"]
    B --> G["w:t runs outside fields<br/>matching «…»"]
    C --> H["field → ancestor w:p / w:tr,<br/>text before (60 chars)"]
```

- Text before = the paragraph's visible text up to the field, else the previous paragraph's last 60
  characters ("where" column).
- `words_outside_fields` = all `w:t` text not between a field's `separate` and `end`, split on
  whitespace, in document order, across parts.

**Worked examples:** E9–E12 ([business-rules § 2](business-rules.md#2-rules--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Are footnotes/endnotes read? | No — Sablon 0.4.3 processes only document, headers and footers |
| Why not use Sablon to render and diff? | Rendering needs merge data; the static check has none |

### ③ Rules

`SablonTemplateCheck.call(reading)` → `TemplateCheckResult`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `RULES` (1–10), keyword list, fix texts, severities, misspelling map | `FieldReading` | `TemplateCheckResult` (status, problems, summary counts); `expression_problem(expr)` for single expressions |

```mermaid
flowchart TD
    E["expression"] --> Q1{"starts with = ?"}
    Q1 -- "yes" --> Q2{"ends in a<br/>keyword?"}
    Q2 -- "yes" --> R1["rule 1"]
    Q2 -- "no" --> V["value field ✓"]
    Q1 -- "no" --> Q3{"known keyword?"}
    Q3 -- "yes" --> B["block field → stack"]
    Q3 -- "misspelt (:elseif,<br/>:endif, :unless…)" --> R2["rule 2"]
    Q3 -- "none" --> R3["rule 3"]
    B --> S{"pairing"}
    S -- "end, empty stack" --> R7["rule 7"]
    S -- "end ≠ top" --> R8["rule 8"]
    S -- "stack left at end" --> R6["rule 6"]
    S -- "multi-line pair" --> L{"control line<br/>alone?"}
    L -- "other block field" --> R9["rule 9"]
    L -- "other text" --> R10["rule 10"]
```

- Pairing mirrors `OperationConstruction#consume_multi_block`: `:elsif`/`:else` belong to the top `:if`
  of the same expression; `:endIf` must equal the top's expression.
- "Other text" ignores punctuation and whitespace only (staging prototype: no false positives).
- Table rows: rule 9/10 checked per `w:tr` for row sections; marked not auto-fixable.

**Worked examples:** H3, E9–E24, X4 ([business-rules § 2](business-rules.md#2-rules--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why is `:elsIf` accepted? | Sablon's pattern is `els[iI]f` |
| Is `:if(any?)` accepted? | Yes — `:if(predicate)` is Sablon syntax |
| Does it check that `=fund.nmae` exists? | No — only the record check (⑦) can |

### ④ Stored result

`TemplateCheck` — one append-only row per check of one file. Schema in
[Part 4](#data-model-and-schema-changes).

| Owns | Reads / receives | Produces |
|---|---|---|
| `template_checks` | `TemplateCheckResult`, document, file id, source, user | `Document#current_template_check` |

- `TemplateCheck.record!(document, result, source:, user:)` — never updates a row.
- `current` = `where(document_id:, file_id: document.file.id).order(created_at: :desc).first`.

**Worked examples:** H4, E25, E26 ([business-rules § 1](business-rules.md#1-upload-and-card--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Are old rows deleted? | No; a few rows per template. Deleted with the document (`dependent: :delete_all`) |

### ⑤ Where people meet it

Upload form, card + Check now, generation gate, Fix Me rules.

| Owns | Reads / receives | Produces |
|---|---|---|
| Error partial, card partial, `TemplateChecksController#create`, `TemplateCheckJob`, gate in `DocGenJob`, guard in `convert` | ④, ③ | Form rows, card, toasts/emails, skipped templates |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| `POST /documents/:document_id/template_check` | `TemplateChecksController#create` | `authorize document, :check_template?`; enqueue `TemplateCheckJob(document.id, user.id)` | turbo_stream replace `#document_template_check` ("Checking…"); HTML redirect fallback |

**Access**

| Role | See card | Check now |
|---|---|---|
| Anyone with `DocumentPolicy#show?` on a Word template | ✓ | — |
| `DocumentPolicy#update?` | ✓ | ✓ (`check_template?` = `update? && record.template?`) |
| Other firm | ✗ (document not in `policy_scope`) | ✗ |

**Generation gate**

```mermaid
flowchart TD
    G["DocGenJob#generate:<br/>template for model"] --> M{"gate memo<br/>has template?"}
    M -- "no" --> C["current_template_check<br/>or check + store"]
    C --> M
    M -- "stop problems" --> S["skip; first time:<br/>notify + @error_msg"]
    M -- "warnings" --> W["generate;<br/>@template_warnings << t"]
    M -- "clean" --> N["generate"]
    W --> E["completed: one warning<br/>per template"]
```

- `TemplateCheckJob`: reloads the document through its entity, re-checks `update?` for the user, runs
  ③, stores ④ (`source: check_now`), broadcasts the card. Idempotent (a duplicate run adds a row).

**Worked examples:** H5–H8, E27–E34, X5–X8 ([business-rules § 3](business-rules.md#3-generation--phase-2)); Fix Me: E59, E60 ([business-rules § 6](business-rules.md#6-fix-me-agent--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Two runs at once on a never-checked template? | Both may check and store a row — harmless duplicates |
| Does the stop path send the error email? | Yes, through the existing `email_errors` with the problem text |

### ⑥ Automatic fix

`SablonTemplateFixer.call(path)` → `FixResult` (changes, remaining problems, words before/after, accepted?).

| Owns | Reads / receives | Produces |
|---|---|---|
| The fix operations, the word gate | A .docx path, ③'s problems | A fixed .docx (temp path) or a refusal |

| Rule | Operation |
|---|---|
| 1 | Rewrite the field's instruction without the leading `=`; display text «=x» → «x» |
| 2 | Map `:elseif`/`:elseIf` → `:elsif`, `:endif`/`:EndIf`/`:endIF` → `:endIf`, `:endeach` → `:endEach` in the instruction |
| 3 | Add `=` to the instruction |
| 4 | Append ` \* MERGEFORMAT` when the name has no space/quote |
| 5 | Replace the literal «expr» text run with a real field from `DocxFieldBuilder` |
| 9, 10 | Split the paragraph around the field: text before / field alone / text after, each with the original `pPr` (field paragraph without `numPr`) |

- Order: 2 → 1 → 3 → 4 → 5 → 9/10 (keyword fixes first so pairing is right for splits).
- Gate per operation: an operation whose result changes `words_outside_fields` (e.g. splitting
  "Place:«a:endIf»Mumbai", which would break one word into two) is undone and listed as "could not be
  fixed safely"; the rest go ahead.
- Final gate: `words_outside_fields(before) == words_outside_fields(after)` and the file re-opens; else
  `accepted? = false` and nothing is returned (backstop).
- Re-check the result; remaining problems are reported, never "fixed" further.

**Worked examples:** H9, H10, E35–E42, X9 ([business-rules § 4](business-rules.md#4-automatic-fix--phase-4)).

**FAQ**

| Question | Answer |
|---|---|
| Could a split break Word numbering? | The text paragraphs keep their `numPr`; only the field-only paragraph drops it, and Sablon deletes that paragraph at render |
| Why not fix row control lines? | Splitting a table row changes the table's shape — a person decides |

### ⑦ Record check

`TemplateRecordCheck.call(reading, record:, user:)` → `RecordCheckResult`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Expression evaluation, registry | `FieldReading`, a record the user may open | Per condition Yes/No/error; per value field exists?; loops not lists |

```mermaid
sequenceDiagram
    participant T as CheckDocumentTemplateTool
    participant RC as TemplateRecordCheck
    participant REG as TemplateContextRegistry
    participant G as CapitalCommitmentDocGenerator
    T->>RC: call(reading, record D1234)
    RC->>REG: context_for(record)
    REG->>G: context_for(capital_commitment)
    G-->>RC: merge data (no images)
    RC->>RC: while_preventing_writes { evaluate each expression }
    RC-->>T: gteq_2 Yes, gteq_3 No, 0 missing
```

- Evaluation walks each dotted segment like `Sablon::Expression::LookupOrMethodCall`, but records the
  first segment the receiver does not `respond_to?` → "does not exist on this record".
- Block conditions evaluate the expression before the keyword, then the predicate when given; truthy
  per `Statement::Condition#truthy?`.
- `ActiveRecord::ReadOnlyError` or any error → that field reported as "could not be evaluated".
- Record types: `CapitalCommitment`, `InvestorKyc`, `Fund`; others → "not available".

**Worked examples:** H11, H12, E43–E48, X10–X12 ([business-rules § 5](business-rules.md#5-support-assistant--phases-3-and-4)).

**FAQ**

| Question | Answer |
|---|---|
| Can a template field write data during a record check? | No — the whole evaluation runs inside `ActiveRecord::Base.while_preventing_writes`, as generation does |
| Why skip images? | `add_image` downloads files; conditions don't need them |

### ⑧ Support Assistant

New lookup, guide, fix action and filter carve-out in the existing chat.

| Owns | Reads / receives | Produces |
|---|---|---|
| `CheckDocumentTemplateTool`, `SupportAssistantFixTemplateTool`, skill file, prompt lines, `TemplateFixedNotifier` | ③④⑦⑥, user, chat session | Answers, before-fix copy, replaced file, bell alert |

**Tools**

| Tool | Kind | Params | Returns |
|---|---|---|---|
| `check_document_template` (MCP, ontology `document.yml`) | detail | `document_id` or `document_name`; optional `record_type` (`CapitalCommitment`/`InvestorKyc`/`Fund`), `record_id` | status, problems (rule, field, where, fix, stops, fixable), summary, record check, `view_link` |
| `fix_document_template` (chat, web only) | action | `document_id`, `mode` (`preview`/`apply`), `reference` (apply) | preview: `warning` (verbatim text), `reference`, fixes; apply: changes, remaining, links |
| `load_skill` | read | `skill_name` | `document_templates.md` |

**Access**

| Check | Where enforced |
|---|---|
| Template visible | `McpRecordLookup.find(user, "Document", id)` (policy_scope + `show?`) |
| Record visible | `McpRecordLookup.find(user, record_type, id)` |
| May fix | `Pundit.policy(user, document).update?` at preview **and** apply |
| Same user/session/file | Token payload vs `analyst.id`, `chat_session.id`, `document.file.id` |
| Template-only | `document.template? && docx?` |

**Apply edge flows**

```mermaid
sequenceDiagram
    participant A as Assistant
    participant FT as Fix tool
    participant DB as template_checks
    A->>FT: apply(ref)
    FT->>FT: verify signature + 15 min
    alt expired / bad signature
        FT-->>A: refused: preview again
    else other user or session
        FT-->>A: refused: preview again
    else file id changed
        FT-->>A: refused: file changed, preview again
    else ok
        FT->>DB: insert row fix_nonce (unique)
        alt duplicate nonce
            FT-->>A: refused: already applied
        else inserted
            FT-->>A: applied
        end
    end
```

- The prompt (one new block): offer a fix when the check lists fixable problems; call `preview` only when
  the user asks to fix; show `warning` exactly; call `apply` only after the user's next message says
  yes, overwrite; never call apply in the same turn as preview.
- `load_skill("document_templates")` is named in the prompt for template / generated-document questions.
- Progress labels: "Checking the template", "Preparing the fix", "Fixing the template".
- Every call is recorded in `SupportAssistantRead` like other lookups; the table has no `kind` column, so a fix
  is marked by its tool name `fix_document_template`, with reasons `expired`, `other_chat`, `same_turn`,
  `file_changed`, `already_applied`, `not_allowed`.
- The warning is shown by the app, not the model: the tool hands it to the answer filter's `append:` list,
  which adds it under the answer after every rule (H13).

**Worked examples:** H11–H16, E43–E58, X10–X20 ([business-rules § 5](business-rules.md#5-support-assistant--phases-3-and-4)).

**FAQ**

| Question | Answer |
|---|---|
| Can the model apply in the same turn as the preview? | The tool refuses an apply whose token was issued in the current turn (`turn request_id` in the payload) |
| Why not on WhatsApp? | Overwriting a template from a phone message is out of scope; the check lookup still works there |
| What if the before-fix copy fails to save? | The transaction rolls back; the template is unchanged |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace core_documents {
        class Document {
            <<Model>>
            +template_checks
            +current_template_check()
            -template_fields_check()
            -store_template_check()
        }
        class TemplateCheck {
            <<Model>>
            +record!(document, result, source, user)$
            +current_for(document)$
        }
        class SablonFieldReader {
            <<Service>>
            +call(io)$ FieldReading
            +words_outside_fields()
        }
        class SablonTemplateCheck {
            <<Service>>
            +call(reading)$ TemplateCheckResult
            +expression_problem(expr)$
        }
        class SablonTemplateFixer {
            <<Service>>
            +call(path)$ FixResult
        }
        class DocxFieldBuilder {
            <<Service>>
            +runs(doc, expression)$
        }
        class TemplateRecordCheck {
            <<Service>>
            +call(reading, record, user)$
        }
        class TemplateContextRegistry {
            <<Service>>
            +register(type, block)$
            +context_for(record)$
        }
        class TemplateChecksController {
            <<Controller>>
            +create()
        }
        class TemplateCheckJob {
            <<Job>>
            +perform(document_id, user_id)
        }
        class DocGenJob {
            <<Job>>
            -template_check_gate(template)
        }
        class TemplateCheckBackfill {
            <<Service>>
            +call(entity_id, execute)$
        }
    }
    namespace ai {
        class CheckDocumentTemplateTool {
            <<McpTool>>
            +call(server_context, ...)$
        }
        class SupportAssistantFixTemplateTool {
            <<Tool>>
            +execute(document_id, mode, reference)
        }
        class SupportAssistantAnswerFilter {
            <<Service>>
            +call(text)
        }
        class LoadSkillTool {
            <<Tool>>
            +execute(skill_name)
        }
        class FmCsChatProvider {
            <<Service>>
            +tools()
        }
        class TemplateFixedNotifier {
            <<Notifier>>
        }
        class DocxWorkspace {
            <<Service>>
        }
    }
    Document --> TemplateCheck
    Document ..> SablonFieldReader
    SablonFieldReader ..> SablonTemplateCheck
    SablonTemplateFixer ..> SablonTemplateCheck
    SablonTemplateFixer ..> DocxFieldBuilder
    TemplateRecordCheck ..> TemplateContextRegistry
    DocGenJob ..> TemplateCheck
    TemplateCheckJob ..> SablonTemplateCheck
    CheckDocumentTemplateTool ..> TemplateRecordCheck
    CheckDocumentTemplateTool ..> TemplateCheck
    SupportAssistantFixTemplateTool ..> SablonTemplateFixer
    SupportAssistantFixTemplateTool ..> TemplateFixedNotifier
    FmCsChatProvider ..> SupportAssistantFixTemplateTool
    FmCsChatProvider ..> LoadSkillTool
    FmCsChatProvider ..> SupportAssistantAnswerFilter
    DocxWorkspace ..> SablonTemplateCheck
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ template_checks : "scopes"
    documents ||--o{ template_checks : "has (NEW)"
    users ||--o{ template_checks : "checked by"
    documents ||--o| template_checks : "before-fix copy of"
    template_checks {
        bigint id PK
        bigint entity_id FK
        bigint document_id FK
        string file_id
        string status "clean | problems | unreadable"
        int problem_count
        int stop_count
        int auto_fixable_count
        json result
        string source "upload | check_now | generation | backfill | assistant | fix"
        bigint user_id FK "nullable"
        bigint before_fix_document_id FK "nullable"
        string fix_nonce UK "nullable"
        datetime created_at
    }
    documents {
        bigint id PK
        bigint entity_id
        boolean template
        text file_data
        bigint from_template_id
    }
```

**Indexes:** `[document_id, file_id, created_at]`; `[entity_id]`; unique `[fix_nonce]`.

**Schema changes**

**`template_checks`** (new): one append-only result per check of one template file, so readers never
re-parse the file and fixes leave a history.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added: bigint, not null, FK | Tenant scoping for every query and the policy |
| `document_id` | Added: bigint, not null, FK | The template checked |
| `file_id` | Added: string(255), not null | Shrine id of the file checked — staleness |
| `status` | Added: string(12), not null | `clean` / `problems` / `unreadable` for the card badge |
| `problem_count` | Added: integer, not null, default 0 | Card summary, generation warning |
| `stop_count` | Added: integer, not null, default 0 | Generation gate decision without reading json |
| `auto_fixable_count` | Added: integer, not null, default 0 | Assistant offers a fix only when > 0 |
| `result` | Added: json | Problem rows, summary counts, fix changes |
| `source` | Added: string(12), not null | Which caller stored it (support history) |
| `user_id` | Added: bigint, null, FK | Who triggered it (null for backfill/generation) |
| `before_fix_document_id` | Added: bigint, null, FK documents | Link to the before-fix copy (fix rows) |
| `fix_nonce` | Added: string(36), null | Single-use preview reference |
| `created_at` | Added: datetime, not null | Ordering; no `updated_at` (append-only) |
| `[document_id, file_id, created_at]` | Added index | `current_template_check` in one indexed read |
| `[entity_id]` | Added index | Tenant scoping |
| unique `[fix_nonce]` | Added index | DB-enforced single apply |

**Changes to existing models** (need approval — existing-model rule):
- `Document`: `has_many :template_checks, dependent: :delete_all`; `current_template_check`; validation
  `template_fields_check` on file change; `after_save_commit :store_template_check`.
- `CapitalCommitmentDocGenerator`, `KycDocGenerator`, `FundDocGenerator`: extract class method
  `context_for` (no output change).
- `DocGenJob`: `template_check_gate`; `DocumentGeneratorBase#convert`: guard when `doc_template:` given.
- `DocxWorkspace`: delegate expression validation; `DocxFieldBuilder` extracted.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `SablonFieldReader.call(io)` | Reader never writes the file |
| ② → ③ | `FieldReading` value object | Rules never touch XML |
| ③ → ④ | `TemplateCheck.record!(document, result, source:, user:)` | Insert only |
| ④ → ⑤ | `Document#current_template_check` → `TemplateCheck` or nil | Callers never compute status themselves |
| ② → ⑦ | block/value expressions from `FieldReading` | Record check is read-only |
| ⑦ → ⑧ | `RecordCheckResult#as_json` | Only names from the template |
| ④ → ⑧ | `TemplateCheck#result` | Lookup returns stored problems for the current file, else checks and stores (`source: assistant`) |
| ⑧ → ⑥ | `SablonTemplateFixer.call(path)` → `FixResult` | Fixer never saves; the tool saves |
| ③ → ⑥ | `problems.select(&:auto_fixable?)` | Fixer acts only on these |
| ⑥ → ① | fixed temp path → `document.file_attacher.attach` | Only after an accepted gate and a valid reference |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Template warning at generation (new text, existing mechanism) | Run used a template with warning problems | The user who ran generation (`user_id` of the job) | Existing toast (`send_notification`, `danger` level "warning") + existing error email (`email_errors`) | No | On | Once per template per run (memo in the job) |
| Template skipped at generation (new text) | Template with stop problems | Same | Same | No | On | Once per template per run |
| Template fixed (new `TemplateFixedNotifier`) | Fix applied by a user other than the template's `user` | The template's uploader (`document.user`), if active and still in the entity | Bell (Noticed, `BaseNotifier`) | No | On | Once per `fix_nonce` |
| Check now finished | Job done | The clicking user's open page | Turbo stream only (not a notification) | — | — | — |
| Investors | — | **None** — templates and checks are internal; generated documents' emails are unchanged | — | — | — | — |
| Upload refusal / backfill | — | None (form error; rake report) | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries

- Upload: validation reads the cached file (no DB); one insert after commit.
- Fix apply: one transaction — insert before-fix `Document`, attach + save original, insert
  `template_checks` (nonce) — then notify after commit. Shrine promotes files after commit; the old file
  is copied (not moved) to the before-fix copy before the original is re-attached.
- Generation: one `current_template_check` query per template per run.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| File unreadable at upload | Uploader | Form error | status `unreadable` |
| Check crashes in generation gate | Run user + existing error report | Toast/email via existing `rescue` | Gate treats as "not checked", generation proceeds as today |
| `TemplateCheckJob` fails | Developers | `ExceptionNotifier` (existing) | Card stays "Checking…" until reload; reload shows previous result |
| Fix apply fails mid-way | User | Chat answer | Transaction rolled back; "Nothing was changed" |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Checker/fixer/model in `core`; assistant parts in `ai`; registry lets `funds` register without `core → funds` | `ai` depends on `core` already | ②③④⑥⑦ core; ⑧ ai |
| 2 | Thin controllers | `TemplateChecksController#create` authorizes + enqueues; logic in services | `DocumentsController#run_fix` → `TemplateFixJob` | ⑤ |
| 3 | Deep modules | Reader / rules / fixer / record check each one `.call` | `DocxFormattingPreserver.apply!` | ②③⑥⑦ |
| 4 | Reuse before you add | Sablon parser, `McpRecordLookup`, `McpToolBridge`, `LoadSkillTool`, answer-filter set-aside, `BaseNotifier`, `Trackable`, `send_notification`/`email_errors`; **existing models changed: Document, 3 generators, DocGenJob, DocxWorkspace — flagged** | listed | all |
| 5 | Configuration as data | Not needed — rules are the engine's, not firm policy; no switch (D15) | — | — |
| 6 | Explicit state machines | Status derived from rows; drawn in Lifecycles; no status column transitions | — | ④ |
| 7 | Append-only audit records | `template_checks` insert-only; fixes add a row; Document change audited by `Trackable` with comment | `SupportAssistantRead` | ④ ⑧ |
| 8 | Background work | Check now in `TemplateCheckJob`; backfill rake; chat turns already in `SupportAssistantTurnJob` | `TemplateFixJob` | ⑤ ⑧ |
| 9 | Notifications | `TemplateFixedNotifier < BaseNotifier`; generation messages via existing job helpers | `DocumentNotifier` | ⑧ ⑤ |
| 10 | UI | Turbo stream card, existing card/form styles; no new CSS | `documents/_fix_me` | ⑤ |
| 11 | Queries and data | Indexed current-row read; no large tables touched; grouped count for the warning | — | ④ ⑧ |
| 12 | AI | AI only chooses when to call tools; all results structured; no AI in upload/generation | `FmCsChatProvider` tools | ⑧ |
| 13 | Rollout | Phased (tasks); backfill per environment before users meet the card | — | — |
| 14 | YAGNI / DRY | No list-skills tool (one skill); no file-version table; one rule list shared by Fix Me | — | — |

#### Performance

- Check cost: one zip open + XML parse; FATCA (≈290 paragraphs, 64 fields) ≈ 0.2 s locally.
- Generation reads ④ once per template per run, never per record.
- Backfill: `Document.where(template: true).find_each(batch_size: 100)`; one download + one insert each.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Document page with card | 0–50 problem rows | ≤ existing + 2 | current check by index; policy memo | Rows come from json, no queries |
| Upload/replace save | 1 template | ≤ existing + 1 (insert) | — | — |
| `TemplateCheckJob` | 1 template | ≤ 6 | — | — |
| `DocGenJob` gate | N records × T templates | ≤ T (one per template) | memo by template id | No per-record check query |
| `check_document_template` | 1 template (+1 record) | ≤ 8 + generator's context queries | record via `McpRecordLookup` | — |
| Fix preview | 1 template | ≤ 8 | one grouped count of generated docs by e-sign state | — |
| Fix apply | 1 template | ≤ 15 | — | — |
| Backfill | all templates | 2 per template (batch read + insert) | `find_each` | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize document, :check_template?` in the controller; tools use `McpRecordLookup` (scope + `show?`) and `update?` for fix; job re-checks `update?` | `DocumentPolicy`, ⑤ ⑧ | X5, X13, X14 |
| 2 | Tenant isolation | Document loaded through `policy_scope`; `template_checks.entity_id` set from the document, `attr_readonly`; before-fix copy takes the original's entity/folder | ④ ⑧ | X6, X15 |
| 3 | Mass assignment | Controller takes only `document_id`; no new permitted params | ⑤ | X5 |
| 4 | No code from data | Record check evaluates template expressions as generation already does (Sablon `public_send` behind `respond_to?`), under `while_preventing_writes`; `record_type` is an allow-list key (`McpRecordLookup::TYPES`), never constantized from input | ⑦ | X11 |
| 5 | Injection | No SQL built from template text; problem text rendered escaped (`h`), never `html_safe` | ⑤ | E8 |
| 6 | Background jobs | `TemplateCheckJob` takes ids, reloads via entity, re-checks the user's `update?` | ⑤ | X7 |
| 7 | Files and documents | Only `.docx` templates parsed; zip entries read by fixed names (no path from data); size cap 25 MB for checking (larger → `unreadable`); before-fix copy served through existing document URLs | ②⑥ | E7, X3 |
| 8 | AI / LLM | Template text is data (existing prompt rule); the AI's only write goes through hard controls: `update?`, rule-based fixer, word gate, signed single-use reference bound to user/session/file, preview-then-next-turn apply, before-fix copy | ⑧ | X16–X20 |
| 9 | Webhooks, tokens, links | Fix reference: purpose-scoped `message_verifier(:template_fix)`, 15-min expiry, single use; `view_link`s are relative app paths | ⑧ | X16, X17 |
| 10 | Rate limiting and cost | Existing Support Assistant caps (25 lookups/answer, 50 questions/day); Check now debounced (one job per document per minute) | ⑤ ⑧ | E30 |
| 11 | Audit and logging | `template_checks` rows; Document file change audited by `Trackable` with comment; `SupportAssistantRead` logs every tool call | ④ ⑧ | H14 |
| 12 | Verification | Brakeman + bundler-audit; `features/security/template_check_security.feature` (other firm refused, owner allowed, direct POST refused) | — | X5, X6 |
| 13 | Stored paths and merge fields | Templates' fields are evaluated only in the record check, with the same read-only guard as generation; no new stored paths | ⑦ | X11 |
| 14 | File names from data | Before-fix name built from the document name + `l(time)`; file name of the attached file = original's | ⑧ | — |
| 15 | Hosts and URLs | N/A — no outbound fetch; links are relative | — | — |
| 16 | Enforce at the endpoint | `check_template?` enforced in the controller and job; fix enforced in the tool at both steps, not by the prompt | ⑤ ⑧ | X5, X14 |
| 17 | Impersonation | Support Assistant already refuses impersonated/`:support` sessions (its gate); Check now allowed under impersonation (read + recompute only) | ⑧ | X18 |
| 18 | Second person on money | N/A — no money figures | — | — |
| 19 | Verification flags | N/A — no verified/approved fields | — | — |
| 20 | Security events | N/A — not a credential/role/access change; recorded in audit + read log | — | — |
| 21 | PII and secrets | Problem rows hold field expressions and ≤ 60 chars of template text (no investor data); record check returns Yes/No and field names, not values | ④⑦ | H12 |
| 22 | Emails that carry access | Error email text names the template only; no links that bypass sign-in | ⑤ | — |
| 23 | Front end | Card and chat render through existing escaped partials / markdown sanitiser | ⑤ ⑧ | E8 |
| 24 | Inbound and switch-on | N/A — no switch; the check is always on (D15) | — | — |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and feature —
lives in [business-rules.md](business-rules.md) (H1–H16, E1–E61, X1–X20). The cards above cite the IDs;
the QA checklist and tasks reuse them.

### Testing

- Cucumber only. Fixture templates are built by `test/fixtures/files/sablon_check/build_fixtures.rb`
  (one small .docx per rule, plus FATCA) and checked in; no Ruby under `features/`.
- Reused steps: `support_assistant_steps.rb` ("the model will look up … with", "the model will
  answer"), document upload/form steps, doc-gen steps; new `template_check_steps.rb`.
- **Drift guard:** `features/documents/template_check_sablon_drift.feature` renders each rule fixture with
  Sablon and asserts the effect the rule predicts (prints as text, section kept, generation fails).
- Traceability: every scenario has a `# <ID> — <path>: …` comment; code comments name the IDs.

### Risks and open questions

- Changing `Document` (validation, association) → approved by the user on 2026-12-08.
- A checker false positive blocks a good upload → staging prototype found none; drift feature; fixed in code (no switch, D15).
- Sablon upgrade changes rules → drift feature fails on any behaviour change.
- Model calls apply without a real "yes" → apply refused in the same turn; user sees the warning first;
  before-fix copy always kept.
- Large templates slow uploads → 25 MB cap; checks measured in the qa-checklist.
- The `cucumber-feature-reorg` branch moves feature folders → tasks list paths relative to the area;
  rebase adjusts.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| — | None | All decisions resolved with the user on 2026-12-08 | — |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| tc-backfill-dry | staging_in, production_in, production_us | `RAILS_ENV=<env> bundle exec rake template_checks:backfill` | See counts per rule before storing | Report saved to the ticket |
| tc-backfill | staging_in, production_in, production_us | `RAILS_ENV=<env> EXECUTE=1 bundle exec rake template_checks:backfill` | Fill the cards for stored templates | "N checked, M with problems" printed |
| tc-cs-list | production_in, production_us | Send CS the list of templates with stop problems (from the report), per region | Those templates are skipped at generation | CS acknowledged |
| tc-qa | staging_in | Run qa-checklist.md sections 1–5 | Manual verification | Checklist signed off |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Part 1 picture → D4/D5 (behaviour changes) → card ⑧ (the only write by the assistant) |
| Which existing models change? | `Document`, three generators, `DocGenJob`, `DocumentGeneratorBase`, `DocxWorkspace` — listed above for approval |
| Is anything enabled per firm? | No new switch; the Support Assistant parts follow its existing per-firm switch |
