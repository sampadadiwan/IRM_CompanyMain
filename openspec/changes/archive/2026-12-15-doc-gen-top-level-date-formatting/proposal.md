# Configurable Top-Level Date Fields in Document Templates — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

Word templates for generated documents — portfolio reports, commitment agreements, distribution
and call notices, investor statements, KYC and fund documents — can show their own dates only in
whatever fixed style each document type happens to provide ("30/09/2026" in a portfolio report,
"30 September 2026" in a notice). If a template author needs a date shown as "30th September,
2026", "September 2026" or "30-Sep-26", there is no way to do that from the template itself. The
only path is to ask engineering to hard-code a new date format and ship a release, even for a
single template's one-off need.

This change brings the capability to portfolio reports (per-company documents and the
consolidated cover, summary and disclaimer pages), commitment agreements, distribution notices,
drawdown/call notices, investor statements, KYC documents and fund documents. The remaining
generated documents are listed under "What This Feature Does NOT Cover".

## What Changes

- Three dates — the document's **start date**, **end date**, and **today's date** (the date the
  document is generated) — become individually available for template authors to format in a
  **choice of common styles**, directly inside the Word template, with no engineering change
  required. Which date is the start and end for each document type is in the table below.
- The same styles work on any date or date-and-time field of a record the template reads, with
  the field's own name as the date: `capital_commitment.date_as_legal_commitment_date`,
  `capital_call.date_as_ordinal_due_date`. (Added after the first release, which only reached the
  three dates above.)
- A small, named menu of common date styles is available out of the box: **US** (September 30,
  2026), **global** (30 September 2026), **ISO** (2026-09-30), **short** (30/09/2026),
  **banking** (30-Sep-26), **period** (September 2026), **ordinal** (30th September 2026), and
  **legal** (30th September, 2026).
- For a one-off style that isn't in the named menu, a template author can also build a custom
  date style directly in the field name (for example, day + full month name + year).
- **Nothing about existing templates changes.** Every field that published templates already use
  keeps rendering exactly as it does today. This feature only adds new, optional fields.

| Document | Start date | End date |
|---|---|---|
| Portfolio report (per company, and consolidated pages) | Report period start | Report period end |
| Investor statement | Statement period start | Statement period end |
| KYC document | Period start chosen when generating | Period end chosen when generating |
| Fund document | Period start chosen when generating (blank if none) | Period end chosen when generating (blank if none) |
| Commitment agreement | Blank — one business date, not a period | Commitment date |
| Distribution notice | Blank | Distribution payment date |
| Drawdown / call notice | Blank | Remittance date |

### Flow Diagram

```mermaid
flowchart LR
    A["Template author needs a date\nshown in a new style"] --> B["Raises a request to engineering"]
    B --> C["Engineer hard-codes the new\ndate format in code"]
    C --> D["Change goes through a release"]
    D --> E["Template author can now\nuse the new date style"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D manual
```
*Before: getting a new date style requires an engineering request and a release.*

```mermaid
flowchart LR
    F["Template author needs a date\nshown in a new style"] --> G{"Is it one of the\nnamed styles?"}
    G -->|Yes| H["Types the named style directly\ninto the Word field"]
    G -->|No| I["Builds a custom style directly\ninto the Word field"]
    H --> J["Document generates with\nthe requested style — done"]
    I --> J
    classDef added fill:#e6f4ea,stroke:#2e7d32,color:#000
    class H,I,J added
```
*After: a template author picks or builds the date style themselves, with no release involved.*

---

## User Stories

### US-1: Reference the document's own dates individually

**As a** document template author,
**I want** to reference the document's start date, end date, and generation date separately,
**So that** I can control exactly which date appears in which part of the document.

**Acceptance criteria:**
- All three are available in every covered document type, with the start and end date each
  type gets as in the table under What Changes; today's date is the date the document is
  generated.
- Where a document has one business date rather than a period (commitment agreement,
  distribution notice, call notice), start date renders blank rather than an invented value.
- In one portfolio report run covering several companies, every company's report and the
  consolidated pages show the same three dates.
- Using any of the three by itself, with no style specified, renders in the standard long date
  style for the deployment's region — the same style existing date fields already use: "30
  September 2026" on India production, "September 30, 2026" on US production and on staging.

### US-2: Use a named date style for formal wording

**As a** template author,
**I want** to render a date as "30th September, 2026",
**So that** a notice or report reads the way formal correspondence customarily does.

**Acceptance criteria:**
- Selecting the "legal" named style on any of the three dates renders `<ordinal day> <full
  month>, <year>` (comma before the year).
- Selecting the "ordinal" named style renders the same date without the comma ("30th September
  2026"), for templates that want the ordinal day but not the comma.

### US-3: Use a named style for a common business format

**As a** template author,
**I want** to pick from a short list of named date styles (US, global, ISO, short, banking,
period, ordinal, legal),
**So that** I don't have to hand-build a format for the common cases.

**Acceptance criteria:**
- Each of the eight named styles is available on each of the three dates and renders the
  example shown in the Validation Rules table below.

### US-4: Build a custom date style when no named style fits

**As a** template author,
**I want** to build an ad-hoc date style (for example, day number + full month name + year)
directly in the field, when none of the named styles fit,
**So that** I'm not blocked waiting on a new named style to be added.

**Acceptance criteria:**
- A template author can combine a small set of date-part codes (day, month number, month name —
  short or full, year — 2 or 4 digit) directly in the field text to produce a custom style. The
  parts are separated by spaces in the rendered date (e.g. "30 09 2026").
- If the field text isn't a valid combination of date-part codes and isn't a known named
  style, that document fails with a clear, specific error (for a portfolio report, in the run's
  summary notification) rather than producing a wrong or blank date.

### US-5: Existing templates are unaffected

**As the owner of an already-published template,**
**I want** every template that exists today to keep rendering exactly as it does today,
**So that** nothing changes or breaks in documents when this ships.

**Acceptance criteria:**
- Each document type's existing date fields and every other existing field are untouched in name
  and rendered style.
- No currently-published template needs to be edited or re-approved because of this change.

---

## UI Behavior

### Word Template Field Editor

This feature has no application screen — it is used by editing the merge field text inside
the Word template itself, the same way template authors already reference the document's other
data today.

```
┌──────────────────────────────────────────────────────────┐
│  Field Codes (Word)                                    ✕ │
│                                                            │
│  Existing field (unchanged):                              │
│  ┌──────────────────────────────────────────────────┐    │
│  │ =current_date                                     │    │
│  └──────────────────────────────────────────────────┘    │
│  Renders as: 30/09/2026                                   │
│                                                            │
│  New — named style:                                       │
│  ┌──────────────────────────────────────────────────┐    │
│  │ =dates.date_as_legal_end_date                     │    │
│  └──────────────────────────────────────────────────┘    │
│  Renders as: 30th September, 2026                         │
│                                                            │
│  New — custom style:                                      │
│  ┌──────────────────────────────────────────────────┐    │
│  │ =dates.date_as_d_B_Y_start_date                   │    │
│  └──────────────────────────────────────────────────┘    │
│  Renders as: 01 July 2026                                 │
└──────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The existing `=current_date` field (a portfolio report field) is shown only for contrast — it
  is not part of this change.
- The new fields are typed directly into the Word field code, exactly like every other data
  field templates already reference (fund name, investor name, amounts, etc.), and are named the
  same in every covered document type.
- There is no new settings screen, toggle, or admin page — the capability lives entirely in
  how the template is written.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Expression of interest documents | A later change, once it is decided which of the record's dates is its "end date" |
| Evergreen contract notes and redemption advices | A later change |
| Secondary sale documents: interest documents, offer SPAs, allocation SPAs, sale documents | A later change, once each type's "end date" is decided |
| The AI portfolio report draft export | A later change |
| Period-boundary dates (beginning/end of month, quarter, or year) | Deferred to a future change — fiscal-year rules vary by fund/entity and need their own design |
| A settings screen or database configuration for date styles | Not planned — styles are chosen by editing the template's field text |
| Formatting the time of day (hours/minutes) | Not covered — this feature is date-only |
| Non-English rendering of the named styles | Not covered — named styles always render in English, whatever the deployment's region (only the no-style default follows the region) |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Date to format | On `dates`: one of start date, end date, today's date. On a record: one of its date or date-and-time fields | — |
| Named style | One of: `us`, `global`, `iso`, `short`, `banking`, `period`, `ordinal`, `legal` | none — plain reference renders in the standard long date style for the deployment's region |
| Custom style | A combination of day / month number / short month / full month / 2-digit year / 4-digit year codes | — |

Named style examples (for "30 September 2026"):

| Style | Renders as |
|---|---|
| `us` | September 30, 2026 |
| `global` | 30 September 2026 |
| `iso` | 2026-09-30 |
| `short` | 30/09/2026 |
| `banking` | 30-Sep-26 |
| `period` | September 2026 |
| `ordinal` | 30th September 2026 |
| `legal` | 30th September, 2026 |

Single-digit days (for "1 July 2026"): `us`, `global`, `ordinal` and `legal` show the day without
a leading zero ("July 1, 2026", "1 July 2026", "1st July 2026", "1st July, 2026"); `iso`,
`short`, `banking` and the custom day code always use two digits ("2026-07-01", "01/07/2026",
"01-Jul-26", "01").

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Template references the start date, end date, or today's date with no style | The standard long date style for the deployment's region, e.g. "30 September 2026" (India production) or "September 30, 2026" (US production and staging) |
| Template applies a named style (e.g. `legal`, `iso`, `banking`) | The style's example rendering, as in the Validation Rules table |
| Template builds a valid custom day/month/year combination | The date rendered in that order, e.g. day + full month + year → "30 September 2026" |
| Template references a date that the thing it is read from does not have (on `dates`: not the start date, end date or today's date; on a record: not one of its date fields) | That document is not produced and the generation error names the unrecognized field. In a portfolio report run, the other companies still generate and the run's summary notification lists the error |
| Template's custom style text isn't a valid combination and isn't a named style | Same — the document is not produced and the error names the bad style, instead of guessing |
| Template references the start date in a commitment agreement, distribution notice or call notice | Renders blank — those documents have one business date, not a period |
| One portfolio report run covers several companies | Every company's report and the consolidated pages show the same start date, end date, and today's date |
| An existing, already-published template is regenerated | Renders identically to before this change — no visible difference |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Does this change how any existing date field behaves? | No. They are left completely untouched; every addition here is a new, optional field. |
| 2 | Which dates get this capability? | The document's start date, end date and today's date (`dates.…`), and any date or date-and-time field of a record the template reads (e.g. `capital_commitment.date_as_legal_commitment_date`, `capital_call.date_as_ordinal_due_date`). Computed dates — a method that returns a date rather than a stored field — keep using `date_format_`. Period boundaries are not included (row 4). |
| 3 | Are "ordinal" and "legal" the same style? | No — two separate named styles: `ordinal` has no comma ("30th September 2026"), `legal` has a comma ("30th September, 2026"), matching formal wording. |
| 4 | Are period-boundary dates (start/end of month, quarter, year) included? | No — deferred. Fiscal-year rules differ by country and can differ by fund within the same investor entity, which needs its own design rather than being folded into this change. |
| 5 | Which documents get it? | Portfolio reports (per company and consolidated pages), commitment agreements, distribution notices, call notices, investor statements, KYC documents and fund documents. The others are listed under "What This Feature Does NOT Cover". |
| 6 | Where do the start and end dates come from? | The period chosen when generating, where the document has one (portfolio reports, investor statements, KYC and fund documents). Otherwise the document's own business date is the end date — commitment date, distribution payment date, remittance date — and start date is blank rather than invented. |

---

## Capabilities

### New Capabilities

- `documents/template-date-formatting`: Lets Word document templates render the document's
  start date, end date, and today's date in a choice of named or custom date styles, in addition
  to the existing fields, with no engineering change or release required per new style.

### Modified Capabilities

None. This is an additive capability; no existing spec's requirements change.

---

## Impact

- **Affected documents:** portfolio reports (per company and consolidated pages), commitment
  agreements, distribution notices, call notices, investor statements, KYC documents and fund
  documents.
- **Affected code area:** the shared template-formatting logic and those document types'
  generators. The Template Check's record check reads the same dates as generation.
- **No new external dependencies.** No new third-party services or libraries.
- **No database changes.** Nothing about this feature is stored; it is entirely driven by the
  text already present in each Word template.
- **No pricing, billing, or notification impact.**

---

## Benefits

1. Template authors can get the date style a document actually needs (formal notice wording,
   compact table style, "September 2026" period headings) without waiting on an engineering
   change and a release.
2. Zero risk to documents already in production — the existing fields and every
   currently-published template are untouched.
3. The same field names work in every covered document type, and the building blocks are shared,
   so extending them to the remaining document types later is a small, separate step.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who edits the underlying Word templates today — no new application permission or role is introduced. |
| Will any existing generated document look different after this ships? | No. The existing fields and every currently-published template keep rendering exactly as before. Only templates explicitly edited to use a new field will look different. |
| Can I use these fields in an SPA or an expression of interest? | Not yet — see "What This Feature Does NOT Cover". |
| Does this work the same for all funds/entities, regardless of country? | The named and custom styles render the same everywhere. Only a plain reference with no style follows the deployment's region ("30 September 2026" on India production, "September 30, 2026" on US production and staging), exactly like existing date fields. Country-specific (fiscal year) date logic is explicitly out of scope for this change. |
| Does this need any setup, migration, or new settings? | No. Nothing is stored in the database and there is no settings screen — the style is chosen entirely by what's typed into the Word template. |
| What happens if a template author mistypes a field? | That document fails with a clear error identifying the problem field (for a portfolio report, in the run's summary notification; the Template Check's record check also flags it for commitment, KYC and fund templates), rather than silently producing a wrong or blank date — so a mistake is caught while testing the template, not after it reaches an investor. |
| Does this affect billing or notifications? | No. |

---

## Design Principle for the Next Phase

The design should stay small and explicit rather than becoming a general-purpose "any date, any
format" engine:
- Reuse the codebase's existing date-formatting building blocks (the current default date style,
  and the existing ordinal-day helper already used elsewhere in the product) instead of
  re-implementing ordinal-day logic from scratch.
- Follow the same field-naming conventions already used by other data fields in these templates,
  so this doesn't introduce a second, inconsistent mini-language for template authors to learn.
- Keep the named-style menu and the custom-style codes both small, fixed, and explicit (no
  open-ended format strings) so every combination is predictable and easy for QA to test
  one-by-one.
- Build the formatting logic in the shared template layer, not inside any one generator, so each
  document type only hands its dates over.
