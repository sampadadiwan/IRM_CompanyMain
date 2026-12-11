# KYC Doc Extractor Enhancements — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Explain the design with mermaid diagrams and tables. Put real class, method,
> table and path names inside the diagrams and tables instead of pasting code blocks.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Config UI](#-config-ui)
  - [② Extraction pipeline](#-extraction-pipeline)
  - [③ Cross-verification step](#-cross-verification-step)
  - [④ Freshness check step](#-freshness-check-step)
  - [⑤ Results storage](#-results-storage)
  - [⑥ Field indicators](#-field-indicators)
  - [⑦ Processing progress indicator](#-processing-progress-indicator)
  - [⑧ Banner cleanup](#-banner-cleanup)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Architecture and design patterns](#architecture-and-design-patterns)
  - [Security](#security)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Extends `KycDocExtractorAgent` with three new pipeline steps: **document validation** (verify each document matches its label before extraction), **cross-document verification** (compare the same field from two documents), and **freshness checking** (validate document age against a configurable limit).
- Document validation is combined into the same LLM call as extraction — zero additional calls.
- Stores extraction + verification results in `InvestorKyc.json_fields["extraction_results"]` and renders **inline field indicators** (🟢/🟡/🔴) on the KYC edit form.
- Follows the existing pattern of the `KycOnboardingAgent`'s freshness sub-rows and the `KycDocExtractorAgent`'s per-form-type config UI.

### The idea in one picture

```mermaid
flowchart LR
    A["① Config UI<br/>Admin sets extraction +<br/>validation + cross-verify +<br/>freshness rules"] -- "rules JSON" --> B
    B["② Extraction Pipeline<br/>Validates + extracts values<br/>from primary documents"] -- "extracted values" --> C
    B -- "extracted values" --> D
    C["③ Cross-Verification<br/>Compares field across<br/>two documents"] -- "match / mismatch" --> E
    D["④ Freshness Check<br/>Checks document age<br/>against configured limit"] -- "fresh / stale" --> E
    E["⑤ Results Storage<br/>Saves extraction +<br/>verification outcomes"] -- "stored results" --> F
    F["⑥ Field Indicators<br/>Renders badges on<br/>the KYC form"]
    G["⑦ Progress Indicator<br/>Real-time processing<br/>updates via Turbo Stream"]
    B -.-> G
    C -.-> G
    D -.-> G
```

### Key concepts

```mermaid
flowchart TD
    ER["Extraction Rule"] --> |"primary doc"| EX["Extraction"]
    ER --> |"cross-verify doc"| CV["Cross-Verification"]
    ER --> |"max age months"| FC["Freshness Check"]
    EX --> |"value + source"| XR["Extraction Result"]
    CV --> |"match / mismatch"| XR
    FC --> |"fresh / stale"| XR
    XR --> |"per-field status"| FI["Field Indicator"]
```

**Glossary:**

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| Extraction Rule | Config entry: doc label → prompt → target field | "PAN Card" → "Extract PAN" → "PAN" | `SupportAgent.json_fields["extraction_rules"]` |
| Validate Documents | Top-level toggle: verify each document matches its label before extraction | validate_documents: true | `SupportAgent.json_fields["validate_documents"]` |
| Cross-Verify Rule | Extension to extraction rule: second doc + prompt | cross_verify_doc: "CML", cross_verify_prompt: "Extract PAN" | Same JSON, additional keys on the rule hash |
| Freshness Rule | Extension to extraction rule: age limit | check_freshness: true, max_age_months: 6 | Same JSON, additional keys on the rule hash |
| Extraction Result | Per-field outcome of running the pipeline | PAN: verified, primary=ABCDE1234F, xv=ABCDE1234F | `InvestorKyc.json_fields["extraction_results"]` |
| Field Indicator | Coloured badge rendered next to a form field | 🟢 Verified / 🟡 Warning / 🔴 Mismatch / 🔴 Invalid Doc | Derived from extraction results at render time |

#### Document Validation

- Verifies that each uploaded document actually matches its label (e.g., "is this really a PAN card?")
- **Two paths depending on whether the document has extraction rules:**
  - **With extraction rules** — validation is combined into the same LLM call as extraction (zero additional cost). The prompt asks the LLM to first validate then extract.
  - **Without extraction rules** — a standalone validation-only LLM call is made (one call per document). This ensures ALL uploaded documents are validated when the toggle is on.
- Controlled by a **single top-level toggle** (`validate_documents: true`) on the agent config — not per-rule
- Uses the document label as context: `"This document is labeled as 'Upload Tax ID'. Based on its contents, does it match this label?"`
- Reuses the same approach as `KycOnboardingAgent#validate_single_document` default prompt
- If validation fails, extracted values are still stored but all fields from that document get a red "Invalid Doc" badge. Validation-only results (no extraction fields) also appear in the results array.
- One validation per unique document (grouped like extraction — Upload Tax ID validated once even if 2 rules use it)

#### Cross-Verification

- Compares the same logical value extracted from two uploaded documents via two separate LLM calls
- Only runs when the extraction rule has `cross_verify_doc` set (XV prompt is optional — falls back to extraction prompt)
- Comparison is case-insensitive, whitespace-trimmed
- Does NOT compare extracted value against the form field — that is KycOnboardingAgent's `check_field_to_document_consistency`
- If the cross-verify document is not uploaded, the step is silently skipped

```mermaid
sequenceDiagram
    participant P as Primary Doc
    participant LLM as LLM
    participant XV as Cross-Verify Doc
    P->>LLM: Extract PAN from PAN Card
    LLM-->>P: ABCDE1234F
    XV->>LLM: Extract PAN from CML
    LLM-->>XV: ABCDE1234F
    Note over P,XV: Compare: match → verified
```

#### Freshness Check

- Asks the LLM to extract the issue/certification date from the document
- Compares against `today - max_age_months`
- Falls back to upload date if LLM cannot determine a date
- One check per unique document label — not per rule (multiple rules sharing a doc get one check)

### Walkthrough: one example, start to finish

**Setup:** Entity "Growth Fund" with KycDocExtractorAgent enabled. IndividualKyc form type with 3 extraction rules configured:

| Rule | Doc Label | Target Field | Cross-Verify | Freshness |
|---|---|---|---|---|
| R1 | PAN Card | PAN | CML | — |
| R2 | Address Proof | address | — | 6 months |
| R3 | CML | bank_account_number | Cancelled Cheque | — |

Investor "ABC Corp" has a KYC with no documents uploaded yet.

**Phase 1 — Upload, validation, and extraction (combined LLM call):**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | RM opens KYC edit | Doc-first wizard shown (no docs yet) | ① loads rules from config | Upload page |
| 2 | RM uploads PAN Card, Address Proof, CML, Cancelled Cheque | Documents saved | Files attached to KYC | 4 docs uploaded |
| 3 | RM clicks "Continue to Fill Form →" | Redirect to processing spinner | ② groups rules by doc_label: PAN Card(R1), Address Proof(R2), CML(R3) | Spinner page |
| 4 | — | LLM validates PAN Card ("does this match Upload Tax ID?") + extracts PAN → "ABCDE1234F" | ② single call: validate + extract | PAN Card valid, PAN extracted |
| 5 | — | LLM validates Address Proof + extracts address → "123 MG Road" | ② single call: validate + extract | Address Proof valid, address extracted |
| 6 | — | LLM validates CML + extracts bank account → "1234567890" | ② single call: validate + extract | CML valid, bank account extracted |

**Phase 2 — Cross-verification:**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 7 | — | PAN: extract from CML → "ABCDE1234F" | ③ calls `extract_json_from_document` for cross-verify | PAN cross-verify value |
| 8 | — | PAN: compare "ABCDE1234F" == "ABCDE1234F" | ③ case-insensitive trim compare | **Match → verified** |
| 9 | — | Bank: extract from Cancelled Cheque → "9876543210" | ③ calls `extract_json_from_document` for cross-verify | Bank cross-verify value |
| 10 | — | Bank: compare "1234567890" ≠ "9876543210" | ③ case-insensitive trim compare | **Mismatch** |

**Phase 3 — Freshness:**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 11 | — | Address Proof: extract date → "2026-04-15" | ④ LLM date extraction | Date found: 7.5 months ago |
| 12 | — | Address Proof: 7.5 months > 6 month limit | ④ compares age vs max_age_months | **Stale** |

**Phase 4 — Write and display:**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 13 | — | Write PAN, address, bank_account to KYC | ⑤ writes to DB columns / json_fields | Fields pre-filled |
| 14 | — | Store extraction_results with all statuses | ⑤ saves to `json_fields["extraction_results"]` | Results persisted |
| 15 | RM sees form | PAN: 🟢 Verified, Address: 🟡 Warning (stale), Bank: 🔴 Mismatch | ⑥ renders indicators from results | Form with indicators |

**What the RM sees:**

```
┌──────────────────────────────────────────────────────────────┐
│  ┌── ✅ 3 fields extracted · 🔴 1 mismatch · 🟡 1 warning ─┐│
│                                                              │
│  PAN            [ABCDE1234F          ]  🟢 Verified          │
│  Address        [123 MG Road         ]  🟡 Warning           │
│  Bank Account   [1234567890          ]  🔴 Mismatch          │
└──────────────────────────────────────────────────────────────┘
```

**Failure path — RM corrects the mismatch:**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 16 | RM clicks 🔴 on Bank Account | Tooltip: "CML: 1234567890 / Cancelled Cheque: 9876543210" | ⑥ renders tooltip from results | RM sees both values |
| 17 | RM checks the cancelled cheque, corrects to 9876543210 | RM edits the field | — | Field updated |
| 18 | RM submits KYC | Normal submission | Indicator tooltip notes "manually edited" | KYC submitted |

**What to notice:**
- Cross-verification runs only for rules with `cross_verify_doc` configured — R2 (address) skips it
- Freshness runs only for rules with `check_freshness` — R1, R3 skip it
- The mismatch does NOT block submission — the RM corrects and moves on
- Each unique document triggers one LLM call for extraction + one for cross-verify (if configured) + one for freshness date (if configured)

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Extend, don't replace | New steps added to existing pipeline; existing extraction unchanged | [② Extraction pipeline](#-extraction-pipeline) |
| Config as data | Cross-verify and freshness are optional JSON keys on existing rule hashes | [① Config UI](#-config-ui) |
| Results in json_fields | No new table; extraction results stored alongside the KYC | [⑤ Results storage](#-results-storage) |
| Indicators are advisory | Badges inform but never block editing or submission | [⑥ Field indicators](#-field-indicators) |
| Batch by document | One LLM call per document, not per rule | [② Extraction pipeline](#-extraction-pipeline) |
| Freshness reuses pattern | Same approach as KycOnboardingAgent freshness, different trigger point | [④ Freshness check step](#-freshness-check-step) |

**FAQ:**

| Question | Answer |
|---|---|
| Why not merge into KycOnboardingAgent? | The two agents serve different moments: DocExtractor runs at upload time (pre-fill with validation), Onboarding runs post-submission (audit). Merging them would conflate pre-fill and audit flows and break the existing doc-first wizard. |
| Why combine validation with extraction instead of a separate step? | The document is already loaded and sent to the LLM for extraction. Adding validation to the same prompt costs zero additional LLM calls. The Onboarding Agent uses separate calls because it doesn't extract in the same step. |
| Why a single toggle instead of per-rule validation? | Validation checks if the document matches its label — this is a document-level check, not a field-level one. A single toggle keeps the config simple and avoids redundant checkboxes across rules sharing the same document. |
| Why json_fields instead of a new table? | Extraction results are per-KYC, write-once-per-run, and queried only when rendering the form. A new table adds migration complexity for no query benefit. |
| What about the ~40 fields from the client? | Those are config entries, not code changes. The admin adds them as extraction rules in the config UI. |

---

## 2. The same picture with real names

```mermaid
flowchart LR
    A["① _kyc_doc_extractor_config.html.erb<br/><i>Config partial + Stimulus controller</i>"]
    B["② KycDocExtractorAgent#extract_and_populate<br/><i>Groups rules, calls LLM per doc</i>"]
    C["③ KycDocExtractorAgent#cross_verify_fields<br/><i>NEW: extracts from 2nd doc, compares</i>"]
    D["④ KycDocExtractorAgent#check_freshness<br/><i>NEW: LLM date extraction + age compare</i>"]
    E["⑤ KycDocExtractorAgent#store_extraction_results<br/><i>NEW: writes to json_fields</i>"]
    F["⑥ _extraction_indicators partial<br/><i>NEW: renders badges + tooltips</i>"]

    A -- "json_fields config" --> B
    B -- "primary values" --> C
    B -- "primary values" --> D
    C -- "verification status" --> E
    D -- "freshness status" --> E
    E -- "extraction_results JSON" --> F

    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef modified fill:#fff3e0,stroke:#ef6c00,color:#000
    classDef reused fill:#f5f5f5,stroke:#9e9e9e,color:#000

    class C,D,E,F new
    class A,B modified
```

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Config UI | `_kyc_doc_extractor_config.html.erb`, `kyc_doc_extractor_config_controller.js` | Renders per-form-type rule tables with new X-V and freshness columns | Admin edits agent config | Which rules have cross-verify / freshness enabled | [Card ①](#-config-ui) |
| ② | Extraction + Validation | `KycDocExtractorAgent#extract_and_populate` | Groups rules by doc_label, validates + extracts via LLM per doc, writes values to KYC | `KycDocExtractorJob` via doc-first flow or manual trigger | Which fields to extract, whether to validate, overwrite mode | [Card ②](#-extraction-pipeline-with-validation) |
| ③ | Cross-verify | `KycDocExtractorAgent#cross_verify_fields` (NEW) | For rules with cross-verify, extracts from 2nd doc and compares | After extraction, within same job | Match vs mismatch per field | [Card ③](#-cross-verification-step) |
| ④ | Freshness | `KycDocExtractorAgent#check_freshness` (NEW) | For rules with freshness, extracts doc date and compares to age limit | After extraction, within same job | Fresh vs stale per document | [Card ④](#-freshness-check-step) |
| ⑤ | Storage | `KycDocExtractorAgent#store_extraction_results` (NEW) | Writes per-field extraction + verification + freshness results to json_fields | After cross-verify and freshness | — (pure storage) | [Card ⑤](#-results-storage) |
| ⑥ | Indicators | `_extraction_indicators` partial, `extraction_indicator_controller.js` | Renders coloured badges + tooltips next to form fields | KYC edit page load, when extraction_results exist | Badge colour from result status | [Card ⑥](#-field-indicators) |

### One run, end to end

```mermaid
sequenceDiagram
    participant RM as RM (Browser)
    participant C as Controller
    participant J as KycDocExtractorJob
    participant A as KycDocExtractorAgent
    participant LLM as LLM Service
    participant DB as InvestorKyc

    RM->>C: POST doc_first_upload (with documents)
    C->>DB: Save uploaded documents
    C->>J: Enqueue KycDocExtractorJob
    C-->>RM: Redirect to processing spinner

    J->>A: run(investor_kyc)
    A->>A: rules_for(investor_kyc)
    A->>A: group rules by doc_label

    loop Each primary document
        alt validate_documents enabled
            A->>LLM: validate + extract_json_from_document(doc, fields)
            LLM-->>A: document_valid + extracted values
        else validation disabled
            A->>LLM: extract_json_from_document(doc, fields)
            LLM-->>A: extracted values
        end
    end

    A->>A: write_field for each extracted value

    loop Each rule with cross_verify_doc
        A->>LLM: extract_json_from_document(xv_doc, xv_prompt)
        LLM-->>A: cross-verify value
        A->>A: compare primary vs cross-verify
    end

    loop Each unique doc with check_freshness
        A->>LLM: extract document date
        LLM-->>A: document date
        A->>A: compare age vs max_age_months
    end

    A->>DB: Save extraction_results to json_fields
    A->>DB: Save KYC field values
    J-->>C: Job complete

    RM->>C: GET edit (redirected from spinner)
    C-->>RM: Form with extraction indicators
```

### Lifecycles

**Extraction Result Status** (derived, not stored as a state machine — computed per field from results):

```mermaid
stateDiagram-v2
    [*] --> extracted : LLM returned value
    extracted --> verified : cross-verify matched
    extracted --> mismatch : cross-verify differed
    extracted --> extracted : no cross-verify rule
    
    state freshness <<choice>>
    extracted --> freshness
    verified --> freshness
    mismatch --> freshness
    freshness --> stale : doc age > limit
    freshness --> fresh : doc age ≤ limit
```

- Status is **derived** each time from the stored result hash — not a persisted state column
- A field can have BOTH a cross-verify status (verified/mismatch) AND a freshness status (fresh/stale)
- The indicator colour picks the worst: mismatch > stale > verified/extracted

### What users see

**At a glance:**

| Screen | What changes |
|---|---|
| Agent config edit (`_kyc_doc_extractor_config.html.erb`) | Same per-rule layout with per-document pagination (Previous/Next). New: Validate Documents toggle (top-level). Existing: Cross-Verify checkbox + XV doc + XV prompt sub-row per rule, Doc Age Limit per rule |
| KYC edit form (`_form.html.erb`) | New: summary banner + inline indicator badges + tooltip popovers |
| Doc-first wizard (`doc_first_for_edit.html.erb`) | Unchanged — extraction triggers after upload as before |

**Screen standards:**

| Screen | Kind | Copies | Turbo | Actions |
|---|---|---|---|---|
| Agent config — new rule columns | Existing config partial | `_kyc_onboarding_config.html.erb` freshness sub-rows | No frames — same full-page form | Save button (existing) |
| KYC form — indicators | Existing form partial | No existing indicator pattern — new partial | No frame — indicators rendered server-side in form | Tooltip via Stimulus popover |

**Main journey — RM reviews form with indicators:**

```
 ①                        ②                            ③
 Summary banner           Field with indicator          Tooltip on click
 ┌────────────────────┐   ┌──────────────────────┐     ┌──────────────────────┐
 │ ✅ 3 extracted     │   │ PAN [ABCDE1234F] 🟢  │ --> │ PAN Card: ABCDE1234F │
 │ 🔴 1 mismatch     │   │                      │     │ CML:      ABCDE1234F │
 │ 🟡 1 warning      │   │                      │     │ ✅ Verified           │
 └────────────────────┘   └──────────────────────┘     └──────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| 1 | Opens KYC edit after extraction | Summary banner with counts (① above) |
| 2 | Scans form fields | Each extracted field has a coloured badge (② above) |
| 3 | Clicks a badge | Tooltip with source document(s) and values (③ above) |
| 4 | Edits a mismatched field | Badge stays; tooltip notes "manually edited" |
| 5 | Submits | Normal submission — no blocking |

### Design decisions

**At a glance:**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Store results in json_fields, not a new table | Per-KYC, write-once-per-run, no cross-KYC queries needed |
| D2 | Indicators rendered server-side | No JS complexity for badge rendering; Stimulus only for tooltip popover |
| D3 | Freshness date via LLM, fallback to upload date | Documents vary too much for regex; upload date is a reliable fallback |
| D4 | Comparison is case-insensitive, whitespace-trimmed | PAN "ABCDE 1234F" and "abcde1234f" are the same value |
| D5 | One LLM call per document, not per rule | Rules sharing a doc are batched — the existing `extract_and_populate` pattern |
| D6 | Cross-verify batched by cross-verify doc | Multiple rules cross-verifying against the same doc share one LLM call |
| D7 | Validation combined with extraction | Zero additional LLM calls — validation added to the extraction prompt, not a separate call |
| D8 | Per-document paginated config UI | Per-rule layout (Prompt | Target | XV sub-row | Freshness sub-row) paginated by document with Previous/Next navigation; scales to 40+ rules across 10 documents without a wall of content |
| D9 | No Document dropdown in rule rows | The document context is implicit from the per-document page card header — a per-row dropdown was redundant and confusing (user could select a different document than the page they're on) |
| D10 | Re-extract button on banner + show page (unverified only) | After the initial doc-first extraction, there was no way to re-run extraction when documents are replaced. The existing `extract_docs_data` controller action was a dead endpoint with no UI trigger. Added in two places: (1) the extraction summary banner on the edit form, and (2) the KYC Actions dropdown on the show page. Both are gated to unverified KYCs only — once a KYC is verified, re-extraction is blocked to prevent overwriting reviewed data. |
| D11 | Previous button on KYC form wizard steps | The KYC edit form wizard only had a "Next" button — users could not navigate backward between steps (Identity → Address & Bank → Documents & Other). The wizard controller already supported `.prevBtn` class but the buttons were never rendered. Added "Previous" buttons on steps 2+ so users can move back and forth. No validation on back navigation (the step being left already passed validation to reach it). |

#### D1: Results in json_fields

- **Problem:** Where to store per-field extraction + verification outcomes?
- **Decision:** `InvestorKyc.json_fields["extraction_results"]` — a JSON array of per-field result hashes
- **Why:**
  - Results are per-KYC, written once per extraction run, read only when rendering the form
  - No need to query across KYCs ("show all mismatches across all KYCs") — that would be a dashboard feature for a future phase
  - json_fields is already used for custom field values and agent-specific data
  - No migration required
- **Not chosen:** A new `extraction_results` table — adds migration, model, association, and query overhead for data that is always loaded alongside the KYC anyway
- **Where:** `KycDocExtractorAgent#store_extraction_results`, `InvestorKyc`

#### D2: Server-side indicators

- **Problem:** How to render indicator badges on the KYC form?
- **Decision:** A shared partial `_extraction_indicator` renders the badge HTML inline next to each field input, using extraction results loaded at form render time
- **Why:**
  - No JS needed for badge rendering — simple ERB conditional
  - Tooltip interaction (click to show details) uses a minimal Stimulus controller
  - Server-side rendering matches the existing form pattern (no client-side data fetching)
- **Not chosen:** Client-side rendering via Turbo Stream — adds latency, complexity, and a separate endpoint for no benefit since results are already loaded
- **Where:** `_extraction_indicator.html.erb` partial, called from `_form.html.erb`

#### D3: LLM date extraction for freshness

- **Problem:** How to determine a document's date for freshness checking?
- **Decision:** Ask the LLM to extract the issue/certification date from the document content; fall back to `document.created_at` (upload timestamp)
- **Why:**
  - Document dates vary widely (issue date, certification date, board resolution date, notarisation date)
  - Regex parsing would need per-document-type patterns and would miss many formats
  - The LLM already reads the document for extraction — one additional prompt field is cheap
  - Upload date is a reasonable fallback and always available
- **Not chosen:** Manual date entry by RM — defeats the purpose of automation
- **Where:** `KycDocExtractorAgent#check_freshness`

#### D4: Case-insensitive comparison

- **Problem:** How to compare values extracted from two documents?
- **Decision:** Downcase, strip whitespace, then string equality
- **Why:**
  - PAN cards may format as "ABCDE 1234F" while CML shows "ABCDE1234F"
  - Bank account numbers may have leading zeros or spaces
  - Simple string comparison after normalisation catches the vast majority of genuine matches
- **Not chosen:** Fuzzy matching (Levenshtein distance) — introduces false positives; a genuine mismatch should surface as a mismatch
- **Where:** `KycDocExtractorAgent#cross_verify_fields`

**FAQ:**

| Question | Answer |
|---|---|
| Can an admin configure cross-verify without extraction? | No — cross-verify is an extension of an extraction rule. You need a primary extraction rule to cross-verify. |
| What if the same target_field has two rules (different docs)? | target_field must be unique per form type (existing validation). The admin chooses one primary doc per field. |
| Does re-extraction keep old results for fields NOT in the new run? | Yes — re-extraction merges with existing results. Fields that are re-extracted get updated entries; fields that were skipped (e.g., blank_only mode, already has a value) retain their prior extraction metadata. This preserves indicator badges for all previously-extracted fields even when re-running in blank_only mode. In "always" overwrite mode, all fields are re-extracted so the merge is effectively a full replace. |

---

## 3. One card per box

### ① Config UI

**What it is:** The agent config partial and Stimulus controller, redesigned with a document-centric layout.

| Owns | Reads/receives | Produces |
|---|---|---|
| Document cards, field tables, toggle show/hide | `SupportAgent.json_fields` | Updated `json_fields` on save |

**Layout — per-document paginated rules (replaces single flat table):**

The old layout was a single flat table of all rules across all documents. With 40+ rules across 10 documents, this became a long wall of repetitive rows.

The new layout adds **pagination by document** — one page per known document (standard uploads + File-type FormCustomFields), navigated with Previous/Next buttons. Each page shows that document's rules in the original per-rule format:

```
┌──────────────────────────────────────────────────────────────┐
│  IndividualKyc [Default]                          [+ Add Rule] │
│                                                              │
│  📄 Upload Tax ID           [◀ Previous] Doc 1 of 5 [Next ▶]│
│  2 rules configured                                          │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │  #  │ Extraction Prompt             │ Target Field │ [×] │ │
│  │  1. │ Extract the PAN number...     │ PAN          │     │ │
│  │  ☐ Cross-Verify — compare with another doc   [CML ▼]     │ │
│  │    [Extract PAN from this CML document...               ] │ │
│  │  ☐ Doc Age Limit — max document age          [6] mo.      │ │
│  │───────────────────────────────────────────────────────────│ │
│  │  2. │ Extract the full name...      │ full_name    │     │ │
│  │  ☐ Cross-Verify — compare with another doc                │ │
│  │  ☐ Doc Age Limit — max document age                       │ │
│  └──────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────┘
```

Key differences from old layout:
- **Pagination by document** — one page per known document, Previous/Next buttons navigate (inline with document heading). Only one page visible at a time — no wall of content.
- **Page title** — each page shows the document name as heading with rule count.
- **Rule numbering** — each rule within a document page is numbered sequentially (1., 2., 3., ...). Numbers update dynamically when rules are added or removed.
- **No Document dropdown** — the document context is implicit from the page card header (D9). Each rule row has: # | Extraction Prompt | Target Field | [×], with Cross-Verify and Doc Age Limit sub-rows below.
- **Inline help text** — Cross-Verify and Doc Age Limit sub-rows show help text inline next to the checkbox label (e.g., "Cross-Verify — compare with another doc"), not on a separate line below. Saves vertical space.
- **Cross-verify is per-rule opt-in** — checkbox below each rule row. When checked, reveals XV doc dropdown + XV prompt textarea. This is opt-in because each XV doc group costs an additional LLM call.
- **Cross-verify prompt textarea** — wider textarea (rows="2") for the XV extraction prompt, spanning full width of the sub-row. The admin can specify a different prompt for extraction from the XV document. Falls back to the extraction prompt if left blank.
- **Freshness is per-rule** — Doc Age Limit checkbox + max_age_months input, with help text inline next to the checkbox.
- **"+ Add Rule"** adds a new rule to the currently visible document page (doc_label is set from the page's data attribute).

**Top-level settings (above the document pages):**
- Overwrite Mode dropdown (existing)
- Validate Documents checkbox (new)

**Changes to Stimulus controller:**
- `syncConfig()` reads rule rows from all document pages (not just visible), deriving `doc_label` from each row's containing `[data-doc-page]` element's `data-doc-label` attribute (not from a per-row dropdown). Produces the same `extraction_rules` JSON shape (backward compatible).
- New target: `docsContainer` replaces `rulesBody` — holds `[data-doc-page]` elements with pagination
- Actions: `addRule` (appends to current page), `removeRule`, `toggleCrossVerify`, `toggleFreshness`, `prevDocument`, `nextDocument`

**Top-level config keys (in `SupportAgent.json_fields`):**

| Key | Type | Required | Default |
|---|---|---|---|
| `overwrite_mode` | string | No | `"blank_only"` |
| `validate_documents` | boolean | No | false |
| `extraction_rules` | object | Yes | `{}` |

**Rule JSON shape after enhancement (per rule in `extraction_rules`):**

| Key | Type | Required | Default |
|---|---|---|---|
| `doc_label` | string | Yes | — |
| `prompt` | string | Yes | — |
| `target_field` | string | Yes | — |
| `cross_verify_doc` | string | No | null (absent) |
| `cross_verify_prompt` | string | No (optional — defaults to `prompt` if blank) | null (absent) |
| `check_freshness` | boolean | No | false (absent) |
| `max_age_months` | integer | No | null (absent) |

**FAQ:**

| Question | Answer |
|---|---|
| Why use dropdowns for document labels? | Both Document Label and Cross-Verify Document use `<select>` dropdowns populated from standard upload fields (Tax ID, Address Proof, Correspondence Address Proof) plus File-type FormCustomFields for the form type. This prevents label mismatch errors where the config value doesn't match the actual document name in the database. |
| Can a document be both a primary source and a cross-verify source? | Yes — CML can be a primary doc for bank_account_number and a cross-verify doc for PAN. |
| Why is cross-verify opt-in per rule? | Each cross-verify doc group costs an additional LLM call. The admin should consciously opt in per rule. Not every rule needs cross-verification (e.g., address extracted from address proof may not appear in any other document). |
| Why have a separate XV prompt? | The extraction prompt is written for the primary document ("Extract the PAN from this PAN card"). The XV document may be different (e.g., CML), so the admin may need a different prompt ("Extract the PAN from this CML"). If left blank, the extraction prompt is reused as a sensible default. |
| Why paginate by document? | With 10+ documents and 40+ rules, a single flat table becomes a wall. Pagination groups rules by document and shows one page at a time. The admin focuses on one document, then navigates to the next. |

### ② Extraction pipeline (with validation)

**What it is:** The existing `extract_and_populate` method, extended with document validation.

| Owns | Reads/receives | Produces |
|---|---|---|
| Rules grouping, validation + extraction LLM calls, field writing | Rules from config, uploaded documents, `validate_documents` flag | Extracted values in KYC fields, validation results, raw extraction data for ③④⑤ |

**Flow (enhanced):**
1. `rules_for(investor_kyc)` reads extraction_rules from agent json_fields, keyed by form_type_id
2. Groups rules by `doc_label`
3. Per document group: finds the matching uploaded document by label
4. If `validate_documents` is enabled: **combines validation into the extraction prompt**. The LLM is asked to first verify the document matches its label, then extract the fields. Single LLM call per document.
5. Calls `extract_json_from_document(llm, doc, field_map)` — sends structured JSON prompt (now includes `document_valid` and `validation_note` in the response schema when validation is on)
6. Writes extracted values via `write_field` (DB column if exists, else json_fields)
7. Respects `overwrite_mode` (blank_only vs always)
8. After extraction, calls `cross_verify_fields` and `check_freshness` before saving

**Combined validation + extraction prompt (when validate_documents is on):**
```
First, verify: This document is labeled as "Upload Tax ID".
Based on its contents, does it match this label?

Then extract the following fields:
PAN: Extract the PAN number from this document...

Reply strictly in JSON:
{"document_valid": true/false, "validation_note": "short reason",
 "PAN": "ABCPS1234K"}
```

**Zero additional LLM calls** — validation piggybacks on the existing extraction call.

**FAQ:**

| Question | Answer |
|---|---|
| Does the extraction order change? | No. Validation + extraction run together per document, then cross-verify, then freshness. |
| What if validation fails? | Extracted values are still stored, but all fields from that document get a red "Invalid Doc" badge. Extraction is not blocked — the RM sees both the values and the warning. |
| Why not a separate LLM call for validation? | The document is already loaded for extraction. Combining saves one call per document. The Onboarding Agent uses separate calls because it doesn't extract in the same step. |

### ③ Cross-verification step

**What it is:** New method `cross_verify_fields` added to `KycDocExtractorAgent`.

| Owns | Reads/receives | Produces |
|---|---|---|
| Cross-verify LLM calls, value comparison | Rules with `cross_verify_doc`, uploaded documents, extracted values | Per-field verification status (verified / mismatch) |

**Algorithm:**
1. Collect all rules with `cross_verify_doc` present
2. Group by `cross_verify_doc` (batch LLM calls per document)
3. For each cross-verify document:
   - Find the matching uploaded document by label
   - If not found → skip (status remains "extracted" for those fields)
   - Build a field_map of `{ target_field → cross_verify_prompt }` for all rules sharing this doc
   - Call `extract_json_from_document(llm, xv_doc, field_map)` — reuses existing method
4. For each rule: compare primary value vs cross-verify value
   - **Skip when primary is blank:** if the primary extracted value is empty (field was never populated), skip cross-verification for that field — there is nothing meaningful to verify, and comparing "" vs "N/A" produces misleading "Verified" badges
   - Normalise: `value.to_s.strip.downcase.gsub(/\s+/, '')`
   - Equal → "verified"
   - Not equal → "mismatch"

**FAQ:**

| Question | Answer |
|---|---|
| What if the LLM returns empty for the cross-verify doc? | The field's cross_verify_value is stored as null, status remains "extracted" (not verified, not mismatch). No error shown. |
| Is the comparison always string? | Yes — all extracted values are strings from the LLM. Numeric comparison would need field-type awareness which is out of scope. |
| What if the primary value is blank but the XV doc returns a real value? | XV is skipped — the field has no primary data to verify. The XV value is not used to populate the field (that is extraction's job, not cross-verify's). |

### ④ Freshness check step

**What it is:** New method `check_freshness` added to `KycDocExtractorAgent`.

| Owns | Reads/receives | Produces |
|---|---|---|
| Document date extraction, age comparison | Rules with `check_freshness`, uploaded documents | Per-document freshness status (fresh / stale / unknown) |

**Algorithm:**
1. Collect all rules with `check_freshness: true`
2. Deduplicate by `doc_label` (one check per document, not per rule)
3. For each unique document:
   - Find the matching uploaded document by label
   - If not found → skip
   - Ask LLM: "What is the issue date, certification date, or most recent date on this document? Return as YYYY-MM-DD."
   - If LLM returns a valid date → compute age in months from today
   - If LLM cannot determine date → fall back to `document.created_at`, set `freshness_note`
   - Compare age against `max_age_months` from the rule
   - Age > limit → "stale"
   - Age ≤ limit → "fresh"
4. Apply freshness status to ALL extraction results from that document

**Reuses pattern from:** `KycOnboardingAgent#check_document_validity` freshness block (same LLM date prompt approach, same age comparison logic).

**FAQ:**

| Question | Answer |
|---|---|
| Why not reuse the KycOnboardingAgent freshness method directly? | Different context — the Onboarding Agent works with `validity_rules_from_setup` and runs post-submission. The extraction freshness runs pre-submission within the extraction pipeline. The logic is similar but the data flow is different. |
| What if two rules share a doc with different max_age_months? | Use the strictest (smallest) limit. Edge case — unlikely in practice since freshness is per-document, not per-field. |

### ⑤ Results storage

**What it is:** New method `store_extraction_results` — writes the combined extraction + verification + freshness data to `json_fields`.

| Owns | Reads/receives | Produces |
|---|---|---|
| Results serialisation | Extraction data, cross-verify data, freshness data | `json_fields["extraction_results"]` on InvestorKyc |

**Data shape per field:**

| Key | Type | Always present | Description |
|---|---|---|---|
| `target_field` | string | Yes | The field name (matches extraction rule) |
| `primary_doc` | string | Yes | Document label the value was extracted from |
| `primary_value` | string | Yes | The extracted value |
| `status` | string | Yes | "extracted", "verified", "mismatch", or "invalid_doc" |
| `document_valid` | boolean | Only if validation enabled | Whether the document matched its label |
| `validation_note` | string | Only if validation ran | LLM's reason for valid/invalid |
| `cross_verify_doc` | string | Only if XV configured | Cross-verify document label |
| `cross_verify_value` | string | Only if XV ran | Value extracted from cross-verify doc |
| `freshness_status` | string | Only if freshness configured | "fresh", "stale", or "unknown" |
| `document_age_months` | integer | Only if freshness ran | Computed age of the document |
| `max_age_months` | integer | Only if freshness configured | Configured limit |
| `freshness_note` | string | Only if fallback used | "Could not determine document date — using upload date" |
| `extracted_at` | datetime | Yes | Timestamp of this extraction run |

**Storage:**
- `investor_kyc.json_fields["extraction_results"] = results_array`
- Saved with `validate: false` (same as existing extraction writes)
- On re-extraction, new results are **merged** with existing ones: re-extracted fields update their entry, skipped fields (blank_only mode) retain their prior result. This ensures indicator badges persist for all previously-extracted fields.

**FAQ:**

| Question | Answer |
|---|---|
| Why an array, not a hash keyed by target_field? | An array preserves insertion order and simplifies iteration for the banner counts. Lookup by target_field is O(n) but n is typically ≤ 40, which is negligible. |

### ⑥ Field indicators

**What it is:** A new ERB partial rendered inline next to each form field, plus a Stimulus controller for tooltip interaction.

| Owns | Reads/receives | Produces |
|---|---|---|
| Badge rendering, tooltip content | `extraction_results` from json_fields | HTML badges + popovers on the form |

**Partial: `_extraction_indicator.html.erb`**
- Accepts: `field_name`, `extraction_results` (the array from json_fields)
- Looks up the result entry matching `target_field == field_name`
- If no match → renders nothing
- If match → renders a badge span with the appropriate colour and label
- Badge has `data-controller="extraction-indicator"` and `data-extraction-indicator-details-value` with the tooltip JSON

**Integration points on `_form.html.erb`:**
- After each `form.text_field` / `form.text_area` call, render `<%= render 'extraction_indicator', field_name: 'PAN', extraction_results: @extraction_results %>`
- For custom fields: the `custom_form_fields` helper needs a hook to render indicators per field — either extend the helper or render indicators in a wrapper
- Summary banner: rendered whenever `extraction_results` are present (not just on the initial `doc_first_done` redirect) — this ensures the banner and re-extract button are always visible after extraction

**Re-extract button (D10, D17, D18):**
- Available only from the KYC Actions dropdown on the show page (removed from edit page banner per D17)
- Posts to `extract_docs_data` controller action which enqueues `KycDocExtractorJob` and redirects to the processing spinner page (D18)
- Same async flow as first-time doc-first extraction — progress updates via Turbo Stream, no 504 timeout
- Gated by `policy(investor_kyc).extract_docs_data?` and unverified status
- Uses `confirm#popup` confirmation to prevent accidental re-runs

**Stimulus controller: `extraction_indicator_controller.js`**
- Targets: `badge`, `tooltip`
- Actions: `click->extraction-indicator#toggleTooltip`
- Shows/hides a popover div with source details
- Minimal — no data fetching, just show/hide of pre-rendered content

**Colour logic:**

| Condition | Badge | Colour |
|---|---|---|
| document_valid == false | 🔴 Invalid Doc | `bg-danger` |
| status == "mismatch" | 🔴 Mismatch | `bg-danger` |
| freshness_status == "stale" AND status != "mismatch" | 🟡 Stale Doc | `bg-warning` |
| status == "verified" | 🟢 Verified | `bg-success` |
| status == "extracted" AND freshness_status != "stale" | 🔵 Extracted | `bg-info` |

**Priority:** invalid_doc > mismatch > stale > verified > extracted

**FAQ:**

| Question | Answer |
|---|---|
| How do indicators work with custom_form_fields helper? | We'll add an optional `extraction_results` parameter to the helper. When present, the helper renders the indicator partial after each field. This keeps the integration clean without modifying the helper's core logic. |
| Do indicators survive Turbo cache? | The form is not Turbo-cached (it's a full page load). Indicators are rendered server-side from stored results, so they're consistent on every page load. |

### ⑦ Processing progress indicator

**What it is:** Real-time document-level + step-level progress updates on the processing spinner page during extraction.

| Owns | Reads/receives | Produces |
|---|---|---|
| Turbo Stream broadcasts per document/step | Progress callback from agent | Live UI updates on processing page |

**Problem:** The processing page shows a generic indeterminate spinner ("Processing your documents…") with no feedback on which document is being processed or how many remain. Even 1-2 minutes feels long to the user, and they may hit the back button thinking the page is stuck.

**Solution:** Broadcast Turbo Stream updates to the processing page at each meaningful boundary:
1. When each document **starts** processing
2. When extraction **completes** for a document
3. When cross-verification **starts/completes** per document
4. When freshness check **completes**

**What the user sees:**

```
┌──────────────────────────────────────────────────────────────┐
│  ┌────────────────────────────────────────────────────────┐  │
│  │  [doc icon with scan animation]                       │  │
│  │                                                       │  │
│  │  Processing your documents…                           │  │
│  │  ══════════════════════░░░░░  3 of 7 documents        │  │
│  │                                                       │  │
│  │  ✓ Upload Tax ID — Extracted                          │  │
│  │  ✓ CML — Extracted, Cross-verified                    │  │
│  │  ⟳ Address Proof — Checking freshness…                │  │
│  │                                                       │  │
│  │  ⚠ Please do not navigate away or press the           │  │
│  │    back button while processing is in progress.       │  │
│  └────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────┘
```

**Architecture — callback-based, agent stays broadcast-unaware:**

```mermaid
sequenceDiagram
    participant J as KycDocExtractorJob
    participant A as KycDocExtractorAgent
    participant T as Turbo::StreamsChannel
    participant B as Browser (processing.html.erb)

    J->>A: call(progress_callback: lambda)
    loop Each document
        A->>J: progress_callback(:start, doc: "PAN Card", current: 1, total: 7)
        J->>T: broadcast_replace_to("kyc_extraction_#{id}")
        T-->>B: Update #extraction_progress div
        A->>J: progress_callback(:extracted, doc: "PAN Card", current: 1, total: 7)
        J->>T: broadcast_replace_to
        T-->>B: Update progress
    end
    Note over A,J: Cross-verify phase
    A->>J: progress_callback(:cross_verifying, doc: "CML", current: 2, total: 7)
    J->>T: broadcast_replace_to
    T-->>B: Update progress
```

**Design decisions:**

| # | Decision | Why |
|---|---|---|
| D12 | Callback lambda, not direct broadcast from agent | Agent service stays decoupled from Turbo — testable without ActionCable. The job injects the broadcast behaviour. |
| D13 | Document-level + step-level, not token streaming | LLM responses are structured JSON — streaming partial JSON is unreadable. The meaningful progress unit is each LLM call boundary (~5-15 seconds). |
| D14 | Determinate progress bar (N of M documents) | Removes ambiguity about how much is left. Total document count is known upfront from `rules_by_doc.size`. |
| D15 | Completed document log below progress bar | User sees which documents finished and what steps ran on each, confirming the system is working. |
| D16 | Prominent "do not navigate away" warning | Banks and payment gateways use this pattern. Prevents premature back-button presses. |
| D17 | No Re-extract button on edit page banner | Product decision (call 2026-12-10): keep the edit page flow simple. Re-extract is available only from the KYC Actions dropdown on the show page. Avoids confusion about unsaved form edits being lost on re-extract. |
| D18 | Async re-extract via job + processing page | Re-extract from show page now enqueues `KycDocExtractorJob` and redirects to the processing spinner page — same flow as first-time doc-first extraction. Fixes 504 timeouts from synchronous LLM calls and gives re-extract the same progress indicator as first-time extraction. |
| D19 | Non-conditional documents extracted before conditional ones | On a fresh KYC (doc-first flow), conditional fields like `nominee` are blank. Documents gated by those fields (e.g. "PAN File of Nominee 1" requires `nominee >= 1`) would be skipped because the parent value hasn't been extracted yet. The extraction loop sorts `rules_by_doc` so non-conditional documents (CML, Tax ID, etc.) are processed first. By the time the loop reaches conditional documents, the parent field values have been populated in memory by earlier extractions (e.g. CML sets `nominee=2`), so the conditional check passes and extraction proceeds. |
| D20 | Dynamic total_docs recalculation at conditional boundary | When the extraction loop reaches the first conditional document, `total_docs` is recalculated. By then, non-conditional extractions have populated parent values in memory, so previously-hidden conditional docs become visible and the progress count updates (e.g. "5 of 5" → "6 of 7"). A note "X more documents detected from extracted data" appears below the document count. |
| D21 | Progress font consistency | "Document X of Y" text uses `fw-semibold` to match the "Processing your documents…" heading style, replacing the previous `small text-muted` styling. |
| D22 | View Extraction Report uses tab query param | The "View Extraction Report" link in the extraction banner uses `?tab=extraction-report-tab` (query param) instead of `#extraction-report-tab` (URL hash anchor), because the tabs Stimulus controller reads `?tab=` to activate tabs. `data-turbo-frame="_top"` ensures full page navigation from the edit page to the show page. |
| D23 | Account Type select defaults to blank | Added `include_blank: true` to the `bank_account_type` select in `_form.html.erb` so it defaults to blank when no value is extracted, instead of silently pre-selecting the first option ("Savings Account"). Matches the existing behavior of other optional selects (e.g. nominee fields). This change required updating existing cucumber test steps that relied on the implicit pre-selection: `I fill the kyc form` (kyc/investor_steps.rb), `I create a new InvestorKyc` (core/investor_steps.rb), and the doc-first wizard magic link scenario (kyc_doc_first_wizard.feature) now explicitly select "Savings Account" before advancing past step 2 — matching real user behavior. |
| D24 | Info icon tooltip on doc-first upload pages | Added `info:` keyword to `file_fields` helper so it passes `FormCustomField.info` through to the `_file.html.erb` partial. Doc-first pages (`_doc_first_upload.html.erb`, `doc_first_for_edit.html.erb`) now pass `info: cf.info` so the ℹ️ tooltip renders next to the label — same position as on the main form. Previously the doc-first pages called `file_fields` which built a throwaway `FormCustomField` without `info`, so the icon never appeared. |
| D25 | Add esign_emails to db_target_fields | Added `["Investor Signatory Emails", "esign_emails"]` to the `db_target_fields` array in `_kyc_doc_extractor_config.html.erb` so admins can map CML extraction rules to populate the investor signatory email field. |

**Changes across 4 files:**

| File | Change |
|---|---|
| `kyc_doc_extractor_agent.rb` | Accept optional `progress_callback` in context. Call it at each step boundary in `extract_and_populate`, `cross_verify_fields`, `check_freshness`. |
| `kyc_doc_extractor_job.rb` | Build a progress callback lambda that broadcasts Turbo Stream updates to `"kyc_extraction_#{id}"`. Pass it to the agent via context. |
| `processing.html.erb` | Add `#extraction_progress` target div with progress text, determinate progress bar, completed-docs log, and prominent warning. |
| `investor_kycs_controller.rb` | Change `extract_docs_data` from synchronous agent call to enqueue `KycDocExtractorJob` + redirect to processing page (D18). Same flow as first-time doc-first extraction. Fixes 504 timeout. |

### ⑧ Banner cleanup

**What it is:** Simplify the extraction summary banner on the KYC edit form by removing detailed breakdowns and linking to the Extraction Report tab.

| Owns | Reads/receives | Produces |
|---|---|---|
| Summary counts + link | `extraction_results` array | Cleaner banner on edit form |

**Problem:** The summary banner shows inline details of every mismatch, partial match, stale document, and invalid document. This makes the first screen after extraction feel "cluttered" (product feedback from call 2026-12-10). The same details already exist on the Extraction Report tab on the show page.

**Solution:** Keep the alert box and badge counts row, remove the detailed breakdowns (field-level mismatch lists, stale document lists, etc.), and replace with a link to "View Extraction Report" on the show page. Keep the Re-extract button.

**Before → After:**

```
BEFORE:                                 AFTER:
┌─────────────────────────────────┐    ┌────────────────────────────────┐
│ ⚠ Extraction complete           │    │ ⚠ Extraction complete          │
│ 3 fields extracted              │    │ 3 fields extracted             │
│                                 │    │                                │
│ ✅ 2 Verified  🔴 1 Mismatch   │    │ ✅ 2 Verified  🔴 1 Mismatch  │
│                                 │    │                                │
│ Mismatched Fields:              │    │ 📋 View Extraction Report      │
│ • Bank Account: "123" vs "987" │    │                                │
│                                 │    │ [🔄 Re-extract from Documents] │
│ Stale Documents:                │    └────────────────────────────────┘
│ • Address Proof — 7 months old │
│                                 │
│ [🔄 Re-extract from Documents] │
└─────────────────────────────────┘
```

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace SupportAgents {
        class KycDocExtractorAgent {
            +extract_and_populate(investor_kyc)
            +cross_verify_fields(investor_kyc, rules, extracted_data) NEW
            +check_freshness(investor_kyc, rules, extracted_data) NEW
            +store_extraction_results(investor_kyc, results) NEW
            +extract_json_from_document(llm, doc, field_map)
            +rules_for(investor_kyc)
            +read_field(investor_kyc, field)
            +write_field(investor_kyc, field, value)
        }
    }

    namespace InvestorKycs {
        class InvestorKyc {
            +json_fields : json
            +extraction_results() accessor
        }
    }

    KycDocExtractorAgent --> InvestorKyc : reads/writes
```

### Data model and schema changes

N/A — no migration. All new data stored in existing `json_fields` JSON column on `investor_kycs`.

**Changes to existing models:**
- `InvestorKyc`: add convenience accessor `extraction_results` that reads/writes `json_fields["extraction_results"]`
- No new tables, columns, or indexes

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① Config UI → `SupportAgent.json_fields` | JSON with `extraction_rules` including new XV/freshness keys | Write on save |
| `SupportAgent.json_fields` → ② Pipeline | `rules_for(investor_kyc)` reads rules with new keys | Read at run time |
| ② Pipeline → ③ Cross-verify | Extracted values hash + rules with `cross_verify_doc` | Internal method call |
| ② Pipeline → ④ Freshness | Rules with `check_freshness` + document references | Internal method call |
| ③ Cross-verify → ⑤ Storage | Per-field status hash (verified/mismatch) | Return value |
| ④ Freshness → ⑤ Storage | Per-document freshness hash (fresh/stale) | Return value |
| ⑤ Storage → `InvestorKyc.json_fields` | `extraction_results` array | Write with validate: false |
| `InvestorKyc.json_fields` → ⑥ Indicators | `extraction_results` array | Read at render time |

### Notifications

None — this change sends no emails, in-app alerts, or messages.
- Extraction runs silently in a background job (existing behavior)
- Indicators are rendered on the form page only
- No notification to investors about extraction results
- No notification to admins about mismatches or stale documents
- Future phase could add: email to RM summarising extraction results, or dashboard alert for mismatches

### Cross-cutting concerns

#### Performance

**Query budget:**

| Page / frame / job | Rows | Queries budget | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| KYC edit form (with indicators) | 1 KYC | +0 (results already in json_fields, loaded with KYC) | json_fields loaded with the KYC record | No per-field query — indicators read from in-memory hash |
| KycDocExtractorJob (extraction + XV + freshness) | 1 KYC, N rules | Existing extraction queries + N LLM calls for XV + M LLM calls for freshness (M = unique docs with freshness) | Documents preloaded once per KYC | XV docs grouped and batched per unique doc_label |
| Agent config page | 1 agent, N rules | +0 (rules read from json_fields, form_types already loaded) | No change | — |

- Indicator rendering adds zero database queries — it reads from `json_fields` already loaded with the KYC
- Cross-verify LLM calls are batched per unique cross-verify document (not per rule)
- Freshness LLM calls are deduplicated per unique document
- Typical KYC: 3-5 extraction LLM calls (existing) + 2-3 cross-verify calls + 2-3 freshness date calls = ~10 total LLM calls

#### Exception handling

- LLM failures during cross-verify: catch and log, set status to "extracted" (graceful degradation — extraction still works)
- LLM failures during freshness date extraction: catch and log, fall back to upload date
- Invalid JSON from LLM: existing `extract_json_from_document` already handles this (strips markdown fences, retries parse)

### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| Pack boundaries | All new code in `app/packs/ai/support_agents/` | KycDocExtractorAgent already lives there | ②③④⑤ |
| Thin controllers | No controller changes — extraction runs in job | `KycDocExtractorJob` | ② |
| Single responsibility | Each new method does one thing: cross_verify, check_freshness, store_results | Existing pipeline steps in KycOnboardingAgent | ③④⑤ |
| Reuse before add | Reuses `extract_json_from_document` for XV calls; reuses freshness pattern from KycOnboardingAgent; reuses sub-row UI pattern from onboarding config | `extract_json_from_document`, `check_document_validity` | ②③④① |
| Configuration as data | XV and freshness are JSON config keys on existing rules | Existing extraction_rules pattern | ① |
| Explicit state machines | Not needed — no persisted status column | — | — |
| Append-only audit | extraction_results are write-once-per-run (replaced, not updated) | — | ⑤ |
| Background work | Extraction + XV + freshness all run in existing KycDocExtractorJob | Existing job | ② |
| Notifications | None added | — | — |
| UI | Stimulus for tooltip; server-side badge rendering; copies Bootstrap badge classes | Existing badge patterns on KYC form | ⑥ |
| Queries and data | Zero additional queries for indicators; LLM calls batched | Existing batching in extract_and_populate | ② |
| AI / LLM | All LLM calls via existing `extract_json_from_document`; prompts in service; output validated as JSON | Existing extraction pipeline | ②③④ |
| Rollout | Per-entity — only entities with enabled agent and configured XV/freshness rules see new behavior | Existing agent enablement | All |
| YAGNI / DRY | No new abstractions; extends existing methods; no new table | — | All |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new controller actions. Extraction runs in existing authorized flow (doc_first_upload / extract_docs_data). Config edit uses existing SupportAgent policy. | Controller, Policy | Existing tests |
| 2 | Tenant isolation | Rules scoped to entity's SupportAgent. KYC loaded through policy_scope. LLM calls use documents from the same KYC. | Agent, Controller | Existing scoping |
| 3 | Mass assignment | No new params. Config saved via existing json_fields hidden field. | Config UI | — |
| 4 | No code from data | No eval/send on extracted values. Field names are written to DB columns or json_fields by name lookup, not dynamic dispatch. | write_field method | — |
| 5 | Injection | Extracted values stored as-is in json_fields (JSON, not SQL). Badge text uses ERB escaping (no html_safe on LLM output). | ⑤⑥ | — |
| 6 | Background jobs | KycDocExtractorJob already reloads KYC through entity scope. No change. | Job | Existing tests |
| 7 | Files and documents | Documents served through existing authorized URLs. No new upload paths. | — | — |
| 8 | AI / LLM | Document text is data input to LLM. Extracted values validated as JSON. No tools given to LLM. Entity's configured provider used. | ②③④ | H1-H5 |
| 9 | Webhooks, tokens, links | N/A — no new tokens or webhooks. | — | — |
| 10 | Rate limiting | Extraction runs in background job, not request path. Per-entity LLM rate limits from existing LlmService apply. | ② | — |
| 11 | Audit and logging | extraction_results stored with timestamp. Agent run logged via existing SupportAgentRun. | ⑤ | — |
| 12 | Verification | No new controller actions. Existing Brakeman/bundler-audit coverage. | — | — |
| 13 | Stored paths | N/A — no user-editable paths. | — | — |
| 14 | File names from data | N/A — no file name construction from data. | — | — |
| 15 | Hosts and URLs | N/A — no URL construction. | — | — |
| 16 | Enforce at endpoint | Config changes go through SupportAgent update (authorized). Extraction runs in authorized job. | Controller, Job | — |
| 17 | Impersonation | N/A — no credential or privilege changes. | — | — |
| 18 | Second person on money | N/A — no money figures or payouts. | — | — |
| 19 | Verification flags | N/A — does not set verified/approved flags. Extraction writes field values, not verification status. | — | — |
| 20 | Security events | N/A — no role changes, credential changes, or sensitive actions. | — | — |
| 21 | PII and secrets | Extracted values (PAN, bank account) are written to existing KYC fields that are already in filter_parameters. extraction_results stores these values in json_fields — PAN and bank_account_number should be added to the scrub list for json_fields. | InvestorKyc, DevPiiScrubber | E3 |
| 22 | Emails that carry access | N/A — no emails sent. | — | — |
| 23 | Front end | Badge text uses textContent / ERB escaping. No innerHTML on LLM output. No external scripts. | ⑥ | — |
| 24 | Inbound and switch-on | N/A — no inbound email or webhooks. Feature is per-entity via agent config (already gated). | — | — |

### Worked examples

**Shared setup:**

| Entity | Agent | Form Type | Rules |
|---|---|---|---|
| Growth Fund | KycDocExtractorAgent (enabled) | IndividualKyc (ID: 1) | R1: PAN Card→PAN (XV: CML), R2: Address Proof→address (Fresh: 6mo), R3: CML→bank_account (XV: Cancelled Cheque) |

| Investor | KYC | Documents uploaded |
|---|---|---|
| ABC Corp | IK-1 | PAN Card (PAN: ABCDE1234F), Address Proof (dated 2026-04-15), CML (PAN: ABCDE1234F, bank: 1234567890), Cancelled Cheque (bank: 9876543210) |
| XYZ Ltd | IK-2 | PAN Card (PAN: FGHIJ5678K), CML (PAN: FGHIJ5678K) — no Address Proof, no Cancelled Cheque |
| DEF Inc | IK-3 | No documents uploaded |

**Happy Path:**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Extraction with XV match | IK-1 with all 4 docs | Extraction runs | PAN extracted, XV verified (match) | Cross-verify: both docs, values match | `kyc_doc_extractor_cross_verify.feature` |
| H2 | Extraction with XV mismatch | IK-1 with all 4 docs | Extraction runs | Bank extracted, XV mismatch flagged | Cross-verify: both docs, values differ | `kyc_doc_extractor_cross_verify.feature` |
| H3 | Freshness: stale document | IK-1 with Address Proof dated 7.5 months ago | Extraction runs | Address fields marked stale | Freshness: document exceeds age limit | `kyc_doc_extractor_freshness.feature` |
| H4 | Freshness: fresh document | IK-1 with Address Proof dated 2 months ago | Extraction runs | Address fields marked fresh | Freshness: document within age limit | `kyc_doc_extractor_freshness.feature` |
| H5 | Indicators on form | IK-1 after extraction | RM opens edit form | Badges render: PAN 🟢, Address 🟡, Bank 🔴 | Indicator: verified/warning/mismatch badges | `kyc_doc_extractor_indicators.feature` |
| H6 | Summary banner | IK-1 after extraction | RM opens edit form | Banner: "3 extracted · 1 mismatch · 1 warning" | Banner: mixed results | `kyc_doc_extractor_indicators.feature` |
| H7 | Config with XV and freshness | Growth Fund agent config | Admin enables XV on PAN rule, freshness on Address rule | Config saved with new keys | Config: cross-verify and freshness toggles | `kyc_doc_extractor_config.feature` |
| H8 | Document validation pass | IK-1 with valid PAN Card, validate_documents=true | Extraction runs | document_valid=true for PAN Card, PAN extracted normally | Validation: document matches label | `kyc_doc_extractor_validation.feature` |
| H9 | Document validation fail | IK-1 with wrong doc uploaded as PAN Card, validate_documents=true | Extraction runs | document_valid=false, fields from that doc get "Invalid Doc" badge | Validation: document does not match label | `kyc_doc_extractor_validation.feature` |

**Edge Cases:**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | XV doc not uploaded | IK-2 with PAN Card + CML but no Cancelled Cheque | Extraction runs for R3 | Bank extracted from CML, XV skipped, status "extracted" | Cross-verify: cross-verify doc not uploaded | `kyc_doc_extractor_cross_verify.feature` |
| E2 | Freshness doc not uploaded | IK-2 with no Address Proof | Extraction runs for R2 | R2 skipped entirely (no primary doc) | — (existing: primary doc missing) | `kyc_doc_extractor_freshness.feature` |
| E3 | PII in extraction_results | IK-1 after extraction | Dev scrubber runs | PAN and bank values in extraction_results are scrubbed | — (security) | `kyc_doc_extractor_security.feature` |
| E4 | Re-extraction merges results | IK-1 after extraction, then doc replaced | Re-extraction runs | Re-extracted fields updated, skipped fields retain prior results | Re-extraction merges with previous results | `kyc_doc_extractor_cross_verify.feature` |
| E5 | No extraction run | IK-3 with no docs | RM opens edit form | No indicators, no banner, form unchanged | No extraction results exist | `kyc_doc_extractor_indicators.feature` |
| E6 | LLM returns empty for XV | IK-1, LLM returns null for CML PAN | Extraction runs | PAN XV value null, status "extracted" (not verified, not mismatch) | Cross-verify: LLM returns empty | `kyc_doc_extractor_cross_verify.feature` |
| E7 | Manual edit after extraction | IK-1, PAN shows 🔴 | RM edits PAN field | Badge stays, tooltip notes "manually edited" | Indicator: RM edits a mismatched field | `kyc_doc_extractor_indicators.feature` |
| E8 | Config with no XV or freshness | Growth Fund agent with extraction-only rules | Extraction runs | No XV step, no freshness step, indicators show 🟢 Extracted | Config: extraction-only rules | `kyc_doc_extractor_config.feature` |
| E9 | Validation disabled | Growth Fund agent with validate_documents=false | Extraction runs | No validation step, extraction only | Validation: toggle off | `kyc_doc_extractor_validation.feature` |

**Error Cases:**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | LLM failure during XV | IK-1, LLM raises during CML PAN extraction | XV step runs | Error caught, PAN status set to "extracted" (graceful degradation) | Cross-verify: LLM failure | `kyc_doc_extractor_cross_verify.feature` |
| X2 | LLM cannot determine date | IK-1, LLM returns "unknown" for Address Proof date | Freshness step runs | Falls back to upload date, freshness_note set | Freshness: date cannot be determined | `kyc_doc_extractor_freshness.feature` |
| X3 | Invalid max_age_months in config | Admin enters 0 or negative for max_age_months | Admin saves config | Validation rejects — must be ≥ 1 | — (config validation) | `kyc_doc_extractor_config.feature` |

### Testing

- **Cucumber only** — one feature file per capability: `kyc_doc_extractor_cross_verify.feature`, `kyc_doc_extractor_freshness.feature`, `kyc_doc_extractor_indicators.feature`, `kyc_doc_extractor_config.feature`
- **Shared setup:** Reuse existing `kyc_doc_extractor_steps.rb` step file for agent/KYC setup; new step file `kyc_doc_extractor_verification_steps.rb` for XV/freshness/indicator assertions
- **Traceability:** Each scenario carries a comment naming its H/E/X ID (e.g., `# H1: Extraction with XV match`)
- **LLM mocking:** Use existing test pattern — stub `extract_json_from_document` to return controlled values

### Risks and open questions

| Risk | Mitigation |
|---|---|
| LLM date extraction unreliable across document types | Fallback to upload date; freshness is advisory only (never blocking) |
| Config UI complexity with 40+ rules | Collapsible sections per document type; consider pagination in a future phase |
| json_fields size growth with extraction_results | Monitor — typical results for 40 fields ≈ 5-8KB JSON, well within MySQL JSON limits |
| Cross-verify adds 2-3 extra LLM calls per KYC | Calls are batched per document and run in background job — no user-facing latency |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| 1 | all | No post-deploy steps required | Feature is per-entity config — entities enable XV/freshness by configuring rules in the agent setup. No migration, no rake task, no flag to flip. | Automatically available after deploy |

**FAQ:**

| Question | Answer |
|---|---|
| Do existing extraction rules need updating? | No — existing rules without XV/freshness keys work exactly as before. New keys are opt-in. |
| Does this need a feature flag? | No — the feature is gated by the extraction rule config. No rules with XV/freshness = no new behavior. |
