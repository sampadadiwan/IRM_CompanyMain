# Template Check (Sablon merge-field checker)

Design and worked examples: `openspec/changes/add-sablon-template-check/` (design.md, business-rules.md, lld.md).
User-facing guide: `docs/user_guides/document_templates_user_guide.md#template-check`.

## The idea in one picture

A Word template is a .docx with merge fields that Sablon 0.4.3 fills in. Sablon never complains about
a field it cannot handle. It prints the field's «…» text, keeps a section it should hide, or (for a
few structures) raises when the document is generated. The Template Check reads the template the way
Sablon does and lists every field Sablon would mishandle, *before* any document is generated.

```mermaid
flowchart LR
  U[Upload / replace a Word template] --> V{Document validation<br/>TemplateCheckable}
  V -- problems --> R[Refused: form lists the problems]
  V -- clean --> S[Saved; TemplateCheck row 'upload']
  C[Check now on the card] --> J[TemplateCheckJob] --> T[(template_checks)]
  B[rake template_checks:backfill] --> T
  F[Fix Me draft] --> T
  S --> T
  T --> Card[Template check card on documents/show]
```

**Running example:** the staging "FATCA check" template.
- Its UBO conditions were written `=…compare_ubo_no_gteq_3:if`, with a leading `=`.
- `…gteq_2:endIf` and `…gteq_3:if` shared the "Date: Place:" line.
- So Sablon treated the conditions as values, and the UBO 3 page printed for every investor.
- The check reports 7 problems on that file, and none on the fixed one.

## The parts

| Part | File | Job |
|---|---|---|
| Field reader | `app/packs/core/documents/services/sablon_field_reader.rb` | Opens the .docx (≤ 25 MB) and walks document, header and footer parts in document order. Builds the same fields Sablon builds (complex and simple), plus the fields Sablon ignores, typed «…» text and the paragraphs. |
| Rules | `app/packs/core/documents/services/sablon_template_check.rb` | Applies rules 1–10 (table below) and returns a `TemplateCheckResult` with problems in document order. |
| Result | `app/packs/core/documents/services/template_check_result.rb` | Holds the problems, the status (clean / problems / unreadable), the counts and the summary (values, conditions, loops). |
| Stored result | `app/packs/core/documents/models/template_check.rb` | `template_checks` table. Append-only rows keyed by document + Shrine file id. `current_for(document)` gives the newest row for the current file. |
| Upload gate | `app/packs/core/documents/models/concerns/template_checkable.rb` | `Document` validation: a Word template whose file is created or replaced must be clean. Always on, no switch. |
| Card + Check now | `documents/_template_check_card`, `_template_check`, `_template_check_problems`; `TemplateChecksController`; `TemplateCheckJob` | Shows the stored result. Check now queues the job (once a minute), and the job broadcasts the new card body over Turbo. |
| Backfill | `TemplateCheckBackfill`, `lib/tasks/template_checks.rake` | One-off check of every stored Word template. Dry run by default; `EXECUTE=1` stores; `ENTITY_ID` limits it to one entity. |
| Fixer | `app/packs/core/documents/services/sablon_template_fixer.rb` | Applies the auto-fixable problems to a copy. Never changes a word. Used by the Support Assistant's `fix_document_template` (`SupportAssistantFixTemplateTool`), which saves the result with a before-fix copy and a `source: "fix"` row (see `docs/modules/ai/support_assistant.md` §17). |
| Fixed alert | `app/packs/core/documents/mailers/template_fixed_notifier.rb` | Bell to the template's uploader when someone else fixed it; links to the before-fix copy. |
| Field builder | `app/packs/core/documents/services/docx_field_builder.rb` | The 5-run Word complex field. Shared by the fixer and `DocxWorkspace`. |
| Merge data registry | `TemplateContextRegistry`, `config/initializers/template_context_registry.rb` | CapitalCommitment, InvestorKyc (by base class) and Fund register their generator's `context_for`, so the record check reads what generation merges. |
| Record check | `app/packs/core/documents/services/template_record_check.rb` | How each field comes out for one record (Yes / No, missing, not a list, could not be evaluated), inside `while_preventing_writes`, never a value. Used by the Support Assistant's `check_document_template` (see `docs/modules/ai/support_assistant.md` §17). |

## The rules

Sablon matches a field's instruction against `MERGEFIELD ([^ ]+) \* MERGEFORMAT`. It then hands the
expression to the first handler whose pattern matches, in this order: `=` value, `:each`, `:if`,
`@…:start` image, `comment`. There is no default handler.

| Rule | Example | What Sablon does | Stops generation | Auto-fixable |
|---|---|---|---|---|
| 1 Equals sign on a block field | `=x:if` | Value handler takes it: the condition is ignored | | ✓ |
| 2 Unknown or misspelt keyword | `x:elseIf`, `x:endif`, `x:unless` | Prints as text, or the section stays open | | ✓ (known misspellings only) |
| 3 Field with no = and no keyword | `investor_kyc.PAN` | No handler: prints «…» | | ✓ |
| 4 Field Sablon cannot read | no `\* MERGEFORMAT`, a space in the name | Not a field to Sablon: prints «…» | | ✓ (switch only) |
| 5 Typed «…» text | `«=fund.name»` typed by hand | Printed as typed | | ✓ |
| 6 Section with no end | `x:if` without `x:endIf` | Raises | ✓ | |
| 7 Section end with no start | stray `x:endIf` | Prints as text | | |
| 8 Crossed sections / end name differs | `a:if b:if a:endIf b:endIf` | Raises | ✓ | |
| 9 Two block fields on one control line | `a:endIf b:if` on one paragraph | Raises or merges the wrong range | ✓ | ✓ (paragraphs) |
| 10 Other text on a control line | `Date: a:endIf` | The whole paragraph or row is deleted | | ✓ (paragraphs) |

Pairing (rules 6–9) uses the *corrected* expression: the `=` is stripped and known misspellings are
mapped. So one mistake gives one problem, not a cascade.

```mermaid
sequenceDiagram
  participant Doc as Document#valid?
  participant Chk as SablonTemplateCheck
  participant Rd as SablonFieldReader
  Doc->>Chk: call_file(cached upload)
  Chk->>Rd: read parts, fields, literals, paragraphs
  Rd-->>Chk: fields in document order
  Chk->>Chk: per-field rules 1–5
  Chk->>Chk: pair sections per part (6–8), control lines (9–10)
  Chk-->>Doc: TemplateCheckResult
  Doc-->>Doc: errors.add(:base) unless clean
  Note over Doc: after_save_commit stores the row once the file is promoted to "store"
```

## Things that are easy to get wrong

- **Shrine file id changes on promotion.** The upload validates the *cached* file, and promotion gives
  it a new id. The row is stored in `after_save_commit` only when `file.storage_key == "store"`.
  Otherwise the card would read "Not checked yet".
- **`skip_template_check`** is for writers that store their own row: the Fix Me draft
  (`DocxWorkspace#save_as_new_document!`, source "upload") and the Support Assistant's fix (phase 4).
  Nothing else should set it.
- **Large table:** `documents` is large. The backfill selects only the columns it needs and uses
  `find_each`.
- **Drift guard:** `features/documents/template_check_sablon_drift.feature` renders each rule's fixture
  with Sablon itself. After a Sablon upgrade, a failing scenario there means a rule no longer matches
  the engine.
- **Fixtures** are built per scenario by `test/fixtures/sablon_check/docx_template_builder.rb` from the
  named lists in `sablon_check_fixtures.rb`. Run `ruby test/fixtures/sablon_check/build_fixtures.rb`
  to write them all for manual QA.
