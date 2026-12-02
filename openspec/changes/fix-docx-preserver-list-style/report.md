# Doc generation fails on lists that take their levels from a list style — Report

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion document:** [Tasks](tasks.md) · [QA checklist](qa-checklist.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Every claim in Root Cause carries a `file.rb:LINE` that was opened.
> Those line numbers are **as of `b4f2e7c080`**. The fix changes the lines they point at, so read
> them with `git show b4f2e7c080:<path>`.

---

## Summary

- Generating a document from a Word template fails with `undefined method '[]' for nil` when a
  numbered paragraph sets only a left indent and its list level has no indent of its own. The most
  common case is a list that takes its levels from a **list style** (`numStyleLink`).
- The DOCX post-processor looks up that list level's hanging indent, finds no level (or a level with
  no indent), and indexes `nil`. The error then reaches the user without a backtrace anywhere,
  because DocGenJob logs the backtrace at debug level and production logs at info.

---

## The Feature — how it is meant to work

### The idea

- Templates are Word `.docx` files. Doc generation merges data into them with Sablon, then converts
  the merged `.docx` to PDF with LibreOffice.
- LibreOffice mis-reads parts of Word's formatting, mainly the style inheritance chain and list
  numbering. Fonts change, indents shift, and numbers collide with text.
- Between the merge and the PDF step, `DocxFormattingPreserver` rewrites the merged `.docx` so
  LibreOffice has less to infer. It copies the resolved style values onto each paragraph, and makes
  each numbered list's level definition match the indents its paragraphs actually use.
- It edits a temporary copy. `DocumentGeneratorBase#convert` keeps a backup and restores it if the
  preserver fails, then re-raises. A preserver failure fails that document.
- Word itself is unaffected: direct paragraph formatting always wins over inherited values, so
  the preserver only spells out what Word would show anyway.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Numbered paragraph | A paragraph that belongs to a list via `w:numPr` (a list id + level) | "1) In managing the aforesaid conflicted transactions…" | `word/document.xml` |
| List (`w:num`) | The list id a paragraph points at; maps to one list definition | `numId 37 → abstractNum 44` | `word/numbering.xml` |
| List definition (`w:abstractNum`) | Holds the levels (0–8): number format, text, indent | `abstractNum 142`, level 0 = `%1)`, indent left 720 hanging 360 | `word/numbering.xml` |
| List style | A named numbering style a list definition can borrow its levels from | `ImportedStyle26` | `word/styles.xml` |
| Style-linked list definition | A list definition with **no levels**, only `numStyleLink` to a list style | `abstractNum 44` → `numStyleLink ImportedStyle26` | `word/numbering.xml` |
| Left / hanging indent | Left = where the text starts; hanging = how far the number sits out to the left of it | left 1134 (2 cm), hanging 360 (0.25") | `w:ind` on a paragraph or a level |
| Partial indent | A paragraph `w:ind` that sets only one of left/hanging; Word inherits the other from the list level | `<w:ind w:left="1134"/>` | `word/document.xml` |
| Dominant indent | The left+hanging pair most paragraphs at one list level use | `44_0 → left 1134, hanging 360` | computed, not stored |

**List styles and style-linked lists**

- **What:** Word lets a list definition say "my levels are those of list style X" instead of listing
  them itself. The chain is: list definition (`numStyleLink X`) → style X → its list → the list
  definition marked `styleLink X`, which holds the real levels.
- **Why it exists:** several lists can share one style's numbering. Pasting a list from another
  document usually brings its style along, which is why Word names them "Imported Style N".
- **What it does NOT mean:** the linked definition is shared, so editing its levels changes every
  list that uses the style, not just one.
- **Example (Consent template):** `numId 37 → abstractNum 44 (numStyleLink ImportedStyle26) →
  style ImportedStyle26 → numId 7 → abstractNum 142 (styleLink ImportedStyle26)`, whose level 0
  says left 720, hanging 360.

**Partial indents**

- **What:** Word fills in a missing attribute from the next level down the chain: list level, then
  style, then default.
- **Example:** `<w:ind w:left="1134"/>` in list 37 shows left 1134 (from the paragraph) and
  hanging 360 (from `abstractNum 142`, level 0).
- **Rule the preserver already follows:** it never overwrites a partial indent (see the comment at
  `docx_formatting_preserver.rb:373-382`). It only reads the list level to work out the hanging
  value for the dominant pair.

### How it fits together

```mermaid
sequenceDiagram
    actor U as GP user
    participant J as CapitalCommitmentDocJob
    participant G as CapitalCommitmentDocGenerator
    participant S as Sablon
    participant P as DocxFormattingPreserver
    participant L as LibreOffice

    U->>J: Generate (template "Consent")
    J->>G: new(commitment, template)
    G->>S: render merge fields
    S-->>G: merged .docx
    G->>P: apply!(merged .docx)
    P->>P: tally paragraph indents per list level
    P->>P: dominant pair, hanging from list level
    P->>P: write level indents, stamp list paragraphs
    P-->>G: rewritten .docx
    G->>L: convert to PDF
    L-->>G: PDF
    G-->>U: "Document generated" alert
```

| Part | Responsibility | Talks to |
|---|---|---|
| `DocGenJob` (+ 11 subclasses) | Loops models × templates; reports failures as toasts and one error email | generator class |
| `DocumentGeneratorBase#convert` | Merge, then post-process with backup/restore, then PDF | Sablon, `DocxFormattingPreserver`, LibreOffice |
| `DocxFormattingPreserver#patch_numbering_levels!` | Tallies paragraph indents per list level and rewrites each level's indent to the dominant pair | `numbering.xml`, `document.xml` |
| `DocxFormattingPreserver#enforce_list_ind!` | Stamps list paragraphs that have no indent of their own; corrects complete-but-outlier pairs | `document.xml` |

### What it rests on

- Every list level the preserver reads may be missing, or may have no `w:pPr/w:ind`. Both are valid
  Word, so the preserver must treat them as "no value" rather than fail.
- A partial indent inherits its missing half from the list level the list actually uses. For a
  style-linked list, that is the linked style's level.
- The preserver must never change how a document looks in Word. It only restates values.
- Shared definitions (a list style's levels) are not the preserver's to rewrite, since they serve
  other lists too.

---

## Symptom

| | |
|---|---|
| **What the user sees** | Error toast and error email: `CapitalCommitmentDocGenerator Document generation completed with 1 errors.` / `Error generating Consent for Test Investor1 - F-002 undefined method '[]' for nil` |
| **Reproduce** | 1. Upload `Consent (3).docx` as a Commitment Template on a fund. 2. On a commitment with a verified KYC, Actions › Generate › Consent. 3. Error toast and email. |
| **Who is affected** | Any firm, any doc-gen job (commitment, call, distribution, KYC, SOA, fund, EOI, secondaries, portfolio report). The template's shape decides it, not the data. |
| **How often** | Every time, for every record, with such a template. Not intermittent. |
| **Since when** | `b12a98ddda` (2026-08-22, "Fix template 2", #1639) added the hanging lookup at line 237. Seen in production IN on 2026-12-02 (fund 400, commitment 16524, template 126677). |

- Merged data never matters: the template renders fine in Sablon with any data. The failure is in the
  post-processing step that runs on every document.

---

## Root Cause

- **Unchecked nil at the bottom.** `wattr(el, name)` indexes `el` with no nil check
  (`app/packs/core/documents/services/docx_formatting_preserver.rb:696-697`).
- **The tally keeps a blank hanging value.** For a paragraph with a left indent and no hanging, the
  preserver looks up the list level (`:217-220`). The lookup uses `abstractNum[@id]/w:lvl[@ilvl]`.
  For a style-linked definition that finds **no level**, so `hanging` stays blank. The key becomes
  `"1134|"` (`:224`).
- **The dominant-pair step looks again, without a guard.** A blank hanging becomes `hang_val = 0`
  (`:234`), which triggers a second lookup of the same level (`:235-239`). Here `lvl_ind` is nil
  and `wattr(lvl_ind, "hanging")` is called unguarded (`:239`). That is the
  `undefined method '[]' for nil`. The first lookup (`:220`) has `if lvl_ind`; this one does not.
- **Style links are never followed.** Nothing in the preserver reads `numStyleLink` or `styleLink`
  (no match for either in the file). Even with the nil fixed, the hanging for a style-linked list
  would come out as **0** instead of the linked level's value (360 in Consent). Any list paragraph
  then stamped or corrected from the dominant pair (`:386-397`) would get hanging 0, and its number
  would run into its text.
- **Same crash without a style link.** A list level that exists but has no `w:pPr/w:ind` gives the
  same `lvl_ind = nil` at `:238-239`.
- **The failure is fatal.** `DocumentGeneratorBase#convert` restores the backup and re-raises
  (`app/packs/core/documents/helpers/document_generator_base.rb:55-59`), so the document is not
  generated.

**Why it was hard to see:**

- `DocGenJob#generate` rescues and logs the backtrace with `Rails.logger.debug e.backtrace`
  (`app/packs/core/documents/jobs/doc_gen_job.rb:126-127`).
- Production logs at info (`config/environments/production.rb:81`), so the backtrace is dropped.
- The toast and email carry only `e.message` (`doc_gen_job.rb:129`), with no class and no frame.
- So the report names neither the step nor the file. It read like a merge-field error in the
  template, and was found only by re-running each step on the uploaded template by hand. The fix
  closes this too (Fix row 3).

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| All 11 `DocGenJob` subclasses (commitment, SOA, KYC, call, distribution, fund, EOI, interest, offer SPA, allocation SPA, portfolio report) via `DocumentGeneratorBase#convert` | Only for templates that crash today; others give byte-identical output | `features/documents/template_kyc_verification.feature`, `features/core/generated_document_name.feature`, `features/core/doc_gen.feature` |
| Other generators calling `convert` (14 files, e.g. `PortfolioReportDocGenerator`, `CapitalRemittanceDocGenerator`) | Same as above | covered by the run above + `features/funds/` doc-gen features touched by the regression run |
| `TemplateFixAgent` and `DocxRunKnownFixerTool` (run the preserver on a template being fixed) | Same: no crash on these templates; otherwise unchanged | `features/ai/support_agents/template_fix_agent.feature` |
| `DocGenJob#generate` rescue (all 11 jobs) | Logs class + backtrace at error level; toast/email text unchanged | X1; `features/core/doc_gen.feature` |
| Ordinary lists (levels defined in place, with an indent) | No: the lookup returns the same level and value as today | E2 |
| List styles' shared definitions | No: still never written | E3 |

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    participant G as DocGenerator
    participant P as Preserver
    participant N as numbering.xml
    participant J as DocGenJob

    G->>P: apply!(merged.docx)
    P->>N: level of abstractNum 44, ilvl 0?
    N-->>P: none (numStyleLink only)
    P->>P: tally "1134|" so hang_val 0
    P->>N: level of abstractNum 44 again
    N-->>P: none
    rect rgb(253,236,234)
        P->>P: wattr(nil, "hanging")
        P-->>G: NoMethodError [] for nil
        G-->>J: re-raise after restoring backup
        J->>J: log backtrace at DEBUG (dropped)
        J-->>J: toast + email: message only
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    participant G as DocGenerator
    participant P as Preserver
    participant N as numbering.xml
    participant J as DocGenJob

    G->>P: apply!(merged.docx)
    P->>N: level of abstractNum 44, ilvl 0?
    rect rgb(232,245,233)
        N-->>P: follow ImportedStyle26 to abstractNum 142 lvl 0
        P->>P: tally "1134|360", dominant 1134/360
        P->>N: write levels of 44 only (none), 142 untouched
        P-->>G: rewritten .docx
    end
    G->>G: convert to PDF, upload
    G-->>J: generated document
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | `wattr(nil, …)` raises | Returns nil for a missing element | `DocxFormattingPreserver#wattr` |
| 2 | Two copies of the level lookup, by `abstractNumId` only; a style-linked list has no level, so hanging is blank and then 0 | One lookup helper used by both. It follows `numStyleLink` to the definition carrying the matching `styleLink`, reads only, and returns nil if there is none | `DocxFormattingPreserver#list_level` (new, private), called from `#patch_numbering_levels!` |
| 3 | Backtrace logged at debug only | Error class, message and the first 15 backtrace lines logged at error level, with template and record ids; toast/email text unchanged | `DocGenJob#log_generation_error` (new), called from the `#generate` rescue |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | The link is resolved inside `numbering.xml`: `numStyleLink X` → the list definition marked `styleLink X`, not style X → its list → that definition through `styles.xml` | Word marks the style's own definition with `styleLink`, so the result is the same with one hop instead of three, and the preserver needs no `styles.xml` lookup. Definitions are indexed once per document and compared in Ruby, not interpolated into XPath, since ids and style names come from the uploaded file. |
| 2 | The scenarios use `there is a user … for an entity` instead of the browser login | None of them is UI; it keeps the feature free of Playwright |
| 3 | The rewritten lookup lines use `blank?` / `present?` | RuboCop's Rails/Blank and Rails/Present flagged the old lines; the preserver file is now clean |

**Not chosen:**

- **Only make `wattr` nil-safe.** It stops the crash, but the hanging for style-linked lists becomes
  0. Any list paragraph stamped from the dominant pair then gets the wrong hanging, so the number
  overlaps the text in the PDF. That swaps a loud failure for a silent formatting defect.
- **Write the dominant indent into the linked style's levels.** That definition is shared by every
  list using the style, so one list's indent would move the others.
- **Make preserver failures non-fatal** (log and continue with the unprocessed `.docx`). It would
  have turned this incident into a generated document. But it also hides the next preserver bug
  behind a slightly-off PDF, and it changes behaviour for all generators. Left for a separate
  decision (see Risks).
- **Follow style links everywhere the preserver reads a level** (`build_level_tab_cache`,
  `enforce_list_ind!`'s fallback). That changes the output of documents that generate fine today.
  This fix only changes outcomes that crash today.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case

Shared setup: a `.docx` built at runtime with a style-linked list (list 37 → `abstractNum 44`
`numStyleLink ImportedStyle26` → style → list 7 → `abstractNum 142`, level 0 left 720 hanging 360),
mirroring the Consent template.

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Style-linked list with partial indents is post-processed | Two list-37 paragraphs with `<w:ind w:left="1134"/>` | Preserver runs | No error; both paragraphs keep `left 1134` with no hanging added; `abstractNum 142` level 0 still left 720 hanging 360 | `features/documents/docx_formatting_preserver.feature` |
| H2 | Commitment document generates from such a template | Fund "Horizon Growth Fund II", Commitment Template "Consent" built as above, Farah Ali's commitment with a verified KYC | Documents are generated from "Consent" for Farah Ali's commitment | Commitment has a document from "Consent"; no generation error reported | `features/documents/docx_formatting_preserver.feature` |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Paragraph without its own indent in a style-linked list | Two list-37 paragraphs `left 1134` only, one list-37 paragraph with no `w:ind` | Preserver runs | The bare paragraph gets `left 1134 hanging 360` (hanging from the linked style's level, not 0) | `features/documents/docx_formatting_preserver.feature` |
| E2 | Ordinary list is unchanged | List 1 → `abstractNum 0` with level 0 `left 720 hanging 360`; two paragraphs `left 1134` only | Preserver runs | Level 0 of `abstractNum 0` becomes `left 1134 hanging 360`, as today | `features/documents/docx_formatting_preserver.feature` |
| E3 | Shared style definition is never written | As H1 | Preserver runs | `abstractNum 142` level 0 still `left 720 hanging 360`; no `w:lvl` added to `abstractNum 44` | `features/documents/docx_formatting_preserver.feature` |
| E4 | List level with no indent of its own | List 1 → `abstractNum 0` level 0 with no `w:pPr`; two paragraphs `left 1134` only | Preserver runs | No error; level 0 gets `left 1134 hanging 0` | `features/documents/docx_formatting_preserver.feature` |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | Generation error is logged with its backtrace | Farah Ali's commitment, a Commitment Template "Consent", and the generator raising `NoMethodError` | Documents are generated from "Consent" for Farah Ali's commitment | Generation reports `Error generating Consent for Farah Ali - … undefined method …` (unchanged); the Rails log has an ERROR line naming `NoMethodError` and a backtrace frame | `features/documents/docx_formatting_preserver.feature` |
| X2 | Style link that cannot be resolved | `abstractNum 44` → `numStyleLink MissingStyle` (no such style); two paragraphs `left 1134` only | Preserver runs | No error; paragraphs keep `left 1134`; nothing written to any level | `features/documents/docx_formatting_preserver.feature` |

**Fails against current code:** H1, H2, E1, E3, E4 and X2 raise `undefined method '[]' for nil`
(E3 shares H1's input). X1 fails because no ERROR line is logged. E2 passes today and guards the
unchanged path.

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 7 | Files and documents | The template stays untrusted input: a style link is followed one hop, never recursively, and a missing target returns nil instead of raising. Style names and ids from the file are compared in Ruby, never put into XPath. | X2 |
| 11 | Audit and logging | The new error log line has the exception class, message, backtrace, and template and record ids only. No names or merge data beyond the message already shown in the toast and email. | X1 |

---

## Risks and Rollout

- Style-linked list numbers in the PDF follow the list style's own indent, since the preserver does
  not rewrite shared definitions. That is how LibreOffice already renders these lists in documents
  that generate today. → QA checks the two affected Consent sections in the PDF (qa-checklist H1).
  A misplaced number there is a follow-up, not a reason to write shared definitions.
  Checked during the build: the real Consent template, merged, post-processed and converted with
  LibreOffice, shows both lists the same as a merge-only PDF (numbers hanging, text aligned).
- Following a link chain could loop on a malformed file → each lookup follows one link only (list
  definition → the `styleLink` definition) and stops.
- Logging at error level adds one log entry per failed document → it only happens on failures,
  which already send an email.
- Open: should a preserver failure fail the document at all? Deferred to the team. This fix keeps
  today's behaviour.

| | |
|---|---|
| **Safe to deploy alone?** | Yes |
| **Data backfill needed?** | No. Users re-run generation for affected templates. |
| **Both regions together?** | No. Code only; each region gets it with its next deploy. |
| **Rollback** | Revert the commit. Nothing is persisted that the old code cannot read. |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Done when |
|---|---|---|---|
| qa-checklist | staging_in | Run [qa-checklist.md](qa-checklist.md) and record the sign-off | Sign-off row filled, result Pass |
| regenerate-consent | production_in | Tell the fund 400 user (who reported it on 2026-12-02) to run Generate › Consent again on commitment 16524 | The document is generated with no error email |

---

## Spec Impact

**None.** No spec covers DOCX post-processing, and the expected behaviour (a valid Word template
generates) does not change. The code simply did not meet it. `skip_specs: true` is set in this
change's `.openspec.yaml`.
