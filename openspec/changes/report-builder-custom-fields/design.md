# Report Builder: custom fields as columns — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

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
  - [① Firm's custom field list](#-firms-custom-field-list)
  - [② Column catalog](#-column-catalog)
  - [③ Key reader](#-key-reader)
  - [④ Report engine](#-report-engine)
  - [⑤ Column pickers](#-column-pickers)
  - [⑥ Gatekeepers](#-gatekeepers)
  - [⑦ AI draft](#-ai-draft)
  - [⑧ Report page and Configure Grids](#-report-page-and-configure-grids)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Deferred: many-per-row custom fields](#deferred-many-per-row-custom-fields)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- The Report Builder's column list today is the same for every firm: it comes only from each table's class
  (searchable attributes, `STANDARD_COLUMNS`, `ADDITIONAL_COLUMNS`). This adds the **signed-in firm's custom
  fields** to that list, for the row table and for one-per-row related data.
- It follows the pattern Configure Grids already uses (`custom_fields.<name>` column keys, a per-firm lookup of
  form fields) and the pattern list filters use to read a custom value in SQL (`WithCustomField.json_value_node`).
- It also removes a dead end: Configure Grids on a Report Builder report now points to the builder.

### The idea in one picture

```mermaid
flowchart LR
    F["① Firm's custom field list<br/>this firm's fields per table"]
    C["② Column catalog<br/>what a report may show"]
    K["③ Key reader<br/>root or related? which type?"]
    E["④ Report engine<br/>reads each row's values"]
    P["⑤ Column pickers<br/>Guided setup and builder"]
    G["⑥ Gatekeepers<br/>refuse what isn't allowed"]
    A["⑦ AI draft<br/>told the fields, checked after"]
    R["⑧ Report page<br/>Edit columns, not Configure Grids"]
    F -- "names, labels,<br/>types" --> C
    F -- "field types" --> K
    C -- "offered columns" --> P
    C -- "allowed columns" --> G
    C -- "column list" --> A
    A -- "draft" --> G
    K -- "where to read" --> E
    R -- "opens" --> P
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Set up by the firm (exists today)"]
        FT["Form type<br/>one per table, sometimes several"] --> FCF["Custom field<br/>name, label, type"]
    end
    subgraph REPORT["One report"]
        RT["Row table"] --> OWN["Own custom column<br/>custom_fields.risk_rating"]
        RT --> ONE["One-per-row related data"] --> REL["Related custom column<br/>investor_kyc.custom_fields.risk_rating"]
        RT -.-> MANY["Many-per-row related data<br/>(no custom columns yet)"]
    end
    subgraph RECORD["One record"]
        JF["Its custom values<br/>json_fields"]
    end
    FCF --> OWN
    FCF --> REL
    OWN --> JF
    REL --> JF
```

- The firm defines custom fields on a **form type**; each record keeps its values in its own `json_fields`.
- A report picks columns: standard ones, its **own custom columns**, and **related custom columns** of
  one-per-row related data.
- A column's **key** says where to read; the field's **type** says how to show it.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Custom field | A field a firm adds to a form | Risk rating (Select) | `form_custom_fields` |
| Form type | A firm's form for one table | Acme's "InvestorKyc" form | `form_types` (`name` = class name) |
| Custom value | A record's value for a custom field | Ravi's Risk rating = Low | `<table>.json_fields` |
| Row table | What each report row is | Capital Commitment | `reports.template.root_model` |
| Related data | Another table joined to each row | Investor KYC | `reports.template.joins` |
| One-per-row | Related data with at most one record per row | commitment → its KYC | Not stored (from the association) |
| Many-per-row | Related data with several records per row | KYC → its commitments | Not stored (from the association) |
| Column key | The saved address of a column | `investor_kyc.custom_fields.risk_rating` | `grid_view_preferences.key` |
| Own custom column | A row-table custom field as a column | `custom_fields.risk_rating` | `grid_view_preferences.key` |
| Related custom column | A one-per-row table's custom field | `investor_kyc.custom_fields.rm_name` | `grid_view_preferences.key` |
| Field type | How a custom value is kept and shown | NumberField, DateField, CheckBox | `form_custom_fields.field_type` |
| Catalog | The list of columns a report may show | KYC standard fields + Risk rating | Not stored (worked out per request) |

#### Column key — where a column reads from

- **What:** the string saved for each report column. Custom keys use the same shape Configure Grids already saves.
- **Why:** one shape everywhere means stored keys are already validated (`GridViewPreference#key_is_attribute_path`,
  `SafeAttributePath`) and need no migration.

| Kind | Key shape | Example |
|---|---|---|
| Standard root column | `<column>` | `committed_amount` |
| Standard related column | `<relation>.<column>` | `investor_kyc.full_name` |
| Own custom column (new) | `custom_fields.<name>` | `custom_fields.source` |
| Related custom column (new) | `<relation>.custom_fields.<name>` | `investor_kyc.custom_fields.risk_rating` |

**What it does NOT cover:** `<many-per-row relation>.custom_fields.<name>` — refused in this change.

```mermaid
sequenceDiagram
    actor U as Rahul
    participant P as Picker
    participant G as Gatekeeper
    participant DB as grid_view_preferences
    U->>P: Add "Investor KYC › Risk rating"
    P->>G: key investor_kyc.custom_fields.risk_rating
    G->>G: Acme has risk_rating on InvestorKyc? one-per-row?
    G->>DB: save key + label "Investor KYC › Risk rating"
```

**Rules**
- The `custom_fields` segment is never an association; anything after it is a field name.
- A key is root when it has no dot **or** starts with `custom_fields.` — not "has no dot" as today.
- Refused keys are reported the same way unknown standard columns are today.

#### Field type — how a value is shown

| Field type | Shown as | Example |
|---|---|---|
| NumberField, Money | number (right-aligned, totalled) | 9,00,000.00 |
| DateField | date | 31 Mar 2026 |
| CheckBox | Yes/No, or the field's two option labels | Yes / "PEP" |
| Calculation | as stored (text) | "Medium" |
| Everything else (TextField, Select, Radio, MultiSelect, TextArea…) | text | Low |
| GridColumns, Header, File | never offered — no value of their own (a File's upload is a document) | — |

**What it does NOT cover:** currency of Money custom fields — shown as plain numbers (no symbol), as `json_fields`
carries no currency.

### Walkthrough: one example, start to finish

**Setup:** Acme has an Investor KYC form with *Risk rating* (Select), *Relationship manager* (Text), *Annual
income* (Number), *KYC review date* (Date). Ravi's KYC: Low / Asha Iyer; Meena's: High / Vikram Rao. Commitments:
F-001 ₹50 L (Ravi), F-002 ₹75 L (Ravi), F-003 ₹25 L (Meena), F-004 ₹10 L (no KYC). Rahul builds "Folios with
KYC risk".

Legend: ✓ done · ● we are here (this step is in progress, not done yet) · ○ not started.

**Phase 1 — pick the table and own columns**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | Rahul starts Guided setup | Picks Capital Commitment | — | ✓&nbsp;Pick&nbsp;table<br>**●&nbsp;Pick&nbsp;columns**<br>○&nbsp;Add&nbsp;related&nbsp;data<br>○&nbsp;Open&nbsp;report |
| 2 | Columns step opens | Sees standard fields plus *Source (Custom)* | the column catalog (②) asks the firm's custom field list (①) for Acme's Capital Commitment fields | Same as row 1 |
| 3 | Adds Folio, Committed amount, Source | 3 columns saved | the gatekeepers (⑥) accept `custom_fields.source` | ✓&nbsp;Pick&nbsp;table<br>✓&nbsp;Pick&nbsp;columns<br>**●&nbsp;Add&nbsp;related&nbsp;data**<br>○&nbsp;Open&nbsp;report |

**Phase 2 — related custom columns, including a mistake**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 4 | Adds Investor KYC | KYC columns listed, incl. Risk rating, RM | the key reader (③) says investor_kyc is one-per-row, so the column catalog (②) adds its custom fields | Same as row 3 |
| 5 | Adds Risk rating and RM | Columns `Investor KYC › Risk rating`, `› Relationship manager` | the gatekeepers (⑥) accept both | Same as row 3 |
| 6 | Mistake: a hand-edited request adds `capital_remittances.custom_fields.x` | Refused: "isn't available in this report" | the gatekeepers (⑥) see many-per-row | Same as row 3 |
| 7 | Preview | F-004 shows blank KYC cells | the report engine (④) reads the KYC values in one grouped query | ✓&nbsp;Pick&nbsp;table<br>✓&nbsp;Pick&nbsp;columns<br>✓&nbsp;Add&nbsp;related&nbsp;data<br>**●&nbsp;Open&nbsp;report** |

**Phase 3 — use it, and a stall**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 8 | Sorts by Risk rating | High, Low, Low, blank → reversed on desc | the report engine (④) uses the computed sort | ✓&nbsp;Open&nbsp;report |
| 9 | Meera deletes the RM field | RM column goes blank; health check warns | the gatekeepers (⑥) no longer find `rm_name` | Same as row 8 |
| 10 | Rahul clicks *Edit columns* on the report page | Builder opens on Columns; he removes RM | the report page (⑧) links to `edit_report_builder_path(tab: "columns")` | Same as row 8 |

**Snapshot at row 7:**

```
+--------+------------------+--------+-------------------+-------------------+
| Folio  | Committed amount | Source | Investor KYC >    | Investor KYC >    |
|        |                  |        | Risk rating       | Relationship mgr  |
+--------+------------------+--------+-------------------+-------------------+
| F-001  |    50,00,000.00  | Direct | Low               | Asha Iyer         |
| F-002  |    75,00,000.00  | Direct | Low               | Asha Iyer         |
| F-003  |    25,00,000.00  | Agent  | High              | Vikram Rao        |
| F-004  |    10,00,000.00  |        |                   |                   |   <- no KYC linked
+--------+------------------+--------+-------------------+-------------------+
| Total  |  1,60,00,000.00  |        |                   |                   |   50L+75L+25L+10L
+--------+------------------+--------+-------------------+-------------------+
```

**What to notice**
- One per-firm list (①) feeds every consumer, so the picker, the gatekeepers and the AI never disagree.
- Own custom values cost no query: they are already on the loaded row.
- Related custom values ride the existing one-per-row query; there is no query per row.
- A deleted field degrades to a blank column plus a warning, never an error.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Per-firm, per-request list | Custom fields are looked up for the signed-in firm on each request, never cached on a class | [①](#-firms-custom-field-list) |
| 2 | One catalog | Every reader of "allowed columns" goes through the catalog, now firm-aware | [②](#-column-catalog) |
| 3 | `custom_fields` is not a relation | The key reader decides root vs related and the type | [③](#-key-reader) |
| 4 | Read where it already is | Own values from the loaded row, related values in the existing grouped SQL | [④](#-report-engine) |
| 5 | Builder owns builder columns | Configure Grids sends Report Builder reports to the builder | [⑧](#-report-page-and-configure-grids) |

**FAQ**

| Question | Answer |
|---|---|
| Does any existing report change? | No. Only reports that add a custom column read custom values. |
| Why not cache the list? | Custom fields are per firm; a class-level cache would show one firm's fields to another. See [D2](#d2-per-firm-list-memoised-per-request). |
| Why not the many-per-row case too? | Deferred by decision; sized in [Deferred](#deferred-many-per-row-custom-fields). |
| Why are filters not included? | Out of scope for this change; filters on custom fields use separate per-firm ransackers. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    F["① ReportBuilderCustomFields<br/>FormType + FormCustomField<br/><i>this firm's fields per table</i>"]:::new
    C["② ReportBuilderColumnCatalog<br/><i>columns a report may show</i>"]:::mod
    K["③ ReportBuilderColumnType<br/>ReportBuilderConfig<br/><i>root or related; type</i>"]:::mod
    E["④ ReportBuilderQueryEngine<br/>ReportBuilderChildAggregator<br/><i>reads each row's values</i>"]:::mod
    P["⑤ wizard/columns, wizard/joins<br/>_column_groups, _tab_related<br/><i>offer the columns</i>"]:::mod
    G["⑥ add_column, ReportSpecValidator<br/>ReportSpecPruner, HealthCheck<br/><i>refuse what isn't allowed</i>"]:::mod
    A["⑦ ReportDraftGenerator<br/><i>prompt lists custom fields</i>"]:::mod
    R["⑧ reports/show<br/>GridViewPreferencesController#configure_grids<br/><i>Edit columns → builder</i>"]:::mod
    F -- "fields_for(klass)" --> C
    F -- "field(klass, name)" --> K
    C -- "columns_for /<br/>related_columns_for" --> P
    C -- "columns_for /<br/>related_columns_for" --> G
    C -- "own_columns /<br/>related_data" --> A
    A -- "spec hash" --> G
    K -- "relation_for,<br/>custom_field_ref" --> E
    R -- "edit_report_builder_path<br/>tab: columns" --> P
    click F "#-firms-custom-field-list" "Open card ①"
    click C "#-column-catalog" "Open card ②"
    click K "#-key-reader" "Open card ③"
    click E "#-report-engine" "Open card ④"
    click P "#-column-pickers" "Open card ⑤"
    click G "#-gatekeepers" "Open card ⑥"
    click A "#-ai-draft" "Open card ⑦"
    click R "#-report-page-and-configure-grids" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Firm's custom field list | `ReportBuilderCustomFields`, `FormType`, `FormCustomField` | Loads a firm's fields per table | First use in a request | Which fields exist, label, type | [card ①](#-firms-custom-field-list) |
| ② | Column catalog | `ReportBuilderColumnCatalog` | Adds custom entries to column lists | Every picker / check | What may be shown | [card ②](#-column-catalog) |
| ③ | Key reader | `ReportBuilderColumnType`, `ReportBuilderConfig` | Parses keys, types columns | Every column use | Root vs related; type | [card ③](#-key-reader) |
| ④ | Report engine | `ReportBuilderQueryEngine`, `ReportBuilderChildAggregator` | Reads values | Preview, view, export | The cell value | [card ④](#-report-engine) |
| ⑤ | Column pickers | wizard `columns`/`joins`, `_column_groups`, `_tab_related` | Lists columns with a *Custom* tag | Page render | — | [card ⑤](#-column-pickers) |
| ⑥ | Gatekeepers | `#column_key_allowed?`, `ReportSpecValidator`, `ReportSpecPruner`, `ReportBuilderHealthCheck` | Accept / refuse / warn | Add column, draft, builder render | Allowed or not | [card ⑥](#-gatekeepers) |
| ⑦ | AI draft | `ReportDraftGenerator` | Lists custom fields in the prompt | Draft job | — | [card ⑦](#-ai-draft) |
| ⑧ | Report page | `reports/show.html.erb`, `GridViewPreferencesController#configure_grids` | Edit columns; redirect | Page render / GET | Where to send the user | [card ⑧](#-report-page-and-configure-grids) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Rahul
    participant RB as ReportBuilderController
    participant CF as ReportBuilderCustomFields
    participant CAT as ReportBuilderColumnCatalog
    participant QE as ReportBuilderQueryEngine
    participant AG as ReportBuilderChildAggregator
    U->>RB: GET wizard/columns
    RB->>CAT: columns_for(CapitalCommitment, custom_fields: cf)
    CAT->>CF: fields_for(CapitalCommitment)
    CF-->>CAT: [source (TextField)]
    CAT-->>RB: standard + custom entries
    U->>RB: POST add_column key=custom_fields.source
    RB->>CAT: allowed? (same list)
    RB-->>U: column added
    U->>RB: GET preview
    RB->>QE: run(limit: 20)
    QE->>QE: pass1 loads commitments (json_fields included)
    QE->>AG: anchored investor_kyc, keys incl. custom_fields.risk_rating
    AG-->>QE: {commitment_id => {risk_rating => "Low"}}
    QE->>QE: merge: root custom from json_fields, cast by type
    QE-->>U: rows
```

### Lifecycles

N/A — no stored or derived status; a custom column is a saved key like any other column.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Guided setup › Columns | Standard fields only | + own custom fields, *Custom* tag | Report creators |
| Guided setup › Related Data columns | Standard fields only | + custom fields for one-per-row related data | Report creators |
| Builder › Columns / Related data tabs | Standard fields only | Same additions, grouped by type | Report creators |
| Report view / export | — | Custom columns typed like others | Report viewers |
| Reports › report page | Configure Grids → Access Denied | *Edit columns* → builder Columns tab | Report editors |

Main journey (proposal [Workflow Journey](proposal.md#workflow-journey) has the full one):

```
+----------------------------------------------+
| Available on Investor KYC          (1)       |
|  Full name                       [+ Add]     |
|  Risk rating   [Custom] (2)      [+ Add] (3) |
|  # Annual income [Custom]        [+ Add]     |
+----------------------------------------------+
(1) one list, standard + custom, sorted by label
(2) badge bg-info-subtle text-info "Custom"
(3) same add_report_builder_column_path button as today
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the Columns step | the full list incl. custom fields |
| ② | scans for their field | the *Custom* tag on firm fields |
| ③ | clicks Add | the column on the right, as today |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Guided setup › Columns | wizard step (changed) | itself (`report_builder/wizard/columns`) | unchanged | N/A | unchanged `wizard_columns_panels` frame | N/A | search box above the list, outside the frame (D12) | unchanged | tooltip on *Custom* badge: "A field your firm added to this form" | unchanged |
| Builder › Columns tab | tab (changed) | itself (`_column_groups`) | unchanged | unchanged | unchanged `report_builder_settings` frame | unchanged | unchanged | unchanged | same tooltip | unchanged |
| Reports › report page | show (changed) | itself (`reports/show`) | unchanged | N/A | none (link) | N/A | N/A | *Edit columns* outline button replaces *Configure Grids* | tooltip "Opens the builder on its Columns tab" | unchanged |

- No new screen; every change is inside an existing frame and keeps its current Turbo behaviour.
- Badge `bg-info-subtle text-info`, one icon per type (`ReportBuilderColumnCatalog::TYPE_ICONS`).

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Keys `custom_fields.<name>` / `<relation>.custom_fields.<name>` | Same shape Configure Grids saves; already validated |
| D2 | Per-firm list, built once per request and passed down | Never leaks between firms; always fresh |
| D3 | All the firm's forms a table declares (KYC subtypes too), merged by name | A report covers records of every form |
| D4 | The firm travels on `ReportBuilderConfig` | One place for types → formatting, totals, export follow |
| D5 | One "is this a root key?" rule | `custom_fields.x` contains a dot but is not related data |
| D6 | Own values read from the loaded row | No extra query |
| D7 | One-per-row values read in the existing grouped SQL | Keeps visibility rules; no per-row queries |
| D8 | Many-per-row custom fields neither offered nor accepted | Deferred scope |
| D9 | Sort through the existing computed sort, type-aware | No new SQL |
| D10 | Builder reports: Configure Grids → builder Columns tab | Removes the dead end |
| D11 | Filters unchanged | Out of scope |
| D12 | Guided setup lists get a search box outside the re-rendered frame | Long lists; the search must survive each Add |

#### D1. Column key shape

- **Problem:** a custom column needs a saved key, e.g. for Risk rating on a KYC report.
- **Decision:** `custom_fields.risk_rating` (own) and `investor_kyc.custom_fields.risk_rating` (related).
- **Why:**
  - Configure Grids already saves this shape; `GridViewPreference#key_is_attribute_path` and `SafeAttributePath`
    accept it (a name after `custom_fields` may even be `class`).
  - No migration, no new column.
- **Not chosen:** a prefix like `cf:risk_rating` — would need new validation and a second shape to learn.
- **Where:** `grid_view_preferences.key`, `ReportBuilderColumnType`.

#### D2. Per-firm list, memoised per request

- **Problem:** Acme's KYC has *Risk rating*; Beta's has *Sebi case ref*. The catalog is class-level today and caches
  `@probes` on the class.
- **Decision:** `ReportBuilderCustomFields.new(entity)` is a plain object holding one firm's fields, memoised inside
  the instance. `ReportBuilderController` builds it once per request (`report_custom_fields`) and passes it to every
  config, engine and health check it creates; objects built elsewhere (export and draft jobs) build their own from
  the report's firm. Never stored on a class or in `Current`.
- **Why:**
  - A class-level cache would show one firm's fields to another and keep deleted fields until restart
    (the `_cf_filter_fields` bug, fixed in `fix-custom-field-filter-scoping`).
  - `Current` holds only who is acting, by the rule written on it; a plain object passed down keeps that.
  - Two queries per instance (form types, fields) is cheap.
- **Not chosen:** memo on `Current` — breaks its one-thing rule; `Rails.cache` keyed by entity — needs invalidation on
  every form edit for little gain.
- **Where:** `ReportBuilderCustomFields`, `ReportBuilderController#report_custom_fields`.

#### D3. All form types for a table, merged by name

- **Problem:** Acme has a default and a *Feeder* Capital Commitment form; a commitment report covers both. KYCs are
  stored as `IndividualKyc` / `NonIndividualKyc`, and most firms name their KYC forms so (21 of 27 KYC forms on dev).
- **Decision:** load every form type of the firm whose `name` is one the table declares —
  `workflow_rule_form_type_names` (InvestorKyc: IndividualKyc, NonIndividualKyc, InvestorKyc), else the base class
  name — in every tag. A field on several forms is one column: its label is the first non-blank one, and when the
  forms disagree on its type it reads as text (shown as entered). Each field keeps the forms it is on; the pickers
  show them as a hint when it is not on all of the table's forms, and the *Custom* tag's tooltip lists them all.
  *(Changed during the build — see log 12.)*
- **Why:** a report row can be a record of either form; offering only the first form's fields would hide data.
- **Not chosen:** `GridColumnOptions#custom_field_names` as is — it keeps only the lowest-id form type, which is right
  for a grid header but not for a report.
- **Where:** `ReportBuilderCustomFields#fields_for`.

#### D4. The firm travels on `ReportBuilderConfig`

- **Problem:** types decide formatting, alignment, totals and Excel types, all through `config.column_type`, which
  has no firm today.
- **Decision:** `ReportBuilderConfig.new(template, entity: nil)`; `config.custom_fields` builds from it lazily.
  Callers with a firm in scope pass it; without one, no custom fields are known (custom keys type as `:unknown`,
  and the formatter then uses the value's own Ruby type).
- **Why:** one place; `ReportBuilderValueFormatter`, `ReportBuilderTotals`, `ReportBuilderXlsxExporter` need no
  change of their own.
- **Not chosen:** passing the firm into every formatter/totals call — 20+ call sites, easy to miss one.
- **Where:** `ReportBuilderConfig`, `ReportBuilderColumnType`, callers listed in lld.

#### D5. One root-key rule

- **Problem:** about ten places decide "related" by `key.include?(".")`; `custom_fields.source` has a dot.
- **Decision:** `ReportBuilderColumnType#root_key?(key)` (no dot, or starts with `custom_fields.`) and
  `#relation_for` returns `nil` for a root custom key; touched paths use them.
- **Why:** one rule instead of ten copies; a missed copy silently blanks a column.
- **Not chosen:** a special case in each place — the bug class this change is fixing.
- **Where:** `ReportBuilderColumnType`, `ReportBuilderQueryEngine#merge/#pass2/#root_column_keys`,
  `ReportBuilderHealthCheck#blank_columns`, `ReportBuilderController#column_key_allowed?`, `ReportSpecValidator`.

#### D6. Own values from the loaded row

- **Problem:** reading `custom_fields.source` on 20,000 commitments.
- **Decision:** `ReportBuilderColumnCatalog.read` reads `record.json_fields[name]` for a root custom key and casts it
  by field type (BigDecimal, Date, boolean, else string).
- **Why:** `json_fields` is already loaded by `pass1`; zero extra queries; typed values sort and total correctly.
- **Not chosen:** `SafeAttributePath.read` of `custom_fields.x` — same value, but untyped strings.
- **Where:** `ReportBuilderColumnCatalog.read`, `ReportBuilderQueryEngine#merge`.

#### D7. One-per-row values in the existing grouped SQL

- **Problem:** `investor_kyc.custom_fields.risk_rating` for each commitment.
- **Decision:** `ReportBuilderChildAggregator` (anchored mode) recognises a `custom_fields` segment: path validity
  checks the field exists for the firm; the SQL column becomes `WithCustomField.json_value_node(table, name, as:)`.
- **Why:**
  - Keeps the child's Pundit scope (M16-2) and one query per relation.
  - The same switch is the foundation of the deferred many-per-row case.
- **Not chosen:** preloading the association and reading in Ruby — bypasses the child scope, and nested paths
  multiply preloads.
- **Where:** `ReportBuilderChildAggregator#column_path_valid?`, `#db_col`, `#read_value`.

#### D8. Many-per-row custom fields not offered or accepted

- **Problem:** an Investor KYC report adding *Capital commitments › Source*.
- **Decision:** the catalog adds custom entries for related data only when `strategy_for(relation) == :anchored_one`;
  every gatekeeper uses the same list, so the key is refused.
- **Why:** decided scope; totals of custom values are a separate piece of work.
- **Not chosen:** offering them with "Latest" only — half a feature, still needs the aggregator work.
- **Where:** `ReportBuilderColumnCatalog.related_columns_for`.

#### D9. Sort through the computed sort, type-aware

- **Problem:** sort by Annual income (values "9", "10", "100").
- **Decision:** `computed_sort?` already treats any non-DB key as computed; values arrive typed (D6/D7). A number
  field value that can't be read stays as entered for display and is treated as blank when sorting.
- **Why:** no new SQL; matches how sort works for related columns.
- **Not chosen:** SQL ORDER BY on `json_value_node` — faster, but a second sort path to maintain for one column kind.
- **Where:** `ReportBuilderQueryEngine#sort_rows`.

#### D10. Configure Grids for builder reports goes to the builder

- **Problem:** `reports/show` always offers Configure Grids; for a builder report `Report#model` is
  `"ReportBuilder"`, `GridColumnsContext.for_owner` returns nil, `RecordNotFound` is shown as "Access Denied".
- **Decision:** `reports/show` shows *Edit columns* (`edit_report_builder_path(report, tab: "columns")`) for
  `report_builder?` reports, gated by `policy(report).edit?`; `configure_grids` authorizes as today, then redirects
  builder reports to the same path.
- **Why:** builder columns include joins, formulas and pivot positions that Configure Grids does not understand.
- **Not chosen:** making Configure Grids work for builder reports — would corrupt those positions.
- **Where:** `reports/show.html.erb`, `GridViewPreferencesController#configure_grids`.

#### D11. Filters unchanged

- **Problem:** should the Filters step offer custom fields?
- **Decision:** no; `filter_columns_for` is unchanged.
- **Why:** filters need per-firm ransackers (`register_cf_ransackers`) on root and related tables — its own change.
- **Not chosen:** —
- **Where:** `ReportBuilderColumnCatalog.filter_columns_for`.

#### D12. Search in Guided setup's column lists

- **Problem:** a firm with 49 KYC custom fields makes the Columns step's list long, and each **Add** re-renders the
  Turbo frame holding the list, so the list's own scroll goes back to the top (measured: 600 px → 0 px).
- **Decision:** a search box above the Columns step's list and above the Summarize step's related lists, placed
  **outside** the frame the Add buttons re-render, wired to the builder picker's existing `report-builder-select`
  Stimulus controller; a `rowTargetConnected` hook re-applies the typed search to rows rendered after an Add.
  Each row's search text is its label, plus "custom" for a custom field (and the related data's name on Summarize).
- **Why:**
  - Reuses the builder's search (same controller, same "custom" word) — no new JavaScript component.
  - Outside the frame the typed text survives an Add, so the filtered list doesn't jump back.
  - Each Add still saves at once (autosave, server-side checks unchanged).
- **Not chosen:** adding in the browser and saving on Continue — loses autosave and duplicates server rules in
  JavaScript; keeping scroll position only — still means scrolling a 50-row list.
- **Where:** `wizard/columns.html.erb`, `wizard/aggregates.html.erb`, `report_builder_select_controller.js`.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | File and Header fields are excluded with GridColumns (①, spec, E2) | Neither holds a value in `json_fields` (a File upload is a document); they'd be always-blank columns — decided with the user |
| 2 | X7 is "the builder address Edit columns opens is refused for another firm's report" | `ReportPolicy#edit?` = `update?`: every user of a firm may edit its saved reports, so no view-only user exists — decided with the user |
| 3 | E13's budget is 15 queries, measured on this branch for 3 and 30 KYCs | The same report can't be built on `main` (no custom columns there); the test asserts the count is constant and within 15 |
| 4 | `ReportBuilderQueryEngine#root_column_keys` unchanged | It already leaves dotted keys out of preloads, which is right for root custom keys |
| 5 | `_column_menu` and `_draft_understood` use `root_key?` (E14, E15) | Found by the root-key sweep: a root custom column got a Total picker and a "related data" card |
| 6 | Pivot forms (Summarize step, Related data tab) leave custom fields out; the Summarize step's "Add a column" list carries the Custom badge | Related columns are added there in Guided setup; pivots on custom fields are deferred (D8) |
| 7 | Brace-less `ReportBuilderConfig.new("root_model" => …)` calls now pass a braced hash | With keyword arguments on `initialize`, Ruby reads a brace-less string-keyed hash as keywords |
| 8 | `ReportBuilderColumnCatalog.icon_for` added | `TYPE_ICONS` lives on the catalog's singleton class, so it isn't reachable as a constant |
| 9 | Scenarios use the existing Acme report builder data (KYCs Aditi Rao Family Trust, Mehta HUF, Nikhil Shah; folios F-1…F-4) | Reuses the shared fixture instead of a second one; the figures in the tables above are illustrative |
| 12 | D3 widened: a table's fields come from every form name it declares (KYC: IndividualKyc, NonIndividualKyc, InvestorKyc); shared fields merge (first non-blank label; differing types read as text); fields carry their forms as a picker hint and in the Custom tooltip, searchable (E17, E18, E19) | Code review: looking up only "InvestorKyc" hid every KYC custom field at firms whose forms are named after the subtypes (21 of 27 on dev) — the reported case |
| 13 | Related custom values are read in SQL as text and typed by `Field#cast`; `Field#sql_kind` removed (E21). Multi-select values join as "A, B" (E20). Check box and Calculation columns sort (E22, E23) | Code review: a SQL number cast turned "1,000" into 1; arrays showed as `["A", "B"]`; true/false don't compare in Ruby, so the sort silently failed |
| 14 | Health check warns on a many-per-row custom column (E24); Excel header uses `root_key?` (E25); the catalog's order is untouched when a firm has no custom fields for the table (E26) | Code review |
| 11 | Search boxes added to Guided setup's Columns and Summarize steps (D12; H12, H13, E16) | Asked for after review: long lists and the scroll reset on each Add. The picker controller now opens only the `<details>` holding rows, so Summarize's pivot section stays closed |
| 10 | Not changed (pre-existing): a one-per-row related column in the Summarize step shows a "Sum" combine dropdown | The dropdown has no blank option; the engine ignores it for one-per-row data. Outside this change — noted in `docs/modules/reports/report_builder_backlog.md` |

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse `GridColumnOptions` directly? | It keeps one form type per table (D3) and has no types; ① shares its query shape, not its result. |
| What if a field name changes? | The old key no longer matches; the column is blank and the health check warns (⑥). |
| What happens with no firm on the config? | No custom fields known; existing behaviour exactly. |

---

## 3. One card per box

### ① Firm's custom field list

A small per-firm object that answers "which custom fields does this firm have on this table?".

| Owns | Reads / receives | Produces |
|---|---|---|
| The per-request memo | `FormType` (entity_id, name), `FormCustomField` (name, label, field_type, meta_data, position) | `fields_for(klass)` → list of `{name, label, field_type, options}`; `field(klass, name)` |

```mermaid
flowchart TD
    A["fields_for(klass)"] --> B{"memo has<br/>klass?"}
    B -- "yes" --> R["return list"]
    B -- "no" --> C["load all needed form types<br/>for the firm (1 query)"]
    C --> D["their fields (1 query)"]
    D --> E["drop GridColumns, Header,<br/>File, blank field_type"]
    E --> F["dedupe by name<br/>form type id, position"]
    F --> R
```

- Built by `ReportBuilderCustomFields.new(entity)`; memo lives in the instance; the controller builds one per request and passes it down (D2).
- Loads for one class name on first ask; a request that asks for several tables batches into one query each.
- Labels use `FormCustomField#human_label`.

**Worked examples:** H1, E1, E2, E3, E17, E18, E19, E26, X3

**FAQ**

| Question | Answer |
|---|---|
| Why not memoise on `Current`? | `Current` holds only who is acting, by the rule written on it; see D2. |
| Calculation fields? | Included; their values are written to `json_fields` on save. |

### ② Column catalog

Adds custom entries to the lists it already returns.

| Owns | Reads / receives | Produces |
|---|---|---|
| Column entry shape | ① list; `strategy_for` from ③ | `columns_for`, `related_columns_for`, `grouped_for`, `label_for` with custom entries |

- New keyword `custom_fields:` (a ① instance) on `columns_for`, `related_columns_for`, `grouped_for`, `label_for`;
  default `nil` keeps today's result.
- Custom entry: `{ key: "custom_fields.risk_rating", raw_key: same, label: "Risk rating", custom: true,
  field_type: "Select" }`.
- `related_columns_for(klass, custom_fields:, one_per_row:)` adds custom entries only when `one_per_row`.
- `grouped_for` drops keys ending `_id`/`_cents` today — custom keys are kept even if a field name ends in `_id`.
- `read(record, key)` gains the root custom branch (D6).

**Worked examples:** H1, H2, E6, E7

**FAQ**

| Question | Answer |
|---|---|
| Why a keyword, not a firm-aware catalog instance? | 29 call sites use the class methods; a keyword keeps every untouched caller unchanged. |

### ③ Key reader

Knows what a key means.

| Owns | Reads / receives | Produces |
|---|---|---|
| Root-key rule, custom type mapping | config (template + entity), ① | `root_key?`, `relation_for`, `custom_field_ref`, `base_type` |

```mermaid
flowchart TD
    K["clean key"] --> A{"starts with<br/>custom_fields. ?"}
    A -- "yes" --> R["root custom<br/>relation nil"]
    A -- "no" --> B{"contains<br/>.custom_fields. ?"}
    B -- "yes" --> C["related custom<br/>relation = before it"]
    B -- "no" --> D{"contains a dot?"}
    D -- "yes" --> E["related standard<br/>(today)"]
    D -- "no" --> F["root standard<br/>(today)"]
```

| Field type | `base_type` |
|---|---|
| NumberField, Money | `:number` |
| DateField | `:date` |
| CheckBox | `:boolean` |
| other | `:text` |
| field not found | `:unknown` |

**Worked examples:** H5, H6, H7, E8, E9

**FAQ**

| Question | Answer |
|---|---|
| Why `:number` for Money, not `:money`? | `:money` adds a currency prefix from the column's `_cents` model; a custom Money value has no currency. |

### ④ Report engine

Reads the values.

| Owns | Reads / receives | Produces |
|---|---|---|
| Value reading | root records; ③; anchored join config | row hashes |

- `pass2` groups a related custom key under its relation (③ `relation_for`); root custom keys are skipped.
- `merge` uses `root_key?`; root custom → `ReportBuilderColumnCatalog.read` (typed).
- `ReportBuilderChildAggregator` (anchored, one-per-row): `"value"` aggregate = `MAX(json_value_node)`; `as:` from
  the field type (`:number`, `:date`, else `:text`); `read_value` casts back (BigDecimal, Date, boolean).
- `sort_rows`: unreadable number → treated as nil.

```mermaid
sequenceDiagram
    participant QE as QueryEngine
    participant AG as ChildAggregator
    participant DB as MySQL / SQLite
    QE->>AG: anchored investor_kyc, keys [investor_kyc.custom_fields.risk_rating]
    AG->>AG: column_path_valid? walks investor_kyc, field in ① ?
    AG->>DB: SELECT root.id, MAX(NULLIF(NULLIF(investor_kycs.json_fields->>'$.risk_rating','null'),'')) ... GROUP BY root.id
    DB-->>AG: rows
    AG-->>QE: {id => {key => "Low"}}
```

**Worked examples:** H3, H4, H5, E4, E5, E8, E12, E13

**FAQ**

| Question | Answer |
|---|---|
| Two joins to the same table? | Same limitation as standard related columns today (table name, no alias); not made worse. |
| MySQL vs SQLite? | `json_value_node` already handles both (`->>`, cast differences). |

### ⑤ Column pickers

| Owns | Reads / receives | Produces |
|---|---|---|
| *Custom* badge, type icon | ② entries | HTML |

- `wizard_step` / `load_builder_columns` pass `custom_fields:` and `one_per_row:` (from ③) to ②.
- `wizard_type_icon_for` reads ③ for custom keys (today it reads `model_columns_hash`, which has no custom fields).
- Routes unchanged: `add_report_builder_column_path` POST as today.

**Worked examples:** H1, H2, E6, H12, H13, E16

**FAQ**

| Question | Answer |
|---|---|
| Separate "Custom fields" group? | No; custom fields sit in their type's group with a badge, so Amounts stay together. |

### ⑥ Gatekeepers

| Owns | Reads / receives | Produces |
|---|---|---|
| Accept / refuse / warn | ② lists for this firm | added columns, pruned spec, warnings |

| Gatekeeper | Change |
|---|---|
| `ReportBuilderController#column_key_allowed?` | uses ③ `root_key?`; ② with the firm and `one_per_row` |
| `ReportSpecValidator#catalog_column?` | same |
| `ReportSpecPruner` | builds config with the firm, so it keeps valid custom columns |
| `ReportBuilderHealthCheck#blank_columns` | root custom key: warn when ① has no such field; related custom key: same with the related class |

Access: unchanged — `authorize @report, :update?` before any add; ② only returns the signed-in firm's fields, so a
key naming another firm's field is refused (X1).

**Worked examples:** H11, E10, X1, X2, X4

**FAQ**

| Question | Answer |
|---|---|
| Does a refused key error? | No; same "isn't available in this report" toast as today. |

### ⑦ AI draft

| Owns | Reads / receives | Produces |
|---|---|---|
| Prompt text | ② with the firm | `own_columns`, `related_data` lines |

- `own_columns` lines gain custom entries: `custom_fields.risk_rating | Risk rating | text (custom)`.
- `related_data` adds custom keys only for `(one)` relations.
- Names, labels and types only — never values (unchanged rule).
- The reply goes through ⑥ (pruner, validator) as today.

**Worked examples:** H8, X4, X5

**FAQ**

| Question | Answer |
|---|---|
| Does the prompt grow much? | By one line per custom field of the chosen table and its one-per-row relations. |

### ⑧ Report page and Configure Grids

| Owns | Reads / receives | Produces |
|---|---|---|
| Button choice, redirect | `report.report_builder?`, `policy(report).edit?` | link / 302 |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/reports/:id` | `ReportsController#show` | shows *Edit columns* for builder reports | HTML |
| GET `/grid_view_preferences/configure_grids?owner_type=Report&owner_id=:id` | `#configure_grids` | authorize `configure_grids?` (unchanged), then redirect builder reports | 302 to `/report_builder/:id/edit?tab=columns` |

```mermaid
flowchart TD
    A["configure_grids"] --> B["find_parent"]
    B --> C["authorize configure_grids?"]
    C -- "refused" --> X["Access Denied<br/>(other firm)"]
    C -- "ok" --> D{"Report and<br/>report_builder?"}
    D -- "yes" --> E["redirect to builder<br/>tab columns"]
    D -- "no" --> F["today's page"]
```

- The builder then authorizes `update?` as today; a viewer who can't edit is refused there.

**Worked examples:** H9, H10, E11, X6, X7

**FAQ**

| Question | Answer |
|---|---|
| Card menu? | Already hidden for builder reports (`allow_custom_grid_columns?` is false); unchanged. |
| Open redirect? | No; the target is built from the report id, never from params. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace CoreBaseModels {
        class ReportBuilderCustomFields {
            <<Model>>
            +initialize(entity)
            +fields_for(klass) Array
            +field(klass, name) Hash
        }
        class ReportBuilderColumnCatalog {
            <<Service>>
            +columns_for(klass, custom_fields)$
            +related_columns_for(klass, custom_fields, one_per_row)$
            +grouped_for(config, relation)$
            +label_for(config, key)$
            +read(record, key, custom_fields)$
        }
        class ReportBuilderColumnType {
            <<Model>>
            +root_key?(key) bool
            +relation_for(key) String
            +custom_field_ref(key) Hash
            +base_type(key) Symbol
        }
        class ReportBuilderConfig {
            <<Model>>
            +initialize(template, entity)
            +custom_fields() ReportBuilderCustomFields
        }
        class ReportBuilderChildAggregator {
            <<Service>>
            -column_path_valid?(col)
            -db_col(col)
            -read_value(col, raw, agg)
        }
        class ReportBuilderQueryEngine {
            <<Service>>
            -merge(records, child_data)
            -sort_rows(rows)
        }
    }
    namespace Controllers {
        class ReportBuilderController {
            <<Controller>>
            -column_key_allowed?(key)
            -load_builder_columns()
        }
        class GridViewPreferencesController {
            <<Controller>>
            +configure_grids()
        }
    }
    ReportBuilderConfig --> ReportBuilderCustomFields
    ReportBuilderColumnType --> ReportBuilderConfig
    ReportBuilderColumnCatalog --> ReportBuilderCustomFields
    ReportBuilderQueryEngine --> ReportBuilderChildAggregator
    ReportBuilderQueryEngine --> ReportBuilderColumnType
    ReportBuilderController --> ReportBuilderColumnCatalog
```

### Data model and schema changes

N/A — no tables or columns change. Custom columns reuse `grid_view_preferences.key`; values are read from existing
`json_fields` columns; field definitions from `form_types` / `form_custom_fields`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `fields_for(klass)` → `[{name:, label:, field_type:, options:}]` | ② never queries form tables itself |
| ① → ③ | `field(klass, name)` → hash or nil | nil means "unknown field" (blank + warning) |
| ② → ⑤ | column entries with `custom: true` | views never build keys |
| ② → ⑥ | same entries | the only source of "allowed" |
| ② → ⑦ | same entries | prompt lists exactly what ⑥ will accept |
| ⑦ → ⑥ | spec hash | AI output never bypasses ⑥ |
| ③ → ④ | `root_key?`, `relation_for`, `custom_field_ref`, `base_type` | ④ never parses `custom_fields` itself |
| ⑧ → ⑤ | `edit_report_builder_path(report, tab: "columns")` | target from report id only |

### Notifications

None. No email, in-app alert or WhatsApp message is sent, added, changed or suppressed — for investors (reports are
internal) or internal users (adding a column and opening a page notify no one). Scheduled report delivery
(`report-builder-delivery`) sends the same email with the extra columns in its attachment; its recipients and
schedule are unchanged.

### Cross-cutting concerns

#### Transactions and queries

- `add_column` keeps its existing `Report.transaction`; no new writes.
- Reads: ① adds two queries per request (form types, fields), memoised; ④ adds none for own values and none for
  related values (same grouped query, one more expression).

#### Exception handling and monitoring

N/A — no new failure mode. A custom read that fails logs and reads blank, as `ReportBuilderColumnCatalog.read`
does today (X6 of report-builder-trust).

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `core/base`; reads `misc/form_custom_fields` models already used by core | `GridColumnOptions` reads `FormType` the same way | ① |
| 2 | Thin controllers | Controllers only pass the firm; logic in ①②③ | `load_builder_columns` | ⑤⑧ |
| 3 | Single responsibility | ① knows fields, ② lists columns, ③ parses keys | — | ①②③ |
| 4 | Reuse before you add | `json_value_node`, `SafeAttributePath` rule for `custom_fields`, `human_label`, existing computed sort | `WithCustomField` | ③④ |
| 5 | Configuration as data | Custom fields already are firm data | `FormCustomField` | ① |
| 6 | Explicit state machines | not needed — no status | — | — |
| 7 | Append-only audit | not needed — no records written beyond today's column rows | — | — |
| 8 | Background work | not needed — draft and export jobs unchanged | `ReportDraftJob`, `ReportBuilderExportJob` | ⑦ |
| 9 | Notifications | not needed — none sent | — | — |
| 10 | UI | Badge + icon in existing partials, existing frames | `TYPE_ICONS` | ⑤⑧ |
| 11 | Queries and data | Aggregate in SQL for related; no per-row queries | `ReportBuilderChildAggregator` | ④ |
| 12 | AI | Same `LlmService` path; output validated by ⑥ | `ReportDraftGenerator` | ⑦ |
| 13 | Rollout | No flag: additive, invisible until a column is added | — | — |
| 14 | YAGNI / DRY | One root-key rule; no filter work; no many-per-row work | — | ③ |

#### Performance

- Volume: exports up to the existing caps (20k+ rows). Own values: zero extra queries. Related: zero extra queries.
- ① is memoised per request; nothing inside a row loop queries.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Guided setup › Columns | 1 report, 40-80 columns | today + 2 | ① memo | field per entry → one list |
| Builder edit page + preview | 20 preview rows | today + 2 | ① memo; one grouped query per relation | json read per row → loaded row |
| Report view | 25-500 rows | today + 2 | same | same |
| Export job | up to cap | today + 2 | same | same |
| Draft job | — | today + 2 per table described | ① memo | — |

"today" is measured on `main` when implementing and written into the scenario. Each row is asserted by a
"runs at most N database queries" step on data with 3 and 30 records (E13); features run under `PROSOPITE=1`.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new action; `add_column` authorizes `update?`; `configure_grids` authorizes before redirect | ⑥⑧ | X6, X7 |
| 2 | Tenant isolation | ① is built from the signed-in firm on each request, never cached on a class | ① | X1, X3 |
| 3 | Mass assignment | No new params beyond `key`/`keys` already permitted | ⑥ | X1 |
| 4 | No code from data | No `send`/`constantize` on field names; values read via `json_fields[name]` | ④ | X1 |
| 5 | Injection | Field names reach SQL only through `json_value_node` (`build_quoted`); names already allowlisted by ① | ④ | X1 |
| 6 | Background jobs | Draft / export jobs unchanged; they rebuild config with the report's firm | ⑦ | H8 |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | Only names/labels/types sent; reply validated by ⑥; firm's own provider | ⑦ | X4, X5 |
| 9 | Webhooks, tokens, links | Redirect target from report id, not params | ⑧ | H10 |
| 10 | Rate limiting and cost | N/A — no new endpoint; prompt grows by a few lines | ⑦ | — |
| 11 | Audit and logging | Column rows unchanged (`GridViewPreference` as today); no PII logged | ⑥ | — |
| 12 | Verification | Brakeman clean; X1, X6 in the change's features | — | X1, X6 |
| 13 | Stored paths and merge fields | Keys validated by `key_is_attribute_path` on save; root reads use `json_fields[name]`, never `send` | ④ | X1 |
| 14 | File names from data | N/A — no file names | — | — |
| 15 | Hosts and URLs | N/A — no stored hosts | — | — |
| 16 | Enforce at the endpoint | Button hidden without `edit?`; the builder action it opens authorizes `update?`, so a pasted link from another firm is refused | ⑧ | X7 |
| 17 | Impersonation | N/A — no credentials or resets | — | — |
| 18 | Second person on money | N/A — no money figures prepared or approved | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | N/A — report column edits are not security events (unchanged) | — | — |
| 21 | PII and secrets | Custom values may hold PII; shown only to users who see the row today (Pundit scope unchanged) | ④ | X3 |
| 22 | Emails that carry access | N/A — delivery unchanged | — | — |
| 23 | Front end | Labels rendered through ERB escaping; no `html_safe` | ⑤ | — |
| 24 | Inbound and switch-on | N/A — nothing inbound, no flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Firm | Acme | KYC form (also a Header and a File field birth_certificate): risk_rating (Select "Risk rating"), rm_name (TextField "Relationship manager"), annual_income (NumberField), kyc_review_date (DateField), pep (CheckBox, options "PEP,Not PEP"), layout (GridColumns), risk_score (Calculation) |
| Firm | Acme | Commitment forms: default (source, TextField), "Feeder" (feeder_ref, TextField); Money field fee_waiver on default |
| Firm | Beta | KYC form: sebi_case_ref (TextField) |
| KYC | Ravi (Acme) | Low, Asha Iyer, 900000, 2026-03-31, pep ticked |
| KYC | Meena (Acme) | High, Vikram Rao, 10, 2026-06-30 |
| KYC | Nikhil (Acme) | no custom values; annual_income "n/a" (legacy) |
| Commitments | Acme | F-001 ₹50 L Ravi (source Direct, fee_waiver 5000000), F-002 ₹75 L Ravi (7500000), F-003 ₹25 L Meena (2500000), F-004 ₹10 L no KYC |
| Users | Rahul (Acme, can edit reports), Bob (Beta admin) — every user of a firm may edit its saved reports (`ReportPolicy#edit?`), so there is no view-only user | — |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Own fields in Guided setup | Acme KYC report | Rahul opens Columns step | Risk rating, RM, Annual income listed with *Custom* | KYC custom field offered | report_builder/custom_fields |
| H2 | Own fields in builder picker | Same | Rahul opens builder Columns tab | Annual income under Amounts, Risk rating under Names & text, each *Custom* | KYC custom field offered | report_builder/custom_fields |
| H3 | Value shown | KYC report with Risk rating column | Preview, view, export | Ravi "Low" in all three | Value shown | report_builder/custom_fields |
| H4 | Related custom value | Commitment report + investor_kyc + Risk rating | Preview | F-001 Low, F-003 High | KYC custom field on a commitment report | report_builder/custom_fields |
| H5 | Numeric sort | KYC report, Annual income column | Sort ascending | 10, 900000 (Meena, Ravi) after blanks | Numeric sort | report_builder/custom_fields |
| H6 | Money total | Commitment report, fee_waiver column, F-001..F-003 | View | Total 1,50,00,000.00 | Number column totalled | report_builder/custom_fields |
| H7 | Date exported | KYC report, KYC review date column | Export | Excel cell is a date 31-Mar-2026 | Date column exported as a date | report_builder/custom_fields |
| H8 | AI uses custom field | Acme AI stubbed to answer with investor_kyc.custom_fields.risk_rating | Ask the question | Draft has Investor KYC › Risk rating | Question names a custom field | report_builder/custom_fields |
| H9 | Edit columns button | Acme builder report | Rahul opens Reports › report | *Edit columns*, no Configure Grids; click → builder Columns tab | Report Builder report page offers Edit columns | grid_columns_inline_settings |
| H10 | Old address redirects | Same | Rahul opens configure_grids URL | Builder Columns tab | Old Configure Grids address for a Report Builder report | grid_columns_inline_settings |
| H11 | Health check quiet | KYC report with Risk rating | Builder opens | No warning for Risk rating | Existing field, no warning | report_builder/custom_fields |
| H12 | Search the Columns step | KYC report | Type "annual" in the Columns step's search | Only Annual income listed to add | Search the Columns step | report_builder/custom_fields |
| H13 | Search the Summarize step | Commitment report + investor_kyc | Type "relationship" on Summarize | Only Relationship manager listed to add | Search the Summarize step | report_builder/custom_fields |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Two forms | Default + Feeder commitment forms | Commitment report Columns step | Source and Feeder ref each once | Two forms for one table | report_builder/custom_fields |
| E2 | Layout / heading / file / calculation | KYC form has layout (GridColumns), a Header, birth_certificate (File), risk_score (Calculation) | Columns step | layout, Header, Birth certificate absent; risk_score listed | Layout, heading and file fields not offered | report_builder/custom_fields |
| E3 | Field added later | Report exists | Admin adds "Source of funds"; reopen Columns | New field listed | Field added after the report exists | report_builder/custom_fields |
| E4 | No value | Nikhil has no Risk rating | Preview | Blank cell, page loads | No value | report_builder/custom_fields |
| E5 | No related record | F-004 has no KYC | Preview | Blank KYC cells | No related record | report_builder/custom_fields |
| E6 | Many-per-row not offered | KYC report + capital_commitments | Related data columns | No custom fields for commitments | Many-per-row related data | report_builder/custom_fields |
| E7 | Field named like an id | Custom field "client_id" | Columns step | Listed (not dropped as an id) | KYC custom field offered | report_builder/custom_fields |
| E8 | Unreadable number | Nikhil annual_income "n/a" | Sort ascending | Shows "n/a", sorts with blanks | Unreadable number value | report_builder/custom_fields |
| E9 | Checkbox labels | pep options "PEP,Not PEP"; Ravi ticked, Meena not | View | Ravi "PEP", Meena "Not PEP" | Checkbox with its own labels | report_builder/custom_fields |
| E10 | Field deleted | Report has RM column | Admin deletes rm_name; open builder | Warning: RM will be blank, tab Columns | Deleted field | report_builder/custom_fields |
| E11 | Classic report unchanged | Acme classic report | Open report page | Configure Grids shown and works | From a report page | grid_columns_inline_settings |
| E12 | Descending blanks last | Annual income column | Sort descending | 900000, 10, then blanks | Numeric sort | report_builder/custom_fields |
| E13 | Query budget | KYC report with 2 own + 1 related custom column | View with 3 then 30 KYCs | Same query count both times, ≤ 15 (measured on the branch, the firm's field list included) | Value shown | report_builder/custom_fields |
| E14 | No total on a root custom column | KYC report with Annual income | Open the builder preview's Annual income header menu | No Total picker | Number column totalled | report_builder/custom_fields |
| E15 | Draft card for a root custom column | AI answers InvestorKyc with custom_fields.risk_rating | Describe | Card shows Risk rating as the row's own column, not related data | Question names a custom field | report_builder/custom_fields |
| E16 | Search for custom fields survives an Add | KYC report | Type "custom", add Risk rating | Search still "custom"; list still the 6 custom fields | Search for custom fields survives an Add | report_builder/custom_fields |
| E17 | Field from one KYC form type | LEI code only on the NonIndividualKyc form | Open an Investor KYC report's Columns step | LEI code listed, Custom, hint "Non individual" | Field from one KYC form type | report_builder/custom_fields |
| E18 | Shared field, different types | risk_rating: Select on Individual, Text "Risk" on Non-individual | Columns step; run | Listed once; tag says Also labelled "Risk"; Mehta HUF shows "High" | Shared field with a different type on each form | report_builder/custom_fields |
| E19 | Field on a tagged form | FATCA status on IndividualKyc tagged SEBI | Search "sebi" | Only FATCA status, hint "Individual (SEBI)" | Field on a tagged form | report_builder/custom_fields |
| E20 | Multi-select values | sectors = [Equity, Debt] on Aditi's KYC | KYC report; commitment report via investor_kyc | "Equity, Debt" on both | Multi-select values | report_builder/custom_fields |
| E21 | Related custom number as entered | Mehta's annual_income "1,000" | Commitment report via investor_kyc | F-2 shows "1,000" | Related custom number as entered | report_builder/custom_fields |
| E22 | Sort by a check box | accredited: Aditi true, Mehta false, Nikhil blank | Sort ascending | Nikhil, Mehta, Aditi | Sort by a check box | report_builder/custom_fields |
| E23 | Sort by a calculated field | risk_score: 10.5, 9, "pending" | Sort ascending | Mehta, Aditi, Nikhil | Sort by a calculated field | report_builder/custom_fields |
| E24 | Many-per-row custom column flagged | KYC report with capital_commitments.custom_fields.source | Open builder | Warning: will be blank — one record per row only | Custom column of many-per-row related data | report_builder/custom_fields |
| E25 | Excel header of a root custom column | Stored total sum on custom_fields.annual_income | Export | Header "Annual income", no "(Sum)" | Excel header of a root custom column | report_builder/custom_fields |
| E26 | Column order unchanged without custom fields | A firm with no custom fields | Investor KYC column list | Same as without a field list | Column order unchanged without custom fields | report_builder/custom_fields |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Tampered key | Acme KYC report | POST add_column key=custom_fields.sebi_case_ref | Not added; "isn't available in this report" | Tampered request | report_builder/custom_fields |
| X2 | Many-per-row key | KYC report | POST add_column key=capital_commitments.custom_fields.source | Not added | Many-per-row related custom field refused | report_builder/custom_fields |
| X3 | Cross-firm list | Rahul opened an Acme KYC report first in the same process | Bob opens a Beta KYC report's Columns step | Sebi case ref listed; Risk rating not | Another firm's field never offered | report_builder/custom_fields |
| X4 | AI invents a field | AI stub answers custom_fields.net_worth (no such field) | Draft | Column removed; listed under couldn't do | Invented custom field removed | report_builder/custom_fields |
| X5 | No values sent | AI stub records the prompt | Draft | Prompt has "risk_rating", not "Low" or "Asha Iyer" | No values sent | report_builder/custom_fields |
| X6 | Other firm's builder report | Beta builder report | Rahul opens its configure_grids URL | Access Denied | Another firm's Report Builder report | grid_columns_inline_settings |
| X7 | Edit columns enforced at the endpoint | Beta builder report | Rahul pastes the builder Columns-tab address of Beta's report | Access Denied | Edit columns enforced at the builder | grid_columns_inline_settings |

### Testing

- Cucumber only. New `features/core/report_builder/custom_fields.feature` (H1–H8, H11–H13, E1–E10, E12–E26, X1–X5);
  `features/core/grid_columns_inline_settings.feature` gains H9, H10, E11, X6, X7.
- Reuse `report_builder_wizard_steps.rb`, `report_builder_editor_steps.rb`, `report_builder_assistant_steps.rb`
  (fake AI chat), `grid_columns_inline_settings_steps.rb`; new `report_builder_custom_fields_steps.rb` for the
  shared setup (form types, fields, values).
- Every scenario carries a comment with its ID; code comments name the IDs they implement.

### Deferred: many-per-row custom fields

Custom fields of related data with several records per row (an Investor KYC report totalling its commitments'
*Source*). **Size: medium** — roughly half this change again, less once this change is in.

| Piece | What it needs | Size |
|---|---|---|
| Typed totals | `GROUP_SQL` over `json_value_node` with `as:` per aggregate: Sum/Avg `:number`, Min/Max `:date` or `:number`, Count/List `:text` | S |
| Latest | `run_latest_aggregates` selects raw columns and tests `c.include?('.')`, which `$.key` breaks — needs a custom branch | S |
| Default total by type | `ReportBuilderColumnType#default_aggregate`: Number/Money → sum, Date → max, else latest | S |
| Pivot on a custom field | `ReportBuilderPivotAggregator` resolves group-by and value columns separately | M |
| Filters on related custom fields | Related data filters are Ransack on the child; needs that child's per-firm ransackers (`register_cf_ransackers`) | M |
| AI, validator, pruner, Summarize step | Offer many-per-row custom fields with totals | S |
| Tests | Number casting inside SUM on SQLite and MySQL, pivots, filters | M |

Risks: number casting inside `SUM` across adapters; per-firm ransacker registration on child tables (history of
cross-firm scoping bugs).

### Risks and open questions

- Missing a `key.include?(".")` site → a custom column silently blanks → D5 single rule; E13/H3/H4 cover preview,
  view, export; lld lists every site.
- A firm with hundreds of custom fields makes the picker long → existing search box in the picker; grouped by type.
- `Money` custom values shown without currency → stated in Key concepts; matches the record page.
- Same table joined twice in a one-per-row path → existing limitation, unchanged.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | — | — | None open |

### Post-deploy steps

None — no flags, data changes or rake tasks; the change is additive and visible only when a user adds a custom
column.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ③ (the key rule), then ④ (where values are read), then ① (tenancy). |
| What breaks if ① is wrong? | Wrong fields offered or accepted — X1 and X3 are the guard scenarios. |
| Can this ship without the Configure Grids part? | Yes, ⑧ is independent; it ships together by decision. |
