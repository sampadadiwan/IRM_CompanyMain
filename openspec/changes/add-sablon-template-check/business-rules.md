# Template Check — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Upload and card — Phase 1](#1-upload-and-card--phase-1)
- [2. Rules — Phase 1](#2-rules--phase-1)
- [3. Generation — Phase 2](#3-generation--phase-2)
- [4. Automatic fix — Phase 4](#4-automatic-fix--phase-4)
- [5. Support Assistant — Phases 3 and 4](#5-support-assistant--phases-3-and-4)
- [6. Fix Me agent — Phase 1](#6-fix-me-agent--phase-1)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Upload and card"]
        G2["2 Rules"]
        G6["6 Fix Me agent"]
    end
    subgraph P2["Phase 2"]
        G3["3 Generation"]
    end
    subgraph P3["Phases 3–4"]
        G5["5 Support Assistant"]
        G4["4 Automatic fix"]
    end
    G1 --> S1["documents/template-field-check"]
    G2 --> S1
    G3 --> S1
    G4 --> S1
    G6 --> S1
    G5 --> S2["ai/support-assistant-template-help"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run
  across the whole file.
- **Spec scenario** column: `TFC: <scenario>` = documents/template-field-check; `SAT: <scenario>` =
  ai/support-assistant-template-help.
- **Feature** column: planned files under `features/documents/`, `features/ai/support_assistant/`,
  `features/ai/mcp_server/`, `features/ai/support_agents/`, `features/security/`.
- Every scenario carries a comment above it: `# E12 — Edge case: …`.
- Every When-step drives the real screen (Playwright), except the rake task row (E25, E26) and the MCP
  client row (E56), which drive the task and the `/mcp` endpoint as an external client would.
- Times are IST; the 15-minute fix window is measured from the preview's issue time.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Golden Angels | entity 18; Support Assistant on |
| Second firm | Northwind Capital | entity 77; user Omar Khan (company admin) |
| Fund | Alpha AIF I | Golden Angels |
| Fund | Alpha AIF II | Golden Angels |
| User | Meera Iyer | Golden Angels fund manager; may edit templates |
| User | Priya Nair | Golden Angels; uploaded the templates |
| User | Arjun Rao | Golden Angels; may view documents, not edit |
| Investor / commitment | Delta LLP / D1234 | Alpha AIF I; KYC `ubo_no` "2" |
| Investor / commitment | Kappa Trust / K5678 | Alpha AIF I; KYC `ubo_no` "3" |
| Commitments | 10 commitments | Alpha AIF I, for run-level rows |
| Fixture | `fatca_broken.docx` | 8 fields; 4 rule-1, 1 rule-9, 2 rule-10 (heading "Disclosure on Controlling Persons of the Entity 2" and "Date: Place:") = 7 problems; 55 words outside fields |
| Fixture | `fatca_fixed.docx` | Same words; 0 problems |
| Fixture | `clean.docx` | 20 value fields, `x:if/elsif/else/endIf`, `rows:each(r)/endEach`, `@logo:start/end`, `comment/endComment`, `x:if(any?)`; 0 problems |
| Fixture | `rule_<n>.docx` | One per rule 1–10 (see § 2) |
| Fixture | `no_end.docx` | `investor_kyc.individual?:if` with no end (rule 6) |
| Template "FATCA check" | doc on Alpha AIF I | file `fatca_broken.docx`, stored before release (no check row); 12 generated documents, 2 sent for e-sign |

---

## 1. Upload and card — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Upload refused | Meera on Alpha AIF I › Documents › New Document, Template on | she saves `fatca_broken.docx` | not saved; "This template has 7 problems…"; 7 rows with where / field / fix | TFC: Upload refused | documents/template_check_upload.feature |
| H2 | Clean upload | same | she saves `clean.docx` | saved; card "✓ No problems found", checked time, counts "20 values, 1 condition, 1 loop" | TFC: Card after a clean upload; TFC: Clean template | documents/template_check_upload.feature |
| H4 | Check now on a stored template | "FATCA check" stored before release (no row) | Meera opens it and clicks Check now | card "Checking…", then "⚠ 7 problems found" without reload | TFC: Check now on a stored template | documents/template_check_upload.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Replace with broken file | template "Clean T" with `clean.docx` | Meera edits it and uploads `fatca_broken.docx` | refused; "Clean T" still downloads `clean.docx`; card still ✓ | TFC: Replace refused keeps the stored file | documents/template_check_upload.feature |
| E2 | Rename only | "FATCA check" card ⚠ 7 | Meera renames it "FATCA check v1" | saved; card unchanged | TFC: Rename a stored template with problems | documents/template_check_upload.feature |
| E3 | PDF template | — | Meera saves a PDF with Template on | saved; no card | TFC: PDF template not checked | documents/template_check_upload.feature |
| E4 | Non-template Word | — | Meera saves `fatca_broken.docx` with Template off | saved; no card | TFC: Upload refused (negative) | documents/template_check_upload.feature |
| E5 | Exactly 50 problems | fixture `fifty.docx` (50 rule-3) | Meera saves it | 50 rows; no "more" line | TFC: Upload refused | documents/template_check_upload.feature |
| E6 | 51 problems | fixture `fifty_one.docx` | Meera saves it | 50 rows + "…and 1 more problem" | TFC: Upload refused | documents/template_check_upload.feature |
| E7 | Over 25 MB | a 26 MB .docx | Meera saves it with Template on | refused: "too large to check (over 25 MB)" | TFC: Upload refused | documents/template_check_upload.feature |
| E8 | Markup in "where" text | fixture with "<b>Total</b>" typed before a rule-3 field | Meera saves it | row shows the literal text `<b>Total</b>`, not bold | TFC: Upload refused | documents/template_check_upload.feature |
| E25 | Backfill dry run | 3 templates on Golden Angels, none checked | ops runs `template_checks:backfill ENTITY_ID=18` | report "3 checked, 1 with problems (rule 1: 1)"; cards still "Not checked yet" | TFC: One-off run | documents/template_check_backfill.feature |
| E26 | Backfill execute | same | ops runs it with `EXECUTE=1` | all 3 cards show a result; no file changed; no notification | TFC: One-off run | documents/template_check_backfill.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Not a zip | a text file renamed `.docx` | Meera saves it with Template on | refused: "The file is not a readable Word document" | TFC: Upload refused | documents/template_check_upload.feature |
| X2 | Stored template, same broken file re-uploaded | "FATCA check" stored before release (card ⚠ 7) | Meera edits it and uploads `fatca_broken.docx` again | refused with the 7 rows; stored file unchanged | TFC: Replace refused keeps the stored file | documents/template_check_upload.feature |
| X3 | Zip without document body | a zip with no `word/document.xml`, named `.docx` | Meera saves it | refused: "The file is not a readable Word document" | TFC: Upload refused | documents/template_check_upload.feature |

---

## 2. Rules — Phase 1

All rows: Meera saves the fixture as a new template (Template on) and reads the problem rows.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H3 | FATCA rules | `fatca_broken.docx` | saved | rows: 4 × rule 1 "Delete the =", fixable, warning; 1 × rule 9 on "Date: Place:", fixable, not a stop as written (its fields start with "=", E63) — it stops once the "=" are removed, so the fix splits the line; 2 × rule 10 ("…Entity 2", "Date: Place:"), fixable | TFC: Equals sign on a condition; TFC: Two block fields on one line | documents/template_check_rules.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E9 | `:elsif` and `:elsIf` | `x:if`, `x:elsif`, `x:elsIf`, `x:else`, `x:endIf` on own lines | saved | no problems | TFC: Supported else-if spelling | documents/template_check_rules.feature |
| E10 | `:elseIf` | `x:elseIf` | saved | rule 2 "Use :elsif", fixable | TFC: Unsupported else-if spelling | documents/template_check_rules.feature |
| E11 | `:unless` | `x:unless` … | saved | rule 2, not fixable, "Use the opposite condition with :if" | TFC: Unsupported else-if spelling | documents/template_check_rules.feature |
| E12 | `:endif` lowercase | `x:if` … `x:endif` | saved | rule 2 fixable; no rule 6 reported for `x:if` (pairing uses the corrected keyword) | TFC: Unsupported else-if spelling | documents/template_check_rules.feature |
| E13 | Bare field | `investor_kyc.PAN` | saved | rule 3 "Add = at the start", fixable | TFC: Clean template (negative) | documents/template_check_rules.feature |
| E14 | No format switch | `MERGEFIELD Qty_in_words` | saved | rule 4, fixable | TFC: Field without format switch | documents/template_check_rules.feature |
| E15 | Space and quotes | `MERGEFIELD "=collected amount" \* MERGEFORMAT` | saved | rule 4, not fixable | TFC: Name with a space | documents/template_check_rules.feature |
| E16 | Literal «…» | text «=fund.name» typed | saved | rule 5, fixable | TFC: Clean template (negative) | documents/template_check_rules.feature |
| E17 | No end | `no_end.docx` | saved | rule 6, stops generation, not fixable | TFC: Section with no end | documents/template_check_rules.feature |
| E18 | Stray end | `x:endIf` alone | saved | rule 7, warning, not fixable | TFC: Clean template (negative) | documents/template_check_rules.feature |
| E19 | Crossed | `a:if`, `b:if`, `a:endIf`, `b:endIf` | saved | rule 8, stops generation | TFC: Clean template (negative) | documents/template_check_rules.feature |
| E20 | End name differs | `x:if` … `y:endIf` | saved | one rule 8 "«y:endIf» does not match the open section «x:if»" | TFC: Clean template (negative) | documents/template_check_rules.feature |
| E21 | Inline section | "Dear «x:if»Mr «x:endIf»Rao" | saved | no problems | TFC: Same-line section keeps its text | documents/template_check_rules.feature |
| E22 | Every keyword | `clean.docx` | saved | no problems | TFC: Clean template | documents/template_check_rules.feature |
| E23 | Header field | rule-1 field in the page header | saved | rule 1 row, where "Header: …" | TFC: Equals sign on a condition | documents/template_check_rules.feature |
| E24 | Table row control line | `rows:each(r)` in a row whose other cell says "Total" | saved | rule 10, not fixable ("table row") | TFC: Two block fields on one line | documents/template_check_rules.feature |
| E62 | Branch of a "?" condition | `else_question.docx`: `investor_kyc.individual?:if` … `:else` … `:endIf` | Meera uploads it | refused; 1 row, rule 2: "the condition name contains \"?\""; the engine builds the branch regex from the name unescaped, so the :else is never seen (found by the drift guard while building) | TFC: Unknown keyword | documents/template_check_rules.feature |
| E63 | Stop follows the engine: "=" start | `equals_no_end.docx`: `=x:if` with no end | uploaded / generated | rule 1 + rule 6 listed; rule 6 has no "Stops generation" (the engine takes `=x:if` as a value and renders); the FATCA file is likewise warning-only at generation (H8) | TFC: Stop problem (negative) | documents/template_check_sablon_drift.feature |
| E64 | Stop follows the engine: misspelt end | `endif_lowercase.docx`: `x:if` … `x:endif` | uploaded | one rule-2 row (E12) marked "Stops generation": the engine never finds «x:endIf» and raises | TFC: Stop problem | documents/template_check_rules.feature |
| E65 | Check now while one is queued (review of PR 2005) | an earlier Check now is still queued | Check now again | card shows "Checking…", not the previous result | TFC: Check now | documents/template_check_upload.feature |
| E66 | Before-fix copy name (review) | preview at 10:31 | "yes, overwrite" 14 min 59 s later | the copy is named with the preview's time, as the warning said | SAT: Confirmed fix | ai/support_assistant/template_fix.feature |
| E67 | E-signature count (review) | 2 generated documents: one e-signature cancelled, one sent | preview | warning: "1 of those 2 is out for e-signature or signed" | SAT: Overwrite warning | ai/support_assistant/template_fix.feature |
| E68 | Ordinary words and links (review) | lookup returned the bare field «date» and FATCA fields | answer uses "date" in prose and a link whose path holds a field name | "date" stays prose; the link is whole | SAT: Field names in answers | ai/support_assistant/template_check.feature |
| E69 | Typed «…» sharing a run (review) | `two_typed.docx`: "Name: «investor_name», PAN: «pan»", "«pan» and «pan»" | fix | 4 changes, every word kept, nothing left | SAT: Confirmed fix | ai/support_assistant/template_fix.feature |
| E70 | Two sections in one table row (review) | `row_two_sections.docx`: «x:endIf» and «y:if» in one row | uploaded | refused with 3 rows (rule 9 not fixable in a row); no error | TFC: Two block fields on one line | documents/template_check_rules.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X4 | Drift guard | each `rule_<n>.docx` stored before release | Meera generates it for D1234 | the rendered document shows each rule's predicted effect (rule 1: section kept; rule 3/4/5/7: placeholder text; rule 6/8/9: generation fails; E62: a "?" condition's :else branch lost; rule 10: text missing) | TFC: Equals sign on a condition; TFC: Section with no end | documents/template_check_sablon_drift.feature |

---

## 3. Generation — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H5 | Clean template | `clean.docx` template, card ✓ | Meera generates for 10 commitments | 10 documents; no added message | TFC: Warning problem (negative) | documents/template_check_generation.feature |
| H6 | Warning template | template with 4 rule-1, stored before release | Meera generates for 10 commitments | 10 documents; one warning "Template '…' has 4 problems…" | TFC: Warning problem | documents/template_check_generation.feature |
| H7 | Stop template | `no_end.docx` template (stored before release) + clean template in the same run | Meera generates for 10 commitments | no document from `no_end`; one message "'…' was not generated: the section starting «investor_kyc.individual?:if» has no end"; 10 documents from the clean one | TFC: Stop problem | documents/template_check_generation.feature |
| H8 | Never checked | "FATCA check" stored before release | Meera generates for D1234 | check runs once, row stored (`generation`); document generated; one warning | TFC: Never checked | documents/template_check_generation.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E27 | Two warning templates | two templates with problems | one run | two warnings, one per template | TFC: Warning problem | documents/template_check_generation.feature |
| E28 | Stop × 10 records | `no_end` template, 10 commitments | run | exactly one message, not 10 | TFC: Stop problem | documents/template_check_generation.feature |
| E29 | File replaced | template checked ⚠, then replaced with `clean.docx` | run | no warning (new file's row is clean) | TFC: Never checked | documents/template_check_generation.feature |
| E30 | Check now twice | Meera on the card | clicks Check now twice within a minute | one job; one new row | TFC: Check now on a stored template | documents/template_check_upload.feature |
| E31 | Generator outside the run loop | `no_end` used as an evergreen order template | Meera generates the order document | fails with the plain problem text | TFC: Stop problem | documents/template_check_generation.feature |
| E32 | FATCA fixed end to end | "FATCA check" with `fatca_fixed.docx` | Meera generates for D1234 and K5678 | D1234's document has no "Entity 3" heading; K5678's has it | TFC: Warning problem (negative) | documents/template_check_generation.feature |
| E33 | Rule 10 only | template with "Date:" on an endIf line | run for D1234 | generated; one warning | TFC: Warning problem | documents/template_check_generation.feature |
| E34 | Unreadable stored file | stored template whose file can't be opened | run | gate treats as not checked; generation proceeds as today (and fails as today with the engine's error) | TFC: Never checked | documents/template_check_generation.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X5 | View-only Check now | Arjun on "FATCA check" | opens it; posts Check now directly | no button; direct POST refused (not authorized) | TFC: Check now on a stored template | security/template_check_security.feature |
| X6 | Other firm | Omar (Northwind) | posts Check now for Golden Angels' template id | refused (not found) | TFC: Check now on a stored template | security/template_check_security.feature |
| X7 | Lost edit rights | job queued for Meera; her edit rights removed before it runs | job runs | no row stored; card unchanged | TFC: Check now on a stored template | documents/template_check_upload.feature |
| X8 | Error email | `no_end` template run | run completes | error email lists "'…' was not generated: …" | TFC: Stop problem | documents/template_check_generation.feature |

---

## 4. Automatic fix — Phase 4

Driven through the Support Assistant (§ 5): Meera asks to fix, confirms "yes, overwrite", then the
template's file is downloaded and inspected.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H9 | FATCA fix | "FATCA check" (7 problems) | fix confirmed | 6 changes (4 "=" removed, 2 lines split) fixing 7 problems; 55 = 55 words; re-check clean | TFC: FATCA fix | ai/support_assistant/template_fix.feature |
| H10 | Every fixable rule | template with one each of rules 1, 2 (`:elseIf`), 3, 4 (switch), 5, 9, 10 | fix confirmed | 7 changes; re-check clean | TFC: FATCA fix | ai/support_assistant/template_fix.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E35 | Numbered line | rule 10 on a numbered paragraph "5.2 Date: «x:endIf»" | fixed | "5.2 Date:" keeps its number; field paragraph has none | TFC: FATCA fix | ai/support_assistant/template_fix.feature |
| E36 | 9 and 10 together | "Date: Place: «a:endIf» «b:if»" | fixed | three paragraphs: text / «a:endIf» / «b:if» | TFC: FATCA fix | ai/support_assistant/template_fix.feature |
| E37 | `:unless` left | rule 1 + `:unless` | fixed | rule 1 fixed; `:unless` listed "needs a person" | SAT: Partly fixable | ai/support_assistant/template_fix.feature |
| E38 | Space name left | rule 3 + `"=collected amount"` | fixed | rule 3 fixed; rule 4 listed | SAT: Partly fixable | ai/support_assistant/template_fix.feature |
| E39 | Row line left | rule 1 + E24's row | fixed | rule 1 fixed; row listed | SAT: Partly fixable | ai/support_assistant/template_fix.feature |
| E40 | Only unfixable | `no_end.docx` | Meera asks to fix | no warning; explains adding the end in Word | SAT: Nothing to fix automatically | ai/support_assistant/template_fix.feature |
| E41 | Split instruction runs | rule-1 field whose code spans 3 `instrText` runs | fixed | field reads `x:if`; one run holds the code | TFC: FATCA fix | ai/support_assistant/template_fix.feature |
| E42 | Header fix | rule-1 field in the header | fixed | header field fixed | TFC: FATCA fix | ai/support_assistant/template_fix.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X9 | Split would join/break words | "Place:«a:endIf»Mumbai" (no space) + one rule-1 | fix confirmed | rule 1 fixed; that line not split, listed "could not be fixed safely"; words unchanged | TFC: Word change refused | ai/support_assistant/template_fix.feature |

---

## 5. Support Assistant — Phases 3 and 4

Rows use the scripted model steps ("the model will look up … with", "the model will answer") and the
real chat window.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H11 | Check a template | "FATCA check" | Meera asks "What's wrong with the FATCA check template?" | guide loaded; lookup returns 7 problems; answer shows `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if` | SAT: Check a template; SAT: Template question loads the guide; SAT: Field name kept | ai/support_assistant/template_check.feature |
| H12 | Record check | same | Meera asks "Why did the UBO 3 page print for Delta LLP?" | lookup with D1234: `compare_ubo_no_gteq_2` Yes, `compare_ubo_no_gteq_3` No; result holds no KYC values | SAT: Condition value for Delta LLP | ai/support_assistant/template_check.feature |
| H13 | Preview | same | Meera: "Fix the FATCA check template" | template unchanged; warning verbatim: folder, 6 changes, 55 words, 12 generated, 2 e-sign, copy name, "Reply "yes, overwrite"" | SAT: Preview shows the warning | ai/support_assistant/template_fix.feature |
| H14 | Confirmed fix | H13 done | Meera: "yes, overwrite" (2 minutes later) | file replaced (H9); copy "FATCA check (before fix …)" not a template; card ✓; history entry "Fixed by Meera Iyer via the Support Assistant"; answer lists 6 changes with links | SAT: Confirmed fix | ai/support_assistant/template_fix.feature |
| H15 | Uploader notified | Priya uploaded "FATCA check" | H14 | Priya's bell: "Meera Iyer fixed 'FATCA check' through the Support Assistant" + copy link | SAT: Uploader notified | ai/support_assistant/template_fix.feature |
| H16 | Copy never a template | H14 done | Meera generates FATCA for Alpha AIF I | only "FATCA check" used; copy not offered | SAT: Before-fix copy never used for generation | ai/support_assistant/template_fix.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E43 | Missing field on record | template with `=investor_kyc.custom_fields.ubo_nmbr` | asked with D1234 | listed "does not exist on this record — prints blank" | SAT: Field missing on the record | ai/support_assistant/template_check.feature |
| E44 | KYC and fund records | KYC template; fund template | asked with Delta LLP's KYC; with Alpha AIF I | conditions evaluated for each (a KYC is an IndividualKyc / NonIndividualKyc: looked up by its base class) | SAT: KYC and fund records | ai/support_assistant/template_check.feature |
| E45 | Unsupported record type | call notice template | asked with a capital call | "a record check is not available…"; problems still listed | SAT: Check a template | ai/support_assistant/template_check.feature |
| E46 | Non-template question | — | Meera asks about a call amount | guide not loaded | SAT: Other question does not load it | ai/support_assistant/template_check.feature |
| E47 | Other identifier | model answer also names `capital_commitment_doc_generator` | H11 | that name removed; field name kept | SAT: Other identifier still removed | ai/support_assistant/template_check.feature |
| E48 | Not yet checked | "FATCA check" no row | H11 | lookup checks and stores a row (`assistant`); card now ⚠ 7 | SAT: Check a template | ai/support_assistant/template_check.feature |
| E49 | Declines | H13 done | Meera: "no, leave it" | nothing changes; "OK, I've left the template as it is." | SAT: User declines | ai/support_assistant/template_fix.feature |
| E50 | Partly fixable | 2 rule-1 + 1 rule-6 | fix confirmed | 2 fixed and saved; answer: section with no end needs a person; card ⚠ 1 | SAT: Partly fixable | ai/support_assistant/template_fix.feature |
| E51 | Nothing fixable | `no_end.docx` | Meera asks to fix | no warning, no copy | SAT: Nothing to fix automatically | ai/support_assistant/template_fix.feature |
| E52 | Already clean | `clean.docx` | Meera asks to fix | "This template has no problems to fix"; no copy | SAT: Nothing to fix automatically | ai/support_assistant/template_fix.feature |
| E53 | Two previews | Meera previews twice | confirms the first | first applies; a later apply of the second is refused (file changed) and re-previews | SAT: File changed since preview | ai/support_assistant/template_fix.feature |
| E54 | At 14:59 | preview at 14:20:00 | "yes, overwrite" at 14:34:59 | applied | SAT: Confirmed fix | ai/support_assistant/template_fix.feature |
| E55 | WhatsApp | Meera on WhatsApp | asks to fix | no fix action; explains how to fix and that fixing is in the web chat | SAT: No fix on WhatsApp | ai/support_assistant/template_fix.feature |
| E56 | External AI client | MCP client of Golden Angels | lists tools; calls `check_document_template` | lookup listed and works; no fix tool | MCP: External client checks a template | api/mcp_check_document_template.feature |
| E57 | PDF template | a PDF template | Meera asks to check it | "This is not a Word template; only Word templates are checked" | SAT: Check a template | ai/support_assistant/template_check.feature |
| E58 | Name matches two | two templates named "FATCA check" (Fund I, Fund II) | asked by name | both listed with fund; asks which | SAT: Check a template | ai/support_assistant/template_check.feature |
| E61 | Fixer is the uploader | Meera uploaded the template | she fixes it | no bell | SAT: Uploader notified (negative) | ai/support_assistant/template_fix.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | Template not visible | a template in a folder Arjun can't open | Arjun asks about it | fixed access reply | SAT: Template the user may not open | ai/support_assistant/template_check.feature |
| X11 | Writer field | template with `=capital_commitment.touch` | asked with D1234 | field "could not be evaluated"; D1234 `updated_at` unchanged | SAT: Record check never writes | ai/support_assistant/template_check.feature |
| X12 | Record not visible | D1234 in a fund Arjun can't see | Arjun asks with D1234 | fixed access reply | SAT: Template the user may not open | ai/support_assistant/template_check.feature |
| X13 | View-only fix | Arjun may view "FATCA check" | asks to fix | fixed access reply; no change | SAT: View-only user | ai/support_assistant/template_fix.feature |
| X14 | Reference in another session | Meera's preview reference | scripted apply in Arjun's chat | refused; nothing changes | SAT: Confirmed fix (negative) | security/template_check_security.feature |
| X15 | Other firm's document | Omar's chat | scripted preview of Golden Angels' template id | not found or no access | SAT: Template the user may not open | security/template_check_security.feature |
| X16 | Expired | preview at 14:20:00 | "yes, overwrite" at 14:35:01 | nothing changes; fresh warning | SAT: Expired preview | ai/support_assistant/template_fix.feature |
| X17 | File changed | Priya replaces the file after the preview | "yes, overwrite" | nothing changes; fresh warning for the new file | SAT: File changed since preview | ai/support_assistant/template_fix.feature |
| X18 | Impersonated session | support signed in as Meera | asks to fix | Support Assistant refused (existing gate) | SAT: View-only user | security/template_check_security.feature |
| X19 | Apply in the preview turn | model scripted to call preview and apply in one turn | Meera: "fix it" | apply refused; only the warning shown | SAT: Preview shows the warning | security/template_check_security.feature |
| X20 | Apply twice | H14 done | scripted apply with the same reference | "already applied"; no second copy | SAT: Confirmed fix | ai/support_assistant/template_fix.feature |
| X21 | Unreadable template outside the run loop (review) | a stored template the check cannot read | a generator runs it outside DocGenJob | not refused as a Template Check stop (left to the engine, as E34) | TFC: Stop problem (negative) | documents/template_check_generation.feature |
| X22 | Fix would change words (review) | the fixer's final word check refuses | preview | "cannot be fixed automatically without changing the document's words"; no warning, no copy | SAT: Word gate | ai/support_assistant/template_fix.feature |
| X23 | No template copy left in /tmp (review) | — | preview and apply | the fixer's temp folder is removed each time | SAT: Confirmed fix | ai/support_assistant/template_fix.feature |

---

## 6. Fix Me agent — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | Covered by E59, E60 | The agent's normal flow is unchanged | — | — | — | — |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E59 | Fixer refuses `=…:if` | Fix Me workspace on a template (the insert tool is not offered to the model today, so the workspace call it makes is exercised directly) | insert `=investor_kyc.individual?:if` | insert refused: "block fields never start with \"=\"" | TFC: Fixer refuses equals on a condition | ai/support_agents/template_fix_agent.feature |
| E60 | Draft checked | Fix Me run on a template with a rule-3 field | draft saved | result panel lists "Template check: 1 problem" | TFC: Fixer draft checked | ai/support_agents/template_fix_agent.feature |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| — | None | Fix Me's own errors are unchanged | — | — | — | — |

---

## Coverage

| Group | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Upload and card | 3 | 10 | 3 | template_check_upload, template_check_backfill |
| 2 Rules | 1 | 16 | 1 | template_check_rules, template_check_sablon_drift |
| 3 Generation | 4 | 8 | 4 | template_check_generation, template_check_upload, security |
| 4 Automatic fix | 2 | 8 | 1 | support_assistant/template_fix |
| 5 Support Assistant | 6 | 17 | 11 | support_assistant/template_check, template_fix, mcp_server, security |
| 6 Fix Me agent | 0 | 2 | 0 | support_agents/template_fix_agent |
| **Total** | **16** | **61** | **20** | **9 files** |

- Every TFC and SAT spec scenario appears at least once in a Spec scenario column.
