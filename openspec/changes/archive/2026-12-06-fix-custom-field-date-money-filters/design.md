# Custom-field Date & Money Filters — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/forms/custom-field-filters/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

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
  - [① Field kinds](#-field-kinds)
  - [② Value input](#-value-input)
  - [③ Comparison builder](#-comparison-builder)
  - [④ Value reader](#-value-reader)
  - [⑤ Date reader](#-date-reader)
  - [⑥ Save-time normaliser](#-save-time-normaliser)
  - [⑦ One-time clean-up](#-one-time-clean-up)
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

- Tells the existing Filter panel the kind (date / number / text) of each "Show in Filter" custom field, so it reuses the date box it already has for date columns and shows a number box for Money/Number.
- Makes the one SQL expression every custom-field comparison already goes through treat empty values (missing, JSON `null`, `""`) as SQL `NULL`, and compare dates by their `YYYY-MM-DD` part.
- Stores every Date custom-field value as `YYYY-MM-DD` on save (same place as the existing custom-field format checks), and ships a dry-run-first console script in the docs for old values — modelled on [dashboard_widget_metadata_cleanup.md](../../../docs/operations/dashboard_widget_metadata_cleanup.md).

### The idea in one picture

```mermaid
flowchart LR
    K["① Field kinds<br/>date, number or text<br/>for each filter field"]
    I["② Value input<br/>date box, number box<br/>or text box"]
    C["③ Comparison builder<br/>one comparison<br/>per custom field"]
    R["④ Value reader<br/>a field's stored value,<br/>empty = no value"]
    D["⑤ Date reader<br/>reads a date the way<br/>the date check does"]
    S["⑥ Save-time normaliser<br/>stores dates as<br/>YYYY-MM-DD"]
    U["⑦ One-time clean-up<br/>rewrites old dates"]
    K -- "field kind" --> I
    I -- "ISO date<br/>or number" --> C
    C -- "field name<br/>+ kind" --> R
    S -- "reads with" --> D
    U -- "reads with" --> D
    S -- "new values" --> R
    U -- "old values" --> R
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Setup (exists today)"]
        FCF["Custom field<br/>type: DateField / Money / NumberField / …"] -->|"filter_in_search"| SIF["Show in Filter"]
    end
    subgraph QUERY["One filter request"]
        SIF --> REG["Registered filter field<br/>name, label, kind"]
        REG --> COND["Filter condition<br/>field · predicate · value"]
        COND --> EXPR["Value expression<br/>SQL for one field's value"]
    end
    subgraph STORE["One record"]
        JF["json_fields value"] -->|"missing / null / ''"| EMP["Empty value"]
        JF -->|"DateField"| STD["Standard date form<br/>YYYY-MM-DD"]
    end
    EXPR --> JF
```

- Setup: a company admin ticks Show in Filter on a custom field (exists today).
- One filter request: the controller registers that company's filter fields; each submitted condition is turned into SQL over the field's **value expression**.
- One record: custom values live in the record's `json_fields`; a Date custom field's value should be in the **standard date form**.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Custom field | A firm-defined field on a form type | *KYC Date* (DateField) | `form_custom_fields` |
| Show in Filter | Flag that offers the field in list filters | ticked on *KYC Date* | `form_custom_fields.filter_in_search` |
| Registered filter field | This company's filter field, as known for this request | `kyc_date → {label: "KYC Date", field_type: "DateField"}` | Not stored (`_cf_filter_fields` class attribute, per entity) |
| Field kind | How a field compares: date, number or text | DateField → date; Money → number | Not stored (derived from `field_type`) |
| Filter condition | One Filter panel row | KYC Date · gt · 2025-01-01 | URL `q` params |
| Predicate | The comparison in a condition | `gt`, `lteq`, `null`, `blank` | URL `q` params |
| Value expression | The SQL that reads one custom field's value for comparison | `SUBSTR(NULLIF(NULLIF(json_fields->>'$.kyc_date','null'),''),1,10)` | Not stored |
| Empty value | Missing key, JSON `null` or `""` | Investor C has no KYC Date | `json_fields` |
| Standard date form | `YYYY-MM-DD` text | `2025-02-20` | `json_fields` |
| Date reading | What the existing date check (`Date.parse`) makes of a value | `"20/02/2025"` → 20 Feb 2025 | Not stored |
| Doubtful reading | A reading worth a human look: no 4-digit year, or year outside 1900–2100 | `"01-03-25"` → 2001-03-25 | Not stored (clean-up `CHECK` marker) |

#### Empty value

- **What:** a custom field with no meaningful value.
- **Why:** MySQL's `->>` returns the 4-letter text `'null'` for a JSON `null`, and number casts turn `''` and `'null'` into `0`. Both then "pass" comparisons.

| Kind | Where it comes from | Example | Today on MySQL | After |
|---|---|---|---|---|
| Missing key | Field added after the record | `{}` | SQL NULL | SQL NULL |
| JSON null | `ensure_json_fields`, imports of blank cells | `{"kyc_date": null}` | `'null'` text | SQL NULL |
| Empty string | Blank number box on the form | `{"placement_fee": ""}` | `''` (number: `0`) | SQL NULL |

**What it does NOT cover:** a Text value `" "` or `"none"` — they are values. A Text value that is literally the word `null` is treated as empty (see [D1](#d1-empty-values-become-sql-null-in-one-expression)).

```mermaid
sequenceDiagram
    actor U as Rahul
    participant P as Filter panel
    participant DB as MySQL
    U->>P: KYC Date gt 01/01/2025
    P->>DB: SUBSTR(NULLIF(NULLIF(v,'null'),''),1,10) > '2025-01-01'
    DB-->>P: '2025-03-01' > ... true
    DB-->>P: NULL > ... unknown, row dropped
```

**Rules**
- Every predicate except `null` / `blank` / `not_null` / `present` drops empty values (SQL three-valued logic).
- `null` and `blank` match empty values; `not_null` does not.
- Same result on MySQL and SQLite.

#### Standard date form

- **What:** a Date custom field stored as `YYYY-MM-DD`.
- **Why:** text in this form sorts in date order, so comparisons on the first 10 characters are date comparisons on both databases.

| Source value | Date reading | Stored | Doubtful? |
|---|---|---|---|
| `Date` 2025-03-01 (xlsx date cell → `sanitize_cell` → `"2025-03-01"`) | 1 Mar 2025 | `2025-03-01` | no |
| `"2025-03-01T00:00:00+05:30"` (xlsx datetime cell) | 1 Mar 2025 | `2025-03-01` | no |
| `"20/02/2025"` | 20 Feb 2025 | `2025-02-20` | no |
| `"1-Mar-2025"` | 1 Mar 2025 | `2025-03-01` | no |
| `"01-03-25"` | 25 Mar 2001 | `2001-03-25` | yes — no 4-digit year |
| `"45292"` | 19 Oct 2045 | `2045-10-19` | yes — no 4-digit year form |
| `"TBD"` | none | unchanged → validation error | n/a |

**What it does NOT cover:** reinterpreting values. The reading is exactly what the existing `validate_date_field` already accepts and what record pages already show for a day-first user.

**Rules**
- Already `YYYY-MM-DD` → untouched.
- Unreadable → untouched (validation rejects on save; the clean-up prints `SKIP`).
- Empty → untouched.

### Walkthrough: one example, start to finish

Alpha Capital, fund *Alpha Growth Fund II*. Commitment form has *KYC Date* (DateField) and *Placement Fee* (Money), both Show in Filter. Production is MySQL.

Legend: ✓ correct · ✗ wrong · — not applicable.

**Phase 1 — data as it is today**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Before release | A: form save, 1 Mar 2025, fee 50000 | native date input | `kyc_date: "2025-03-01"`, `placement_fee: "50000"` |
| 2 | Before release | B: form save, 15 Jun 2024, fee 200000 | same | `"2024-06-15"`, `"200000"` |
| 3 | Before release | C: created, both left blank | `ensure_json_fields` writes nulls; blank number box sends `""` | `kyc_date: null`, `placement_fee: ""` |
| 4 | Before release | D: imported, KYC Date text cell `20/02/2025`, fee 75000 | `ImportUtil#setup_custom_fields` stores as given | `"20/02/2025"`, `"75000"` |

**Phase 2 — after release, before clean-up**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 5 | Day 1 | Rahul opens the filter, picks KYC Date | field kinds (①) says *date*; value input (②) swaps in the date box | Date box shown |
| 6 | Day 1 | Types `01/01/2025`, adds Placement Fee `lt` `100000`, searches | value input (②) submits `2025-01-01`; comparison builder (③) asks the value reader (④) for a date / number expression | SQL with `SUBSTR(NULLIF…)` and `CAST(NULLIF… AS DECIMAL)` |
| 7 | Day 1 | Results | value reader (④) makes C's values NULL; D's `"20/02/2025"` sorts before `"2025-01-01"` | A ✓<br>B excluded ✓<br>C excluded ✓<br>**D excluded ✗ (old value)** |
| 8 | Day 1 | A new import row for E, `05/04/2025` | save-time normaliser (⑥) uses the date reader (⑤) | `kyc_date: "2025-04-05"` |
| 9 | Day 1 | Import row F, `TBD` (mistake) | normaliser (⑥) leaves it; `validate_date_field` fails | Row error "KYC Date must be a valid date" |

**Phase 3 — support runs the clean-up**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 10 | Day 2 | Priya pastes the script, `apply = false` | one-time clean-up (⑦) scans DateField values not in standard form, reads each with the date reader (⑤) | `WOULD FIX CapitalCommitment #812 (entity 41) kyc_date: "20/02/2025" -> "2025-02-20"` |
| 11 | Day 2 | Sets `apply = true`, runs again | `update_all(json_fields: …)` per record | `FIX …` line; D stores `"2025-02-20"` |
| 12 | Day 2 | Runs once more | nothing left outside the standard form | `0 fixed` |
| 13 | Day 2 | Rahul re-runs his filter | same as row 6 | A ✓<br>**D ✓**<br>E ✓ (`2025-04-05`, fee none → excluded by fee) |

Snapshot at row 10:

```
WOULD FIX CapitalCommitment #812 (entity 41) kyc_date: "20/02/2025" -> "2025-02-20"
WOULD FIX InvestorKyc #3307 (entity 41) dob: "01-03-25" -> "2001-03-25" CHECK
SKIP      CapitalCommitment #915 (entity 41) kyc_date: "TBD" (not a date)
-- dry run: 2 would fix (1 CHECK), 1 skipped
```

**What to notice**
- The UI fix is reuse: the date box already exists; only its trigger was missing.
- One expression (④) fixes empties for every type and for auto-assignment rules.
- New data is clean from release; old data is fixed by a person who reviews before writing.
- Phase 2 row 7 is the expected interim state; the post-deploy step closes it.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Kinds come from registered filter fields | The helper already knows each company's field types per request | [①](#-field-kinds) |
| 2 | Reuse the date box | Same widget and invariant as date columns | [②](#-value-input) |
| 3 | One value expression | Empties → NULL, dates → first 10 chars, numbers → cast | [④](#-value-reader) |
| 4 | One date reading | Save-time normaliser and clean-up share `normalize_date_value` | [⑤](#-date-reader) |
| 5 | Humans apply the data fix | Dry run, CHECK/SKIP review, then apply | [⑦](#-one-time-clean-up) |

**FAQ**

| Question | Answer |
|---|---|
| Why not just cast dates to DATE in SQL? | MySQL `CAST` and SQLite `DATE()` treat odd strings and time-zone offsets differently; SQLite shifts `+05:30` into UTC. See [D2](#d2-dates-compare-on-the-first-10-characters). |
| Does this need a migration? | No schema change. Data fix is a manual script. |
| Why does the walkthrough show D wrong after release? | Old values change only when support runs the clean-up; that step is in [Post-deploy steps](#post-deploy-steps). |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    K["① ApplicationHelper#ransack_filter_attribute_types<br/>+ WithCustomField.cf_filter_kinds<br/><i>kind of each filter field</i>"]:::mod
    I["② layouts/_condition_fields + filter_controller.js<br/>+ ransack_date_value_field<br/><i>shows the matching input</i>"]:::mod
    C["③ WithCustomField.define_cf_ransacker<br/>+ ransacker :json_field_number<br/><i>one comparison per field</i>"]:::mod
    R["④ WithCustomField.json_value_node<br/><i>SQL for one field's value</i>"]:::mod
    D["⑤ WithCustomField.normalize_date_value<br/><i>Date.parse reading to YYYY-MM-DD</i>"]:::new
    S["⑥ WithCustomField#normalize_custom_date_fields<br/><i>before_validation on save</i>"]:::new
    U["⑦ docs/operations/<br/>custom_field_date_cleanup.md<br/><i>console script, dry run first</i>"]:::new
    K -- "{name => 'date'<br/>| 'number'}" --> I
    I -- "q[c][n][v]<br/>ISO / number" --> C
    C -- "json_value_node<br/>(table, name, as:)" --> R
    S -- "normalize_date_value(v)" --> D
    U -- "normalize_date_value(v)" --> D
    S -- "json_fields[name]<br/>= 'YYYY-MM-DD'" --> R
    U -- "update_all<br/>(json_fields:)" --> R
    click K "#-field-kinds" "Open card ①"
    click I "#-value-input" "Open card ②"
    click C "#-comparison-builder" "Open card ③"
    click R "#-value-reader" "Open card ④"
    click D "#-date-reader" "Open card ⑤"
    click S "#-save-time-normaliser" "Open card ⑥"
    click U "#-one-time-clean-up" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Field kinds | `ransack_filter_attribute_types`, `WithCustomField.cf_filter_kinds` | Adds custom-field kinds (own + association) to the type map | Filter panel render | `date` / `number` / none per name | [card ① →](#-field-kinds) |
| ② | Value input | `_condition_fields.html.erb`, `filter_controller.js#toggleValueField`, `ransack_date_value_field` | Shows date box, number box or text box | Render + attribute change | Which input is enabled | [card ② →](#-value-input) |
| ③ | Comparison builder | `define_cf_ransacker`, `ransacker :json_field_number` | Asks ④ for the right expression | Every filter / rule query | Kind from current company's field type | [card ③ →](#-comparison-builder) |
| ④ | Value reader | `WithCustomField.json_value_node` | Builds the value SQL | Every custom-field comparison | Empty → NULL; text / date / number form | [card ④ →](#-value-reader) |
| ⑤ | Date reader | `WithCustomField.normalize_date_value` | One value → `YYYY-MM-DD` or unchanged | ⑥ and ⑦ | Readable or not | [card ⑤ →](#-date-reader) |
| ⑥ | Save-time normaliser | `before_validation :normalize_custom_date_fields` | Rewrites DateField values before checks | Every save with a form type | Which fields are DateField | [card ⑥ →](#-save-time-normaliser) |
| ⑦ | One-time clean-up | Script in `docs/operations/custom_field_date_cleanup.md` | Finds + rewrites old values | Once, by hand | FIX / CHECK / SKIP | [card ⑦ →](#-one-time-clean-up) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Rahul
    participant CC as CapitalCommitmentsController
    participant WF as WithCustomFieldFilter
    participant H as ransack_filter_attribute_types
    participant JS as filter_controller.js
    participant RS as define_cf_ransacker
    participant JV as json_value_node
    participant DB as MySQL
    U->>CC: GET /capital_commitments?filter=true
    CC->>WF: load_filterable_custom_fields
    WF->>WF: register_cf_ransackers(entity, fields)
    CC->>H: type map (render _filter)
    H-->>JS: {"kyc_date":"date","placement_fee":"number",…}
    U->>JS: pick KYC Date
    JS-->>U: date box (hidden ISO enabled)
    U->>CC: GET ?q[c][0][a][0][name]=kyc_date&p=gt&v=2025-01-01
    CC->>RS: Ransack builds condition
    RS->>JV: json_value_node(table, "kyc_date", as: :date)
    JV-->>RS: SUBSTR(NULLIF(NULLIF(->>,'null'),''),1,10)
    RS->>DB: … > '2025-01-01'
    DB-->>U: matching commitments, empties dropped
```

### Lifecycles

N/A — no stored or derived status. A Date value's form (non-standard → standard) is a one-way rewrite, shown in [⑥](#-save-time-normaliser) and [⑦](#-one-time-clean-up).

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Any list › Filter, Date custom field | Plain text box | Locale date box with calendar | All users with the list |
| Any list › Filter, Money/Number custom field | Plain text box | Number box | Same |
| Filter results | Empty values match comparisons | Empty values never match | Same |

The main journey and mockups are in the [proposal](proposal.md#workflow-journey).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Filter panel condition row (`layouts/_condition_fields`) | partial in every index | Its own date-column row (same partial) | unchanged | n/a | unchanged (GET submit) | unchanged | the subject of the change | unchanged | date box tooltip "Enter date in dd/mm/yyyy format" (exists) | unchanged |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Empty values become SQL NULL in one expression | One place, same on MySQL and SQLite |
| D2 | Dates compare on the first 10 characters | ISO text sorts as dates; no time-zone shift |
| D3 | Field kind token, not Rails column types | No change for standard numeric columns |
| D4 | Normalise in `before_validation` of `WithCustomField` | Covers every write path, before uniqueness |
| D5 | Normalised reading = existing `Date.parse` reading | Displayed dates don't move |
| D6 | Clean-up is a docs console script reusing ⑤ | User asked; reviewable dry run |

#### D1. Empty values become SQL NULL in one expression

- **Problem:** on MySQL `json_fields->>'$.kyc_date'` is `'null'` for a JSON null, so `'null' > '2025-01-01'`; `CAST('' AS DECIMAL)` is `0`, so empty fees pass `lt 100000`.
- **Decision:** `json_value_node` wraps the `->>` node in `NULLIF(NULLIF(x, 'null'), '')` for every kind, before any date/number shaping.
- **Why:**
  - Every filter ransacker and `json_field_number` already go through it.
  - `NULLIF` exists on both adapters; on SQLite the inner value is already NULL, so it is a no-op there.
  - Fixes `null`/`blank`/`not_null` too.
- **Not chosen:** `CASE WHEN JSON_TYPE(JSON_EXTRACT(…))='NULL'` — exact, but MySQL-only, needs an adapter branch and a different SQLite path that tests would never exercise.
- **Where:** `WithCustomField.json_value_node`.
- **Trade-off:** a Text value literally `"null"` now counts as empty. Accepted — no realistic input.

#### D2. Dates compare on the first 10 characters

- **Problem:** `"2025-01-01T00:00:00+05:30" > "2025-01-01"` is true, so "after 1 Jan" included 1 Jan.
- **Decision:** for `as: :date`, `SUBSTR(<D1 node>, 1, 10)`; compared against the ISO value the date box submits.
- **Why:**
  - Standard-form text sorts in date order.
  - `SUBSTR` is identical on MySQL and SQLite; no time-zone handling.
  - Non-standard values keep misbehaving the same way on both DBs until ⑦ fixes them — no silent per-DB difference.
- **Not chosen:** `CAST(x AS DATE)` / SQLite `DATE(x)` — SQLite converts `+05:30` to UTC (31 Dec), MySQL returns NULL for `20/02/2025`: results would differ between tests and production.
- **Where:** `WithCustomField.json_value_node`, `define_cf_ransacker`.

#### D3. Field kind token, not Rails column types

- **Problem:** the type map holds Rails column types; giving custom numeric fields `:decimal` and teaching JS "decimal → number box" would also change every standard decimal/integer column's input.
- **Decision:** custom fields map to `"date"` (reuses the existing `DATE_TYPES` branch) or `"number"` (new `NUMBER_TYPES = ["number"]` branch); standard columns keep their Rails types.
- **Why:** smallest blast radius; date reuses the existing branch unchanged.
- **Not chosen:** number box for all numeric columns — out of scope, untested across ~40 index pages.
- **Where:** `WithCustomField.cf_filter_kinds`, `ApplicationHelper#ransack_filter_attribute_types`, `filter_controller.js`.

#### D4. Normalise in `before_validation` of `WithCustomField`

- **Problem:** imports, API, MCP/onboarding tools and forms all write `json_fields`; fixing only `ImportUtil#setup_custom_fields` misses the rest.
- **Decision:** `before_validation :normalize_custom_date_fields`, guarded like `check_custom_field_formats` (`form_type.present? && skip_cf_before_save != true`).
- **Why:**
  - One place for every write path that validates.
  - Runs before `validate_unique_field`, so `"20/02/2025"` and `"2025-02-20"` are seen as the same value.
  - Reads `form_type.form_custom_fields` in memory (the same association `required_fields_for` loads) — no extra query.
- **Not chosen:** `before_save` — runs after uniqueness; import-only — misses API/MCP.
- **Where:** `WithCustomField`.
- **Gap accepted:** `save(validate: false)` and `skip_cf_before_save` paths (bulk account entries) don't normalise; they don't write user-entered dates.

#### D5. Normalised reading = existing `Date.parse` reading

- **Problem:** `"03/01/2025"` could be 3 Jan or 1 Mar.
- **Decision:** `normalize_date_value` uses `Date.parse` — what `validate_date_field` accepted at import and what record pages show (fallback in `Date.local_parse`) for day-first users.
- **Why:** no displayed date changes for day-first users (all `en` defaults); no second parsing rule.
- **Not chosen:** request locale (`Date.local_parse`) — imports run in Sidekiq at the default locale, so the reading would depend on where the save ran.
- **Where:** `WithCustomField.normalize_date_value`.
- **Known effect:** US-locale browsers showed ambiguous old text dates month-first; after normalisation they show the day-first reading. ⑦'s dry run lists these values for review.

#### D6. Clean-up is a docs console script reusing ⑤

- **Problem:** old non-standard values remain after release.
- **Decision:** paste-into-console script in `docs/operations/custom_field_date_cleanup.md`, `apply = false` by default, optional `entity_id`, calls `WithCustomField.normalize_date_value`.
- **Why:** user's choice (one-off, not a rake task); same reading as ⑥ by construction; a human reviews `CHECK`/`SKIP` before writing.
- **Not chosen:** data migration — no review, runs per environment automatically; rake task — user rule for one-off fixes.
- **Where:** `docs/operations/custom_field_date_cleanup.md`.

**FAQ**

| Question | Answer |
|---|---|
| Why not fix the existing `json_fields` ransacker used by rule *date* conditions? | It is a separate, text-only ransacker for auto-assignment rules; out of scope (proposal "not covered"). |
| Does the number cast still use `DECIMAL(20,4)` / `REAL`? | Yes, unchanged, applied to the D1 node. |
| Does `define_cf_ransacker` change shape? | No — still one ransacker per name, kind decided at query time from the current company. |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Field kinds

Gives the Filter panel the kind of each registered custom filter field, for the listed model and its ransackable associations.

| Owns | Reads / receives | Produces |
|---|---|---|
| `WithCustomField.cf_filter_kinds` | `_cf_filter_fields[Current.user.entity_id]` (set by `WithCustomFieldFilter`) | `{"kyc_date" => "date", "investor_founded_on" => "date", "placement_fee" => "number"}` merged into the type map |

```mermaid
flowchart TD
    A["ransack_filter_attribute_types(klass, assocs)"] --> B["column types (today)"]
    A --> C{"klass includes<br/>WithCustomField?"}
    C -- yes --> D["merge klass.cf_filter_kinds"]
    A --> E["per association"]
    E --> F{"assoc klass includes<br/>WithCustomField?"}
    F -- yes --> G["merge 'assoc_name' => kind<br/>(e.g. investor_onboarded_on)"]
```

- Kind map: `DateField → "date"`, `NumberField`/`Money` → `"number"` (`NUMERIC_FIELD_TYPES`), others omitted.
- A custom field name equal to a real column keeps the column's type (`define_cf_ransacker` leaves real ransackers alone too).
- No query: reads the class attribute.

**Worked examples:** H1, H5, E1, E2.

**FAQ**

| Question | Answer |
|---|---|
| What if the filter panel renders without `filter`/`q` params? | `WithCustomFieldFilter` didn't register, so no custom fields are listed at all — and none get kinds. Unchanged. |
| Another company's kinds leak? | No — keyed by `Current.user.entity_id`, like the names. |

### ② Value input

The condition row's value position: text input or the existing locale date widget; now also a number input.

| Owns | Reads / receives | Produces |
|---|---|---|
| Row markup + `toggleValueField` | type map from ① (`data-filter-attribute-types-value`) | exactly one enabled `value` input |

- Initial render: `_condition_fields.html.erb` already computes `current_attribute_type`; it already treats `date`; adds `"number"` → text input rendered with `type="number" step="any"`.
- On change: `toggleValueField` keeps its invariant (one enabled input) and additionally sets `textInput.type` to `number` or `text`.
- Date: no change to `ransack_date_value_field` or `locale-date` controller; it now fires for custom date fields because ① lists them.
- Build note: `DATE_TYPES` in JS includes `"date"`, so the `"date"` kind needs no JS change.

**Worked examples:** H1, H2, E1, E3.

**FAQ**

| Question | Answer |
|---|---|
| Why not a separate number partial? | The text input with a different `type` keeps the one-name/one-enabled invariant trivially. |
| A hand-typed URL with `v=01/01/2025`? | Compared as text, as today. The UI never submits it. |

### ③ Comparison builder

The ransackers that turn a condition into SQL for a custom field.

| Owns | Reads / receives | Produces |
|---|---|---|
| `define_cf_ransacker`, `ransacker :json_field_number` | field type via `cf_filter_field(name)` | `json_value_node(table, name, as: kind)` |

- `define_cf_ransacker`: kind = `:date` for DateField, `:number` for Money/NumberField, else `:text`.
- `json_field_number` (auto-assignment rules): `as: :number` — inherits D1, so empty values stop matching rules.
- Unchanged: the `json_fields` and `json_field_value` ransackers.

**Worked examples:** H3, H4, E7.

**FAQ**

| Question | Answer |
|---|---|
| Same name is date for one company, text for another? | Kind is decided per query from the current company's registration (existing behaviour). |

### ④ Value reader

The SQL expression for one custom field's value.

| Owns | Reads / receives | Produces |
|---|---|---|
| `json_value_node(table, key, as: :text \| :number \| :date)` | table, key, kind | Arel node |

```mermaid
flowchart LR
    A["table.json_fields ->> '$.key'"] --> B["NULLIF(…, 'null')"] --> C["NULLIF(…, '')"]
    C --> T{"as:"}
    T -- ":text" --> X["as is"]
    T -- ":number" --> N["CAST(… AS DECIMAL(20,4))<br/>SQLite: REAL"]
    T -- ":date" --> D["SUBSTR(…, 1, 10)"]
```

- Keyword change: `numeric: true` → `as: :number` (two callers, both in ③).
- Key still passed through `Arel::Nodes.build_quoted` (no interpolation).

**Worked examples:** H3, H4, E4, E5, E6, E8, E9, E10.

**FAQ**

| Question | Answer |
|---|---|
| Index use? | None today, none after — JSON path expressions are not indexed. |
| Why NULLIF before CAST? | So `''`/`'null'` never become `0`. |

### ⑤ Date reader

One value → standard date form, or unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| `WithCustomField.normalize_date_value(value)` | Any stored/incoming value | `"YYYY-MM-DD"` or the value unchanged |

```mermaid
flowchart TD
    V["value"] --> B{"blank?"}
    B -- yes --> R0["unchanged"]
    B -- no --> I{"Date / Time?"}
    I -- yes --> R1["to_date.iso8601"]
    I -- no --> S{"matches<br/>YYYY-MM-DD?"}
    S -- yes --> R2["unchanged"]
    S -- no --> P{"Date.parse(to_s)<br/>ok?"}
    P -- yes --> R3["iso8601"]
    P -- no --> R4["unchanged"]
```

- `YYYY-MM-DD` check is the whole value (`\A\d{4}-\d{2}-\d{2}\z`); `2025-03-01T…` goes through `Date.parse`, which keeps the date part without shifting.
- Pure function; no I/O.
- Doubtful-reading test (for ⑦ only) lives in the script, not here.

**Worked examples:** H6, H7, E11, E12, E13, X1.

**FAQ**

| Question | Answer |
|---|---|
| Why not reject `"45292"`? | The date check accepts it today; rejecting would be a new validation rule (out of scope). ⑦ flags it as CHECK. |

### ⑥ Save-time normaliser

| Owns | Reads / receives | Produces |
|---|---|---|
| `before_validation :normalize_custom_date_fields` | `form_type.form_custom_fields` (DateField), `json_fields` | rewritten `json_fields[name]` |

```mermaid
sequenceDiagram
    participant IM as ImportUtil#setup_custom_fields
    participant M as CapitalCommitment
    participant N as normalize_custom_date_fields
    participant V as check_custom_field_formats
    IM->>M: json_fields["kyc_date"] = "20/02/2025"
    M->>N: before_validation
    N->>N: normalize_date_value -> "2025-02-20"
    M->>V: validate (Date.parse ok, uniqueness on ISO)
    M-->>IM: saved
```

- Guard identical to `check_custom_field_formats`.
- Only writes when the value changes (no spurious `json_fields` dirty / audit).

**Worked examples:** H6, H7, E12, X1, X2.

**FAQ**

| Question | Answer |
|---|---|
| Audit noise? | Only when a value actually changes; form saves already store ISO, so no change for them. |

### ⑦ One-time clean-up

Console script in the docs: find Date custom-field values not in standard form, print, optionally rewrite.

| Owns | Reads / receives | Produces |
|---|---|---|
| `docs/operations/custom_field_date_cleanup.md` | `form_custom_fields` (DateField) + `form_types`, each model's `json_fields` | `WOULD FIX` / `FIX` / `SKIP` lines + totals; `update_all(json_fields:)` when `apply = true` |

```mermaid
flowchart TD
    A["FormCustomField DateField<br/>join form_types<br/>(entity_id filter optional)"] --> B["model = form_type.name.safe_constantize<br/>skip unless includes WithCustomField"]
    B --> C["model.unscoped.where(form_type_id)<br/>+ JSON_TYPE = 'STRING'<br/>+ NOT REGEXP '^\d{4}-\d{2}-\d{2}$'"]
    C --> D["find_each: normalize_date_value"]
    D --> E{"changed?"}
    E -- no --> S["SKIP (not a date)"]
    E -- yes --> F{"doubtful?"}
    F -- yes --> W1["WOULD FIX … CHECK"]
    F -- no --> W2["WOULD FIX"]
    W1 & W2 --> G{"apply?"}
    G -- yes --> H["reload json_fields,<br/>set key, update_all"]
```

- MySQL-only SQL (`JSON_TYPE`, `REGEXP`) is fine: the script runs on production consoles; bound parameters for the path.
- Records without `form_type_id` are not touched (their type can't be known).
- `update_all` by id (like `update_column`: no callbacks, no Audited row, no `updated_at` change; unlike it, works on read-only `WithSnapshot` rows, which get the same reformat); no Chewy index contains `json_fields` (checked: no `*_index.rb` references it), so no reindex.
- Re-run safe: second run finds nothing.

**Worked examples:** H8, H9, E14, E15, X3.

**FAQ**

| Question | Answer |
|---|---|
| Why not a rake task? | Team rule: one-off fixes are handed over as docs. |
| Big tables (account entries)? | The `REGEXP` filter runs in SQL; only non-standard rows are loaded, in batches. |
| Can it be run per firm? | Yes — `entity_id = 123` at the top. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace form_custom_fields {
        class WithCustomField {
            <<Concern>>
            +json_value_node(table, key, as) Arel$
            +normalize_date_value(value) String$
            +cf_filter_kinds() Hash$
            +define_cf_ransacker(name)$
            -normalize_custom_date_fields()
        }
    }
    namespace base {
        class ApplicationHelper {
            <<Helper>>
            +ransack_filter_attribute_types(klass, associations) Hash
        }
        class filter_controller {
            <<Stimulus>>
            +toggleValueField(select)
        }
    }
    ApplicationHelper ..> WithCustomField : cf_filter_kinds
    filter_controller ..> ApplicationHelper : attributeTypes value
```

### Data model and schema changes

N/A — no tables or columns change. `json_fields` values for DateFields change form only (see [Standard date form](#standard-date-form)).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | JSON `{name => "date" \| "number" \| rails_type}` in `data-filter-attribute-types-value` | ② never computes kinds |
| ② → ③ | `q[c][n][v]`: ISO `YYYY-MM-DD` for date, number text for number | Exactly one enabled input |
| ③ → ④ | `json_value_node(table, name, as:)` | ③ picks the kind; ④ never looks up field types |
| ⑥ → ⑤, ⑦ → ⑤ | `normalize_date_value(value)` → ISO or unchanged | ⑤ has no side effects |
| ⑥ → ④ | stored `json_fields[name]` in standard form | — |
| ⑦ → ④ | `update_all(json_fields:)` by id | apply only after dry run |

### Notifications

None. Considered investors (no emails/alerts about filters or data clean-up; investor-facing pages don't use these filters for notifications) and internal users (no alerts; the clean-up reports to the console only). No CustomNotification or Noticed change.

### Cross-cutting concerns

#### Transactions and queries

- Filter: same single query per page as today; expression is wider, no extra joins.
- ⑥: no extra query (association already loaded by `required_fields_for`).
- ⑦: one query per (form type, field) + batched loads of non-standard rows; one `UPDATE` per fixed record, no transaction needed (each write independent, re-run safe).

#### Exception handling and monitoring

N/A — no new failure modes beyond the existing validation message; the script prints errors per record and continues.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All Ruby in `misc/form_custom_fields`; helper in `core/base` calls its public class methods | `WithCustomFieldFilter` | ①③④⑤⑥ |
| 2 | Thin controllers | No controller change | — | — |
| 3 | Single responsibility | ④ builds SQL only; ⑤ parses only | `json_value_node` | ④⑤ |
| 4 | Reuse before you add | Date widget, `json_value_node`, `NUMERIC_FIELD_TYPES`, validation guard; `WithCustomField` change flagged for approval | `ransack_date_value_field` | ②④⑥ |
| 5 | Configuration as data | Not needed — no per-firm switch | — | — |
| 6 | Explicit state machines | Not needed — no status | — | — |
| 7 | Append-only audit | Not needed — no new records | — | — |
| 8 | Background work | Not needed — no jobs | — | — |
| 9 | Notifications | Not needed — none | — | — |
| 10 | UI | Existing Stimulus controller + partial, no new CSS | `filter_controller.js` | ② |
| 11 | Queries and data | Arel nodes, bound path, no N+1 | `json_value_node` | ④⑦ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Ships to all; data fix per region by hand | dashboard widget clean-up doc | ⑦ |
| 14 | YAGNI / DRY | One reader for ⑥ and ⑦; one expression for filters and rules | — | ④⑤ |

#### Performance

- Volume: filter queries unchanged in count; `SUBSTR`/`NULLIF` per row negligible next to JSON extraction.
- ⑥ runs in-memory per save.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Commitments index with custom-field filter | 10–500 | unchanged from today (no new query) | type map from class attribute | no per-field lookup in ① |
| Save with DateField (form / import row) | 1 | +0 | `form_type.form_custom_fields` reused | no `visible` scope query in ⑥ |
| ⑦ console script | all non-standard values | 1 per (form type, field) + batches | `find_each` on SQL-filtered rows | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new action; index policies unchanged | — | existing |
| 2 | Tenant isolation | Kinds read only the current entity's registration; ⑦ optionally scoped by `entity_id` | ①⑦ | E2 (existing "another company's fields" scenario) |
| 3 | Mass assignment | No new params | — | N/A — no params |
| 4 | No code from data | ⑦ uses `safe_constantize` + `include?(WithCustomField)` on `form_types.name` | ⑦ | console script, reviewed |
| 5 | Injection | JSON path via `build_quoted`; ⑦ binds the path; Ransack names still allowlisted via `cf_filter_names` | ④⑦ | H3 |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting and cost | N/A — no new endpoint | — | — |
| 11 | Audit and logging | ⑦ bypasses Audited (documented); console output is the record | ⑦ | doc |
| 12 | Verification | Brakeman clean on changed files | — | task |
| 13 | Stored paths and merge fields | N/A — no stored paths | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint | N/A — no hidden controls | — | — |
| 17 | Impersonation | N/A — no credential flows | — | — |
| 18 | Second person on money | N/A — no money figures written | — | — |
| 19 | Verification flags | N/A | — | — |
| 20 | Security events | N/A — no role/credential/export events | — | — |
| 21 | PII and secrets | N/A — no new columns; DOB-type dates rewritten in place, not logged beyond the console | ⑦ | — |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | JS only toggles `type`/`disabled`; no `innerHTML` | ② | — |
| 24 | Inbound and switch-on | N/A — no flags | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | TestFund | day-first locale (`en`) |
| FormType | CapitalCommitment / Default | `kyc_date` DateField, `placement_fee` Money, `region` TextField — all Show in Filter |
| Fund | FilterFund | — |
| Commitment A | 100,000 | `kyc_date: "2025-03-01"`, `placement_fee: "50000"`, `region: "West"` |
| Commitment B | 200,000 | `kyc_date: "2024-06-15"`, `placement_fee: "200000"`, `region: "East"` |
| Commitment C | 300,000 | `kyc_date: null`, `placement_fee: ""`, `region: null` (explicit JSON nulls) |
| Commitment D | 400,000 | `kyc_date: "2025-01-01T00:00:00+05:30"`, `placement_fee` key missing |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Date custom field shows date input | setup | open filter, pick KYC Date | date input visible, text input disabled | Date custom field shows the date input | features/core/custom_field_filter_search.feature |
| H2 | Locale date filters | setup | type `01/01/2025` in date box, gt, search | A only | Date entered in the locale format filters on that date | same |
| H3 | Empty date excluded from gt | setup | `kyc_date_gt=2025-01-01` | A listed; B, C, D not | Empty date excluded from greater than | same |
| H4 | Empty money excluded from lt | setup | `placement_fee_lt=100000` | A only (C `""`, D missing excluded) | Empty money excluded from less than | same |
| H5 | Money shows number input | setup | pick Placement Fee | value input `type=number` | Money custom field shows a number input | same |
| H6 | Import day-first text date | CapitalCommitment import with KYC Date `20/02/2025` | import | stored `2025-02-20` | Import of a day-first text date | features/misc/custom_field_date_normalisation.feature |
| H7 | Form save unchanged | setup | edit A, KYC Date 1 Mar 2025, save | stored `2025-03-01`, page shows `01/03/2025` | Form save unchanged | features/misc/custom_field_date_normalisation.feature |
| H8 | Clean-up dry run | Commitment with `kyc_date: "20/02/2025"` (saved skipping callbacks) | run doc script, `apply=false` | `WOULD FIX … "20/02/2025" -> "2025-02-20"`; value unchanged | Dry run changes nothing | manual — qa-checklist |
| H9 | Clean-up apply | same | `apply=true` | stored `2025-02-20`; `FIX` line | Apply rewrites readable values | manual — qa-checklist |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Reload keeps date input | H2 submitted | page reloads | row shows date box with `01/01/2025` | Reload keeps the date input | custom_field_filter_search.feature |
| E2 | Association date field | Investor FormType with filterable `onboarded_on` DateField | pick Investor › Onboarded On | date box | Associated record's Date custom field | same |
| E3 | Switching field resets input | KYC Date picked with value | pick Region | text input, empty | Date custom field shows the date input | same |
| E4 | Stored time part, gt | setup | `kyc_date_gt=2025-01-01` | D not listed | Stored time part ignored for greater than | same |
| E5 | Stored time part, gteq | setup | `kyc_date_gteq=2025-01-01` | A and D listed | Stored time part ignored for greater than or equal | same |
| E6 | Empty money excluded from gt -1 | setup | `placement_fee_gt=-1` | A, B only | Empty money excluded from greater than a negative number | same |
| E7 | Rule number condition skips empty | rule "Ticket Size lt 100", record with `ticket_size: null` | rule evaluated | no match | Less-than rule skips an empty number | features/core/workflow_rule_conditions.feature |
| E8 | Is null finds empties | setup | `kyc_date_null=1` | C listed; A, B, D not | Is null finds empty values | custom_field_filter_search.feature |
| E9 | Is not null excludes empties | setup | `placement_fee_not_null=1` | A, B listed | Is not null excludes empty values | same |
| E10 | Text field empty not matched by not_eq | setup | `region_not_eq=West` | B only (C null excluded) | Empty text excluded from not equals | same |
| E11 | Import date-time cell | import row with datetime 1 Mar 2025 00:00 | import | stored `2025-03-01` | Import of a date-time cell | features/misc/custom_field_date_normalisation.feature |
| E12 | Ambiguous text read day-first | save with `03/01/2025` | save | stored `2025-01-03` | Ambiguous text read day-first | features/misc/custom_field_date_normalisation.feature |
| E13 | Already standard untouched | A | save without change | `json_fields` not dirty | Form save unchanged | features/misc/custom_field_date_normalisation.feature |
| E14 | Doubtful reading flagged | value `01-03-25` | dry run | `… -> "2001-03-25" CHECK` | Doubtful reading flagged for review | manual — qa-checklist |
| E15 | Second run no-op | after H9 | apply again | `0 fixed` | Second run is a no-op | manual — qa-checklist |
| E16 | Is null kept | setup | pick Region, is null (true), search | C listed; row keeps Region / is null / true | Is null applied and kept | custom_field_filter_search.feature |
| E17 | Is blank on a Date custom field | setup | pick KYC Date, is blank, search | C listed; row kept | Is blank on a Date custom field | same |
| E18 | Standard column keeps the row | setup | pick Commitment date, is not null, search | row keeps Commitment date / is not null | Standard column | same |
| E19 | Back to a comparison with a value | Region, is null | switch to equals | empty text box | Back to a comparison with a value | same |
| E20 | Is blank false | setup | pick Region, is blank, false, search | A, B, D listed; row keeps is blank / false | Is blank false lists records with a value | same |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Unreadable import date | import row KYC Date `TBD` | import | row error "KYC Date must be a valid date"; nothing stored | Unreadable date refused | features/misc/custom_field_date_normalisation.feature |
| X2 | Unreadable date on form/API | save with `kyc_date: "TBD"` | save | validation error, record not saved | Unreadable date refused | features/misc/custom_field_date_normalisation.feature |
| X3 | Clean-up skips unreadable | value `TBD` (callbacks skipped) | dry run and apply | `SKIP` both times, value unchanged | Unreadable value skipped | manual — qa-checklist |

### Testing

- Cucumber only. Extend `features/core/custom_field_filter_search.feature` + `custom_field_filter_search_steps.rb` (new steps: filterable money field, commitment with explicit JSON nulls, `filter by … with predicate …`, input-type assertions). Save-time normalisation scenarios go in a new `features/misc/custom_field_date_normalisation.feature` (values assigned through `ImportUtil.sanitize_cell`, exactly as an import stores them, then saved); the rule scenario in `features/core/workflow_rule_conditions.feature`.
- Seeds MUST store explicit JSON `null` and `""` (not just missing keys) — but SQLite already returns NULL for JSON null, so the `'null'` path is only proven on MySQL: QA checklist covers it manually.
- ⑦ is verified by hand on staging (qa-checklist); no Cucumber for a docs script.
- Each scenario carries a comment `# H3 — design.md#worked-examples`; code comments name the IDs they implement.

### Risks and open questions

- Tests on SQLite can't reproduce MySQL's `'null'` → manual MySQL check in the QA checklist on staging before production.
- US-locale users see ambiguous old text dates change → dry run lists every rewrite; support reviews before apply.
- `"null"` literal Text value now treated as empty → accepted (D1).
- Doubtful readings (`01-03-25`) are already displayed that way today → flagged `CHECK`, fixed by the client if wrong.

No open questions.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| cf-date-cleanup-dry-run | production (each region) | Follow `docs/operations/custom_field_date_cleanup.md`: paste script in `bin/rails console` with `apply = false`; save the output | Lists old non-standard dates, CHECK and SKIP lines | Output saved and reviewed |
| cf-date-cleanup-apply | production (each region) | Same script with `apply = true`; then run once more and confirm `0 fixed` | Rewrites old dates so filters match them | Second run reports 0 |
| cf-filter-mysql-check | staging_in | Run the qa-checklist "MySQL null" section | SQLite tests can't prove the MySQL `'null'` path | All checklist rows pass |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [④](#-value-reader) — the one SQL change everything depends on. |
| Can the clean-up wait? | Yes; until it runs, only old non-standard dates misfilter (as today). |
