# KYC Extraction Report: No "Extracted" Badge for a Document That Was Not Uploaded — Design

> **Audience:** Engineering. **Companion documents:** [Proposal](proposal.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md)

> **Planning phase — no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [FAQ](#faq)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
  - [FAQ](#faq-1)
- [3. One card per box](#3-one-card-per-box)
  - [① Extractor run](#-extractor-run)
  - [② Document check](#-document-check)
  - [③ Placeholder loop](#-placeholder-loop)
  - [④ Badges and report](#-badges-and-report)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Architecture and design patterns](#architecture-and-design-patterns)
  - [Security](#security)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)
  - [FAQ](#faq-2)

---

## 1. The idea

### What this adds

- One guard in the existing placeholder loop at the end of `KycDocExtractorAgent#store_extraction_results`.
- It reuses the extraction loop's own tests: "is the document uploaded?" and "is its field hidden by a condition?".
- New entries only: entries already saved on a KYC are not touched.
- The Extraction Report tab on the show page is now visible to the KYC's own investor (the banner's "View Extraction Report" link on the edit page was pointing to a tab they couldn't see).

### The idea in one picture

```mermaid
flowchart LR
    A["① Extractor run<br/>extract or verify"] -->|"rules, values"| C["③ Placeholder loop<br/>entry per filled field"]
    B["② Document check<br/>uploaded + visible?"] -->|"yes / no"| C
    C -->|"entries"| D["④ Badges and report<br/>form + report tab"]
```

### Key concepts

```mermaid
flowchart LR
    RU["Extraction rule"] --> PE["Placeholder entry"]
    UD["Uploaded + visible document"] --> PE
```

| Concept | What it is, in one line | Example from the walkthrough | Stored in |
|---|---|---|---|
| Extraction rule | Field ← document label, per form type | corr_address ← Upload Correspondence Address Proof | `support_agents.json_fields["extraction_rules"]` |
| Report entry | One row per field: status, source document, value | address · extracted · Upload Address Proof | `investor_kycs.json_fields["extraction_results"]` |
| Placeholder entry | Entry for a field the agent did not read because it had a value | corr_address copied from Permanent | same, `value_source: "form"` |
| Uploaded + visible document | Document with a file whose upload field is not hidden by a form condition | Address Proof ✓; Correspondence Proof ✗ | `documents`, form custom field conditions |

#### Placeholder entry

- **What + why:** gives every configured field a badge even when the agent skipped it because it already had a value.
- **Does NOT cover:** fields with a cross-verify rule — their entries come from the cross-verify merge.
- **Rule (new):** created only for an uploaded + visible document; otherwise not created.
- **Not changed:** a placeholder already saved on the KYC stays (the loop skips fields that already have an entry).

```mermaid
sequenceDiagram
    participant Ag as Extractor run
    participant PL as Placeholder loop
    participant ER as extraction_results
    Ag->>PL: rule corr_address, value present
    PL->>PL: entry exists?
    PL->>PL: document uploaded and visible?
    alt yes
        PL->>ER: add entry
    else no
        PL->>PL: skip
    end
```

### Walkthrough: one example, start to finish

Setup: Growth Fund, IndividualKyc (Default) form. Rules: address ← "Upload Address Proof"; corr_address ← "Upload Correspondence Address Proof" (no cross-verify). Investor Ravi, new KYC.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Upload | Ravi uploads Address Proof only | ① extract run reads address | Permanent Address: **Extracted** |
| 2 | Form | Ravi edits Permanent Address | form copies it into corr_address | Both filled |
| 3 | Save | Ravi saves | ① verify run; ② proof missing; ③ skips | corr_address: **no badge** |
| 4 | Later | Ravi uploads the Correspondence proof, saves | ② proof present; ③ adds placeholder | corr_address: badge naming the proof |

What to notice:
- Row 3 is the fix: no entry credits the missing proof.
- Permanent Address (read by the agent) is untouched throughout.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Same test as extraction | Uploaded + visible, exactly as the extraction loop checks | [②](#-document-check) |
| New entries only | Saved entries are never touched | [③](#-placeholder-loop) |

### FAQ

| Question | Answer |
|---|---|
| Why not relabel instead of skip? | With no document there is nothing to credit |
| What about KYC 2063? | Its saved entry stays; out of scope |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    A["① KycDocExtractorAgent<br/>extract_and_populate /<br/>verify_saved_values"] -->|"rules, kyc"| C["③ store_extraction_results<br/>placeholder loop"]
    B["② documents.find(name)&.file<br/>+ conditional_field_hidden?"] -->|"Boolean"| C
    C -->|"extraction_results"| D["④ _extraction_indicator<br/>+ _details report tab"]
    click A "#-extractor-run"
    click B "#-document-check"
    click C "#-placeholder-loop"
    click D "#-badges-and-report"
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reused fill:#eeeeee,stroke:#777,color:#000
    class C mod
    class A,B,D reused
```

*① runs on upload (extract) and on Save (verify). ② existing checks, reused. ③ modified placeholder loop. ④ `_details.html.erb` tab visibility modified.*

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Extractor run | `KycDocExtractorAgent` via `KycDocExtractorJob` | Calls ③ with the rules | Upload / Re-extract / Save | — | [card](#-extractor-run) |
| ② | Document check | `investor_kyc.documents`, `conditional_field_hidden?` | Says if the rule's document counts | Per rule in ③ | Uploaded + visible | [card](#-document-check) |
| ③ | Placeholder loop | `store_extraction_results` | Adds or skips a placeholder | Each run | Entry or none | [card](#-placeholder-loop) |
| ④ | Badges and report | `_extraction_indicator.html.erb`, `_details.html.erb` | Render entries | Page load | — | [card](#-badges-and-report) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Inv as Investor
    participant IK as InvestorKycsController
    participant Ag as KycDocExtractorAgent
    participant V as Views
    Inv->>IK: PATCH update (Save)
    IK->>Ag: verify run (job)
    Ag->>Ag: placeholder loop, document check
    Ag-->>IK: extraction_results saved
    Inv->>V: GET edit
    V-->>Inv: badges (none for corr_address)
```

### Lifecycles

N/A — no stored status added or changed; an entry is either created or not.

### What users see

| At a glance | Change |
|---|---|
| KYC form badge | No new badge for a field whose rule's document is missing/hidden |
| Extraction Report › Extracted tab | No new row crediting a missing document |
| KYC show › Extraction Report tab (investor) | Tab now visible to the KYC's own investor |

Mockups: [proposal › What you see](proposal.md#what-you-see).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KYC edit form (badges) | form | unchanged | unchanged | unchanged | unchanged | n/a | n/a | unchanged | unchanged | unchanged |
| KYC show › Extraction Report | tab | unchanged | unchanged | unchanged | unchanged | counts follow entries | n/a | unchanged | unchanged | unchanged |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Placeholder only for an uploaded + visible document | Same checks the extraction loop already uses |
| D2 | Leave saved entries untouched | Smallest change; agreed scope |
| D3 | Extraction Report tab visible to the KYC's own investor | The banner link on the edit page points to it; investor should see what was extracted |

#### D1 — Placeholder needs the document

- **Problem:** KYC 2063 shows corr_address "Extracted" from "Upload Correspondence Address Proof", which was never uploaded.
- **Decision:** in the placeholder loop, skip unless `documents.find { name.strip == doc_label }&.file.present?` and not `conditional_field_hidden?(kyc, doc_label)`.
- **Why:**
  - Identical to the extraction loop's tests (document lookup and hidden-field skip).
  - With no document there is nothing to credit.
- **Not chosen:** keep the entry with source "—" — a badge with no meaning.
- **Where:** `KycDocExtractorAgent#store_extraction_results`.

#### D2 — Saved entries untouched

- **Problem:** KYCs processed before the fix already have wrong entries saved.
- **Decision:** do nothing about them; the guard only affects entries the loop would newly create.
- **Why:** agreed scope — fix the cause, not old data.
- **Not chosen:** remove stale entries on the next run, or a rake task — out of scope.
- **Where:** `KycDocExtractorAgent#store_extraction_results` (existing `next if existing_by_field[tf]` stays first).

#### D3 — Extraction Report tab visible to the KYC's investor

- **Problem:** the edit-page banner shows "View Extraction Report" to investors, but the show page's tab was hidden from them (`!current_user.curr_role_investor?`).
- **Decision:** allow the tab when `current_user.entity_id == investor.investor_entity_id` (the KYC's own investor).
- **Why:** the investor uploaded the documents and sees the badges; they should be able to see the full report.
- **Not chosen:** hide the "View Extraction Report" link for investors — they still have extraction results they should review.
- **Where:** `investor_kycs/_details.html.erb`, `show_extraction_report` guard.

### FAQ

| Question | Answer |
|---|---|
| Does this change Send To Fund / verification state? | No — only whether a new entry is created |
| Can an affected KYC be fixed by hand? | Yes, by a developer clearing that entry from `extraction_results` — not part of this change |

---

## 3. One card per box

### ① Extractor run

- Existing extract and verify runs; both call `store_extraction_results` with `rules`. Unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| Run orchestration | KYC, rules | calls ③ |

**Worked examples:** H1, H2, E1.

| Question | Answer |
|---|---|
| Both extract and verify runs? | Yes — same method (E1 covers both) |

### ② Document check

- Reused tests, no new method.

| Owns | Reads / receives | Produces |
|---|---|---|
| — | `investor_kyc.documents` (loaded), `form_type.form_custom_fields` | Boolean |

**Worked examples:** E1, E2, X1.

| Question | Answer |
|---|---|
| Name match? | Same as extraction: `doc.name.to_s.strip == doc_label` |

### ③ Placeholder loop

| Owns | Reads / receives | Produces |
|---|---|---|
| Add / skip placeholder | rules, ②, existing entries | `extraction_results` |

```mermaid
flowchart TD
    R["rule (field, doc)"] --> H{"entry<br/>exists?"}
    H -- "yes" --> S["skip"]
    H -- "no" --> V{"field has<br/>a value?"}
    V -- "no" --> S
    V -- "yes" --> D{"doc uploaded<br/>and visible?"}
    D -- "no" --> S
    D -- "yes" --> A["add entry"]
```

**Worked examples:** H2, E1, E2, E3, E4, X1.

| Question | Answer |
|---|---|
| Blank field, document missing? | Nothing added, as today (E3) |
| Entry already saved? | Skipped, as today (E4) |

### ④ Badges and report

- Unchanged views; they render whatever entries exist.

| Owns | Reads / receives | Produces |
|---|---|---|
| Rendering | `extraction_results` | badges, report rows |

**Worked examples:** E1.

| Question | Answer |
|---|---|
| Any view change? | No |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace ai_support_agents {
        class KycDocExtractorAgent {
            <<service>>
            -store_extraction_results()
            -conditional_field_hidden?()
        }
    }
```

### Data model and schema changes

N/A — no tables or columns change; entries keep their shape.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | `store_extraction_results(kyc, extracted, xv, freshness, validation, rules, compared:)` (unchanged) | ③ writes `json_fields` only |
| ② → ③ | `documents.find { name.strip == label }&.file.present?`, `conditional_field_hidden?(kyc, label)` | read-only |
| ③ → ④ | entry hashes in `extraction_results` | views never write |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| None added, changed or suppressed | — | Investors: none; internal users: none | — | — | — | — |

- Both audiences considered: the change only decides whether a badge entry is created.

### Cross-cutting concerns

- **Transactions and queries:** N/A — entries are written by the existing locked saves (`save_extraction`, `KycVerificationStore.finish_run`).
- **Exception handling:** N/A — no new failure path.
- **Performance:**

| Page / frame / job | Rows | Queries budget | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| Extract / verify job (placeholder loop) | ~20 rules | +0 | `documents` and `form_custom_fields` already loaded in the run | no per-rule query |

### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| 1 Pack boundaries | Change stays in ai/support_agents | — | ③ |
| 2 Thin controllers | No controller change | — | — |
| 3 Single responsibility | One guard in one loop | — | ③ |
| 4 Reuse before add | Extraction loop's document lookup and `conditional_field_hidden?` | `extract_and_populate` | ②③ |
| 5 Configuration as data | not needed — no switch | — | — |
| 6 State machines | not needed — no status column | — | — |
| 7 Append-only audit | not needed — derived badge data | — | — |
| 8 Background work | unchanged job | `KycDocExtractorJob` | ① |
| 9 Notifications | not needed | — | — |
| 10 UI | no view change | — | ④ |
| 11 Queries | no new queries | — | ③ |
| 12 AI | no new LLM calls | — | — |
| 13 Rollout | ships for all extractor-enabled entities | — | — |
| 14 YAGNI / DRY | no new helper | — | ③ |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | No action added | — | — |
| 2 | Tenant isolation | Reads the KYC's own documents | ② | — |
| 3 | Mass assignment | N/A — no params | — | — |
| 4 | No code from data | N/A — `doc_label` compared as a string only | ③ | — |
| 5 | Injection | N/A — no SQL or HTML added | — | — |
| 6 | Background jobs | Unchanged job | ① | — |
| 7 | Files | Reads file presence only | ② | — |
| 8 | AI / LLM | N/A — no new prompts | — | — |
| 9 | Webhooks, tokens | N/A | — | — |
| 10 | Rate limiting | N/A | — | — |
| 11 | Audit and logging | N/A — no sensitive change | — | — |
| 12 | Verification | Brakeman clean | — | CI |
| 13 | Stored paths | N/A | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Endpoint enforcement | N/A — no control | — | — |
| 17 | Impersonation | N/A | — | — |
| 18 | Second person on money | N/A | — | — |
| 19 | Verification flags | N/A — no flags written | — | — |
| 20 | Security events | N/A | — | — |
| 21 | PII and secrets | N/A — no new logging or columns | — | — |
| 22 | Emails that carry access | N/A | — | — |
| 23 | Front end | N/A — no view change | — | — |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

Shared setup: Growth Fund with the KycDocExtractorAgent; IndividualKyc form type; rules address ← "Upload Address Proof", corr_address ← "Upload Correspondence Address Proof"; LLM stubbed; no saved extraction entries unless stated.

**Happy path**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Agent read the value | corr_address blank, proof uploaded, LLM returns an address | extraction runs | entry "extracted" crediting the proof | Value read by the agent | kyc_extraction_report_sources |
| H2 | Proof uploaded, field filled | corr_address filled, proof uploaded | extraction runs | entry crediting the proof (as today) | Rule's document uploaded and field already filled | kyc_extraction_report_sources |

**Edge cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Proof not uploaded | corr_address filled, no proof | extraction runs | no corr_address entry | Rule's document not uploaded | kyc_extraction_report_sources |
| E2 | Proof field hidden | corr_address filled, proof field hidden by condition, file present | extraction runs | no corr_address entry | Rule's upload field hidden by a condition | kyc_extraction_report_sources |
| E3 | Blank field, no proof | corr_address blank, no proof | extraction runs | no entry | Rule's document not uploaded | kyc_extraction_report_sources |
| E4 | Saved entry left alone | saved corr_address entry crediting the proof; no proof | extraction runs | saved entry unchanged | A report entry names only a document the KYC has (requirement text) | kyc_extraction_report_sources |

**Error cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Rule names a document label not on the form | rule doc_label "Old Proof" with no matching document; field filled | extraction runs | no entry, no error | Rule's document not uploaded | kyc_extraction_report_sources |

### Testing

- Cucumber only: new `features/kyc/kyc_extraction_report_sources.feature`; reuse `kyc_doc_extractor_agent_steps.rb` (agent, rules, documents, LLM stub); add steps for "results have / have no entry for" and seeding a saved entry.
- Regression: `kyc_doc_extractor_agent.feature`, `kyc_doc_extractor_indicators.feature`.
- Traceability: each scenario has a `# <ID> — …` comment; the code guard names E1/E2/X1.

### Risks and open questions

- Risk: KYCs already showing the wrong badge keep it → accepted scope; a developer can clear one by hand if asked.
- No open questions.

### Post-deploy steps

None — code-only change; saved entries are not touched.

### FAQ

| Question | Answer |
|---|---|
| Does CKYC-filled data behave the same? | Yes — any value already on the form is treated the same way |
| Is the verify-on-save flow affected? | Only through fewer wrong entries; its gate logic is unchanged |
