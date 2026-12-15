# Configurable Top-Level Date Fields in Document Templates — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

---

## Contents

- [Overview](#overview)
- [Architecture](#architecture)
  - [Component Boundaries](#component-boundaries)
  - [Class Diagram](#class-diagram)
  - [Change Footprint](#change-footprint)
- [Data Model and States](#data-model-and-states)
  - [Data Model](#data-model)
  - [State Transitions](#state-transitions)
- [Behaviour](#behaviour)
  - [Pipeline / Flow](#pipeline--flow)
  - [Sequence Diagrams](#sequence-diagrams)
  - [Worked Examples](#worked-examples)
- [Key Components](#key-components)
  - [Decision Flows](#decision-flows)
- [Controllers and Routes](#controllers-and-routes)
- [Policy](#policy)
- [UI Changes](#ui-changes)
- [Cross-cutting Concerns](#cross-cutting-concerns)
  - [Transactions and Queries](#transactions-and-queries)
  - [Exception Handling and Monitoring](#exception-handling-and-monitoring)
  - [Performance and Security](#performance-and-security)
- [Security](#security)
- [Design Decisions](#design-decisions)
- [Testing](#testing)
- [Risks and Open Questions](#risks-and-open-questions)
- [Post-deploy Steps](#post-deploy-steps)

---

## Overview

This adds a small, shared "dates" context object to the existing Sablon document-generation
pipeline, following the same decorator pattern (`TemplateDecorator`) every other context object
already uses. A new `date_as_` prefix on `TemplateDecorator` — parallel to, and independent
from, the existing `date_format_` prefix — resolves named or ad-hoc date styles at render time.
No new service objects, jobs, or persistence are introduced.

It is wired into seven generators, each handing over the dates it already has:

| Generator | Where the dates are added | `end_date` | `start_date` |
|---|---|---|---|
| `PortfolioReportDocGenerator` | `generate` (shipped first, commit `7b44b9c79e`) | report period end | report period start |
| `PortfolioReportConsolidatedDocGenerator` | `call`'s context | report period end | report period start |
| `CapitalCommitmentDocGenerator` | `self.context_for` (shared with the Template Check) | `commitment_date` | `nil` |
| `CapitalDistributionPaymentDocGenerator` | `base_context` | `payment_date` | `nil` |
| `CapitalRemittanceDocGenerator` | `base_context` | `remittance_date` | `nil` |
| `SoaGenerator` | `generate`'s `@context` | statement period end | statement period start |
| `KycDocGenerator` | `prepare_context` (shared with the Template Check) | job period end | job period start |
| `FundDocGenerator` | `prepare_context` (shared with the Template Check) | job period end (may be `nil`) | job period start (may be `nil`) |

The commitment, distribution and remittance jobs pass "now" as both start and end, so those three
use the record's own business date instead and leave `start_date` blank. Not wired:
`EoiDocGenerator`, `EvergreenDocTemplateGenerator`, `InterestDocGenerator`, `OfferSpaGenerator`,
`AllocationSpaGenerator`, `SecondarySaleDocGenerator` and `PortfolioReportSablonWordService`
(see the proposal's "What This Feature Does NOT Cover").

An earlier pass wired five of these on the `doc-gen-date-format` branch, which was never merged
and is far behind `main`; only its decorator and helper code was carried over.

---

## Architecture

### Component Boundaries

```mermaid
flowchart LR
    subgraph GEN["Doc generators (modified)"]
        PRG["PortfolioReportDocGenerator\nPortfolioReportConsolidatedDocGenerator"]
        FG["CapitalCommitmentDocGenerator\nCapitalDistributionPaymentDocGenerator\nCapitalRemittanceDocGenerator\nSoaGenerator · KycDocGenerator · FundDocGenerator"]
    end
    subgraph CHECK["Template Check (unchanged)"]
        REG["TemplateContextRegistry →\nTemplateRecordCheck"]
    end
    subgraph DOCS["core/documents pack (modified)"]
        DGH["DocGeneratorHelper"]
        TLD["TopLevelDates (new struct)"]
    end
    subgraph BASE["core/base pack (modified)"]
        TD["TemplateDecorator"]
    end
    subgraph EXT["Sablon (external gem, unchanged)"]
        SAB["Sablon::Template"]
    end

    PRG -- "report period" --> DGH
    FG -- "record date or period" --> DGH
    REG -- "context_for (commitment, KYC, fund)" --> FG
    DGH -- "wraps into" --> TLD
    DGH -- "decorates with" --> TD
    GEN -- "merges {dates: ...} into context,\nrenders" --> SAB
    SAB -- "public_send(:date_as_*/:date_format_*)" --> TD
    TD -- "rendered string" --> SAB
```

| From → To | Contract | Direction rule |
|---|---|---|
| Generator → `DocGeneratorHelper` | Calls `top_level_dates_context(end_date:, start_date:)` (as `DocGeneratorHelper.top_level_dates_context` from the newly wired generators) with dates it already holds; gets back a `{dates: ...}` hash fragment to merge into its context | The helper never queries the database itself — each generator owns which dates exist |
| `TemplateContextRegistry` → generator | The record check reads a commitment, KYC or fund template's context through the same `context_for` / `prepare_context` generation uses | The dates are added inside those shared builders, never only in `generate`, so the check and generation cannot drift |
| `DocGeneratorHelper` → `TemplateDecorator` | Decorates the 3-field `TopLevelDates` struct the same way every other context object is already decorated | No new decorator subclass — reuses the existing shared decorator |
| Sablon → `TemplateDecorator` | Resolves `dates.date_format_*` and `dates.date_as_*` merge fields via the existing `public_send` / `method_missing` dispatch | Unchanged mechanism; only a new prefix branch is added |

### Class Diagram

```mermaid
classDiagram
    direction LR
    namespace Doc_Generators {
        class PortfolioReportDocGenerator {
            <<Service>>
        }
        class PortfolioReportConsolidatedDocGenerator {
            <<Service>>
        }
        class CapitalCommitmentDocGenerator {
            <<Service>>
            +context_for(commitment)$ Hash
        }
        class CapitalDistributionPaymentDocGenerator {
            <<Service>>
        }
        class CapitalRemittanceDocGenerator {
            <<Service>>
        }
        class SoaGenerator {
            <<Service>>
        }
        class KycDocGenerator {
            <<Service>>
        }
        class FundDocGenerator {
            <<Service>>
        }
    }
    namespace Documents_Pack {
        class DocGeneratorHelper {
            <<Module>>
            +top_level_dates_context(end_date, start_date) Hash
        }
        class TopLevelDates {
            <<Struct>>
            start_date
            end_date
            today
        }
    }
    namespace Base_Pack {
        class TemplateDecorator {
            <<Decorator>>
            +method_missing(name) String
        }
    }

    PortfolioReportDocGenerator --> DocGeneratorHelper : include + call
    PortfolioReportConsolidatedDocGenerator --> DocGeneratorHelper : module call
    CapitalCommitmentDocGenerator --> DocGeneratorHelper : module call
    CapitalDistributionPaymentDocGenerator --> DocGeneratorHelper : module call
    CapitalRemittanceDocGenerator --> DocGeneratorHelper : module call
    SoaGenerator --> DocGeneratorHelper : module call
    KycDocGenerator --> DocGeneratorHelper : module call
    FundDocGenerator --> DocGeneratorHelper : module call
    DocGeneratorHelper --> TopLevelDates : builds
    DocGeneratorHelper --> TemplateDecorator : decorates
    TemplateDecorator --> TopLevelDates : wraps as `object`
```

### Change Footprint

New code lives in `app/packs/core/documents/helpers/doc_generator_helper.rb` (the struct and the
context-builder method) and `app/packs/core/base/decorators/template_decorator.rb` (the new
prefix branch); each of the seven generators gets a one- or two-line call-site change.

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000

    NewStruct["TopLevelDates struct +\ntop_level_dates_context"]:::new --> DGH["DocGeneratorHelper"]:::mod
    NewBranch["date_as_ branch +\nnamed-format table"]:::new --> TD["TemplateDecorator"]:::mod
    DGH --> TD
    Gen["7 generators: PortfolioReport,\nPortfolioReportConsolidated, CapitalCommitment,\nCapitalDistributionPayment, CapitalRemittance,\nSoa, Kyc, Fund"]:::mod --> DGH
    TD --> ExistingBranch["existing date_format_ branch"]:::reuse
    NewBranch --> OrdinalHelper["ApplicationHelper#ordinal"]:::reuse
    ExistingKey["existing date / current_date keys"]:::reuse
    Registry["TemplateContextRegistry\n(record check)"]:::reuse --> Gen
```

---

## Data Model and States

### Data Model

N/A — no database tables or columns change. `TopLevelDates` is an in-memory value object
(`Struct`), never persisted.

### State Transitions

N/A — no stored or derived lifecycle is introduced.

---

## Behaviour

### Pipeline / Flow

N/A — the only branching logic is the `date_as_` field-name parsing, covered under
[Decision Flows](#decision-flows); no generation pipeline changes.

### Sequence Diagrams

```mermaid
sequenceDiagram
    participant Job as PortfolioReportJob (unchanged)
    participant Silent as PortfolioReportDocGenSilentJob (unchanged)
    participant Gen as PortfolioReportDocGenerator
    participant DGH as DocGeneratorHelper
    participant Sablon
    participant TD as TemplateDecorator

    Job->>Silent: perform_now(extract, template, start_date, end_date, ...)
    Silent->>Gen: new(company, template, start_date, end_date, ...)
    Gen->>DGH: top_level_dates_context(end_date:, start_date:)
    DGH-->>Gen: {dates: TemplateDecorator.decorate(TopLevelDates)}
    Gen->>Sablon: template.render_to_file(context)
    Sablon->>TD: dates.public_send(:date_as_legal_end_date)
    alt known attribute + valid style
        TD-->>Sablon: "30th September, 2026"
        Sablon-->>Job: generated .docx (joined into the combined document)
    else unknown attribute or invalid style text
        TD-->>Sablon: raises descriptive error
        Sablon-->>Silent: exception, collected as this company's error
        Silent-->>Job: error_msg
        Job-->>Job: adds to @errors, carries on with the next company, reports once in the run summary
    end
```

The fund and investor generators follow the same path without `PortfolioReportJob`: their own
`DocGenJob` subclass calls the generator, and a raised error reaches `DocGenJob#generate`'s
existing per-record handling ("Error generating <template> for <record> …" notification and the
doc-gen error email).

### Worked Examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Portfolio company | `company A` | Has a portfolio report whose template is built per scenario with the fields under test |
| Portfolio company | `company B` | Same entity and report as A (used by E3, X1) |
| Report run | — | `start_date = 2026-07-01`, `end_date = 2026-09-30` |
| Time | frozen via `travel_to` | `2026-09-30` (so `today` renders deterministically) |
| Fund and investor records | `Test fund`, one commitment with an approved KYC | `commitment_date = 2026-09-30`; one approved call with `remittance_date = 2026-09-30`; one approved distribution with `payment_date = 2026-09-30` (E6–E13) |
| Statement / KYC / fund period | — | `start_date = "2026-07-01"`, `end_date = "2026-09-30"` (E9–E11) |
| Locale | test env default | `en` (no `APP_LOCALE` set), so the no-style rows (H2, E2) render `"%d %B %Y"`; an `en-US` deployment renders them `"%B %d, %Y"` instead |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Existing date field unaffected | A template with the existing `{current_date}` field | Report is generated | Renders "30/09/2026", identical to before this change | Regenerating an already-published portfolio report template | `portfolio_report_date_formatting.feature` |
| H2 | Plain reference, no style | Template field `{dates.date_format_end_date}` | Report is generated | Renders "30 September 2026" | Referencing a date with no style specified | `portfolio_report_date_formatting.feature` |
| H3 | US style | Template field `{dates.date_as_us_end_date}` | Report is generated | Renders "September 30, 2026" | US style | `portfolio_report_date_formatting.feature` |
| H4 | Global style | Template field `{dates.date_as_global_end_date}` | Report is generated | Renders "30 September 2026" | Global style | `portfolio_report_date_formatting.feature` |
| H5 | ISO style | Template field `{dates.date_as_iso_end_date}` | Report is generated | Renders "2026-09-30" | ISO style | `portfolio_report_date_formatting.feature` |
| H6 | Short style | Template field `{dates.date_as_short_end_date}` | Report is generated | Renders "30/09/2026" | Short style | `portfolio_report_date_formatting.feature` |
| H7 | Banking style | Template field `{dates.date_as_banking_end_date}` | Report is generated | Renders "30-Sep-26" | Banking style | `portfolio_report_date_formatting.feature` |
| H8 | Period style | Template field `{dates.date_as_period_end_date}` | Report is generated | Renders "September 2026" | Period style | `portfolio_report_date_formatting.feature` |
| H9 | Ordinal style | Template field `{dates.date_as_ordinal_end_date}` | Report is generated | Renders "30th September 2026" (no comma) | Ordinal style | `portfolio_report_date_formatting.feature` |
| H10 | Legal style | Template field `{dates.date_as_legal_end_date}` | Report is generated | Renders "30th September, 2026" (with comma) | Legal style | `portfolio_report_date_formatting.feature` |
| H11 | Custom DSL combination | Template field `{dates.date_as_d_B_Y_end_date}` | Report is generated | Renders "30 September 2026" | Valid custom combination | `portfolio_report_date_formatting.feature` |
| H12 | `date_as_` with no style | Template field `{dates.date_as_end_date}` | Report is generated | Same as `{dates.date_format_end_date}`: "30 September 2026" (`en`) | Referencing a date with no style specified | `portfolio_report_date_formatting.feature` |
| H13 | A single date part | Template field `{dates.date_as_Y_end_date}` | Report is generated | Renders "2026" | A single date-part code | `portfolio_report_date_formatting.feature` |
| H14 | A record's own date in a chosen style | Commitment template with `{capital_commitment.date_as_legal_commitment_date}`, `{capital_commitment.date_as_commitment_date}` and `{capital_commitment.date_as_iso_created_at}` (a date-and-time field) | The commitment document is generated | Renders "30th September, 2026", the plain long date "30 September 2026" and "2026-08-15" | A record's own date in a chosen style; A record's own date with no style | `doc_gen_date_fields.feature` |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | `today` is the generation date | Template field `{dates.date_as_legal_today}` | Report is generated | Run on 2026-12-14: renders "14th December, 2026", not the period end | All three dates available in a portfolio report | `portfolio_report_date_formatting.feature` |
| E2 | `start_date` is the period start | Template field `{dates.date_format_start_date}` | Report is generated | Renders "01 July 2026" (the `date_format_` style zero-pads the day) | All three dates available in a portfolio report | `portfolio_report_date_formatting.feature` |
| E3 | Same dates for every company | Template fields `{dates.date_as_legal_start_date}` and `{dates.date_as_legal_end_date}` | Report is generated for companies A and B in one run | Both companies' sections of the combined document show "1st July, 2026" and "30th September, 2026" | Same dates for every company in a multi-company run | `portfolio_report_date_formatting.feature` |
| E4 | Single-digit day | Template fields `{dates.date_as_us_start_date}`, `{dates.date_as_global_start_date}`, `{dates.date_as_short_start_date}` | Report is generated | Renders "July 1, 2026", "1 July 2026" (no leading zero) and "01/07/2026" (two-digit day) | US style; Global style; Short style | `portfolio_report_date_formatting.feature` |
| E5 | Consolidated pages | Consolidated part template with `{dates.date_as_legal_start_date}`, `{dates.date_as_legal_end_date}` | Report run for A and B | The combined document shows "1st July, 2026" and "30th September, 2026" | Dates on the consolidated pages | `portfolio_report_date_formatting.feature` |
| E6 | Commitment agreement | Commitment template with `{dates.date_as_legal_end_date}`, `{dates.date_format_start_date}`, `{dates.date_as_iso_today}` | Commitment document is generated | "30th September, 2026" (the commitment date); start date blank; today "2026-09-30" | Documents with a single business date | `doc_gen_date_fields.feature` |
| E7 | Distribution notice | Distribution template with the same fields | Distribution notice is generated for the payment | "30th September, 2026" (the payment date); start date blank | Documents with a single business date | `doc_gen_date_fields.feature` |
| E8 | Drawdown / call notice | Call template with the same fields | Call notice is generated for the remittance | "30th September, 2026" (the remittance date); start date blank | Documents with a single business date | `doc_gen_date_fields.feature` |
| E9 | Investor statement | Investor statement template with `{dates.date_as_legal_start_date}`, `{dates.date_as_legal_end_date}` | Statement generated for 2026-07-01 to 2026-09-30 | "1st July, 2026" and "30th September, 2026" | Documents with a period | `doc_gen_date_fields.feature` |
| E10 | KYC document | KYC template with the same fields | KYC document generated for 2026-07-01 to 2026-09-30 | "1st July, 2026" and "30th September, 2026" | Documents with a period | `doc_gen_date_fields.feature` |
| E11 | Fund document | Fund template with the same fields | Fund document generated for 2026-07-01 to 2026-09-30 | "1st July, 2026" and "30th September, 2026" | Documents with a period | `doc_gen_date_fields.feature` |
| E12 | Fund document without a period | Fund template with the same fields | Fund document generated with no start or end date | Both fields blank; the document is still produced | Fund document generated without a period | `doc_gen_date_fields.feature` |
| E13 | Template Check reads the dates | Commitment template with `{dates.date_as_legal_end_date}` and `{dates.date_as_xyz_end_date}` | The record check reads it for the commitment | `date_as_legal_end_date` is neither missing nor unevaluated; `date_as_xyz_end_date` is listed as could not be evaluated | Template Check sees the same dates | `doc_gen_date_fields.feature` |
| E14 | A record's date field with no value | Commitment template with `{capital_commitment.date_as_legal_commitment_date}` and the commitment's date cleared | The commitment document is generated | The field renders blank and the document is still produced | A record's date field that is empty | `doc_gen_date_fields.feature` |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Unsupported date name | Template field `{dates.date_as_iso_reporting_date}` (`reporting_date` is not `start_date`/`end_date`/`today`) | Report is generated for companies A and B | No document is produced for the failing companies; the run's summary notification lists an error naming `reporting_date`. Same path as any other bad `TemplateDecorator` field in this flow | Referencing an unsupported date name | `portfolio_report_date_formatting.feature` |
| X2 | Invalid style text | Template field `{dates.date_as_xyz_today}` (not a token sequence, not a named style) | Report is generated | No document with a guessed date; the summary notification names `xyz` | Invalid or unrecognized style text | `portfolio_report_date_formatting.feature` |
| X3 | Blank style or stray underscore | Template field `{dates.date_as__end_date}` or `{dates.date_as_Y__end_date}` | Report is generated | No document; the summary notification says "Unrecognized date style: (blank)" or names `Y_` | Blank style or stray underscore | `portfolio_report_date_formatting.feature` |
| X4 | A field of the record that is not a date | Commitment template with `{capital_commitment.date_as_iso_committed_amount}` | The commitment document is generated | No document; the error names `date_as_iso_committed_amount` | A field of a record that is not a date | `doc_gen_date_fields.feature` |
| X5 | A name the record does not have | Commitment template with `{capital_commitment.date_as_iso_no_such_date}` | The commitment document is generated | No document; the error names `date_as_iso_no_such_date` | Referencing a date name the record does not have | `doc_gen_date_fields.feature` |

---

## Key Components

| Component | Responsibility | Notes |
|---|---|---|
| `DocGeneratorHelper#top_level_dates_context` | Builds the `dates:` context fragment: wraps `end_date` / `start_date` (nil-tolerant) / `today` (`Time.zone.today`, always set) in `TopLevelDates`, decorates it | Pure function of the dates passed in — no DB queries of its own |
| `TemplateDecorator` `date_as_` branch | Resolves `date_as_<style>_<attr>` fields (style first, the date field name last): matches the trailing attribute, then routes the preceding style text to DSL token building or named-style lookup | Reuses `ApplicationHelper#ordinal` (day-suffix helper, called as `ApplicationController.helpers.ordinal`) for both the `ordinal` and `legal` styles, which are otherwise hand-built (full month + year) so they differ only by the comma; raises a descriptive error for an unknown attribute or unrecognized style text, matching how every other prefix branch in this class already behaves |
| Six more generators (see the Overview table) | Merge `DocGeneratorHelper.top_level_dates_context(...)` into the context where it is built; the commitment, KYC and fund ones inside the builder the Template Check shares | One expression each; record dates come from the record already loaded, periods from the job's arguments |
| `PortfolioReportDocGenerator#generate` | Includes `DocGeneratorHelper` and merges `top_level_dates_context(end_date: end_date.to_date, start_date: start_date&.to_date)` next to the existing `current_date` key | The dates arrive as job arguments, so they are converted before being wrapped |

### Decision Flows

```mermaid
flowchart TD
    In(["date_as_&lt;remainder&gt;"]) --> Q1{"remainder ends with\na date this object has\n(start/end/today on dates;\na date column on a record),\nlongest first, or equals one ?"}
    Q1 -->|No| ErrAttr(["raise: unrecognized date field"])
    Q1 -->|Yes| Split["strip the trailing attribute\n(+ its leading underscore, if any)\n→ style spec"]
    Split --> Q2{"style spec is all single-letter\ntokens from d m b B y Y ?"}
    Q2 -->|Yes| DSL["build strftime pattern:\njoin %&lt;letter&gt; with spaces"]
    Q2 -->|No| Q3{"style spec matches a named style\n(us/global/iso/short/banking/period/ordinal/legal) ?"}
    Q3 -->|Yes| Named["look up pattern, or build directly\n(ordinal/legal, using the app's ordinal helper for the day suffix)"]
    Q3 -->|No| ErrStyle(["raise: unrecognized date style"])
    DSL --> Render["attribute_value.strftime(pattern)"]
    Named --> Render
```

---

## Controllers and Routes

N/A — no routes or controller actions are added. Every document is still generated from its
existing screen and job, unchanged.

---

## Policy

No new access surface is introduced. This feature only changes what a document can render, not
who can trigger generation.

| Role | Access |
|---|---|
| Anyone already authorized to generate a given document (existing Pundit policies, unchanged) | Same as today — new fields are available inside the document, not through a new action or endpoint |

**Multi-tenancy:** Unchanged. The dates are the requesting user's own period inputs, the current
date, or a date column of the record the generator already loaded for its own (entity-scoped)
document; `TopLevelDates` performs no query.

---

## UI Changes

N/A — no screen, email, or alert changes. The only "interface" is the Word template's own field
text, already covered (non-technically) in the [proposal](proposal.md#ui-behavior).

---

## Cross-cutting Concerns

### Transactions and Queries

N/A — no new database reads or writes.

### Exception Handling and Monitoring

| Failure scenario | Who is alerted | Channel | Detail |
|---|---|---|---|
| Template references an unsupported date name or an invalid style (other document types) | The user who generated the document | `DocGenJob`'s existing per-record "Error generating …" notification and doc-gen error email | Same path any other bad template field takes today; the record check also lists the field as could not be evaluated for commitment, KYC and fund templates |
| Template references an unsupported date name or an invalid style (portfolio report) | The user who ran the report | `PortfolioReportJob`'s existing single summary notification for the run | The error is raised in `TemplateDecorator`, collected per company by `PortfolioReportDocGenSilentJob`, and folded into `PortfolioReportJob`'s `@errors`; other companies carry on. This is the path any other bad template field already takes — nothing new to monitor |

### Performance and Security

- **Performance:** Negligible. One small struct allocation and one decoration per company report
  (already happens for every other context key); style resolution is a fixed-table / whitelist
  lookup, not a loop over any collection.
- **Security:** The new branch never interpolates into SQL or builds a dynamic query — unlike
  `where_`/`compare_`, which have a documented SQL-injection mitigation (`safe_filter_column`)
  for exactly that reason. It only calls `strftime`/`I18n.l`/`ApplicationHelper#ordinal` on a `Date` already in
  memory, so it does not expand the attack surface those other prefixes carry.

---

## Security

One row per item of `docs/security/feature_security_checklist.md`. The change adds no action, route, job, upload,
email, AI call, stored value or screen; its only inputs are text a template author types into a Word merge field,
the period the user already enters, and a date column of a record the generator already loaded. Items 4 and 13
are the ones that apply.

| # | Item | How this design meets it | Test |
|---|---|---|---|
| 1 | Authorization (Pundit) | N/A — no new action; each document's generation stays behind its existing controller's `authorize` calls | — |
| 2 | Tenant isolation | N/A — no new query; `TopLevelDates` holds the user's period, today's date, or a date of the record the generator already loaded for its own entity | — |
| 3 | Mass assignment | N/A — no new params or form fields | — |
| 4 | No code from data | The template field name reaches `public_send` only after `TemplateDecorator.split_date_as` has matched it, whole, against a closed list: `start_date`/`end_date`/`today` for the document's dates, or the names of the date and date-and-time columns the record's model declares (`columns_hash`), never a method name. It is then read through the existing `template_read` guard (M27); the style matches only the fixed `DATE_AS_DSL_TOKENS` / `DATE_AS_NAMED_FORMATS` tables; anything else raises | X1, X2, X3, X4, X5 |
| 5 | Injection | No SQL is built (unlike `where_`/`compare_`); the output is a date string from `strftime`/`I18n.l`, rendered by Sablon as plain text, not HTML | H1–H13 |
| 6 | Background jobs | N/A — no new job; every doc-gen job is unchanged | — |
| 7 | Files and documents | N/A — no upload or new served file; generated reports use the existing document storage and access | — |
| 8 | AI / LLM | N/A — no AI call; extraction is unchanged | — |
| 9 | Webhooks, tokens, links | N/A — none | — |
| 10 | Rate limiting and cost | N/A — no new endpoint; formatting adds one struct per company report | — |
| 11 | Audit and logging | N/A — nothing is saved or changed; a bad field is logged by the decorator's existing `rescue` and reported in the run summary | X1, X2 |
| 12 | Verification | Brakeman and bundler-audit run on the branch (results in tasks.md 3.3); no new action, so no `features/security/` scenario is needed | — |
| 13 | Stored paths, column keys and merge fields | A `date_as_` merge field can read only the three dates on a struct the generator built, or a date or date-and-time column of a record the generator already loaded (a column the model declares, not a method); it cannot call a method on a class or a relation, and cannot read a column that is not a date. Unknown dates and styles are refused, not guessed; the record check reports them as could not be evaluated | X1, X2, X4, X5, E13 |
| 14 | File names from data | N/A — no file names from data | — |
| 15 | Hosts and URLs from stored values | N/A — no hosts or URLs | — |
| 16 | Enforce at the endpoint, import and job | N/A — no new endpoint, import or job | — |
| 17 | Support signed in as a client | N/A — no new action that impersonation could misuse | — |
| 18 | Second person on money | N/A — no money or payout details move | — |
| 19 | Verification and approval flags | N/A — no flags | — |
| 20 | Security events | N/A — no privileged action | — |
| 21 | New personal data or secrets | N/A — no new PII or secret; dates of a report period are not personal data | — |
| 22 | Emails that carry access | N/A — no new email; the existing doc-gen error email is unchanged | — |
| 23 | Front end | N/A — no screen or script; output is text inside a `.docx` | — |
| 24 | Inbound messages; protections switched on | N/A — no inbound message and no switch; nothing to turn on after deploy | — |

---

## Design Decisions

1. **Reuse `TemplateDecorator` directly, no new decorator subclass.** Alternative considered: a
   dedicated `DocGenDateTemplateDecorator < TemplateDecorator` just for the wrapper. Rejected —
   keeps the new prefix logic in the one place template authors and future maintainers already
   look, rather than fragmenting decorator logic across an extra subclass for a 3-field struct.
2. **New `date_as_` prefix, kept separate from `date_format_`.** Alternative considered:
   overload `date_format_` to detect a trailing style suffix. Rejected — `date_format_` already
   consumes its entire remainder as a `send`-able attribute name; reusing it for a two-part
   `<style>_<attr>` field would either break its existing single-attribute contract or require
   guessing where the style text ends and the attribute name begins inside the same prefix. A
   separate prefix keeps both fully independent, so the existing behavior is provably unaffected.
3. **A small closed set of DSL letters plus a small closed named-style table, not an open
   format-string grammar.** Alternative considered: let template authors embed a literal
   strftime-like pattern in the field name. Rejected — Sablon's field syntax forbids spaces and
   has no escaping, so a fully general encoding would need an invented escape scheme nobody
   asked for. A small fixed vocabulary covers the concrete styles identified and stays
   predictable and exhaustively testable.
4. **`TopLevelDates` fixed to exactly `start_date` / `end_date` / `today`.** Alternative
   considered: also add `beginning_of_month/quarter/year` / `end_of_month/quarter/year`.
   Deferred — the existing `quarterly_`/`ytd_` decorator prefixes already show calendar-vs-fiscal
   handling is inconsistent (`quarterly_` is calendar, `ytd_` is fiscal via
   `fund.start_of_financial_year_date`), and fiscal-year rules can differ per fund even within
   one entity. Folding this in now would either perpetuate that inconsistency or require a new
   fiscal-year design that is out of scope here.
4a. **A record's own date columns are formattable too (added after the first release).** The first
   release read only the three dates on `dates`, so `capital_commitment.date_as_legal_commitment_date` or
   `capital_call.date_as_ordinal_due_date` failed with "Unrecognized date field", and the dates people
   most want to format could not be. The date is still the trailing part of the name; it is now matched
   against the date and date-and-time columns of the record (`columns_hash`), longest name first, so a
   record with both `date` and `due_date` columns reads `due_date` for `date_as_iso_due_date`. Alternative
   considered: any method that returns a date. Rejected — it would put free text from the template
   straight into a method call; a column list is closed and declared by the model. Virtual dates computed
   by a method keep using `date_format_`. `dates` itself stays fixed to the three names (X1).
5. **Seven generators, not all fifteen.** The portfolio report shipped first; the consolidated
   pages, commitment, distribution, call notice, investor statement, KYC and fund documents
   followed. Alternative considered: every generator at once. Rejected — the EOI and secondaries
   generators only have "now" as their date, so each first needs a decision on which record date
   is its end date; evergreen notes and the AI draft export were not asked for. They are listed
   in the proposal as not covered.
6. **Reuse `ApplicationHelper#ordinal` (the day-suffix helper) for both the `ordinal` and
   `legal` styles**, called as `ApplicationController.helpers.ordinal` (the codebase's usual way to reach app helpers
   outside a view; the decorator's `h` proxy is whatever view context Draper last set on the thread,
   which in a job may lack app helpers — found when the Cucumber run failed with `undefined method
   'ordinal'`), rather than hand-rolling ordinal-suffix math from scratch. The month/
   year portion is built directly (`strftime('%B')` + year) instead of delegating to the
   fuller `ApplicationHelper#date_with_ordinal`, because that helper's `:month_year` locale
   format is abbreviated (`"%b %Y"`) — using it would make `ordinal` show a different month
   format than `legal`, not just a missing comma. `ordinal` and `legal` are therefore identical
   except for the comma.
7. **Start from a fresh branch off `main`, porting only the shared code.** Alternative
   considered: rebase or merge `doc-gen-date-format`. Rejected — it is far behind `main`, and
   its generator call sites are out of scope; carrying over only the decorator and helper code
   keeps the diff to what this iteration ships.
9. **The dates go inside the builders the Template Check shares** (`CapitalCommitmentDocGenerator.context_for`,
   `KycDocGenerator#prepare_context`, `FundDocGenerator#prepare_context`), not only in `generate`.
   `TemplateContextRegistry` exists so the record check reads exactly what generation merges;
   adding the dates elsewhere would make the check report every `dates.*` field as missing.
10. **New call sites use `DocGeneratorHelper.top_level_dates_context(...)`, a module function,
    instead of including the module.** `CapitalCommitmentDocGenerator.context_for` is a class
    method, so it cannot call an instance helper; calling the module directly everywhere also
    avoids mixing `DocGeneratorHelper`'s other methods into six more classes (checked: none clash
    today). `PortfolioReportDocGenerator` keeps its `include` and implicit call.
11. **Documents with one business date use it as `end_date` and leave `start_date` blank.** Their
    jobs pass "now" as both start and end, which means nothing to the document; the commitment
    date, distribution payment date and remittance date are what such a notice is about.
    Alternative considered: `start_date = end_date`. Rejected — it would claim a period the
    document does not cover. For call notices, `remittance_date` was chosen over the call's
    `call_date`/`due_date`, which those templates already have as text.
8. **`us` and `global` drop the leading zero on the day (`%-d`); `iso`, `short`, `banking` and
   the DSL `d` token keep it (`%d`).** The old branch used `%d` everywhere, giving "July 01,
   2026" — not how either style is normally written. Numeric styles stay two-digit because
   that is their convention. The no-style form is left on `I18n.l(:day_month_year)` so it stays
   identical to the existing `date_format_` fields, including their locale dependence and
   zero-padding.

---

## Testing

Cucumber only (no RSpec tier in this project).

`features/funds/reports/portfolio_report_date_formatting.feature` covers the Worked Examples
H1–H13, E1–E4 and X1–X3: one data-table scenario for H1–H13, E2 and E4 (one report run checks
every field; each table row names its ID in an `id` column, and a failure names the ID — a deliberate
exception to one-scenario-per-ID, saving about 25 minutes per run), separate scenarios for E1 and E3, and a Scenario Outline for X1–X3. The template is
built per scenario from the existing `portfolio_report_template.docx` fixture with one
`<field>: «field»` line per field, so no binary fixture is added. Time is frozen at 2026-09-30,
except E1, which runs on 2026-12-14 so today's date differs from the period end. Rendered text is asserted with the existing `docx_text(path)` helper from
`portfolio_report_combined_packet_steps.rb`, which closes the gap the earlier pass had to leave
open (it could only assert that generation succeeded). E5 (consolidated pages) is a scenario in
the same feature.

`features/documents/doc_gen_date_fields.feature` covers E6–E13, one scenario per document type,
each building its template the same way and calling the generator the way its job does
(`CapitalCommitmentDocGenerator`, `CapitalDistributionPaymentDocGenerator`,
`CapitalRemittanceDocGenerator`, `SoaGenerator`, `KycDocGenerator`, `FundDocGenerator`), reusing the
existing fund, commitment, KYC, call and distribution setup steps. E13 reads the template with
`SablonFieldReader` and runs `TemplateRecordCheck` for the commitment. Existing doc-gen features
give regression coverage for each generator's other content.

---

## Risks and Open Questions

- [Porting onto a much newer `main`] → `template_decorator.rb` has changed since the
  `doc-gen-date-format` branch was cut. Mitigation: re-apply the `date_as_` branch by hand
  against `main`'s file rather than cherry-picking, and rely on the H/E/X scenarios to prove it.
- [A future template author guesses at a `date_as_` style that looks plausible but isn't
  supported] → Mitigation: this fails that document loudly (X2) rather than silently
  rendering a wrong date, so it surfaces during template testing, not after reaching an investor.
- [Template authors may expect the same fields in EOI, secondaries or evergreen documents] →
  Mitigation: listed as not covered in the proposal; adoption is a small follow-up once each
  type's end date is decided.
- [A generator's context is built in two places, so the dates reach generation but not the
  Template Check, or the reverse] → Mitigation: Design Decision #9 puts them in the shared
  builders; E13 proves the record check sees them for commitments.
- [Named-style table may need a 9th entry later] → Mitigation: adding one is a small, additive
  change to the lookup table — no architecture change needed.

---

## Post-deploy Steps

No flag, rake task, migration or data fix — the fields are dormant until a template uses them.

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| `qa-checklist` | `staging_in` | Run `openspec/changes/doc-gen-top-level-date-formatting/qa-checklist.md` (or its copy under `openspec/changes/archive/` once archived) | Manual sign-off on a real template, including the staging date style for rows H2 and E2 | The checklist's sign-off row is filled in |

Written to `post_deploy_steps/doc-gen-top-level-date-formatting.md`.
