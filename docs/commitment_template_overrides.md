# Commitment template overrides ("override wins")

How a single folio (capital commitment) — or a single investing entity (investor KYC) — gets its own
version of a fund template: statements (SOA / Investor Statement), commitment agreements, call notices,
distribution notices and investing-entity statements. Also covers the paths that did not honour it until
this fix.

- **Rule code:** `CapitalCommitment#templates` — `app/packs/funds/capital_commitments/models/concerns/commitment_documents.rb`
- **Bulk twin (same answer, fewer queries):** `CommitmentTemplateResolver` — `app/packs/funds/capital_commitments/services/commitment_template_resolver.rb`
- **Tests:** `features/funds/commitments/commitment_template_override.feature` (CO-*, end to end through the screens — except
  CO-H5 / CO-X2, which drive the notice jobs directly because no screen sends a picked notice template),
  `features/funds/commitments/commitment_template_resolver.feature` (TR-*, rule + bulk/single parity)

---

## 1. Key concepts

| Term | Meaning |
|---|---|
| **Fund template** | A `Document` with `template: true`, owned by the fund, tagged with what it generates (`owner_tag`): `Commitment Template`, `SOA Template`, `Investor Statement Template`, `Call Template`, `Distribution Template`. |
| **Commitment (folio) template** | A `Document` with `template: true` uploaded on one capital commitment's Documents tab. |
| **Override** | A commitment template whose **name is exactly** a fund template's name. For that commitment only, it replaces the fund template. The override needs **no tag** — matching is by name only. It must be marked as a template. |
| **KYC-level override** | The same idea one level up: a template on the **investor KYC** whose name is exactly the picked template's name. Used by investing-entity statements and KYC document generation (`KycDocGenJob`). |
| **Stands in for** | `Document#stands_in_for` (in memory, no column): the picked template a KYC override replaced. The override is generated as that template would be — an untagged override of a statement template is still filed as a statement. |
| **Override wins** | Whenever a run would render fund template *X* for a commitment that has its own *X*, it renders the commitment's *X* instead. Every other commitment still gets the fund's *X*. |
| **Picked template** | A run started for one specific template (a menu item "Generate *X*", or a template dropdown). The job receives that template's **id**. |
| **Narrowing** | Cutting the fund's templates down to the picked one (by `id:`) or to one name (`name:`) before overrides are applied. |
| **Generated document** | The output `Document` (owner_tag `Generated`), with `from_template_id` pointing at the template it was rendered from — fund or override. |

---

## 2. The idea in one picture

```mermaid
flowchart LR
    subgraph Fund["Fund: Horizon Growth Fund II"]
        Q["Quarterly Statement<br/>(fund template)"]
        A["Annual Statement<br/>(fund template)"]
    end
    subgraph Farah["Folio: Farah Ali"]
        QF["Quarterly Statement<br/>(Farah's own - same name)"]
    end
    subgraph Omar["Folio: Omar Khan"]
        none["(no own templates)"]
    end
    Q -- "Omar: run Quarterly" --> OQ["Omar's document<br/>from fund Quarterly"]
    QF -- "Farah: run Quarterly<br/>override wins" --> FQ["Farah's document<br/>from her own Quarterly"]
    A -. "not picked" .-> X["not generated for anyone"]
```

**Running example used throughout:** fund *Horizon Growth Fund II* has two statement templates,
**Quarterly Statement** and **Annual Statement**, and one agreement template, **Subscription Agreement**.
Folio **Farah Ali** has uploaded her own *Quarterly Statement* and her own *Subscription Agreement*
(side-letter wording). Folio **Omar Khan** has nothing of his own.

---

## 3. The rule (medium level)

For a commitment, a tag, and optionally a picked `id:` / `name:`:

```mermaid
flowchart TD
    S["Fund templates of the tag"] --> N{"id: / name: given?"}
    N -- yes --> NR["Narrow to that template / name"]
    N -- no --> ALL["Keep all of them"]
    NR --> O["Look up this commitment's templates<br/>with the SAME names"]
    ALL --> O
    O --> W["Override wins:<br/>swap each overridden fund template<br/>for the commitment's own"]
    W --> K["Keep the remaining fund templates<br/>FROM THE SAME NARROWED SET"]
    K --> D["One per name (newest upload wins)"]
    D --> R["Templates to render"]
```

- Overrides only ever **replace**; they never **add**. A commitment template whose name is not a fund
  template's name is ignored by fund-wide runs (CO-E5).
- Narrowing applies to **both sides**: a run for *Quarterly Statement* renders exactly one statement per
  folio — Farah's own, or the fund's — never *Annual Statement* as well (CO-H2).
- Only real templates (`template: true`) are ever rendered. A fund document that merely carries the tag is not.

### Which entry points use the rule

| Screen / trigger | Job | Override honoured? |
|---|---|---|
| Capital call → generate notices; one remittance → generate | `CapitalRemittanceDocJob` | ✅ (unchanged) |
| Distribution → generate notices; one payment → generate | `CapitalDistributionPaymentDocJob` | ✅ (unchanged) |
| Commitment page → Actions → **Generate *Agreement*** | `CapitalCommitmentDocJob` (one folio) | ✅ (unchanged — the menu offers the override itself) |
| Commitment page → Actions → **Generate All Documents** | `CapitalCommitmentDocJob` (one folio, no pick) | ✅ (unchanged) |
| Commitment page → **Generate Investor Statement** | `CapitalCommitmentSoaJob` (one folio) | ✅ **fixed (bug 1)** |
| Fund page → Generate → ***Agreement*** (all folios) | `CapitalCommitmentDocJob` (fund-wide, picked) | ✅ **fixed (bug 2)** |
| Fund page → Generate → **Generate Investor Statement** (allocate screen, *Commitment*) and allocation runs / reruns | `CapitalCommitmentSoaJob` (fund-wide, picked) | ✅ **fixed (bug 3 + its form)** |
| Evergreen → Statements | `CapitalCommitmentSoaJob` | ✅ (benefits from bug 3) |
| Capital call / distribution notices with a **picked** template id (no screen sends one today) | `CapitalRemittanceDocJob`, `CapitalDistributionPaymentDocJob` | ✅ **fixed (exception 1)** — the id narrows the fund's templates; the folio's same-named one still wins |
| Allocate screen, statements per **Investing Entity**; commitment page statement *For: Investing Entity* | `KycLevelSoaGenJob` → `KycDocGenJob` | ✅ **new (exception 2)** — the **KYC's** same-named template wins |
| KYC page → generate KYC documents | `KycDocGenJob` | ✅ same KYC-level rule |

---

## 4. Worked examples

Each example names the feature scenario that proves it (`features/funds/commitments/commitment_template_override.feature`).

### Bug 1 — CO-H1: statement from an overridden template on the commitment page

**Case.** On Farah's commitment page: *Generate Investor Statement*, template *Quarterly Statement*,
period 2020.

**Before.**

1. The form lists Farah's templates (`generatable_templates`), so the *Quarterly Statement* option carries
   **Farah's override id** (say 555), not the fund template id (100).
2. `CapitalCommitmentSoaJob` narrowed the **fund's** templates by `id: 555` → nothing (555 belongs to the
   commitment).
3. No fund template → no names → no override lookup → **no templates**.
4. The job's start check only asked "does the fund have any statement template?" → yes → "generation
   started"… and nothing was generated. No error was shown.

**Fix.** `CapitalCommitmentSoaJob#picked_fund_template_id` first works out which **fund** template the
picked id stands for:

```mermaid
flowchart TD
    P["picked id"] --> F{"a fund statement template?"}
    F -- yes --> U["use it as is (CO-E1)"]
    F -- no --> C{"an override on one of<br/>THIS fund's folios?"}
    C -- yes --> M["the fund template of the same name<br/>(newest, if duplicated)"]
    C -- no --> K["keep the id: narrows to nothing,<br/>as before (M9, CO-X1)"]
```

**Same case again.** 555 → Farah's override named *Quarterly Statement* → fund template 100 → the rule
(section 3) gives Farah her own *Quarterly Statement*. Result: one document, rendered from her template.

**Still works.**

- CO-E1: Farah picks *Annual Statement* (a fund id, not overridden) → the fund's *Annual Statement*, only.
- CO-X1: a crafted request with another firm's template id → not this fund's, not an override here → no
  statement (the M9 tenant guard is unchanged).

### Bug 3 — CO-H2: fund-wide statements gave overriding folios extra documents

**Case.** Fund page → Generate → *Generate Investor Statement*, statements for *Commitment*, template
*Quarterly Statement*.

**Before.**

| Folio | Got | Should get |
|---|---|---|
| Omar | Quarterly Statement (fund) | Quarterly Statement (fund) |
| Farah | Quarterly Statement (**own**) **+ Annual Statement (fund)** ❌ | Quarterly Statement (own) |

Cause, in `CapitalCommitment#templates`: once an override was found, the fund side was re-read as
`fund.documents.where(owner_tag:).where.not(name: overridden)` — that query dropped the `id:` narrowing
(so every other statement template came back) and the `.templates` scope (so a non-template document with
the tag could be rendered too). The resolver copied the same behaviour for parity, and test TR4 pinned it.

A second problem on the same screen: the template dropdown was built from
`fund.capital_commitments.first.templates(...)`. If the **first** folio overrides *Quarterly Statement*,
the option carried that folio's override id into a run for **every** folio — commitment statements then
generated nothing (bug 1's mechanism), and investing-entity statements rendered that one folio's custom
template for every investor.

**Fix.**

- The fund side is now the **already-narrowed** fund templates minus the overridden names — in both
  `CapitalCommitment#templates` and `CommitmentTemplateResolver#templates`.
- The allocate screen and `AllocationRun#statement_template_id` (reruns) list
  `CommitmentTemplateResolver.fund_templates` — the fund's own templates, one per name — never a folio's.
  (CO-E3 checks every option's value is the fund template's id.)

**Same case again.** Omar → *Quarterly Statement (fund)*. Farah → *Quarterly Statement (own)* — and
nothing else.

**Still works.** *Generate All Documents* (no pick) on Farah's page still mixes: her own *Subscription
Agreement* plus the fund's *Side Letter* (CO-E4) — the fund side without narrowing is "all the fund's
templates of the tag", minus what she overrides.

### Bug 2 — CO-H3: fund-wide agreement generation ignored overrides

**Case.** Fund page → Generate → *Subscription Agreement* (all folios).

**Before.** The menu sends the fund template's id. `CapitalCommitmentDocJob#resolve_templates` took a
picked id literally: "the fund template with this id, or this commitment's own template with this id".
Farah has no template with the *fund's* id, so she got the fund's *Subscription Agreement* in place of her
customised one. (This predates the
October 2026 security fix: before it the code was `Document.find(@template_id)`.)

**Fix.** With a picked id and a commitment, the job asks the per-run `CommitmentTemplateResolver` for
the fund template with that id → the rule swaps in Farah's override. Only if the id is **not** a fund
template (the commitment page offering Farah's own template by its own id, M9-H2) does it read the
commitment's own template with that id.

```mermaid
sequenceDiagram
    participant U as Fund page: Generate "Subscription Agreement"
    participant J as CapitalCommitmentDocJob
    participant R as CommitmentTemplateResolver (one per run)
    U->>J: template_id = fund template 200
    loop each folio
        J->>R: templates(folio, "Commitment Template", id: 200)
        alt folio has its own "Subscription Agreement"
            R-->>J: [folio's own]
        else
            R-->>J: [fund 200]
        end
    end
```

**Same case again.** Farah → *Subscription Agreement (own)*; Omar → *Subscription Agreement (fund)*.

**Still works.**

- CO-E2: Generate *Subscription Agreement* on Farah's page (the menu offers her override's id) → her own.
- CO-E5: Farah's *Subscription Agreement v2* is a different name → not an override → the fund-wide run
  gives her the fund's *Subscription Agreement*.
- M9-X1 / M9-H1 (`features/security/security_review_2026_10_funds.feature`): another fund's or firm's id
  still finds nothing — the resolver only narrows inside the job's fund.
- Designated templates (onboarding's "Commitment Template" column) still filter by name afterwards; an
  override has the same name, so it is kept.

### Exception 1 — CO-H5: a picked notice template ignored the folio's override

**Case.** A call-notice run started for one picked template, *Call Notice* (fund id 300). Farah has her own
*Call Notice*.

**Before.** `CapitalRemittanceDocJob#templates` (and the distribution twin) returned `Document.find(300)`
for every remittance: Farah got the fund's notice. And `Document.find` accepted **any** id — another fund's
or another firm's template would have been rendered for every investor. No screen passes an id today (the
call and distribution pages generate from every notice template), so this was a latent path.

**Fix.** The picked id is passed to the per-run resolver as `id:` — it narrows the fund's notice templates to
that one, and the rule (section 3) swaps in Farah's same-named template. An id that is not one of this fund's
notice templates narrows to nothing: no notices (CO-X2).

**Same case again.** Farah → *Call Notice (own)*; Omar → *Call Notice (fund)*. Without a picked id (the
capital call page, CO-H4) the result is the same, as before.

### Exception 2 — CO-H6: investing-entity statements now use the KYC's own template

**Case.** Allocate screen → statements per **Investing Entity**, template *Quarterly Statement*. Farah's
**investor KYC** has its own template named *Quarterly Statement* (no tag).

**Before.** `KycLevelSoaGenJob` passed the picked id to `KycDocGenJob`, which rendered exactly that
template for every investing entity. A combined statement spans several folios, so a *folio* override has no
single answer here — and nothing at the KYC level was looked at.

**Fix.**

```mermaid
flowchart TD
    P["picked template id(s)"] --> F["this firm's templates with those ids (M9)"]
    F --> K{"does this KYC have a template<br/>with the SAME name?"}
    K -- yes --> O["render the KYC's own<br/>(stands_in_for = picked: a statement stays a statement)"]
    K -- no --> T["render the picked template"]
```

- `KycDocGenJob#with_kyc_overrides` swaps each picked template for the KYC's same-named template (newest
  if several). The KYC templates for every KYC of the run are read in one query.
- The override is untagged, but the generator decides "statement or not" from the tag
  (`Document#is_soa_template?`). So the swapped-in template records the template it `stands_in_for`, and
  `is_soa_template?` answers for that one: Farah's document keeps the period in its name, its `as_of` and
  the statement folder.
- `KycLevelSoaGenJob#kyc_allowed?` judges "Generate only when KYC is verified" by the KYC's own template
  when it has one (CO-E7) — as a commitment override is judged by its own setting.

**Same case again.** Farah → *Quarterly Statement (KYC's own)*, dated as of 31 Dec 2020; Omar →
*Quarterly Statement (fund)*. The commitment page's *For: Investing Entity* gives Farah the same (CO-E6).

---

## 5. Edge cases

| ID | Case | Result |
|---|---|---|
| CO-H1 | Commitment page statement, overridden template picked | Folio's own version |
| CO-E1 | Commitment page statement, template the folio does not override | Fund's version, only that one |
| CO-H2 | Fund-wide statement run, one folio overrides the picked template | That folio: its own only; others: fund's |
| CO-E3 | Allocate screen when the first folio overrides a template | Options are the fund's templates (fund ids) |
| CO-X1 | Crafted statement request with another firm's template id | Nothing generated |
| CO-H3 | Fund-wide agreement run, one folio overrides | That folio: its own; others: fund's |
| CO-E2 | Agreement from the commitment page, folio overrides | Its own |
| CO-E4 | Generate All, folio overrides one of two templates | Its own + the fund's other one |
| CO-E5 | Folio template with a different name | Not an override; fund's version |
| CO-H4 | Call notices from the capital call page, folio overrides | That folio: its own; others: fund's |
| CO-H5 | Call / distribution notices from a picked fund template, folio overrides | That folio: its own; others: fund's |
| CO-X2 | Picked notice id from another firm | No notices |
| CO-H6 | Investing-entity statements, KYC has its own same-named template | That KYC: its own, still a dated statement; others: fund's |
| CO-E6 | Commitment page statement *For: Investing Entity*, KYC override | The KYC's own |
| CO-E7 | KYC override unticked "only when verified", fund template ticked, KYC unverified | Generated from the KYC's own |
| TR1 | Override exists, fund also has a non-template tagged doc | Non-template never rendered |
| TR4 | `id:` given, folio overrides a *different* template | The picked fund template only |
| (dup) | Two same-named templates on one owner (legacy) | Newest upload (highest id) wins |

---

## 6. Code (low level)

| File | Change |
|---|---|
| `commitment_documents.rb` `#templates` | Fund side = narrowed fund templates minus overridden names (no re-query by tag). |
| `commitment_template_resolver.rb` | Same rule; dropped the lazy "every document of the tag" query; new `.fund_templates(fund, tag)` for fund-wide pick lists. |
| `capital_commitment_soa_job.rb` | `#picked_fund_template_id` maps a picked override id to its fund template (once per run). |
| `capital_commitment_doc_job.rb` `#resolve_templates` | Picked id + commitment → resolver (override wins); own-template-by-id only as the fallback. |
| `funds/allocate_form.html.erb`, `allocation_run.rb` `#statement_template_id` | List the fund's templates, not the first folio's. |
| `capital_remittance_doc_job.rb`, `capital_distribution_payment_doc_job.rb` | A picked id narrows via the resolver (`id:`) instead of `Document.find`. |
| `kyc_doc_gen_job.rb` | `#with_kyc_overrides`: the KYC's same-named template replaces the picked one (one query per run). |
| `kyc_level_soa_gen_job.rb` `#kyc_allowed?` | Uses the KYC's own template's verification setting. |
| `document.rb` | `attr_accessor :stands_in_for`; `#is_soa_template?` follows it. In memory only — no column, no migration. |

Query cost: the fund-wide runs use one `CommitmentTemplateResolver` per run — a couple of queries for the
whole fund, not per folio. The SOA job's id mapping is at most three small queries, once per run.

---

## 7. FAQ

**How does a user customise a statement or agreement for one investor?**
Upload the custom `.docx` on that commitment's Documents tab, mark it as a template, and give it **exactly**
the fund template's name (the name picker on the commitment offers the fund template names). From then on
every run that would render that fund template for this folio renders the folio's copy.

**Does the tag on the override matter?**
No. Matching is by name only. The tag of the *fund* template decides which runs pick it up; the override
simply stands in for it.

**What happens if the override's name differs slightly ("Subscription Agreement v2")?**
It is not an override. Fund-wide runs ignore it (CO-E5). It can still be generated on its own from the
commitment page if it appears there.

**Why did the commitment page statement used to generate nothing for an overridden template?**
The form sends the override's id; the job looked that id up among the fund's templates, found nothing, and
silently produced no templates (CO-H1). It now maps the override back to the fund template of the same name.

**Why did some folios get an extra statement in allocation runs?**
When a folio overrode the picked template, the rule rebuilt "the rest of the fund's templates" from every
template of the tag instead of the picked one, so the folio also got every other statement template (CO-H2).
The rest is now taken from the narrowed set.

**Does anything change for folios without an override?**
No. They get exactly the fund template they got before; the generated document's name, the "already
signed / approved / sent for e-sign" skips and the clean-up of earlier unapproved copies are unchanged.

**What does a picked notice template do now?**
It narrows the fund's call / distribution notice templates to that one; each folio's same-named template
still wins (CO-H5). An id that is not one of this fund's notice templates generates nothing (CO-X2) — it used
to be rendered for everyone.

**Can someone pass another folio's override id to generate for a different folio?**
For statements, an override id from another folio **of the same fund** is mapped to the fund template of that
name, and the target folio then gets its own override or the fund's version — never the other folio's file.
Ids from another fund or firm still generate nothing (M9). For agreements, a picked id that is neither a
fund template nor the target folio's own template generates nothing (M9-H2).

**Do investing-entity statements (combined per KYC) use overrides?**
Yes — the **KYC's** own template, not a folio's. Upload the custom template on the investor KYC's Documents
tab, mark it as a template, and give it the fund template's exact name — the KYC's name list does not offer fund
template names, so pick **Other** and type it (no tag needed). A combined statement spans several folios, so a folio-level
override is not used there; the KYC is the one owner the statement belongs to (CO-H6, CO-E6).

**Does an untagged KYC template still produce a proper statement?**
Yes. It is generated as the template it replaces (`Document#stands_in_for`): the name carries the period, the
document is dated as of the period end and goes to the statement folder.

**Which "only when KYC is verified" setting applies to a KYC override?**
The override's own (CO-E7), exactly as for a commitment override.

**Do headers and footers work per folio too?**
Yes, and separately from this rule: documents named `<template> Header`, `<template> Footer`,
`<template> Signature` or `<template> Stamp Paper` on the commitment are merged into that folio's document
(`DocumentGeneratorBase`, `CapitalCommitmentDocGenerator`).
