# Template setting: generate without verified KYC — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Diagrams and tables only; real names inside them.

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
  - [① Template setting](#-template-setting)
  - [② KYC rule](#-kyc-rule)
  - [③ Generation jobs](#-generation-jobs)
  - [④ Commitment actions](#-commitment-actions)
  - [⑤ Journey steps](#-journey-steps)
  - [⑥ Generated documents and alerts](#-generated-documents-and-alerts)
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

- One boolean on `documents`, `require_kyc_verified`, default `true`. It is shown in the Template card of the
  document form.
- One shared check that every document-generation job and the commitment menu call. It replaces the six hard-coded
  "KYC must be verified" checks.
- It follows the existing per-template settings (`template_docs_to_append`, `pdf_conversion_engine`), which live on
  the template document and are read by the generator.

### The idea in one picture

```mermaid
flowchart LR
    T["① Template setting<br/>tick box on the template"]
    K["② KYC rule<br/>may this KYC use this template?"]
    J["③ Generation jobs<br/>one investor x one template"]
    M["④ Commitment actions<br/>menu shows what can run"]
    W["⑤ Journey steps<br/>notice step wording"]
    D["⑥ Documents and alerts<br/>generated or skipped"]
    T -- "ticked / unticked" --> K
    K -- "yes / no" --> J
    K -- "yes / no" --> M
    M -- "starts" --> J
    J -- "result" --> D
    D -- "counted by" --> W
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph RULES["The rules"]
        S["KYC setting<br/>on one template"]
    end
    subgraph ONE["One investor"]
        K["Investor KYC<br/>verified / not / none"]
    end
    S --> R{"KYC rule"}
    K --> R
    R --> G["Generate"]
    R --> X["Skip with message"]
```

- The rule lives on the template, not on the fund or the entity.
- The investor side is the KYC's `verified` flag only. No other KYC field is read.
- The result is decided once per investor and template pair, inside the existing loop.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Template | A document with `template = true` that a generator fills in | "PPM — Horizon Growth Fund II" | `documents` |
| KYC setting | Whether the template needs a verified KYC | PPM: unticked | `documents.require_kyc_verified` |
| Verified KYC | KYC an approver verified | Farah Ali: not verified | `investor_kycs.verified` |
| No KYC | Commitment or payment with no KYC linked | an imported commitment without KYC | `investor_kyc_id IS NULL` |
| Commitment override | A template on the commitment with the same name as a fund template, used instead of it | Farah's own "Contribution Agreement" | `documents` owned by the commitment |
| Skip | A pair (investor, template) the job does not generate, reported in the alert | "Farah Ali is not verified" | Not stored (alert + error email) |

#### KYC rule — one decision for every path

- **What:** "May documents be generated from template T for KYC K?"
- **Why:** today six jobs each hard-code "K must be verified", with three different messages.

| KYC state | Ticked template | Unticked template |
|---|---|---|
| Verified | Generate | Generate |
| Not verified | Skip | Generate |
| None | Skip ("No Investor KYC found") | Skip ("No Investor KYC found") |

**What it does NOT cover:** who may click Generate (policies unchanged), skip-document-generation commitments
(`skip_doc_gen?`, checked first as today), or the existing "already signed / approved / sent for e-sign" guards.

```mermaid
sequenceDiagram
    actor M as Meera
    participant J as Job
    participant R as KYC rule
    M->>J: Generate All for Farah
    J->>R: PPM, Farah (not verified)
    R-->>J: yes (unticked)
    J->>R: Agreement, Farah
    R-->>J: no (ticked)
    J-->>M: PPM link + "Farah Ali is not verified"
```

**Rules**
- A commitment override template is judged by its own setting, not the fund template it replaces.
- Unticking or ticking later changes future runs only. Documents already generated are not touched.

### Walkthrough: one example, start to finish

Setup: Horizon Capital, fund "Horizon Growth Fund II". Two Commitment Templates: "PPM — Horizon Growth Fund II" and
"Contribution Agreement". Farah Ali's commitment of ₹5,00,00,000 has a KYC that is not verified.

Legend: ✓ generated · ✗ skipped · — not run.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Release | Both templates exist | the template setting (①) gets default true | PPM: ticked<br>Agreement: ticked |
| 2 | Day 1 | Meera opens Farah's commitment | commitment actions (④) ask the KYC rule (②): no template allowed | No generate entries (as today) |
| 3 | Day 1 | Meera unticks the PPM template | template setting (①) saved false | PPM: unticked<br>Agreement: ticked |
| 4 | Day 1 | Meera opens the commitment again | commitment actions (④) find the PPM allowed | Menu: Generate All, Generate PPM |
| 5 | Day 1 | Generate All Documents | generation jobs (③) ask the KYC rule (②) per template | PPM: ✓<br>Agreement: ✗ "Farah Ali is not verified" |
| 6 | Day 2 | Mistake: Meera ticks the PPM back by accident and regenerates | KYC rule (②) says no | PPM: ✗ (the earlier PPM stays: skipped pairs delete nothing)<br>Agreement: ✗ |
| 7 | Day 2 | Meera unticks it again | template setting (①) | PPM: unticked |
| 8 | Day 5 | Ravi verifies the KYC; Meera clicks Generate All | KYC rule (②) yes for both | PPM: ✓ (replaces the earlier one)<br>Agreement: ✓ |

Snapshot at row 5:

```
 Alerts
  [ok]  PPM — Horizon Growth Fund II for Farah Ali  (link)
  [x]   Farah Ali is not verified
```

What to notice:
- One decision point serves both the menu and the jobs.
- A skip never deletes a document. Cleanup runs only on the generate path, as today.
- Verified KYCs behave exactly as before.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Setting on the template | Default true, so existing data is unchanged | [①](#-template-setting) |
| 2 | One shared rule | Jobs and menu call the same method | [②](#-kyc-rule) |
| 3 | Per pair, in the existing loop | `validate` gets the template too | [③](#-generation-jobs) |
| 4 | Menu shows only what can run | Policy loosened to "an allowed template exists" | [④](#-commitment-actions) |

**FAQ**

| Question | Answer |
|---|---|
| Why not a fund-level switch? | A fund has both kinds of template: PPM yes, agreement no |
| Does a verified KYC see any difference? | No |
| Can this send an email? | No. Generation never emails investors; sending is a separate action |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    T["① documents.require_kyc_verified<br/>documents/_form, show<br/><i>stores the choice</i>"]:::mod
    K["② Document#allows_generation_for?<br/><i>decides one pair</i>"]:::new
    J["③ DocGenJob#validate(model, template)<br/>6 subclasses + KycLevelSoaGenJob<br/><i>generates or skips</i>"]:::mod
    M["④ CapitalCommitmentPolicy<br/>CommitmentDocuments#generatable_templates<br/><i>menu + SOA form</i>"]:::mod
    W["⑤ WorkflowChecks GenerateNotices<br/><i>step wording</i>"]:::mod
    D["⑥ DocGenJob#generate alerts<br/><i>existing notifications</i>"]:::reuse
    T -- "boolean" --> K
    K -- "true / false" --> J
    K -- "true / false" --> M
    M -- "perform_later" --> J
    J -- "send_notification" --> D
    D -- "documents count" --> W
    click T "#-template-setting" "Open card ①"
    click K "#-kyc-rule" "Open card ②"
    click J "#-generation-jobs" "Open card ③"
    click M "#-commitment-actions" "Open card ④"
    click W "#-journey-steps" "Open card ⑤"
    click D "#-generated-documents-and-alerts" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Template setting | `documents.require_kyc_verified`, `documents/_form`, `documents/show`, `DocumentsController#document_params` | Stores and shows the choice | Document save | — | [card ①](#-template-setting) |
| ② | KYC rule | `Document#allows_generation_for?(investor_kyc)` | Answers one pair | Called by ③ ④ | Generate or skip | [card ②](#-kyc-rule) |
| ③ | Generation jobs | `DocGenJob#generate`, `validate(model, template)` in 6 subclasses, `KycLevelSoaGenJob#perform` | Generates or skips each pair | Sidekiq `doc_gen` | Skip message | [card ③](#-generation-jobs) |
| ④ | Commitment actions | `CapitalCommitmentPolicy#generate_documentation?` / `#generate_soa?`, `CommitmentDocuments#generatable_templates`, `capital_commitments/show`, `generate_soa_form` | Shows only what can run | Page render | Which entries show | [card ④](#-commitment-actions) |
| ⑤ | Journey steps | `WorkflowChecks::CapitalCall::GenerateNotices`, `WorkflowChecks::CapitalDistribution::GenerateNotices` | Wording of `how` | Journey evaluation | — | [card ⑤](#-journey-steps) |
| ⑥ | Documents and alerts | `DocGenJob#send_notification`, `notify_generated`, `completed` | Existing output | Job | — | [card ⑥](#-generated-documents-and-alerts) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant V as capital_commitments/show
    participant P as CapitalCommitmentPolicy
    participant C as CapitalCommitmentsController
    participant J as CapitalCommitmentDocJob
    participant T as Document (template)
    participant G as CapitalCommitmentDocGenerator
    U->>V: open commitment
    V->>P: generate_documentation?
    P->>T: allows_generation_for?(kyc) per template
    P-->>V: true (PPM allowed)
    U->>C: PATCH generate_documentation
    C->>J: perform_later(fund, commitment, user)
    loop each template
        J->>T: allows_generation_for?(kyc)
        alt allowed
            J->>G: new(model, template, ...)
        else not allowed
            J-->>U: send_notification("Farah Ali is not verified")
        end
    end
```

### Lifecycles

N/A — no stored or derived status is added. `require_kyc_verified` is a plain setting.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Document form › Template card | Template, Docs to append | + "Generate only when KYC is verified" ☑ | Document editors |
| Document page | Template details | + "KYC verification required: Yes/No" | Document viewers |
| Commitment › Actions | Generate entries hidden when KYC not verified | Entries for unticked templates | Fund users with update |
| Generate Investor Statement form | All statement templates | Only unticked ones when KYC not verified | Same |

The main journey and mockups are in the [proposal](proposal.md#what-you-see).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Document form | form | itself (one toggle added via `documents/form_toggle`) | unchanged | — | unchanged | — | — | — | tooltip on the toggle | unchanged |
| Document page | show | itself (row like "Docs to append") | unchanged | — | — | — | — | unchanged | — | unchanged |
| Commitment page | show | itself (Actions dropdown) | unchanged | unchanged | unchanged | — | — | Actions dropdown entries filtered | — | unchanged |
| Statement form | form | itself | unchanged | — | — | — | — | — | — | unchanged |

- No new screen. Every change is one field or one filtered list on an existing screen.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | A boolean on `documents`, default true, not null | The default keeps existing behaviour; no backfill |
| D2 | One model method on `Document` | One rule for six jobs and the menu |
| D3 | `validate(model, template)` in the existing loop | The loop already calls `validate` once per pair |
| D4 | Keep each job's current skip message | Feature files and users rely on the current wording |
| D5 | Policy: verified as today, or unverified with an allowed template | Verified commitments unchanged; unverified ones show only what can run |
| D6 | Show the setting on every template | User's choice: one rule everywhere; harmless where unused |

#### D1. Column with a default

- **Problem:** existing templates must keep generating only for verified KYCs.
- **Decision:** `documents.require_kyc_verified boolean, null: false, default: true`.
- **Why:**
  - Adding a column with a default fills every existing row, so no separate backfill is needed.
  - Not null means there's no "unknown" third state.
- **Not chosen:** a key in `documents.json_fields` / `properties`. It isn't queryable, its default is implicit, and
  it's easy to miss in params.
- **Where:** `documents`.

#### D2. One rule on Document

- **Problem:** six jobs each hard-code `investor_kyc.verified`.
- **Decision:** `Document#allows_generation_for?(investor_kyc)` returns `investor_kyc.present? && (investor_kyc.verified || !require_kyc_verified)`.
- **Why:**
  - The template owns the setting, so the template answers.
  - Jobs and the policy share one method; nothing to keep in sync.
- **Not chosen:** a `DocGenJob` helper. The policy isn't a job, so the rule would be written twice.
- **Where:** `Document` (core/documents pack).

#### D3. Pass the template to validate

- **Problem:** `validate(model)` has no template.
- **Decision:** `DocGenJob#generate` calls `validate(model, template)`. The base and every subclass take
  `(model, template = nil)`.
- **Why:** `generate` already calls `validate` inside `templates_to_use.each`, so no loop changes.
- **Not chosen:** filtering `templates(model)` up front. That would hide skips from the alert, and users expect to
  see "X is not verified".
- **Where:** `DocGenJob` and its 6 subclasses.

#### D4. Messages unchanged

- **Problem:** three wordings exist: "<name> is not verified", "InvestorKyc not verified", "Investor Kyc not verified".
- **Decision:** each job keeps its own blank-KYC and not-verified message. Only the condition changes.
- **Why:** step definitions and error emails assert these strings, and unifying them is a separate clean-up.
- **Not chosen:** one shared message. That would be a visible change outside this feature's scope.
- **Where:** each subclass's `validate`.

#### D5. Commitment menu policy

- **Problem:** `generate_documentation?` and `generate_soa?` hide the menu when the KYC isn't verified.
- **Decision:** both become `update? && investor_kyc.present? && (investor_kyc.verified ||
  generatable_templates(tags).any?)` (plus `!esign_completed` for documentation). `generatable_templates` keeps only
  templates where `allows_generation_for?(investor_kyc)` holds. For a verified KYC that's every template.
- **Why:**
  - A verified commitment behaves exactly as today, including showing "Generate All Documents" with no templates,
    which then reports "No templates found" (user's call).
  - An unverified commitment shows entries only when an unticked template exists, and they iterate the same list.
  - The template query runs only for unverified KYCs.
- **Not chosen:** hiding the entry for a verified commitment with no templates. It would change today's behaviour,
  and the user wants the normal message instead.
- **Where:** `CapitalCommitmentPolicy`, `CommitmentDocuments`.

#### D6. Setting on every template

- **Problem:** some templates (deal, offer, SPA, portfolio report) are never generated for an investor KYC.
- **Decision:** show it on every template anyway. The tooltip says it applies where the document is generated for
  an investor.
- **Why:** the user asked for one rule everywhere, and a conditional by owner type would need a list to maintain.
- **Not chosen:** show it only for Fund, CapitalCall, CapitalDistribution, InvestorKyc and InvestmentOpportunity owners.
- **Where:** `documents/_form`.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | D5: a verified commitment keeps "Generate All Documents" even with no templates (the job reports "No templates found") | User's call: show the normal message, don't hide the button |
| 2 | D3: `validate(model, _template = nil)` also added to `OfferSpaJob`, `AllocationSpaJob`, `InterestDocJob`, `PortfolioReportDocGenJob`, `FundDocGenJob` (signature only) | `DocGenJob#generate` now passes two arguments to every subclass |
| 3 | Form help is one line ("Untick for documents such as a PPM…"), not a tooltip | Matches the other Template card toggles (`documents/form_toggle` shows a help line) |
| 4 | X3 asserts the unverified KYC gets nothing (pre-check refuses) rather than "No templates found" | With a foreign template id the pre-check falls back to "must be verified", so the run stops before `KycDocGenJob` |

**FAQ**

| Question | Answer |
|---|---|
| Why does the EOI job change if its button is disabled? | `ExpressionOfInterestPolicy#generate_documentation?` is `false && …`; the job still runs from other paths, and one rule must hold everywhere |
| Does the capital call page need a policy change? | No. It never hid the button by KYC; the job decides |
| What about `skip_doc_gen?` commitments? | Checked before the KYC rule, as today |

---

## 3. One card per box

### ① Template setting

The stored choice and where users see it.

| Owns | Reads / receives | Produces |
|---|---|---|
| `documents.require_kyc_verified` | form param `document[require_kyc_verified]` | the boolean |

- Form: a `documents/form_toggle` row in the Template card, next to "Docs to append", shown while Template is on
  (`docform#showSignature` already toggles that card's dependants).
- Show page: a row after "Docs to append", visible only when `@document.template?`.
- Params: `:require_kyc_verified` added to `DocumentsController#document_params`.

**Worked examples:** H1, E1, E2, X1.

**FAQ**

| Question | Answer |
|---|---|
| Does a copied template keep the setting? | Yes when the copy duplicates the record's attributes; checked in E2 |
| Does an import of documents set it? | No import column; imports get the default (true) |

### ② KYC rule

`Document#allows_generation_for?(investor_kyc)`: a pure method that reads the loaded template and KYC and makes no query.

| Owns | Reads / receives | Produces |
|---|---|---|
| the decision | `require_kyc_verified`, `investor_kyc.verified` | true / false |

```mermaid
flowchart TD
    A{"KYC present?"} -- "no" --> N["false"]
    A -- "yes" --> B{"verified?"}
    B -- "yes" --> Y["true"]
    B -- "no" --> C{"require_kyc_verified?"}
    C -- "yes" --> N
    C -- "no" --> Y
```

**Worked examples:** H2, H3, E3, E4.

**FAQ**

| Question | Answer |
|---|---|
| Why does the method return false for no KYC? | Callers check blank first for their own message; false keeps the method safe on its own |

### ③ Generation jobs

The seven call sites. Each keeps its message and swaps only the condition.

| Owns | Reads / receives | Produces |
|---|---|---|
| per-pair generate/skip | model, template | document or skip alert |

| Job | Model's KYC | Templates | Change |
|---|---|---|---|
| `CapitalCommitmentDocJob` | `capital_commitment.investor_kyc` | Commitment Template (+ overrides) | `validate(model, template)` |
| `CapitalCommitmentSoaJob` | same | SOA / Investor Statement Template | same |
| `KycDocGenJob` | the KYC | picked ids | same |
| `CapitalRemittanceDocJob` | `capital_remittance.investor_kyc` | Call Template | same |
| `CapitalDistributionPaymentDocJob` | `capital_distribution_payment.investor_kyc` | Distribution Template | same |
| `EoiDocJob` | `@investor_kyc` | opportunity templates | same |
| `KycLevelSoaGenJob` | `commitment.investor_kyc` | one `template_id` | pre-check loads the template once (scoped to the commitment's entity) and asks the rule |

- `KycLevelSoaGenJob` runs its check before calling `KycDocGenJob.perform_now`. That job checks again per template,
  and both checks give the same answer.
- Idempotency is unchanged: skips write nothing, and generation keeps the existing cleanup and "already signed" guards.

**Worked examples:** H2–H6, E3–E7, X2, X3.

**FAQ**

| Question | Answer |
|---|---|
| Why keep the `KycLevelSoaGenJob` pre-check at all? | It writes the per-commitment error email for allocation runs; removing it would change that email |
| Retries? | `retry: 1` as today; a re-run regenerates the same pairs |

### ④ Commitment actions

The commitment page's Actions dropdown and the statement form.

| Owns | Reads / receives | Produces |
|---|---|---|
| `generatable_templates(owner_tags)` | `templates(owner_tags)`, investor KYC | filtered Array of templates |

- `capital_commitments/show` iterates `generatable_templates("Commitment Template")` instead of
  `templates("Commitment Template")`.
- `generate_soa_form` lists `generatable_templates(["SOA Template", "Investor Statement Template"])`.
- The controller actions are unchanged. A crafted `template_id` for a ticked template reaches the job, which skips it
  (X2), so the endpoint enforces the rule without relying on the hidden button.

| Role | Sees generate entries | Notes |
|---|---|---|
| Fund user with commitment update | when an allowed template exists | `update?` as today |
| Fund user without update | never | unchanged |
| Investor / other entity | never | unchanged |

**Worked examples:** H4, E5, E6, X2.

**FAQ**

| Question | Answer |
|---|---|
| Two calls to `templates()` per page (policy + view)? | Yes, ≈6 small queries; budgeted below. Memoising is not worth the extra state |

### ⑤ Journey steps

- The `how` text in both `GenerateNotices` checks becomes "Click Generate Documents. Investors whose KYC is not
  verified are skipped until it is, unless the notice template is set to generate without verified KYC."
- The pass/fail logic needs no change: `unverified` is already counted only among remittances or payments without
  a notice.

**Worked examples:** H5, E7.

**FAQ**

| Question | Answer |
|---|---|
| Why no change to the "unverified" count? | Investors who got a notice are excluded before counting |

### ⑥ Generated documents and alerts

Reused unchanged: `notify_generated`, `send_notification`, `completed`, and the error email.

**Worked examples:** covered by H2 and X2's alerts.

**FAQ**

| Question | Answer |
|---|---|
| Any new alert? | No |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace core_documents {
        class Document {
            <<Model>>
            +require_kyc_verified : boolean
            +allows_generation_for?(investor_kyc) bool
        }
        class DocGenJob {
            <<Job>>
            +validate(model, template)
            +generate(start_date, end_date, user_id)
        }
    }
    namespace funds_capital_commitments {
        class CommitmentDocuments {
            <<Concern>>
            +generatable_templates(owner_tags) Array
        }
        class CapitalCommitmentPolicy {
            <<Policy>>
            +generate_documentation?()
            +generate_soa?()
        }
    }
    DocGenJob ..> Document : allows_generation_for?
    CommitmentDocuments ..> Document : allows_generation_for?
    CapitalCommitmentPolicy ..> CommitmentDocuments : generatable_templates
```

### Data model and schema changes

```mermaid
erDiagram
    documents {
        bigint id PK
        boolean template
        boolean require_kyc_verified "NEW default true"
        string owner_type
        bigint owner_id
    }
    investor_kycs {
        bigint id PK
        boolean verified
    }
```

**Indexes:** none added (the column is read on loaded records, never filtered in SQL).

**Schema changes**

**`documents`** (existing): stores the per-template KYC choice.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `require_kyc_verified` | Added: boolean, null false, default true | The setting; the default keeps today's behaviour for every existing row |

**Changes to existing models:**
- `Document#allows_generation_for?` added.
- `CommitmentDocuments#generatable_templates` added.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `require_kyc_verified` boolean | read only |
| ② → ③ | `allows_generation_for?(kyc)` → bool | jobs call, the rule never calls jobs |
| ② → ④ | same | policy calls via `generatable_templates` |
| ④ → ③ | `perform_later(fund_id, commitment_id, user_id, template_id:)` | unchanged |
| ③ → ⑥ | `send_notification(msg, user_id, level)` | unchanged |
| ⑥ → ⑤ | generated documents counted by the checks | unchanged |

### Cross-cutting concerns

#### Transactions and queries

N/A — no multi-row writes. Generation keeps its existing per-document behaviour.

#### Exception handling and monitoring

N/A — no new failure modes. Skips use the existing alert and error-email path.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Rule in core/documents; funds packs call it | `Document#template?` | ② |
| 2 | Thin controllers | No controller logic; policy + model | `generate_documentation` action | ④ |
| 3 | Single responsibility | One method, one decision | — | ② |
| 4 | Reuse before you add | Reuses `templates()`, `validate`, alerts; changes `Document` (flagged) | `CommitmentDocuments#templates` | ②③④ |
| 5 | Configuration as data | Per-template column | `template_docs_to_append` | ① |
| 6 | Explicit state machines | not needed — no status | — | — |
| 7 | Append-only audit | not needed — a setting, not a result | — | — |
| 8 | Background work | Unchanged Sidekiq `doc_gen` jobs | `DocGenJob` | ③ |
| 9 | Notifications | Unchanged | `send_notification` | ⑥ |
| 10 | UI | `documents/form_toggle`; no new CSS | Template card toggles | ① |
| 11 | Queries and data | No query per template; in-memory filter | — | ④ |
| 12 | AI | not needed — no AI | — | — |
| 13 | Rollout | Default true = off until a template is unticked | — | ① |
| 14 | YAGNI / DRY | One method instead of six conditions; messages left alone | — | ②③ |

#### Performance

- No new per-row queries: the rule reads columns already loaded.
- The commitment page adds one extra `templates()` call (policy) at ≈3 queries.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Commitment page Actions menu | 1–20 templates | ≤ +6 vs today | `templates()` twice (policy, view) | rule reads loaded columns |
| Statement form | 1–10 templates | ≤ +3 vs today | `templates()` | same |
| Doc gen jobs | N investors × T templates | unchanged per pair | existing `includes(:investor_kyc)` | rule makes no query |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Existing `authorize` on every generate action; policies only narrowed or loosened by the rule | ④ | E5, X2 |
| 2 | Tenant isolation | Templates still resolved inside the fund/firm (M9 scoping unchanged); `KycLevelSoaGenJob` loads the template scoped to the commitment's `entity_id` | ③ | X3 |
| 3 | Mass assignment | `require_kyc_verified` permitted only on document update, which already needs document edit | ① | X1 |
| 4 | No code from data | N/A — no dynamic dispatch | — | — |
| 5 | Injection | N/A — no SQL built | — | — |
| 6 | Background jobs | Jobs reload records by id as today; rule reads current template state at run time | ③ | E6 |
| 7 | Files and documents | Generated files saved through the existing generator | ⑥ | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A | — | — |
| 10 | Rate limiting and cost | N/A — no new endpoint | — | — |
| 11 | Audit and logging | Documents are not audited today; the setting is visible on the document page. Recorded as a risk | ① | — |
| 12 | Verification | Brakeman clean; X1–X3 in features/security style | all | X1–X3 |
| 13 | Stored paths and merge fields | N/A — merge fields unchanged | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint | The job checks every pair; a crafted `template_id` is skipped | ③ | X2 |
| 17 | Impersonation | N/A — no credentials or privileged action | — | — |
| 18 | Second person on money | Notices with bank details for unverified KYC are possible only by unticking; the tooltip and FAQ warn; payout verification rules unchanged | ① | E7 |
| 19 | Verification flags | `investor_kycs.verified` untouched and not permitted here | ② | — |
| 20 | Security events | N/A — not a role, credential or export change | — | — |
| 21 | PII and secrets | N/A — no new PII column | — | — |
| 22 | Emails that carry access | N/A — no email added | — | — |
| 23 | Front end | Tooltip text static | ① | — |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Horizon Capital | fund admin Meera (company_admin) |
| Fund | Horizon Growth Fund II | INR |
| Template | PPM — Horizon Growth Fund II | Commitment Template |
| Template | Contribution Agreement | Commitment Template, ticked |
| Template | Quarterly Statement | Investor Statement Template |
| Commitment | Farah Ali, ₹5,00,00,000 | KYC not verified |
| Commitment | Omar Khan | KYC verified |
| Commitment | Lee Wong | no KYC |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Untick and see it saved | PPM template | Meera unticks and saves | page shows "KYC verification required: No" | Unticking is saved; New template defaults to ticked | features/documents/template_kyc_verification.feature |
| H2 | Unticked PPM for unverified KYC | PPM unticked | Generate PPM for Farah | PPM on Farah's commitment | Unticked commitment template for an unverified KYC | same |
| H3 | Generate All, mixed | PPM unticked, Agreement ticked | Generate All on Farah | PPM generated; alert "Farah Ali is not verified" | Generate All with mixed templates; Ticked commitment template for an unverified KYC | same |
| H4 | Menu lists unticked only | PPM unticked | open Farah's commitment | "Generate PPM — Horizon Growth Fund II" shown; Agreement entry not shown | Menu lists only unticked templates | same |
| H5 | Unticked call notice | Call Template unticked; call with Farah and Omar | Generate Documents on the call | both remittances have notices; "Generate notices" passes | Unticked call notice template; Unticked notice template passes for unverified investors | features/fund/capital_call_journey_kyc_template.feature |
| H6 | Unticked KYC template | KYC template unticked | generate on Farah's KYC | document on the KYC | Unticked KYC template | features/documents/template_kyc_verification.feature |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Existing templates ticked | templates created before the migration | open one | "KYC verification required: Yes" | Existing templates are ticked after the release | features/documents/template_kyc_verification.feature |
| E2 | Hidden for non-templates | document with Template off | edit it | no KYC toggle | Setting hidden for a non-template | same |
| E3 | Verified KYC unchanged | Agreement ticked | Generate All on Omar | both generated | Ticked commitment template for an unverified KYC (contrast) | same |
| E4 | Commitment override uses its own setting | fund PPM unticked; Farah's own "PPM — Horizon Growth Fund II" override ticked | Generate PPM on Farah | skipped "Farah Ali is not verified" | Generation follows the template's setting (rule) | same |
| E5 | Nothing unticked | all ticked | open Farah's commitment | no generate entries | Nothing unticked keeps the menu hidden | same |
| E6 | Statement form filter | Quarterly Statement unticked, Annual Statement ticked | open Generate Investor Statement on Farah | only Quarterly listed; generate works | Statement form lists only unticked templates; Unticked statement template | same |
| E7 | Ticked distribution notice | Distribution Template ticked | generate notices; Farah unverified | Farah's payment has no notice; alert "Investor Kyc not verified" | Ticked distribution notice template | features/fund/capital_call_journey_kyc_template.feature |
| E9 | Verified, no templates | Omar's fund has no commitment templates | open Omar's commitment, Generate All Documents | entry shown; alert "No templates found" | Verified commitment with no templates keeps the menu | features/documents/template_kyc_verification.feature |
| E8 | Per-investing-entity statements | Quarterly unticked; allocation run statement for investing entity | run with Farah unverified | Farah gets a statement | Unticked statement template per investing entity | features/documents/template_kyc_verification.feature |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | No KYC refused | PPM unticked | Generate PPM on Lee Wong | alert "No Investor KYC found"; no document | No KYC is always refused | features/documents/template_kyc_verification.feature |
| X2 | Direct request for ticked template | Agreement ticked | PATCH generate_documentation with the Agreement's id for Farah | no document; alert "Farah Ali is not verified" | Direct request for a ticked template | same |
| X3 | Other firm's template id | template of another entity, unticked; Farah not verified | KYC-level statement run with that id | nothing generated for Farah (the foreign template is not found, so "must be verified" applies) | Generation follows the template's setting (tenant guard) | same |

### Testing

- Cucumber only. Reuse the steps from `features/fund/kyc_level_doc_gen.feature`, `capital_commitment.rb` and the capital
  call journey steps, and add steps for "the template … is set to generate without verified KYC".
- Every scenario carries `# <ID> — …`; code branches name the IDs they implement.

### Risks and open questions

- Unverified bank details on call or distribution notices → ticked by default; the tooltip and the proposal FAQ warn.
- Documents have no audit trail, so who unticked a template isn't recorded → visible on the document page; adding
  `audited` to Document is out of scope.

No open questions.

### Post-deploy steps

None — the column default keeps every existing template ticked; nothing to switch on.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ② (the rule) and D5 (policy) |
| Is the migration safe on a large `documents` table? | Adding a column with a default is an instant/inplace operation on MySQL 8; see lld.md |
