# Switching a KYC's type keeps the old type's form type — Report

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion document:** [Tasks](tasks.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Every claim in Root Cause carries a `file.rb:LINE` you have opened.
> Those line numbers are **as of `8b83bd7642`** — the fix deletes the lines they point
> at, so read them with `git show 8b83bd7642:<path>`.

---

## Summary

- Changing **KYC Type** (Individual ↔ Non Individual) on a KYC form changes the KYC's `kyc_type` and `type`, but the KYC keeps the **old type's form type**. So it shows, validates and saves the wrong custom fields. On the New page the switch is ignored outright.
- Cause: `InvestorKycsController#edit` never touches `form_type_id`, and `setup_custom_fields` only fills a *blank* one. `#new` reads the type from `investor_kyc[kyc_type]`, but the dropdown sends a top-level `kyc_type`. `#new` also keeps the forced `investor_kyc[form_type_id]` of the old type.

---

## The Feature — how it is meant to work

### The idea

- One table, `investor_kycs`, holds every KYC. Single-table inheritance splits it into `IndividualKyc` and `NonIndividualKyc`.
- Each firm (entity) designs its own extra questions per KYC type as a **form type**: a named, tagged set of custom fields.
- A KYC points at exactly one form type (`form_type_id`). That form type decides which custom fields the form renders, which are required, and what goes into `json_fields`.
- A firm may have several form types for the same type, e.g. `IndividualKyc - Default` and `IndividualKyc - SEBI`. The "New KYC" menu then offers one link per form type.
- The KYC Type dropdown reloads the page with the new type, so the page can re-render with that type's fields. JS can't swap one form type's fields for another's.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| `kyc_type` | The enum the user picks | `individual` / `non_individual` | `investor_kycs.kyc_type` |
| `type` (STI) | Subclass name derived from `kyc_type` | `NonIndividualKyc` | `investor_kycs.type` |
| Form type | A firm's custom-field layout for one model | `NonIndividualKyc - Default` | `form_types` (`name`, `tag`, `entity_id`) |
| Form type `name` | The model class it is for | `IndividualKyc` | `form_types.name` |
| Legacy generic form type | An old layout named `InvestorKyc`, shared by both types | `InvestorKyc - Default` | `form_types.name = "InvestorKyc"` |
| Custom field | One question of a form type | `GST Number` | `form_custom_fields` |

- `type` is always recomputed from `kyc_type` in `before_save :set_investor_name` (`investor_kyc.rb:383-386`). `kyc_type` is the source of truth.
- `IndividualKyc`, `NonIndividualKyc` and `InvestorKyc` are in `FormType::MULTIPLE_FORM_TYPES_ALLOWED` (`form_type.rb:5`). A firm can have many of each, told apart by `tag`.
- A KYC's form type `name` should equal its `type`. The only exception is a legacy `InvestorKyc` form type, which fits either.

### How it fits together

```mermaid
sequenceDiagram
    actor U as Fund user
    participant JS as investor_kycs_controller.js
    participant C as InvestorKycsController
    participant K as InvestorKyc
    participant F as FormType

    U->>C: New KYC › "Non Individual (Default)"
    C->>F: form type of NonIndividualKyc
    C-->>U: form with that form type's fields
    U->>JS: KYC Type → Individual
    JS->>C: reload with ?kyc_type=Individual
    C->>K: kyc_type, type = IndividualKyc
    C->>F: form type of IndividualKyc
    C-->>U: form with Individual fields
```

| Part | Responsibility | Talks to |
|---|---|---|
| `investor_kycs_controller.js#kyc_type_changed` | Reloads the page with `?kyc_type=` | the controller |
| `InvestorKycsController#new` / `#edit` | Build the KYC, pick its form type | `InvestorKyc`, `FormType` |
| `WithSetupCustomFields#setup_custom_fields` | Fill in a **missing** form type (shared by ~84 call sites) | `FormType` |
| `_custom_form_fields.html.erb` | Renders the fields + hidden `form_type_id` | the `create`/`update` submit |

### What it rests on

- The KYC's form type matches its current `type`.
- The page that renders the form already holds the right form type, because `create`/`update` just persist the submitted hidden `form_type_id` (`_custom_form_fields.html.erb:11`).

---

## Symptom

| | |
|---|---|
| **What the user sees** | After switching Individual → Non Individual, the form still shows the Individual custom fields (and vice versa). On New, the dropdown snaps back to the old type. |
| **Reproduce (Edit)** | 1. Open an Individual KYC's Edit page. 2. Set KYC Type = Non Individual. 3. The page reloads as Non Individual with Individual fields. |
| **Reproduce (New)** | 1. KYCs › New › Individual. 2. Set KYC Type = Non Individual. 3. The page reloads still Individual. |
| **Who is affected** | Fund users and investors filling a KYC, in firms with type-specific KYC form types |
| **How often** | Every time. Not intermittent. |
| **Since when** | Unknown; the code paths are long-standing |

- Live data (read-only probe): 2 `NonIndividualKyc` rows carry an `IndividualKyc` form type.
- An unknown value (`?kyc_type=Foo`) raises `ArgumentError: 'Foo' is not a valid kyc_type`, i.e. a 500.

---

## Root Cause

- **Edit never changes the form type.** `investor_kycs_controller.rb:224-232` sets `kyc_type`, `type` and `becomes`, then saves. `form_type_id` is untouched.
- **`setup_custom_fields` skips a set form type.** Its whole body sits under `if model.form_type_id.blank?` (`with_setup_custom_fields.rb:10`). The inner `new_record? || form_type.nil?` (`:19`) can't override that on a persisted KYC.
- **The model fallback skips it too.** `setup_form_type` uses `||=` and the *class* name (`with_custom_field.rb:174`).
- **New reads the wrong param.** The JS sets a top-level `kyc_type` (`investor_kycs_controller.js:78`). `#new` reads only `investor_kyc_params[:kyc_type]` (`investor_kycs_controller.rb:129`), and the original link still carries `investor_kyc[kyc_type]=Individual`.
- **New forces the old form type.** `investor_kyc[form_type_id]` from the menu link (`_index.html.erb:54`) is mass-assigned into `IndividualKyc.new(investor_kyc_params)` (`investor_kycs_controller.rb:132`). That sets `form_type_id`, so `setup_custom_fields` skips. The entity-scoped lookup at `:145` never takes effect, and the id is never checked against the type or the firm.
- **Unknown type → 500.** Assigning an unknown `kyc_type` raises (verified in `rails runner`). Neither action guards it.

**Why it was hard to see:**

- Nothing errors. The record saves, `type` and `kyc_type` agree with each other, and only the form type is stale.
- `setup_custom_fields(@investor_kyc, type: @investor_kyc.type)` *reads* as if it re-picks by type. The `type:` argument is silently ignored once any form type is set.

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| `setup_custom_fields`, ~84 callers (Offer, Interest, SecondarySale, …) | **No**, the concern isn't edited | — |
| `InvestorKycsController#new` | Yes | H2, E2, X1 |
| `InvestorKycsController#edit` (fund user and investor via `signed_id`) | Yes, only when `?kyc_type=` changes the type | H1, E1, E3, X1 |
| `#create` / `#update` | No; they persist the hidden `form_type_id` the page rendered | R1 |
| `ImportInvestorKyc#save_kyc` | No; it already picks the form type per row's type (`import_investor_kyc.rb:70`) | R2 |
| Doc-first wizard (`_doc_first_upload.html.erb:53`) | No | — |
| `InvestorKyc#check_required_file_type_custom_fields` | No; reads `form_type` first, which is now right | — |

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor U as User
    participant JS as kyc_type_changed
    participant C as InvestorKycsController
    participant S as setup_custom_fields
    participant K as InvestorKyc

    U->>JS: KYC Type → Non Individual
    JS->>C: GET edit?kyc_type=Non Individual
    C->>K: kyc_type, type = NonIndividualKyc, save
    C->>S: setup_custom_fields(kyc, type: NonIndividualKyc)
    rect rgb(253,236,234)
        S-->>C: skipped, form_type_id present
        C-->>U: Non Individual KYC, Individual fields
    end
```

```mermaid
sequenceDiagram
    actor U as User
    participant JS as kyc_type_changed
    participant C as InvestorKycsController

    U->>JS: KYC Type → Non Individual
    JS->>C: GET new?investor_kyc[kyc_type]=Individual&<br/>investor_kyc[form_type_id]=ind&kyc_type=Non Individual
    rect rgb(253,236,234)
        C->>C: reads investor_kyc[kyc_type] only
        C-->>U: still Individual, Individual form type
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor U as User
    participant JS as kyc_type_changed
    participant C as InvestorKycsController
    participant S as setup_custom_fields
    participant K as InvestorKyc

    U->>JS: KYC Type → Non Individual
    JS->>C: GET edit?kyc_type=Non Individual
    rect rgb(232,245,233)
        C->>K: kyc_type, type, form type of NonIndividualKyc, save
        C->>S: setup_custom_fields(kyc, type: NonIndividualKyc)
        S-->>C: nothing to fill
        C-->>U: Non Individual KYC, Non Individual fields
    end
```

```mermaid
sequenceDiagram
    actor U as User
    participant JS as kyc_type_changed
    participant C as InvestorKycsController

    U->>JS: KYC Type → Non Individual
    JS->>C: GET new?investor_kyc[kyc_type]=Individual&<br/>investor_kyc[form_type_id]=ind&kyc_type=Non Individual
    rect rgb(232,245,233)
        C->>C: top-level kyc_type wins
        C->>C: form_type_id=ind ≠ NonIndividualKyc, use firm's last
        C-->>U: Non Individual, Non Individual fields
    end
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | Type switch keeps `form_type_id` | Switch re-picks the form type for the new type | `InvestorKycsController#edit` |
| 2 | Reads only `investor_kyc[kyc_type]` | Top-level `kyc_type` wins, then `investor_kyc[kyc_type]`, then Individual | `InvestorKycsController#new` |
| 3 | Forced `form_type_id` mass-assigned whatever its type or firm | Not mass-assigned; used only if it is the KYC firm's form type of this type, else the firm's last one of this type | `InvestorKycsController#new` |
| 4 | Unknown `kyc_type` → 500 | Ignored (Edit keeps the current type; New uses Individual) | `#new`, `#edit` |
| 5 | — | One private helper `kyc_form_type_for(kyc, requested_id = nil)` used by 1 and 3 | `InvestorKycsController` |

- Rule for 1: re-pick only when the current form type's `name` is type-specific and differs from the new `type`. A legacy `InvestorKyc` form type fits both types, so it stays.
- If the firm has no form type for the new type, the KYC gets none. Showing the other type's fields would be wrong.
- `setup_custom_fields` is **not** edited; it is shared by ~84 callers.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Edit: switch to Non Individual | Individual KYC on `IndividualKyc - Default`; firm has `NonIndividualKyc - Default` | open Edit with `kyc_type=Non Individual` | KYC is `NonIndividualKyc` on `NonIndividualKyc - Default`; page shows "GST Number", not "Passport Number" | `features/core/investor_kyc_type_switch.feature` |
| H2 | New: switch to Non Individual | firm has one form type of each | open New from the Individual link, then with `kyc_type=Non Individual` | KYC Type shows Non Individual; page shows "GST Number", not "Passport Number" | same |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Legacy generic form type kept | Individual KYC on `InvestorKyc - Default` | open Edit with `kyc_type=Non Individual` | KYC is `NonIndividualKyc`, still on `InvestorKyc - Default` | same |
| E2 | New: requested form type of the new type kept | firm has `NonIndividualKyc` tagged `Default, Feeder` | open New with `kyc_type=Non Individual` and `form_type_id` of `Feeder` | form type is `NonIndividualKyc - Feeder` | same |
| E3 | No form type for the new type | Individual KYC on `IndividualKyc - Default`; firm has no `NonIndividualKyc` | open Edit with `kyc_type=Non Individual` | KYC is `NonIndividualKyc` with no form type; "Passport Number" not shown | same |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | Unknown type | Individual KYC | open Edit with `kyc_type=Foo` | page renders; KYC stays `IndividualKyc` on its form type | same |
| X2 | Other firm's form type id | another firm's `NonIndividualKyc` form type | open New with `kyc_type=Non Individual` and that id | form type is my firm's `NonIndividualKyc - Default` | same |

**Fails against current code:** H1, H2, E2, E3, X1 (500), X2 (`investor_kyc[form_type_id]` is mass-assigned at `investor_kycs_controller.rb:132`, so the other firm's form type and its field labels are used).

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 2 | Tenant isolation | Form types are looked up only through the KYC's `entity.form_types`; a foreign `form_type_id` is never assigned | X2 |
| 4 | No code from data | `constantize` runs only on `type_from_kyc_type` of an allowlisted `kyc_type` (`InvestorKyc.kyc_types`) | X1 |

- Same mistake elsewhere: no `WithCustomField` model validates that `form_type` belongs to its entity (a grep for a same-entity check on `form_type` finds none). `form_type_id` is also permitted on KYC `create`/`update` (`investor_kyc_policy.rb:110`), so a crafted submit can still attach another firm's form type there. **Out of scope** for this fix; it should get its own change (a model-level same-entity validation in `WithCustomField`).

---

## Risks and Rollout

- Re-picking the form type drops the old type's fields from the page → the stored `json_fields` values stay in the row, so nothing is lost and switching back shows them again.
- Firms with several form types of the new type get the **last** one on Edit → same rule `setup_custom_fields` already uses; New honours the chosen link when its type matches.
- The 2 already-mismatched rows are not fixed by the deploy → they correct themselves the next time someone switches their type; no backfill (a data correction would be a separate, reviewed change).

| | |
|---|---|
| **Safe to deploy alone?** | Yes |
| **Data backfill needed?** | No |
| **Both regions together?** | No, independent |
| **Rollback** | Revert the commit; nothing new is persisted |

### Post-deploy steps

None — code-only fix, no flags, migrations or data changes.

---

## Spec Impact

**None.** The KYC form is already meant to show the custom fields of the selected KYC type; the controller did not match that. `skip_specs: true` is set in `.openspec.yaml`.
