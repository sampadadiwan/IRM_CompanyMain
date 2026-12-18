# KYC registry status filters — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/registry-status-filters/spec.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Real class, method and column names appear in diagrams and tables only.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas) · [FAQ](#faq)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions) · [FAQ](#faq-1)
- [3. One card per box](#3-one-card-per-box)
  - [① Lookup answer](#-lookup-answer) · [② Status reader](#-status-reader) · [③ Sync into the KYC](#-sync-into-the-kyc) · [④ Registry fields](#-registry-fields) · [⑤ Filter and report](#-filter-and-report) · [⑥ Backfill script](#-backfill-script)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model](#data-model-and-schema-changes) · [Component contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting concerns](#cross-cutting-concerns) · [Architecture and patterns](#architecture-and-design-patterns) · [Security](#security) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks](#risks-and-open-questions) · [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- After every CKYC or KRA lookup, the answer's status and number are copied onto the KYC as four read-only custom fields, with **Show in filter** ticked.
- It follows the pattern already used for registry email and phone (`copy_registry_contacts` + `ensure_registry_custom_field`), but writes after every lookup instead of after "Select data".
- Filtering and saved reports need no new code: `WithCustomFieldFilter` already turns every ticked field into a Ransack condition.
- The **New KYC** menu gets CKYC and KRA submenus (Done, Not done, Failed). They are backed by two named Ransack scopes, like the existing `verified` and `expired` shortcuts, because "not done" must include blank statuses ([D10](#d10--shortcuts-use-named-scopes-not-text-conditions)).

### The idea in one picture

```mermaid
flowchart LR
    A["① Lookup answer<br/>what CKYC / KRA said"]
    B["② Status reader<br/>which words to show"]
    C["③ Sync into the KYC<br/>copy after every lookup"]
    D["④ Registry fields<br/>four fields on the KYC"]
    E["⑤ Filter and report<br/>filter, menu shortcuts, heart"]
    F["⑥ Backfill script<br/>fills older KYCs"]
    A -- "status + response" --> B
    B -- "status and number" --> C
    C -- "writes values" --> D
    D -- "Show in filter" --> E
    F -- "same reader, once" --> D
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph LK["One lookup"]
        S["Lookup status<br/>CapHive's word"]
        R["Registry answer<br/>registry's words"]
    end
    subgraph KY["One KYC"]
        V["Four field values"]
    end
    S --> V
    R --> V
    V --> L["Filter / saved report"]
```

- A lookup holds two kinds of words: CapHive's own status and the registry's answer.
- The KYC keeps one status and one number per registry, copied as written.
- The filter reads only those four values.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Lookup | One CKYC or KRA request for a PAN | KRA lookup for PAN ABCDE1234F | `kyc_datas` |
| Lookup status | CapHive's word for how the lookup went | OTP Sent, Success, Failed | `kyc_datas.status` |
| Registry status | The registry's word for the KRA record | Validated (held by NDML) | `kyc_datas.response` |
| Registry fields | The four copied values on the KYC | KRA Number 1234567890 | `investor_kycs.json_fields` |
| Show in filter | Tick that offers a field in the filter | ticked | `form_custom_fields.filter_in_search` |

- No concept here has its own lifecycle beyond the lookup's, so there are no explainers.

### Walkthrough: one example, start to finish

Setup: Meera's fund has KYC "Asha Rao" (PAN ABCDE1234F). The fund has no KYC form type yet.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon | Meera fetches KRA data | The lookup answer (①) is saved: status Success, record "Validated (held by NDML)", app no 1234567890 | Lookup saved |
| 2 | Mon | Nothing else to do | The status reader (②) picks the registry text and the app number; the sync (③) finds no form type, creates a default Individual one, adds the four fields (④), writes values | KRA Status "Validated (held by NDML)"; KRA Number 1234567890; CKYC blank |
| 3 | Tue | Meera fetches CKYC; OTP sent | Lookup status "OTP Sent"; sync copies it | CKYC Status "OTP Sent" |
| 4 | Tue | OTP entered; record downloaded | Lookup status "Success"; CKYC number read from the record | CKYC Status "Success"; CKYC Number 50012345678901 |
| 5 | Wed | Meera filters KRA Status **contains** Validated, saves with the heart (⑤) | Ransack on the ticked field | List shows Asha Rao; report saved |
| 6 | Wed | Meera mistypes the PAN on the KYC, fixes it | Sync (③) finds no lookup for the new PAN | All four blank (undo path) |
| 7 | Thu | KRA is down for a lookup | Lookup status "Unavailable"; no registry text | KRA Status "Unavailable"; number blank (stall path) |

**What to notice**
- Row 2 never reads the lookup's "Success" for KRA Status; the registry's own text wins.
- Rows 6 and 7 show blank and "Unavailable" are different: blank means no lookup for this PAN.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Copy, don't interpret | Status text goes through unchanged | [②](#-status-reader) |
| Recompute from the latest lookups | Each sync reads the KYC's current-PAN lookups, not the row that triggered it | [③](#-sync-into-the-kyc) |
| Reuse the registry-field helper | One helper creates the fields, with the tick and read-only | [④](#-registry-fields) |
| Write without a full save | Verified KYCs stay locked and unchanged | [③](#-sync-into-the-kyc) |
| Shortcuts are named filters | "Not done" must include blank, which text filters cannot do | [⑤](#-filter-and-report) |

### FAQ

| Question | Answer |
|---|---|
| Why not a column on the KYC? | Custom fields already reach the filter, saved reports and the form, with no migration. |
| Why not just filter through the lookup rows? | Ransack on `kyc_datas` needs a join and a "latest row" rule per source; a copied value is a plain SQL condition. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    A["① KycData<br/>status + response"]
    B["② KycData#registry_status<br/>KycData#registry_number"]
    C["③ InvestorKyc#sync_registry_fields<br/>after_save on KycData"]
    D["④ ensure_registry_custom_field<br/>+ default FormType"]
    E["⑤ WithCustomFieldFilter + scopes<br/>filter panel, New KYC menu, favorites"]
    F["⑥ docs/operations script<br/>backfill"]
    A -- "status, response" --> B
    B -- "[status, number]" --> C
    C -- "json_fields via update_columns" --> D
    D -- "FormCustomField filter_in_search" --> E
    F -- "calls B and C" --> D
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    class B,C,F new
    class A,D,E mod
    click B href "#-status-reader"
    click C href "#-sync-into-the-kyc"
    click D href "#-registry-fields"
```

- ① *`KycData` gains two callbacks (after_save, after_destroy) that call ③.*
- ② *Two small readers that decide the words, with no mapping.*
- ③ *Recomputes the four values for one KYC and writes them.*
- ④ *The existing helper gains a tick, read-only and a default form type.*
- ⑤ *Filter panel and favorites are reused. New: two scopes (`ckyc_state`, `kra_state`) and the New KYC submenus. The CKYC 2.0 scope that shares a name with the field is removed.*
- ⑥ *A markdown with a script, run once by hand.*

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Lookup answer | `KycData` | Holds status and response | Every lookup | Nothing new | [card](#-lookup-answer) |
| ② | Status reader | `KycData#registry_status`, `#registry_number` | Says which words and number to show | On sync | KRA: registry text else lookup status; CKYC: lookup status | [card](#-status-reader) |
| ③ | Sync | `InvestorKyc#sync_registry_fields` | Writes four values, no full save | KycData save/destroy, KYC PAN change | Blank when no lookup for the current PAN | [card](#-sync-into-the-kyc) |
| ④ | Registry fields | `InvestorKyc#ensure_registry_custom_field`, `FormType` | Makes the fields and a default form type | First sync of a KYC | Existing fields are kept | [card](#-registry-fields) |
| ⑤ | Filter and shortcuts | `WithCustomFieldFilter`, favorites, `InvestorKyc` scopes `ckyc_state` / `kra_state`, `_index.html.erb` | Filters, saves, and offers six one-click lists | User action | Which bucket a status is in | [card](#-filter-and-report) |
| ⑥ | Backfill | doc script | Fills older KYCs | Once, by Dev | Same readers as ② | [card](#-backfill-script) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant CK as CkycKraService
    participant KD as KycData
    participant IK as InvestorKyc
    participant FT as FormType
    M->>CK: fetch KRA data
    CK->>KD: update(status, response)
    KD->>IK: after_save: sync_registry_fields
    IK->>KD: registry_status, registry_number (kra, ckyc)
    IK->>FT: ensure four fields (create default form type if none)
    IK->>IK: update_columns(json_fields)
    CK-->>M: normal lookup result
```

### Lifecycles

N/A — no new stored status. The four values are derived copies of the lookup's state; the lookup's own statuses are listed under [Worked examples](#worked-examples) and in the spec.

### What users see

| Where | What changes |
|---|---|
| KYC page / form | Four read-only rows |
| KYC list filter | Four more attributes |
| KYC list "CKYC" column and "CKYC: Not registered" link | Gone (CKYC 2.0 only) |
| New KYC menu | CKYC and KRA submenus: Success, Not done, Failed |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KYC list | existing | unchanged | unchanged | unchanged | unchanged | unchanged | four new attributes | unchanged | field help text on each field | unchanged |
| New KYC dropdown (KYC list) | existing menu, two submenus added | `funds/show.html.erb` submenus (`dropdown-submenu dropend`, styled in `scaffolds.scss`) | unchanged | n/a | plain links (no frame change) | none | opens the list with the filter applied | the dropdown itself | item labels | unchanged |
| KYC page / form | existing | unchanged | unchanged | unchanged | unchanged | none | n/a | unchanged | field help text "Copied from CKYC/KRA after each lookup" | unchanged |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Sync from `KycData` after_save / after_destroy | Covers every path that writes a lookup |
| D2 | Recompute from the KYC's current-PAN lookups | No stale values after a PAN change or delete |
| D3 | `update_columns`, not `save` | Verified lock, callbacks and reindex stay out of it |
| D4 | New pass-through readers, `kra_status` left alone | The old one drops unusable records |
| D5 | Fields via the existing helper, extended | One way to make registry fields |
| D6 | Default form type when none | Fields need a home; precedent in `Valuation` |
| D7 | Remove the CKYC 2.0 list filter | Same key `ckyc_status_eq` as the new field |
| D8 | Backfill is a documented script | Standing rule: no prod writes from the app; no rake tasks |
| D9 | Swallow and log sync errors | A lookup must never fail because of a copy |
| D10 | Shortcuts use named scopes, not text conditions | `NOT LIKE` drops blank statuses; "not done" needs them |
| D11 | One definition of the buckets | The scopes, the tests and the docs read the same lists |
| D12 | Menu placement and visibility | Between Send Status and Onboarding Agent; per fund setup; not for investors |

#### D1 — Sync after a lookup is saved
- **Problem:** the status must reflect failed and half-finished lookups; `copy_registry_contacts` only runs on "Select data".
- **Decision:** `KycData` after_save and after_destroy call `investor_kyc.sync_registry_fields`.
- **Why:** every path (`CkycKraService`, `Ckyc::Lookup`, forms, `update_columns` excepted) ends in a `KycData` save; one hook covers all.
- **Not chosen:** calls inside each service method; about 20 sites, easy to miss one.
- **Where:** `KycData`, `InvestorKyc`.
- **Note:** `update_columns` paths in `Ckyc::Lookup` (lines marked `Unavailable`/`Failed`) skip callbacks; they also call the sync explicitly (task in tasks.md).

#### D2 — Recompute, don't copy the saved row
- **Problem:** two lookup rows can exist for a KYC (old PAN, new PAN); the row just saved may not be the current one.
- **Decision:** the sync reads `ckyc_data` and `kra_data` (latest row for the KYC's current PAN) and writes both sources.
- **Why:** one rule for save, delete, PAN change and backfill.
- **Not chosen:** copying from the saved row; wrong after a delete.
- **Where:** `InvestorKyc#sync_registry_fields`.

#### D3 — Write with `update_columns`
- **Problem:** a verified KYC is locked; a full save re-runs every KYC callback and may be refused.
- **Decision:** merge into `json_fields` and `update_columns(json_fields:)`, as `ckyc_identity!` already does for its link.
- **Why:** no validations, no callbacks, no audit noise; the filter reads SQL, so no reindex needed.
- **Not chosen:** `save(validate: false)`; still runs callbacks including the reindex.
- **Where:** `InvestorKyc`.

#### D4 — New readers, not `kra_status`
- **Problem:** `KycData#kra_status` returns nil unless the record is usable, so On Hold / Rejected / Under Process vanish.
- **Decision:** `registry_status` and `registry_number` pass the text through; KRA: `kyc_information.status`, else `status`; CKYC: `status`.
- **Why:** unknown future statuses survive; the page still uses the strict reader.
- **Not chosen:** loosening `kra_status`; other screens depend on it.
- **Where:** `KycData`.

#### D5 — Extend `ensure_registry_custom_field`
- **Problem:** it makes plain TextFields with help text "Copied when its data was selected" and no filter tick.
- **Decision:** add `filter_in_search:` and `read_only:` options and a help text argument; existing fields are left alone.
- **Why:** one helper; the contact fields keep their current behaviour.
- **Not chosen:** a second helper.
- **Where:** `InvestorKyc`.

#### D6 — Default form type
- **Problem:** with no form type the helper returns and the values have no label or filter entry.
- **Decision:** create `entity.form_types.create(name: <KYC class name>)` (tag defaults to Default) when none exists.
- **Why:** precedent in `Valuation`; `setup_form_type` then attaches it on later saves.
- **Not chosen:** skipping such funds; they are the ones with no setup.
- **Where:** `InvestorKyc`.

#### D7 — Remove the CKYC 2.0 list filter
- **Problem:** the scope `ckyc_status_eq` wins over the new field's `ckyc_status_eq` when CKYC 2.0 is on.
- **Decision:** remove the scope, `ckyc_status_label`, the "CKYC: Not registered" link and the CKYC column and its icon, and their steps.
- **Why:** dark today; the new field answers the same question.
- **Not chosen:** renaming the field; the name matches `kra_email` and `ckyc_phone`.
- **Where:** `InvestorKyc`, KYC list view, helper, `ckyc_1_0_steps.rb`.

#### D8 — Backfill is a script in a document
- **Problem:** KYCs looked up earlier have no values.
- **Decision:** `docs/operations/kyc_registry_status_backfill.md` holds a script Dev runs in a Rails console; no rake task.
- **Why:** one-off; app has no production writes of its own accord.
- **Where:** [⑥](#-backfill-script).

#### D9 — Errors are swallowed and logged
- **Problem:** a bug in the copy must not break a lookup.
- **Decision:** the callback rescues `StandardError`, logs with the KYC and lookup ids (no PAN).
- **Why:** the lookup is the user's task.
- **Where:** `KycData`.

#### D10 — Shortcuts use named scopes, not text conditions
- **Problem:** "Not done" must include KYCs never looked up, which have no status. In SQL `kra_status NOT LIKE 'Validated%'` is NULL for those rows, so a text "does not contain" filter would drop them.
- **Decision:** two ransackable scopes on `InvestorKyc`, `ckyc_state` and `kra_state`, each taking `done`, `not_done` or `failed`; any other value returns `none`. They read the same JSON value the field filter reads (`WithCustomField.json_value_node`), so no new column or index.
- **Why:**
  - One SQL condition per group, with `IS NULL` written in for Not done.
  - Precedent: `verified`, `expired`, `due` are scopes and shortcuts in the same menu; saved reports keep `q[kra_state]=done` like any param.
  - The names differ from the fields (`ckyc_status`, `kra_status`), so nothing clashes with [D7](#d7--remove-the-ckyc-20-list-filter).
- **Not chosen:**
  - Ransack text conditions (`kra_status_cont`, `_not_cont`): drops blanks.
  - An OR group of "not contains" and "is blank" in the URL: fragile, and the filter panel cannot show it.
- **Where:** `InvestorKyc` scopes, listed in `ransackable_scopes` (not gated by `Ckyc.v2?`).

#### D11 — One definition of the buckets
- **Problem:** the groups are a business rule that must not drift between the scopes, the tests and the docs.
- **Decision:** constants on `InvestorKyc` hold the lists, and both scopes and the feature steps read them.

| Registry | Done | Failed | Not done |
|---|---|---|---|
| CKYC | `Success` | `Failed`, `Send OTP Failed`, `OTP Failed`, `Face Check Failed`, `Unavailable` | not Done, or blank |
| KRA | starts with `Validated` | `Failed`, `Not Configured`, `Unavailable` | not Done, or blank |

- **Why:** a new status is a one-line change in one place. An unknown status is Not done, a safe default that never claims "done" or "error" it cannot know.
- **KRA Done is a prefix match** (`Validated%`) so "Validated" and "Validated (held by NDML)" both count; "Registered" does not (decision from the proposal).
- **Not chosen:** reading `KycData.kra_success` per row (a per-row Ruby check, not SQL).
- **Where:** `InvestorKyc` constants and scopes.

#### D12 — Menu placement and visibility
- **Problem:** where the shortcuts go and who sees them.
- **Decision:** in `_index.html.erb`, inside the existing `unless cards_offered` block, after the "Send Status" links and before the "Onboarding Agent" links, each submenu a `dropdown-submenu dropend` as on `funds/show.html.erb`. CKYC shows when `entity.permissions.enable_ckyc?`, KRA when `enable_kra?` (the same flags the lookups use). The block is already for the fund's team, not investors.
- **Why:** reuses an existing submenu pattern and the existing permission flags; no new CSS.
- **Not chosen:** six flat links (long menu); a new page.
- **Where:** `_index.html.erb`.

### FAQ

| Question | Answer |
|---|---|
| Why not `after_commit`? | `after_save` is enough and runs inside the lookup's own transaction; a rollback also rolls the copy back. |
| What if a fund un-ticks Show in filter? | The helper leaves existing fields alone, so their choice stays. |

---

## 3. One card per box

### ① Lookup answer

| Owns | Reads / receives | Produces |
|---|---|---|
| `KycData.status`, `.response` | The registries' answers | Nothing new; two callbacks added |

- Statuses written today (all of them go through `KycData`):
  - CKYC: blank, Multiple Found, OTP Sent, Success, Not Found, Send OTP Failed, Failed, Unavailable, OTP Failed, Consent Needed, Consent Form Sent, Face Check Failed.
  - KRA: blank, Success, Failed, Not Configured, Unavailable.
- Paths that skip callbacks (`update_columns`) in `Ckyc::Lookup` call the sync themselves.

**Worked examples:** H1–H4, E3, E4, E13, X1.

| Question | Answer |
|---|---|
| Does `reset_fetched_data` trigger the sync? | Yes: it runs before_save, the same save then fires after_save. |

### ② Status reader

| Owns | Reads / receives | Produces |
|---|---|---|
| `registry_status`, `registry_number` | the row's `status` and `response` | `[text, number]` or blanks |

```mermaid
flowchart TD
    S{"source?"} -- "kra" --> K{"response has<br/>kyc_information.status?"}
    K -- "yes" --> K1["that text"]
    K -- "no" --> K2["row status (Failed, Not Configured, Unavailable)"]
    S -- "ckyc" --> C["row status"]
    N{"number"} -- "kra" --> N1["response.other_details.APP_NO"]
    N -- "ckyc" --> N2["downloaded record's ckyc_no"]
```

- KRA Number: `other_details.APP_NO`. `APP_REGNO` holds the same value; `APP_NO` is used.
- CKYC Number: the downloaded record's `ckyc_no` only; search results carry masked numbers and are not used.
- Blank row status and no response give blank.
- A KRA lookup that returned a registry answer but whose row says Failed (Registered, not validated) shows the registry text.

**Worked examples:** H1–H4, E1, E2, E10, E12.

| Question | Answer |
|---|---|
| Why not map "Failed" with no response to "Not found"? | The data cannot tell no record from an error; mapping would invent a meaning. |

### ③ Sync into the KYC

| Owns | Reads / receives | Produces |
|---|---|---|
| `InvestorKyc#sync_registry_fields` | `ckyc_data`, `kra_data` (current PAN) | four `json_fields` values |

```mermaid
flowchart TD
    T["trigger: KycData save or delete,<br/>KYC PAN change"] --> R["read ckyc_data, kra_data"]
    R --> E["ensure four fields on the form type"]
    E --> W["merge values into json_fields"]
    W --> U["update_columns(json_fields)"]
    T -. "any error" .-> L["log, carry on"]
```

- Blank source → its two values are written blank (key kept, value nil), so "is blank" filters work.
- Skips when the KYC is a new record or has no id.
- A KYC PAN change calls it from an `after_save` on `InvestorKyc` when `saved_change_to_PAN?`.
- A KYC with no form type and no entity form type gets the default one first ([D6](#d6--default-form-type)).

**Worked examples:** H1–H4, E3–E6, E13, X2.

| Question | Answer |
|---|---|
| Is `update_columns` bypassing audits a problem? | The values are derived copies; the lookup row holds the history. |
| Chewy index? | Not updated; the KYC index is not used by the list filter (SQL). |

### ④ Registry fields

| Owns | Reads / receives | Produces |
|---|---|---|
| `ensure_registry_custom_field`, `FormType` default | form type for the KYC class | four `FormCustomField` rows |

| Name | Label | Type | Read-only | Show in filter |
|---|---|---|---|---|
| `ckyc_status` | CKYC Status | TextField | yes | yes |
| `kra_status` | KRA Status | TextField | yes | yes |
| `ckyc_number` | CKYC Number | TextField | yes | yes |
| `kra_app_no` | KRA Number | TextField | yes | yes |

- Existing field with the same name is left as is (same `exists?(name:)` rule as today).
- Help text: "Copied from CKYC/KRA after each lookup".
- Form types: the KYC's own, else the entity's last of that name, else created.

**Worked examples:** H8, E7, E14.

| Question | Answer |
|---|---|
| Two form types (default and a tagged one)? | The helper adds to the KYC's own; the filter unions fields across the fund's form types by name. |

### ⑤ Filter and report

| Owns | Reads / receives | Produces |
|---|---|---|
| scopes `ckyc_state`, `kra_state`; New KYC submenus | ticked fields, `json_fields` values | filter conditions, shortcut lists, favorites |

```mermaid
flowchart LR
    M["New KYC menu<br/>CKYC / KRA submenu"] -- "q[kra_state]=<br/>done | not_done | failed" --> L["KYC list"]
    L --> S["scope: one SQL<br/>condition on the<br/>JSON value"]
    S --> R["rows, heart saves<br/>the same params"]
```

- Scope conditions (value `v` = the field's JSON text):
  - done: CKYC `v = 'Success'`; KRA `v LIKE 'Validated%'`.
  - failed: `v IN (failed list)`.
  - not_done: `v IS NULL OR NOT (done condition)`.
  - anything else: `none`.
- Menu items: six links built with the same helper the Send Status links use, so the URL shape matches (`investor_kycs_path(filter: true, q: { kra_state: "done" })`).

- `WithCustomFieldFilter` registers a text ransacker per ticked field for the user's fund; the scopes read the same JSON key and need no registration.
- Predicates "contains", "equals" and "is blank" work on text.
- The `ckyc_status_eq` scope and the CKYC 2.0 column/link are removed here ([D7](#d7--remove-the-ckyc-20-list-filter)).

**Worked examples:** H5–H7, H10–H14, E8, E9, E16–E20, X3–X5.

| Question | Answer |
|---|---|
| "Is blank" on a missing key? | The ransacker returns SQL NULL for a missing key, so it matches. |
| Why do the scopes work when a fund un-ticks Show in filter? | They read the JSON value directly and do not depend on the tick. |
| Does a scope run on a fund with no form type or no values? | Yes: every value is blank, so Not done lists all KYCs, Done and Failed list none. |

### ⑥ Backfill script

| Owns | Reads / receives | Produces |
|---|---|---|
| doc `docs/operations/kyc_registry_status_backfill.md` | stored `KycData` | the four values on older KYCs |

- Loops KYCs that have `kyc_datas`, calls `sync_registry_fields` (so it uses the same readers).
- Reads first in a dry run (counts per fund), writes only with a flag.
- Safe to run twice; no values change the second time.
- Run by Dev on production; the app and this change never write there.

**Worked examples:** H9, E15.

| Question | Answer |
|---|---|
| Why not a rake task? | A standing rule: one-off data fixes are handed over as a document. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Models {
        class KycData {
            +registry_status() String
            +registry_number() String
            after_save sync
            after_destroy sync
        }
        class InvestorKyc {
            +sync_registry_fields()
            +ensure_registry_custom_field(name, label, registry, filter, read_only)
            -default_kyc_form_type()
            +ckyc_state(group)
            +kra_state(group)
            REGISTRY_STATE_GROUPS
        }
    }
    KycData --> InvestorKyc : sync_registry_fields
```

### Data model and schema changes

N/A — no tables or columns change. Values live in `investor_kycs.json_fields`; fields in `form_custom_fields`; a `form_types` row may be created for funds with none.

Changes to existing models:
- `KycData`: two readers, two callbacks.
- `InvestorKyc`: sync method, extended helper, after_save on PAN change; the CKYC 2.0 scope, `ckyc_status_label` and the `ransackable_scopes` entry are removed.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `status`, `response` | ② reads only |
| ② → ③ | `[status_text, number]` per source | blanks, never raise |
| ③ → ④ | field name, label, registry, flags | ④ never overwrites existing |
| ④ → ⑤ | `FormCustomField` with `filter_in_search` | ⑤ reads only |
| ③ → ⑤ | `json_fields` keys `ckyc_status`, `kra_status` | scopes read, never write |
| ⑥ → ③ | `kyc.sync_registry_fields` | script calls ③ |

### Notifications

None — the change sends no email, in-app alert or WhatsApp message to investors or internal users. Writing the values does not notify anyone.

### Cross-cutting concerns

**Transactions and queries:** the sync runs inside the lookup's save transaction (`after_save`); it reads at most two `kyc_datas` rows and one form type per call.

**Exception handling and monitoring:** N/A — not tied to `Noticed`; errors are logged (D9).

**Performance**

| Page / frame / job | Rows | Queries budget, independent of rows | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Lookup save (sync) | 1 KYC | ≤ 8 extra (2 lookups, form type, field existence ×4 grouped to 1, update) | `UnitOfWorkCache` form type | none in a loop |
| KYC list with filter | any | 0 extra (SQL JSON condition on existing query) | n/a | n/a |
| KYC list via a shortcut | any | 0 extra (one SQL condition on the existing query) | n/a | none |
| New KYC menu | n/a | 0 extra (permission flags already loaded) | n/a | none |
| KYC list, CKYC column removed | any | fewer (no `ckyc_identity` preload needed) | removes preload | removes per-row label |
| Backfill script | N KYCs | ≈ 8 per KYC, in batches | `find_each` | none |

- Budget scenario: a Cucumber "runs at most N queries" for the sync with many lookup rows on the KYC.

### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| Pack boundaries | All code inside `app/packs/core/investor_kycs` | same pack | ①–④ |
| Thin controllers, skinny models | No controller change; small model methods | `copy_registry_contacts` | ③ |
| Single responsibility | reader / sync / field creation are separate | `ckyc_identity!` | ②③④ |
| Reuse before you add | `ensure_registry_custom_field`, `WithCustomFieldFilter`, favorites, `UnitOfWorkCache` | all existing | ④⑤ |
| Configuration as data | fields are `FormCustomField` rows a fund can edit | registry contact fields | ④ |
| State machines | not needed — no new status | — | — |
| Append-only audit | not needed — derived copies | lookup rows keep history | — |
| Background work | not needed — runs in the lookup's own save | — | — |
| Notifications | none | — | — |
| UI | no new screens; removes the CKYC 2.0 column | — | ⑤ |
| Queries and data | SQL JSON text condition, no N+1 | `json_value_node` | ⑤ |
| AI | not used | — | — |
| Rollout | all funds at once, script for older data | — | ⑥ |
| YAGNI / DRY | no mapping, no new table, one helper | — | all |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new action; the list and page keep their policies; the menu block is the existing team-only block | existing | X3, E19 |
| 2 | Tenant isolation | Values are on the fund's own KYC; filter registration is per `entity_id`; scopes run on the policy-scoped list | `WithCustomFieldFilter`, scopes | X4, X5 |
| 3 | Mass assignment | The four names are not added to permitted params; read-only fields are ignored | KYC policy | X3 |
| 4 | No code from data | No `eval`, `send` or `constantize` on registry text | ② | N/A by design |
| 5 | Injection | Registry text goes into JSON via ActiveRecord; filter uses the existing allowlisted ransackers; scopes take only `done`, `not_done`, `failed` (anything else is `none`) and use bound values, no interpolation | ⑤ | E8, E20 |
| 6 | Background jobs | N/A — no job | — | — |
| 7 | Files and documents | N/A — no files | — | — |
| 8 | AI / LLM | N/A | — | — |
| 9 | Webhooks, tokens, links | N/A | — | — |
| 10 | Rate limiting and cost | N/A — no endpoint | — | — |
| 11 | Audit and logging | Log lines carry ids only, never PAN or response; lookup rows keep history | ③ | X2 |
| 12 | Verification | Brakeman on the changed models; a `features/security` scenario for X3/X4 | — | X3, X4 |
| 13 | Stored paths and merge fields | N/A | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint | No control to hide; fields are read-only by field setting and by params | ④ | X3 |
| 17 | Impersonation | N/A | — | — |
| 18 | Second person on money | N/A | — | — |
| 19 | Verification flags | `verified` is not touched by the sync | ③ | E6 |
| 20 | Security events | N/A — not a privileged action | — | — |
| 21 | PII and secrets | The KRA number and CKYC number are identifiers: check `DevPiiScrubber`/`filter_parameters` for `ckyc_number`-style keys; the list below is a task | tasks.md | task |
| 22 | Emails that carry access | N/A | — | — |
| 23 | Front end | Values render as escaped text | ④ | existing |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**Shared setup**

| Name | What |
|---|---|
| Meera | Fund admin of Fund A (CKYC and KRA set up) |
| Asha Rao | Individual KYC, PAN ABCDE1234F |
| Kumar Traders | Non-individual KYC, PAN AAACK1234F |
| Other fund | Fund B, its own KYCs |

**Happy path**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | KRA validated | KRA record Validated (held by NDML), APP_NO 1234567890 | lookup saved | KRA Status "Validated (held by NDML)", Number 1234567890 | Validated record; KRA lookup updates the KYC | `registry_status_filters.feature` |
| H2 | KRA registered, not validated | Row Failed, registry "Registered (held by NDML)" | saved | KRA Status "Registered (held by NDML)" | Registered but not validated record | same |
| H3 | CKYC downloaded | OTP entered, record has ckyc_no | saved | "Success" and the number | Record downloaded | same |
| H4 | CKYC not found | search finds nothing | saved | "Not Found", number blank | No record at CKYC | same |
| H5 | Filter contains | Two KYCs: Validated, Validated (held by NDML), one Registered | filter contains Validated | two listed | Filter by contains | same |
| H6 | Filter blank | One KYC never looked up | CKYC Status is blank | it is listed | Not looked up | same |
| H7 | Saved report | filter on KRA Status | heart, reopen | same results | Saved filter | same |
| H8 | No form type | fund has none | lookup saved | form type and four fields created; values shown | Individual KYC, no form type; Company KYC, no form type; Fields appear after the first lookup | same |
| H9 | Backfill | KYC with stored lookups, no fields | script runs | values filled; second run changes nothing | Filling earlier KYCs; Running twice | same |
| H10 | KRA done shortcut | KYCs: Validated, Validated (held by NDML), Registered (held by NDML), blank | New KYC › KRA › Done | first two listed | KRA done | same |
| H11 | KRA not done shortcut | same plus one "Failed" | KRA › Not done | Registered, blank and Failed listed; the two Validated are not | Not done includes never looked up | same |
| H12 | KRA failed shortcut | KYCs: Failed, Not Configured, Unavailable, Registered | KRA › Failed | first three listed | KRA failed or error | same |
| H13 | CKYC groups | KYCs: Success, Not Found, OTP Sent, Send OTP Failed, blank | each CKYC shortcut | Done: Success; Failed: Send OTP Failed; Not done: the other four | CKYC groups | same |
| H14 | Saved shortcut | KRA › Not done opened | heart, reopen | same list | Saved shortcut | same |

**Edge cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | New status | registry "Suspended (held by CAMS)" | saved | stored and filterable | A status never seen before | same |
| E2 | No registry status | KRA Failed/Not Configured/Unavailable, no response | saved | status is the lookup's, number blank | No record or an error | same |
| E3 | OTP then success | CKYC "OTP Sent" | download completes | "Success" | A later lookup replaces the values; Waiting for the OTP | same |
| E4 | Reset | lookup answered | PAN or date corrected | that source blank | Lookup reset by a corrected PAN or date | same |
| E5 | KYC PAN changed | lookups exist for old PAN | KYC's PAN changed | four blank | KYC's PAN changed | same |
| E6 | Verified KYC | verified KYC | lookup saved | values set; still verified | A verified KYC is still updated | same |
| E7 | Existing field | field `kra_status` already on form type | lookup saved | no duplicate, field untouched | A field that already exists is left alone; Existing form type is kept | same |
| E8 | Equals vs contains | status "Validated (held by NDML)" | equals "Validated" | not listed | Equals matches the whole text | same |
| E9 | CKYC 2.0 on | `CKYC_VERSION=2` | filter `ckyc_status_eq` Success | filters by the field | CKYC 2.0 switched on | same |
| E10 | No app number | record without APP_NO | saved | number blank | Validated record (no number case) | same |
| E11 | Earlier provider row | status Validated, code 007, no cvl code | saved | "Validated", number blank | Record from the earlier KRA provider | same |
| E12 | Lookup deleted | lookup exists | deleted | that source blank | Lookup deleted | same |
| E13 | Company KYC | Kumar Traders | lookup saved | fields on Non-Individual form type | Company KYC, no form type | same |
| E14 | Two form types | default and tagged | lookup saved | added to the KYC's own; filter shows each name once | Existing form type is kept | same |
| E15 | Script on KYC with no lookups | none | script runs | skipped | Filling earlier KYCs | same |
| E16 | Registered is not done | KRA "Registered (held by NDML)" | KRA › Done and KRA › Not done | absent from Done, present in Not done | KRA registered is not done | same |
| E17 | Unknown status | KRA "Suspended (held by CAMS)" | all three KRA shortcuts | only Not done lists it | A status never seen before (shortcuts) | same |
| E18 | Menu follows setup | fund with CKYC off, KRA on | open the list | KRA submenu present, CKYC absent | Menu follows the fund's setup | same |
| E19 | Investor | an investor opens the list | open New KYC | no CKYC or KRA submenu | Investors do not see the shortcuts | same |
| E20 | Unknown group | URL with `q[kra_state]=banana` | open | empty list | Unknown shortcut value | same |

**Error cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Registry unavailable | service down | lookup saved | "Unavailable" | No record or an error | same |
| X2 | Sync raises | forced error | lookup saved | lookup saved, error logged | Update fails | same |
| X3 | Edit by hand | user posts `kra_status` | form saved | stored value unchanged | Fields cannot be edited by hand | `features/security/registry_status_filters_isolation.feature` |
| X4 | Other fund | Fund B user filters | filter on KRA Status | only Fund B's KYCs | Other funds are not shown | same |
| X5 | Other fund, shortcut | Fund A and Fund B KYCs, all blank | Fund B user opens KRA › Not done | only Fund B's | Other funds are not shown in shortcuts | same |

### Testing

- Cucumber only. Shared setup reuses `kra_lookup_steps.rb`, `ckyc_1_0_steps.rb` and the favorites steps; new steps go in `features/step_definitions/kyc/registry_status_filters_steps.rb`.
- Every scenario carries a comment naming its H/E/X ID and the spec scenario; code comments name the IDs they implement.

### Risks and open questions

- **Risk:** `update_columns` leaves the Elasticsearch KYC document stale for these fields → none of the four are indexed or searched there; the list filter uses SQL.
- **Risk:** a callback on `KycData` raises → rescued and logged (D9).
- **Risk:** bulk lookups (an import creating many `KycData`) now run the sync per row → budget above; the sync touches one KYC.
- **Risk:** a fund hand-edits the field to editable → helper never re-applies read-only on existing fields.
- **Resolved:** CKYC "Not registered" shortcut is not re-pointed in this change.
- **Open:** none.

### Changed during the build

| What the plan said | What was built | Why |
|---|---|---|
| Keep hand edits out through the KYC form's permitted params (X3) | A `before_save` on `InvestorKyc` puts the four keys back to their stored values | The form permits any custom field key (`properties: {}`), so params cannot name the four; the lookup's own write uses `update_columns` and skips the guard |
| `WithCustomFieldFilter` needs no change (H5) | It now reads the form types named `IndividualKyc` and `NonIndividualKyc` for a KYC (`custom_field_form_type_names`) | It only loaded form types named exactly `InvestorKyc`, so a KYC field ticked Show in filter never reached the filter. Side effect: KYC fields also appear where `InvestorKyc` is a filterable association of another list (for example capital commitments) |
| One method creates fields | `ensure_registry_status_fields` (new) sits beside `ensure_registry_custom_field`; both share `create_registry_custom_field` | The status fields are created once a value exists, and with Show in filter and read-only on |
| Default form type named after the KYC's class | Named by `type_from_kyc_type` (IndividualKyc / NonIndividualKyc), shared lookup `kyc_form_type_lookup` | The class name of an `InvestorKyc` row is not the form type's name |
| Sync always writes | Skipped when the values already match; fields are created only when a value exists | Keeps the lookup's cost flat and a second backfill run a no-op |
| Query budget 8 | 8 at steady state; the first field creation of a fund costs more | One-off |
| The step "I open the KYC list filtered to" stays | Removed with the `ckyc_status_eq` filter; the "KYC list" scenario in `ckyc_2_0_dark.feature` only checks the link is gone | `ckyc_status_eq` now names the CKYC Status field, so the old "not registered" expectation no longer holds |
| Scrubber and log filters unchanged | `ckyc_number` and `kra_app_no` added to `DevPiiScrubber::JSON_FIELD_KEY` and to `filter_parameters`; scenario P1-3 in `dev_pii_scrub.feature` | The registry numbers now live in `json_fields` and in KYC form params |
| Backfill script tested separately | The scenarios H9 and E15 run the ruby block of the backfill document itself | The document and the test cannot drift |
| Shortcuts are named scopes (D10) | Shortcuts are ransacker attributes `ckyc_state` / `kra_state` with the value done / failed / other (a SQL CASE, so a blank status is `other`). The links are `equals done`, `equals failed` and `does not equal done` (`q[c][..]` conditions, as the Send Status links) | A scope is not a condition, so the filter panel stayed empty, did not count it as an applied filter, and a search from the panel dropped it. As a condition the panel shows an editable row and a saved report reopens with it. Blank statuses are still handled in the database (the CASE is never NULL). Scenario H15; D10, the LLD and the diagrams above still say "scopes" |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| backfill-dry-run | `production_in`, `production_us` | Run the dry-run part of `docs/operations/kyc_registry_status_backfill.md` and read the counts | See how many KYCs will be filled | Counts look right |
| backfill-run | `production_in`, `production_us` | Run the same script with `EXECUTE=1` | Fill older KYCs | A KYC looked up earlier shows its values |
| spot-check | `production_in`, `production_us` | Open the KYC filter, KRA Status contains Validated; then New KYC › KRA › Success | Confirm filter and shortcut work | A known KYC is listed by both |

### FAQ

| Question | Answer |
|---|---|
| Does the app write to production by itself? | Only through normal lookups, as today. The backfill is run by Dev. |
| Why 8 queries? | Two lookup reads, the form type (cached), the field check (one grouped read), the update, and a margin. |
