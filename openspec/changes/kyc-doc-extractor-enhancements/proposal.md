# KYC Doc Extractor Enhancements — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Today's KYC Doc Extractor agent only extracts** — it reads uploaded documents and fills form fields, but has no way to verify that extracted values are correct or consistent across documents.
- **A client needs cross-document verification** — when the same field (e.g., PAN) appears on two different documents (PAN card and CML), mismatches must be caught automatically, not by manual review.
- **Document freshness is missing from extraction** — the existing KYC Onboarding Agent checks freshness post-submission, but the extractor agent runs at upload time and has no freshness awareness.
- **No inline feedback on the KYC form** — after extraction, the RM sees pre-filled fields but has no indication of which values were verified, which had warnings, or which had mismatches. They must check separately.

---

## What Changes

- The KYC Doc Extractor agent gains **five new capabilities** after extraction: document validation, cross-document verification, document freshness checks, inline field-level indicators on the KYC form, and a consolidated Extraction Report tab.
- Uploaded documents can be **validated** against their label before extraction — if a document doesn't match what it claims to be (e.g., a PAN card uploaded as an address proof), extraction is skipped for that document and the mismatch is flagged.
- Extracted values that can be cross-verified against a second document are compared automatically; mismatches surface as errors next to the form field.
- Document age is checked against configurable limits during extraction — stale documents are flagged before the form is even filled. **Freshness-only rules** (no extraction prompt) allow checking document age without extracting any fields.
- After extraction, an **Extraction Report** tab on the KYC show page consolidates all results — invalid documents, mismatches, stale documents, verified fields, and extracted fields — in a compact tab-style navigation.
- The existing extraction flow is unchanged — all new features are **additive** and controlled by toggles. Entities not using verification see zero difference.

### Key concepts

```mermaid
flowchart TD
    ER["Extraction Rule"] --> XR["Extraction Result"]
    XR --> CVR["Cross-Verification"]
    XR --> FC["Freshness Check"]
    CVR --> FI["Field Indicator"]
    FC --> FI
    FI --> FORM["KYC Form"]

    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class CVR,FC,FI new
```

| Concept | What it means for you | Example |
|---|---|---|
| Extraction Rule | A configured instruction telling the agent "from this document, extract this value into this form field" | "From the PAN Card, extract the PAN number and put it in the PAN field" |
| Cross-Verification Rule | An optional extension to an extraction rule: "also extract the same value from a second document and compare" | "Also extract PAN from the CML — if they don't match, flag it" |
| Field Indicator | A coloured badge next to a form field showing whether the extracted value was verified, had a warning, or had a mismatch | 🟢 Verified (PAN matches on both docs) / 🔴 Mismatch (PAN differs between PAN card and CML) |
| Freshness Check | An optional age limit on each document — if the document is older than the configured months, it is flagged as stale | "Board Resolution must be less than 6 months old" — a 9-month-old resolution gets a ⚠️ Stale flag |
| Extraction Result | The stored outcome of running extraction + verification on a KYC — which fields were extracted, from which docs, verification status per field | A JSON record attached to the KYC showing PAN=ABCDE1234F from PAN Card, cross-verified against CML: match |

**Cross-Verification** in detail:
- Compares the same logical value extracted from two different uploaded documents
- Only runs when a cross-verification rule is configured for that field
- Does NOT compare extracted value against the form field (that is the existing KYC Onboarding Agent's job)
- Example: PAN from PAN Card = "ABCDE1234F", PAN from CML = "ABCDE1234F" → ✅ Match

**Field Indicator** in detail:
- Appears inline next to each form field on the KYC edit page, only after extraction has run
- Four states: Verified (green), Partial Match (amber), Warning (amber), Mismatch (red)
- Clicking the indicator shows a tooltip with details (source document, extracted value, comparison result)
- Does NOT block form submission — indicators are advisory. The RM can override any value.

### Flow Diagram

**Before — Extraction only, no verification:**

```mermaid
flowchart LR
    A["RM uploads documents"] --> B["Agent extracts values"] --> C["Form fields pre-filled"]
    D["RM reviews form manually"]
    C --> D --> E["Submit KYC"]

    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class D manual
```

**After — Extraction + Verification + Inline Indicators:**

```mermaid
flowchart LR
    A["RM uploads documents"] --> B["Agent extracts values"]
    B --> C["Agent cross-verifies across docs"]
    B --> F["Agent checks doc freshness"]
    C --> G["Form fields pre-filled with indicators"]
    F --> G
    G --> D["RM reviews form — indicators guide attention"]
    D --> E["Submit KYC"]

    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,F,G new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Admin | Entity admin — configures agents | Sets up extraction rules, cross-verification rules, and freshness limits |
| RM | Fund manager / relationship manager | Uploads documents, reviews pre-filled form with indicators, submits KYC |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Entity has KYC Doc Extractor agent enabled"]
        Z2["KYC form types configured"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Admin opens Doc Extractor agent config"]
        A1 --> A2["A2 Admin adds extraction rules per form type"]
        A2 --> A3{"A3 Enable cross-verification?"}
        A3 -- "yes" --> A4["A4 Admin adds cross-verify doc + prompt per rule"]
        A3 -- "no" --> A5{"A5 Enable freshness?"}
        A4 --> A5
        A5 -- "yes" --> A6["A6 Admin sets max age months per document"]
        A5 -- "no" --> A7["A7 Save config"]
        A6 --> A7
    end
    subgraph PB["Part B — every KYC"]
        B1["B1 RM opens KYC form for investor"]
        B1 --> B2["B2 RM uploads documents"]
        B2 --> B3["B3 Agent extracts + verifies + checks freshness"]
        B3 --> B4["B4 Form shows pre-filled fields with indicators"]
        B4 --> B5{"B5 Any mismatches or warnings?"}
        B5 -- "yes" --> B6["B6 RM reviews flagged fields, corrects if needed"]
        B5 -- "no" --> B7["B7 RM reviews and submits"]
        B6 --> B7
    end
    subgraph PC["Part C — if something changes"]
        C1["C1 Admin adds new extraction/verification rules"]
        C1 --> C2["C2 Existing KYCs unaffected — new rules apply on next run"]
    end
    P0 --> A1
    A7 --> B1
    B7 --> C1

    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef change fill:#fff3e0,stroke:#ef6c00,color:#000
    class A1,A2,A3,A4,A5,A6,A7 once
    class B1,B2,B3,B4,B5,B6,B7 every
    class C1,C2 change
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| KYC Doc Extractor agent enabled for the entity | The extraction + verification pipeline only runs when this agent is active | Entity admin enables it in Support Agents settings |
| At least one KYC form type (Individual or Non-Individual) | Extraction rules are keyed by form type | Entity admin creates form types in Forms setup |
| Documents uploaded to the KYC | The agent needs documents to extract from | RM or investor uploads documents on the KYC form |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Admin | Support Agents › KYC Doc Extractor › Edit | Opens agent configuration | Shows the config page with extraction rules per form type | Config page with per-form-type rule tables |
| A2 | Admin | Config page › form type card › + Add Rule | Adds an extraction rule: Document Label, Extraction Prompt, Target Field | Adds a row to the rules table for that form type | New row appears with three text inputs |
| A3 | Admin | Config page › rule row › Cross-Verify toggle | Toggles cross-verification for a rule | Shows/hides the Cross-Verify Document and Cross-Verify Prompt fields | Toggle switches; additional fields appear when enabled |
| A4 | Admin | Config page › rule row › Cross-Verify fields | Enters the second document label and extraction prompt | Stores the cross-verification config alongside the rule | Two additional inputs filled in |
| A5 | Admin | Config page › rule row › Freshness toggle | Toggles freshness check for the rule's document | Shows/hides the Max Age Months input | Toggle switch; age input appears when enabled |
| A6 | Admin | Config page › rule row › Max Age Months | Enters the maximum document age in months | Stores the freshness limit for that document | Numeric input filled |
| A7 | Admin | Config page › Save | Saves all rules | Serialises rules to agent's json_fields | Success flash: "Agent configuration saved" |

### Part B — every KYC

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | RM | Investor KYCs › Edit (or doc-first wizard) | Opens the KYC form for an investor | Loads the form; if doc-first wizard is enabled and no docs exist, shows the upload page | KYC form or doc-first upload page |
| B2 | RM | KYC form › document upload fields | Uploads PAN card, address proof, CML, etc. | Stores documents; triggers extraction if doc-first flow | "Extracting data from documents…" spinner |
| B3 | — | Background | Agent runs extraction + verification pipeline | For each rule: extracts value from primary doc, optionally extracts from cross-verify doc, compares, checks freshness. Writes extracted values to KYC fields. Stores verification results. | Processing spinner page |
| B4 | RM | KYC form (redirected after extraction) | Views the pre-filled form | Form fields show extracted values with inline indicators (🟢/🟡/🔴) | Pre-filled form with coloured badges next to fields |
| B5 | RM | KYC form | Scans for any mismatches or warnings | — | Red/amber badges draw attention to fields needing review |
| B6 | RM | KYC form › flagged field | Clicks indicator to see details, corrects value if needed | Shows tooltip: "PAN from PAN Card: ABCDE1234F / PAN from CML: XYZAB5678G — Mismatch" | Tooltip with source details; RM can edit the field value |
| B7 | RM | KYC form › Submit | Reviews and submits the KYC | Normal submission flow | KYC submitted |

### What you see

**KYC form after extraction — fields with inline indicators:**

```
┌──────────────────────────────────────────────────────────────────┐
│  KYC Details                                                      │
│                                                                    │
│  Full Name     [  Acme Investments Pvt Ltd  ]  🟢 Verified        │
│                (Extracted from CML, matches Board Resolution)      │
│                                                                    │
│  PAN           [  ABCDE1234F               ]  🔴 Mismatch         │
│                ⚠ PAN Card: ABCDE1234F / CML: XYZAB5678G          │
│                                                                    │
│  Date of Birth [  15-03-1985               ]  🟢 Verified        │
│                (Extracted from PAN Card)                           │
│                                                                    │
│  Address       [  123 MG Road, Mumbai      ]  🟡 Warning          │
│                ⚠ Address Proof is 8 months old (limit: 6 months)  │
│                                                                    │
│  Bank Account  [  1234567890               ]  🟢 Verified        │
│                (Extracted from Cancelled Cheque)                   │
│                                                                    │
│  IFSC Code     [  HDFC0001234              ]  🟢 Verified        │
│                (Extracted from Cancelled Cheque, matches CML)     │
│                                                                    │
│  Upload Tax ID     [PAN_Card.pdf]  ✅ Fresh                       │
│  Upload Address    [Aadhaar.pdf]   ⚠️ Stale (8 months)            │
│                                                                    │
│         [ Save Draft ]              [ Submit KYC → ]              │
└──────────────────────────────────────────────────────────────────┘
```

**Field indicator tooltip (on click):**

```
┌──────────────────────────────────────────────┐
│  🔴 PAN — Cross-Verification Mismatch        │
│                                               │
│  Primary:   PAN Card  →  ABCDE1234F          │
│  Verified:  CML       →  XYZAB5678G          │
│                                               │
│  Action: Check both documents and correct     │
│          the PAN value manually.              │
└──────────────────────────────────────────────┘
```

### What goes wrong

**Scenario: Document too old**

The RM uploads a Board Resolution dated 14 months ago. The extraction rule for Board Resolution has `check_freshness: true, max_age_months: 6`.

1. Agent extracts fields from the Board Resolution normally
2. Agent checks the document date — 14 months old, exceeds 6-month limit
3. Form shows extracted values with 🟡 Warning next to fields sourced from that document
4. Warning text: "Board Resolution is 14 months old (limit: 6 months) — consider requesting an updated document"
5. The RM can still submit — the warning is advisory, not blocking
6. **Fix:** RM requests a fresh Board Resolution from the investor, uploads it, re-runs extraction

**Scenario: Cross-verification mismatch**

The RM uploads a PAN Card showing "ABCDE1234F" and a CML showing "XYZAB5678G" for the PAN field.

1. Agent extracts PAN from both documents
2. Values differ → mismatch
3. Form shows the PAN Card value (primary source) in the field, with 🔴 Mismatch indicator
4. Tooltip shows both values and their sources
5. **Fix:** RM checks both physical documents, corrects the PAN field to the correct value

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Configure extraction rules (with optional cross-verify + freshness) | Admin | Once per form type |
| 2 | Upload documents to KYC | RM | Every KYC |
| 3 | Review pre-filled form with indicators | RM | Every KYC |
| 4 | Correct mismatched/warned fields (if any) | RM | Only when flagged |

---

## User Stories

### US-1: Cross-Document Verification

**As an** RM,
**I want** the system to automatically compare extracted values across two documents,
**So that** I can catch data inconsistencies before submitting the KYC.

**Acceptance criteria:**
- When a cross-verification rule exists for a field (e.g., PAN: primary=PAN Card, verify=CML), the agent extracts the value from both documents
- If values match, the field shows a 🟢 Verified indicator
- If values differ, the field shows a 🔴 Mismatch indicator with both values in a tooltip
- If the cross-verify document is not uploaded, the field shows the extracted value with no cross-verify indicator (extraction-only, no error)
- Cross-verification results are stored with the extraction results for audit

### US-2: Document Freshness During Extraction

**As an** RM,
**I want** the system to check document age during extraction,
**So that** I know immediately if any uploaded document is too old.

**Acceptance criteria:**
- When a freshness rule exists for a document (e.g., Board Resolution: max 6 months), the agent checks the document's date
- If the document is within the age limit, no warning appears
- If the document exceeds the age limit, all fields extracted from that document show a 🟡 Warning indicator
- The warning text includes the document age and the configured limit
- Freshness warnings are advisory — they do not block extraction or form submission

### US-3: Inline Field Indicators on KYC Form

**As an** RM,
**I want** to see verification status next to each form field after extraction,
**So that** I can quickly identify which fields need manual review.

**Acceptance criteria:**
- After extraction runs, each extracted field on the KYC form shows an inline indicator badge
- 🟢 Verified = value extracted and cross-verified successfully (or extracted with no cross-verify rule — single-source OK)
- 🟡 Warning = value extracted but source document is stale, or extraction confidence is low
- 🔴 Mismatch = cross-verification found different values in two documents
- Clicking an indicator shows a tooltip with: source document(s), extracted value(s), and comparison result
- Indicators persist across page loads (stored in extraction results)
- Indicators do not appear for fields that were not extracted (manually filled fields have no indicator)

### US-4: Configurable Verification Rules

**As an** entity admin,
**I want** to configure cross-verification and freshness rules per extraction rule,
**So that** I can control which fields are verified and how.

**Acceptance criteria:**
- Each extraction rule row in the config UI has optional toggles for "Cross-Verify" and "Check Freshness"
- Enabling Cross-Verify reveals two additional fields: Cross-Verify Document Label and Cross-Verify Prompt
- Enabling Check Freshness reveals one additional field: Max Age Months (numeric)
- Saving config persists all new fields in the agent's json_fields alongside existing extraction rules
- Rules without cross-verify or freshness toggles behave exactly as today (extraction-only)

### US-5: Document Validation

**As an** RM,
**I want** the system to automatically verify that each uploaded document matches its label,
**So that** I know immediately if the wrong document was uploaded (e.g., a PAN card in the address proof slot).

**Acceptance criteria:**
- When "Validate Documents" is enabled in the agent config, the agent checks each uploaded document against its label before extraction
- If a document is valid, extraction proceeds normally
- If a document is invalid (doesn't match its label), extraction is skipped for that document and an "Invalid Doc" indicator appears
- Invalid documents are listed in the Extraction Summary banner and Extraction Report tab with a reason
- Validation is a single toggle — no per-document configuration needed

### US-6: Freshness-Only Rules

**As an** entity admin,
**I want** to configure freshness checks on documents without extracting any fields from them,
**So that** I can enforce document age limits on documents like Board Resolutions that need to be fresh but don't have extractable form fields.

**Acceptance criteria:**
- A rule can have freshness enabled with no extraction prompt and no target field
- The agent checks the document's age without making an extraction LLM call
- A "Stale Doc" or "Fresh Doc" badge appears next to the document's upload field
- Freshness-only results are stored alongside extraction results

### US-7: Extraction Report Tab

**As an** RM,
**I want** a consolidated view of all extraction results on the KYC show page,
**So that** I can quickly see all mismatches, stale documents, and invalid documents in one place after saving.

**Acceptance criteria:**
- An "Extraction Report" tab appears on the KYC show page (between Documents and Doc Checks) when extraction results exist
- The tab shows clickable badge pills (Invalid Docs, Mismatches, Stale, Verified, Extracted) — clicking one shows its detail card
- The first badge's detail is shown by default on tab load
- Only visible to fund-side users (not investor-facing)
- Detail cards show: invalid docs with reason, mismatched fields with source docs, stale docs with age vs limit, verified fields with cross-verify source, extracted fields with value and source

### US-8: Re-run Extraction After Document Replacement

**As an** RM,
**I want** to re-run extraction after uploading a replacement document,
**So that** indicators update to reflect the new document.

**Acceptance criteria:**
- After replacing a document and clicking "Re-extract" (or on the doc-first flow, uploading again), the agent re-runs extraction for all rules
- Previous extraction results are replaced with new results
- Field indicators update to reflect the new extraction/verification outcome
- If a previously mismatched field now matches, the indicator changes from 🔴 to 🟢

---

## UI Behavior

### Agent Config Page — Per-Document Sidebar with Rule Panels

```
┌──────────────────────────────────────────────────────────────────────────────┐
│  IndividualKyc                                                               │
│  Overwrite Mode: [Blank Only ▾]    [✓] Validate Documents                   │
│                                                                              │
│  ┌─────────────────┬────────────────────────────────────────────────────┐   │
│  │ Documents       │  PAN Card                              [+ Add Rule]│   │
│  │                 │                                                    │   │
│  │ PAN Card    (2) │  #1  Prompt: [Extract PAN number      ]           │   │
│  │ CML         (3) │      Target: [PAN (PAN) ▾             ]           │   │
│  │ Board Res   (0) │      [✓] Cross-Verify — compare with another doc  │   │
│  │ Cancelled   (1) │          XV Doc: [CML ▾]  XV Prompt: [Extract...] │   │
│  │   Cheque        │      [ ] Doc Age Limit — max document age         │   │
│  │                 │                                                    │   │
│  │                 │  #2  Prompt: [Extract full name        ]           │   │
│  │                 │      Target: [Full Name (full_name) ▾  ]           │   │
│  │                 │      [ ] Cross-Verify                             │   │
│  │                 │      [ ] Doc Age Limit                            │   │
│  └─────────────────┴────────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Left sidebar lists all known documents (standard uploads + File-type FormCustomFields) with rule count badge per document
- Clicking a document name shows its rules panel on the right; active document highlighted
- Target field uses a grouped `<select>` dropdown ("KYC Fields" + "Custom Fields" optgroups) to prevent typos
- "Validate Documents" checkbox at top level — when enabled, every document is validated against its label before extraction
- Freshness-only rules are supported: a rule with no prompt/target but freshness checked still appears and runs the age check
- Config card is 75% width (`col-md-9`) for the KYC Doc Extractor agent only; other agents retain default width
- When X-V is checked, a sub-row appears with Cross-Verify Document dropdown and Cross-Verify Prompt input
- When Doc Age Limit is checked, a numeric Max Age Months input appears inline
- All changes are serialised to the hidden json_fields input via the existing Stimulus controller

### KYC Form — Inline Field Indicators

```
┌──────────────────────────────────────────────────────────────────┐
│  ┌── Fields pre-filled from your documents ──────────────────┐  │
│  │  ✅ 8 fields extracted  •  🔴 1 mismatch  •  🟡 1 warning │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
│  PAN            [ABCDE1234F          ]  🔴                      │
│  Full Name      [Acme Investments    ]  🟢                      │
│  Address        [123 MG Road, Mumbai ]  🟡                      │
│  Bank Account   [1234567890          ]  🟢                      │
│  IFSC Code      [HDFC0001234         ]  🟢                      │
└──────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Indicators render as small coloured badges immediately after the field input
- The summary banner at top (green box) shows counts: extracted, mismatches, warnings
- Badges are rendered server-side from stored extraction results — no additional JS needed for display
- Tooltips on badge click use a Stimulus controller for popover content
- When no extraction has run, no indicators or banner appear — the form looks exactly as today
- Indicators appear on both standard fields (DB columns) and custom fields (json_fields)
- Indicators are read-only — they inform the RM but do not prevent editing or submission

### KYC Show Page — Extraction Report Tab

```
┌──────────────────────────────────────────────────────────────────┐
│  Details  │  Documents  │ Extraction Report │  Doc Checks       │
│           │             │  ◄── active ──►   │                   │
├──────────────────────────────────────────────────────────────────┤
│                                                                  │
│  Extraction Report              Last extracted: 09 Dec 2026     │
│                                                                  │
│  [1 Invalid Doc] [3 Mismatches] [1 Stale] [5 Verified] [2 Ext] │
│        ▲ active                                                  │
│  ┌──────────────────────────────────────────────────────────────┐│
│  │  Invalid Documents                                           ││
│  │  • Upload Address Proof — does not match expected type       ││
│  └──────────────────────────────────────────────────────────────┘│
└──────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Tab appears only when extraction results exist and for fund-side users (not investor-facing)
- Badge pills act as tab selectors — clicking one shows its detail card in a fixed content area below
- First available badge is active by default on page load
- Only one section visible at a time; clicking another badge replaces it
- Detail cards: Invalid Docs (doc name + reason), Mismatches (field + source docs, no values), Stale (doc + age vs max), Verified (field + value + cross-verify source), Extracted (field + value + source doc)

### Extraction Summary Banner (on KYC Edit Form)

```
┌──────────────────────────────────────────────────────────────────┐
│  Extraction Summary                                              │
│  ✅ 5 Verified  📄 2 Extracted  ⛔ 3 Mismatches  ⚠️ 1 Stale     │
│                                                                  │
│  Mismatched Fields:                                              │
│  • Permanent Address (Upload Address Proof vs CML)               │
│  • Bank Name (Cancelled Cheque vs CML)                           │
│                                                                  │
│  Stale Documents:                                                │
│  • Board of Resolution — 21 months old (max 6)                   │
│                                                                  │
│                            [Re-extract from Documents]           │
└──────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Shows on the KYC edit form whenever extraction results exist
- Badge row with colour-coded counts for each status category
- Mismatch section lists field names with source documents (no extracted values shown — just what to check)
- Stale section lists document names with age vs configured maximum
- Re-extract button posts to the existing `extract_docs_data` action with confirmation prompt
- Hidden when KYC is verified

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Blocking form submission on mismatches | Future phase — currently advisory only |
| Replacing the KYC Onboarding Agent's post-submission verification | The Onboarding Agent continues to run its own pipeline after submission |
| Auto-requesting replacement documents from investors | Future phase — currently RM must request manually |
| OCR / non-LLM extraction | The agent uses LLM-based extraction only |
| Cross-entity or cross-fund verification | Out of scope — verification is per-KYC |
| Editing extraction rules from the KYC form itself | Config is on the agent setup page only |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Cross-Verify Document Label | Must reference a valid document label that exists in the same form type's rules | — (no default, must match) |
| Cross-Verify Prompt | Required when Cross-Verify is enabled | — |
| Max Age Months | Must be a positive integer ≥ 1 | 12 |
| Extraction Prompt | Optional — required for extraction rules, omitted for freshness-only rules | — |
| Target Field | Optional — required when prompt is present, omitted for freshness-only rules. Must be unique within a form type when present. Selected from grouped dropdown (KYC Fields + Custom Fields) | — |
| Validate Documents | Boolean toggle — applies to all documents in a single agent config | false |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Extraction runs, no cross-verify rules configured | Fields pre-filled, 🟢 indicator on each extracted field (single-source verified) |
| Cross-verify rule configured, both docs uploaded, values match | 🟢 Verified indicator with tooltip showing both sources |
| Cross-verify rule configured, both docs uploaded, values differ | 🔴 Mismatch indicator with tooltip showing both values |
| Cross-verify rule configured, values partially match (e.g. address without pincode) | 🟡 Partial Match indicator with LLM-generated reason explaining the difference |
| Cross-verify rule configured, cross-verify doc not uploaded | Field extracted from primary doc, no cross-verify indicator (just 🟢 from primary) |
| Freshness rule configured, document within age limit | No freshness warning on fields from that document |
| Freshness rule configured, document exceeds age limit | 🟡 Warning indicator on all fields from that document, with age details in tooltip |
| RM edits a field that had an indicator | Indicator remains visible but tooltip notes "Value was manually edited after extraction" |
| RM re-runs extraction on same KYC | All previous indicators are replaced with new results |
| No extraction has run on this KYC | No indicators appear — form looks exactly as today |
| Agent is disabled for the entity | No extraction, no indicators — form looks exactly as today |
| Validate Documents enabled, correct document uploaded | Document passes validation, extraction proceeds normally |
| Validate Documents enabled, wrong document uploaded | "Invalid Doc" indicator, extraction skipped for that document, reason shown in tooltip and Extraction Report |
| Freshness-only rule (no prompt, no target, freshness checked) | No LLM extraction call, freshness check runs independently, "Fresh Doc" or "Stale Doc" badge on file upload field |
| RM views KYC show page after extraction | "Extraction Report" tab appears with badge pills for each category; first category shown by default |
| RM clicks different badge pill on Extraction Report | Content area swaps to show that category's details |
| Investor views KYC show page | No Extraction Report tab (fund-side only) |
| Doc-first page shows File field with help_text configured | Help text shown below the upload slot (admin-controlled via Form Setup) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Enhance existing Doc Extractor agent vs. create a new agent? | Enhance the existing KycDocExtractorAgent — it already has the extraction pipeline, config UI, doc-first wizard integration, and processing spinner. Adding verification is additive. |
| 2 | Should mismatches block form submission? | No — indicators are advisory. The RM can override any value. Blocking can be a future phase. |
| 3 | Store extraction results where? | In the KYC's json_fields under a dedicated key (e.g., `extraction_results`). This keeps results alongside the KYC without a new table. |
| 4 | What happens to the KYC Onboarding Agent? | Unchanged. It continues to run post-submission. The Doc Extractor handles pre-submission extraction+verification. They are complementary, not competing. |
| 5 | Cross-verify doc label must exist as a rule? | No — the cross-verify document label must match an uploaded document label, not necessarily a rule. For example, a CML might be uploaded but have no extraction rule of its own — it can still be a cross-verify source. |
| 6 | Primary source for the field value when mismatch occurs? | The primary document's value (from the extraction rule) is written to the field. The cross-verify document's value is shown in the tooltip only. |
| 7 | Should freshness check use the document's issue date or upload date? | Issue date extracted by LLM from the document content. If the LLM cannot determine the date, fall back to upload date with a note in the indicator. |

---

## Capabilities

### New Capabilities

- `kyc/doc-extractor-document-validation`: Document validation — verifying that each uploaded document matches its label before extraction. Invalid documents are flagged and their extraction is skipped.
- `kyc/doc-extractor-cross-verification`: Cross-document verification — comparing the same field value extracted from two different uploaded documents and surfacing mismatches.
- `kyc/doc-extractor-freshness`: Document freshness checking during extraction — validating document age against configurable limits before pre-filling the form. Supports freshness-only rules (no extraction prompt).
- `kyc/doc-extractor-field-indicators`: Inline field-level indicators on the KYC form — showing verification status (verified/warning/mismatch/invalid/stale/fresh) next to each extracted field.
- `kyc/doc-extractor-extraction-report`: Extraction Report tab on KYC show page — consolidated view of all extraction results with tab-style navigation by category.

### Modified Capabilities

- `kyc/doc-extractor-config-ui`: Config UI redesigned — per-document sidebar navigation, grouped target field dropdown, Validate Documents toggle, freshness-only rules support, wider card layout.

---

## Impact

- **KYC Doc Extractor agent** — new pipeline steps (cross-verify, freshness), updated config storage
- **KYC form page** — new inline indicator badges and summary banner after extraction
- **Agent config page** — new columns/sub-rows for cross-verify and freshness settings
- **Stimulus controller** — updated to handle new config fields serialisation
- **Extraction results storage** — new json_fields key on InvestorKyc for storing verification outcomes

---

## Benefits

1. **Catch data errors before submission** — cross-verification flags inconsistencies between documents automatically, reducing manual review effort
2. **Instant freshness awareness** — stale documents are flagged at upload time, not after the KYC has been submitted and is in the verification queue
3. **Guided RM review** — inline indicators direct the RM's attention to fields that need scrutiny, making form review faster and more reliable
4. **Fully configurable** — entity admins choose which fields to cross-verify and which documents to check for freshness, matching their compliance requirements
5. **Non-disruptive** — all new features are toggle-based; entities not using them see zero change in behavior

---

## FAQ

| Question | Answer |
|---|---|
| Does this replace the KYC Onboarding Agent? | No. The Onboarding Agent runs after submission for post-submission audit. This enhancement adds pre-submission verification to the Doc Extractor agent. Both agents continue to work independently. |
| Can mismatches block submission? | Not in this phase. Indicators are advisory. Blocking can be added later as a toggle. |
| What if the investor uploads only one of the two documents needed for cross-verification? | Extraction runs normally from the primary document. The cross-verify step is skipped — no error, just no cross-verify indicator for that field. |
| Does this work with custom form fields (json_fields)? | Yes. Extraction already supports custom fields. Indicators will appear next to both standard and custom fields. |
| How many LLM calls does this add per KYC? | For cross-verification: one additional LLM call per unique cross-verify document (not per rule — rules sharing the same cross-verify doc are batched). For freshness: one LLM call per document that needs date extraction. Typical: 3-5 additional calls on top of existing extraction calls. |
| What about the ~40 field mappings from the client's spreadsheet? | Those will be configured as extraction rules in the admin setup — no code change needed. The config UI already supports adding arbitrary rules. |
| Can I see extraction results after the KYC is submitted? | Yes — results are stored in the KYC's json_fields and can be viewed alongside the KYC record. |
| Does the RM need to re-run extraction if they replace a document? | Yes — the RM clicks "Re-extract" or goes through the doc-first flow again. Indicators update to reflect the new documents. |

---

## Design Principle for the Next Phase

- **Reuse the existing extraction pipeline** — the `extract_json_from_document` method already handles LLM calls and JSON parsing. Cross-verification adds a second call with the same method, not a new extraction mechanism.
- **Reuse the existing config UI pattern** — the Stimulus controller already serialises rules to json_fields. New fields (cross-verify, freshness) extend the same pattern with sub-rows, as already done in the KYC Onboarding Agent config.
- **Keep extraction results flat** — store results in a single `extraction_results` key on json_fields, not in a new table. This avoids migrations and keeps the data co-located with the KYC.
- **Watch for config UI complexity** — with 40+ rules across 10+ document types, the rule table may become unwieldy. Consider pagination or collapsible sections in the config UI if the table exceeds ~15 rows per form type.
- **Freshness date extraction is the tricky part** — the LLM must reliably extract dates from diverse document types (some have issue dates, some have certification dates, some have no date at all). The design must handle the "no date found" case gracefully.
