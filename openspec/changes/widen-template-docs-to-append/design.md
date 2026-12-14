# Longer "Docs to append" lists on templates — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Scale to the change.** This is a column-width change plus one validation. Sections that don't apply say `N/A — <reason>`.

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
  - [① Form input](#-form-input)
  - [② Controller](#-controller)
  - [③ Length check](#-length-check)
  - [④ Column](#-column)
  - [⑤ Template page and ⑥ Generators](#-template-page-and--generators)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Widens `documents.template_docs_to_append` from `varchar(255)` to `varchar(2000)`.
- Adds a model length validation and a matching `maxlength` on the form input, so a too-long list is a form error, not a MySQL `Data too long` 500.
- Follows the existing `Document` length-validation pattern (`owner_tag` ≤ 40, `tag_list` ≤ 120).

### The idea in one picture

```mermaid
flowchart LR
    F["① Form input<br/>where the admin types the list"]
    C["② Controller<br/>passes the list through"]
    V["③ Length check<br/>2000 characters or fewer"]
    D["④ Column<br/>stores up to 2000 characters"]
    S["⑤ Template page<br/>shows the saved list"]
    G["⑥ Generators<br/>append listed KYC docs"]
    F -- "typed list" --> C
    C -- "save" --> V
    V -- "valid list" --> D
    D -- "read" --> S
    D -- "read" --> G
```

### Key concepts

```mermaid
flowchart LR
    T["Template<br/>a document marked Template"] --> L["Docs to append list<br/>comma-separated names"]
    L --> M["Character limit<br/>2000"]
    L --> K["KYC documents<br/>matched by name"]
```

- A template carries one Docs to append list.
- The list is limited by character count, not by number of names.
- Generators split the list on commas and match names to the investor's KYC documents.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Template | A document with Template ticked, used for generation | "Commitment Agreement" | `documents.template = true` |
| Docs to append list | Comma-separated KYC document names appended to generated docs | `PAN, Address Proof, Cancelled Cheque` | `documents.template_docs_to_append` |
| Character limit | Most characters the list may hold, spaces and commas included | 2000 | Column limit + model validation |

### Walkthrough: one example, start to finish

Meera edits the "Commitment Agreement" template of fund "Alpha Growth Fund I".

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Edit | Meera types 12 names, 310 characters | the form input (①) allows up to 2000 | List in box |
| 2 | Save | Template saved | the controller (②) calls update; the length check (③) passes; the column (④) stores 310 chars | **Saved** |
| 3 | View | Template page shows full list | the template page (⑤) reads the column (④) | Full list shown |
| 4 | Generate | Ravi generates an agreement | the generators (⑥) split the list and append matching KYC docs | Agreement ends with KYC docs |
| 5 | Mistake | Meera pastes 2,150 chars via an API/JSON call (bypassing `maxlength`) | the length check (③) fails; nothing reaches the column (④) | **Refused**, "Template docs to append is too long (maximum is 2000 characters)"; old list kept |

```
+--------------------------------------------------------------+
| 1 error stopped this document being saved:                   |
|  - Template docs to append is too long (maximum is 2000      |
|    characters)                                               |
+--------------------------------------------------------------+
```

**What to notice**
- The model check (③) and the column (④) share one number, 2000, so the DB never raises first.
- The generators (⑥) don't change: they read the same string.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Widen in place | `varchar(255)` → `varchar(2000)` is metadata-only on MySQL | [④](#-column) |
| 2 | Validation matches column | Same 2000 in the model and DB | [③](#-length-check) |
| 3 | Readers unchanged | Generators and views read a String either way | [⑤⑥](#-template-page-and--generators) |

**FAQ**

| Question | Answer |
|---|---|
| Why not `text`? | A table rebuild (`ALGORITHM=COPY`) on `documents`; see [D1](#d1-varchar2000-not-text). |
| Does this change generation? | No. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    F["① documents/_form.html.erb<br/><i>text_field with maxlength 2000</i>"]:::mod
    C["② DocumentsController#update / #create<br/><i>permits template_docs_to_append</i>"]:::reuse
    V["③ Document validates length<br/><i>maximum: 2000</i>"]:::mod
    D["④ documents.template_docs_to_append<br/><i>varchar(2000)</i>"]:::mod
    S["⑤ documents/show.html.erb<br/><i>Documents to Append</i>"]:::reuse
    G["⑥ KycDocGenerator +<br/>CapitalCommitmentDocGenerator<br/><i>split on commas</i>"]:::reuse
    F -- "params[:document]" --> C
    C -- "@document.update" --> V
    V -- "INSERT/UPDATE" --> D
    D -- "String" --> S
    D -- "String" --> G
    click F "#-form-input" "Open card ①"
    click C "#-controller" "Open card ②"
    click V "#-length-check" "Open card ③"
    click D "#-column" "Open card ④"
    click S "#-template-page-and--generators" "Open card ⑤"
    click G "#-template-page-and--generators" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Form input | `documents/_form.html.erb` | Caps typing at 2000 | Form render | — | [card ①](#-form-input) |
| ② | Controller | `DocumentsController#create/#update` | Permits the param (unchanged) | Request | — | [card ②](#-controller) |
| ③ | Length check | `Document` validation | Refuses > 2000 | On save | Valid / invalid | [card ③](#-length-check) |
| ④ | Column | `documents.template_docs_to_append` | Stores ≤ 2000 chars | — | — | [card ④](#-column) |
| ⑤ | Template page | `documents/show.html.erb` | Shows the list (unchanged) | Page view | — | [card ⑤⑥](#-template-page-and--generators) |
| ⑥ | Generators | `KycDocGenerator`, `CapitalCommitmentDocGenerator` | Append listed docs (unchanged) | Doc generation | — | [card ⑤⑥](#-template-page-and--generators) |

### One run, end to end

```mermaid
sequenceDiagram
    actor A as Admin
    participant F as _form (①)
    participant C as DocumentsController (②)
    participant M as Document (③)
    participant DB as documents (④)
    A->>F: type 310-char list
    F->>C: PATCH /documents/:id
    C->>M: update(template_docs_to_append)
    M->>M: length <= 2000
    M->>DB: UPDATE varchar(2000)
    C-->>A: redirect to show (⑤)
```

### Lifecycles

N/A — no stored or derived status.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Document form › Template: Docs to append | 255 max; longer = 500 | 2000 max (`maxlength`); longer = form error | Users who edit documents |
| Template page › Documents to Append | Shows list | Same | Users who view documents |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Document form | form | existing `documents/_form` (FormCard) | unchanged | none | unchanged | none | none | unchanged | existing `form-text` hint kept | unchanged |

- Only an attribute is added to an existing input; no layout change.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | `varchar(2000)`, not `text` | In-place on MySQL, no table rebuild |
| D2 | Model validation + `maxlength` at the same 2000 | Form error instead of 500; SQLite tests can see it |
| D3 | Plain `change_column` with explicit `up`/`down` | Rails 8.1 keeps default, null, comment, collation, so MySQL stays in place |

#### D1. varchar(2000), not text

- **Problem:** lists over 255 characters fail to save; we need more room without pausing writes to `documents`.
- **Decision:** `change_column :documents, :template_docs_to_append, :string, limit: 2000`.
- **Why:**
  - utf8mb4 `varchar(255)` = 1020 bytes, already a 2-byte length prefix; `varchar(2000)` = 8000 bytes, same prefix → MySQL extends it `INPLACE`, metadata only, concurrent DML allowed.
  - `VARCHAR` → `TEXT` is `ALGORITHM=COPY`: full rebuild of `documents` with writes blocked.
  - 2000 characters ≈ 60–80 document names; far beyond real lists.
- **Not chosen:** `text` (table rebuild); a join table of documents (YAGNI — matching by name works).
- **Where:** `documents.template_docs_to_append`.

#### D2. Validation and maxlength at the same limit

- **Problem:** without a validation, a 2001-char list raises `ActiveRecord::ValueTooLong` on MySQL (500) and saves silently on SQLite (tests).
- **Decision:** `validates :template_docs_to_append, length: { maximum: 2000 }` on `Document`; `maxlength: 2000` on the `text_field`.
- **Why:**
  - Same pattern as `owner_tag` and `tag_list` on `Document`.
  - The form error list already renders `error.full_message`.
  - Only the validation is testable on SQLite.
- **Not chosen:** DB-only limit (500 page; untestable in Cucumber).
- **Where:** `Document`, `documents/_form.html.erb`.

#### D3. change_column, not raw SQL

- **Problem:** if the ALTER restates a different collation or nullability, MySQL falls back to `COPY`.
- **Decision:** use `change_column` in `up`; `down` restores `limit: 255`.
- **Why:**
  - `build_change_column_definition` (activerecord 8.1.4.1) copies `default`, `null`, `comment` and `collation` from the current column.
  - Works on MySQL (dev/prod) and SQLite (test schema) alike.
- **Not chosen:** `execute "ALTER ... ALGORITHM=INPLACE, LOCK=NONE"` — safer guard, but MySQL-only SQL in a migration; the collation check in [Post-deploy](#post-deploy-steps)/pre-deploy covers the risk.
- **Where:** `db/migrate/<ts>_widen_documents_template_docs_to_append.rb`.

**FAQ**

| Question | Answer |
|---|---|
| Is `down` safe? | Only if no value exceeds 255; shrinking is `COPY`. It exists for completeness. |
| Will MySQL ever copy the table? | Only if the column's charset/collation differs from what `change_column` restates; checked before deploy. |

---

## 3. One card per box

### ① Form input

The existing `text_field` in the Template section gets `maxlength: 2000`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Input cap | `document.template_docs_to_append` | `params[:document][:template_docs_to_append]` |

- Stays single-line; visibility toggle (`docform#showSignature`) unchanged.

**Worked examples:** E3.

**FAQ**

| Question | Answer |
|---|---|
| Why not a textarea? | Out of scope (proposal decision 2). |

### ② Controller

Unchanged. `document_params` already permits `:template_docs_to_append`; on validation failure the existing `update`/`create` render the form with errors.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | Form params | `@document.update` / `save` |

**Worked examples:** X1.

**FAQ**

| Question | Answer |
|---|---|
| Any new action? | No. |

### ③ Length check

`Document` validates `template_docs_to_append` length ≤ 2000 (nil/blank allowed).

| Owns | Reads / receives | Produces |
|---|---|---|
| The 2000 rule | Attribute value | `errors[:template_docs_to_append]` |

**Worked examples:** H1, E1, E2, X1.

**FAQ**

| Question | Answer |
|---|---|
| Does it affect non-template documents? | Only if they carry a value; the field is only shown for templates. |
| Can existing rows fail it? | No — today's column caps them at 255. |

### ④ Column

`documents.template_docs_to_append` becomes `varchar(2000)`. See [Data model](#data-model-and-schema-changes).

| Owns | Reads / receives | Produces |
|---|---|---|
| Storage | Validated string | Same string |

**Worked examples:** H1, E1.

**FAQ**

| Question | Answer |
|---|---|
| Data migration? | None; existing values untouched. |

### ⑤ Template page and ⑥ Generators

Unchanged readers. `show.html.erb` prints the string; `KycDocGenerator#generate` and `CapitalCommitmentDocGenerator#generate` do `downcase.split(",").map(&:strip)` and append matching KYC documents in list order.

| Owns | Reads / receives | Produces |
|---|---|---|
| Display / append order | The string | Page / generated PDF |

**Worked examples:** H1 (page). Generation is covered by the existing `doc_gen_commitment_agreements.feature` "image doc" scenario; it reads the same String, so no new scenario.

**FAQ**

| Question | Answer |
|---|---|
| Any change to name matching? | No. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Documents {
        class Document {
            <<Model>>
            +template_docs_to_append : String
            validates length max 2000
        }
    }
```

### Data model and schema changes

```mermaid
erDiagram
    documents {
        bigint id PK
        bigint entity_id FK
        boolean template
        string template_docs_to_append "CHANGED varchar(255) to varchar(2000)"
    }
```

**Indexes:** none on this column; none added.

**Schema changes**

**`documents`** (existing): the Docs to append list needs more than 255 characters.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `template_docs_to_append` | `string` → `string, limit: 2000` | Lists of 10+ KYC document names exceed 255 |

**Changes to existing models:**
- `Document`: one length validation (flagged as an existing-model change for review).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `document[template_docs_to_append]` ≤ 2000 chars | Form to controller |
| ② → ③ | `Document#update(attrs)` | Controller calls model |
| ③ → ④ | Valid String ≤ 2000 | Model writes column |
| ④ → ⑤ | String | Read only |
| ④ → ⑥ | String, comma-separated | Read only |

### Cross-cutting concerns

#### Transactions and queries

N/A — no new queries; single-row update as today.

#### Exception handling and monitoring

N/A — the validation turns the only failure (`ValueTooLong`) into a form error.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `core/documents` | — | ①③⑤ |
| 2 | Thin controllers | Rule in model; controller unchanged | `tag_list` length | ③ |
| 3 | Single responsibility | One rule, one place | — | ③ |
| 4 | Reuse before you add | Existing form, error list, validation style | `Document` length validations | ①③ |
| 5 | Configuration as data | not needed — fixed limit | — | — |
| 6 | State machines | not needed — no status | — | — |
| 7 | Append-only audit | not needed | — | — |
| 8 | Background work | not needed | — | — |
| 9 | Notifications | not needed | — | — |
| 10 | UI | Attribute on existing input | `documents/_form` | ① |
| 11 | Queries and data | Online DDL on a large table | — | ④ |
| 12 | AI | not needed | — | — |
| 13 | Rollout | All entities at once; no flag needed | — | — |
| 14 | YAGNI / DRY | No join table, no new component | — | — |

#### Performance

- `documents` is large: the ALTER must be `INPLACE` (D1/D3); verified before deploy.
- No new page, frame or job.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| None added | — | unchanged | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Unchanged `authorize` in create/update | ② | Existing |
| 2 | Tenant isolation | Unchanged; no new query | ② | Existing |
| 3 | Mass assignment | Param already permitted; no new param | ② | N/A |
| 4 | No code from data | N/A — string only split on commas | ⑥ | — |
| 5 | Injection | Names go into `where(name: [...])` (bound); show page escapes via ERB | ⑤⑥ | — |
| 6 | Background jobs | N/A — no job | — | — |
| 7 | Files and documents | N/A — no upload change | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A | — | — |
| 10 | Rate limiting and cost | N/A — no expensive endpoint | — | — |
| 11 | Audit and logging | N/A — no sensitive field | — | — |
| 12 | Verification | Brakeman clean on changed files | — | Brakeman |
| 13 | Stored paths and merge fields | N/A — not a path | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint | Model validation, not just `maxlength` | ③ | X1 |
| 17 | Impersonation | N/A | — | — |
| 18 | Second person on money | N/A | — | — |
| 19 | Verification flags | N/A | — | — |
| 20 | Security events | N/A | — | — |
| 21 | PII and secrets | N/A — document names, not PII | — | — |
| 22 | Emails that carry access | N/A | — | — |
| 23 | Front end | N/A — no JS change | — | — |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | "Alpha Capital" | — |
| Template document | "Commitment Agreement" | `template = true`, Docs to append `PAN` |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | 310-char list saved and shown | Template | Edit, set a 310-char list, save | Saved; show page displays full list | A list longer than 255 characters is saved and shown | `features/documents/template_docs_to_append.feature` |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Exactly 2000 chars | Template | Save a 2000-char list | Saved with whole list | A list of exactly 2000 characters is saved | same |
| E2 | Blank list | Template with list `PAN` | Clear the list, save | Saved, list blank | A blank list is still allowed | same |
| E3 | Input capped | Template | Open edit form | Docs to append input has `maxlength="2000"` | The form input is limited to 2000 characters | same |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | 2001 chars refused | Template with list `PAN` | Save a 2001-char list | Not saved; "Template docs to append is too long (maximum is 2000 characters)"; list still `PAN` | A list of 2001 characters is refused | same |

### Testing

- Cucumber only: one new `features/documents/template_docs_to_append.feature` (H1, E1–E3, X1).
- Reuse `document_screens_steps.rb` ("I edit the document", "I open the show page of the document"); X1 and E1 at model level (2001 chars can't be typed past `maxlength`).
- Each scenario carries its ID comment.
- Real MySQL behaviour (INPLACE, `ValueTooLong` gone) is checked by hand on dev MySQL — SQLite ignores varchar limits.

### Risks and open questions

- Column collation differs from the table default → ALTER silently becomes `COPY` → check `SHOW FULL COLUMNS FROM documents LIKE 'template_docs_to_append'` (read-only) on prod before deploy; it must match dev.
- Rollback with values > 255 → `down` fails → treat `down` as dev-only.

No open questions.

### Post-deploy steps

None — the migration runs with the deploy; no flags, rake tasks or data fixes.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [D1](#d1-varchar2000-not-text), then the migration and validation. |
| Will deploy pause document saves? | No — in-place, concurrent DML allowed. |
