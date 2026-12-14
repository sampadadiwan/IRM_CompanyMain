# KYC Extraction Report: No "Extracted" Badge for a Document That Was Not Uploaded — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change.

---

## Why

- Found on staging (Growth Fund, KYC 2063): the Correspondence address showed **Extracted · Source: Upload Correspondence Address Proof**.
- No such document was uploaded. The address had been copied from the Permanent Address by the form (the form copies Permanent into Correspondence until the investor edits Correspondence).
- The agent read nothing. When building the report, it adds an entry for every field that has a rule and a value, and names the rule's document as the source — without checking the document exists.
- Result: fund managers see a document credited that the KYC does not have, and lose trust in the badges.

```mermaid
flowchart LR
    A["Permanent Address filled<br/>from Address Proof"] --> B["Form copies it into<br/>Correspondence address"]
    B --> C["Save → report built"]
    C --> D["Rule says: Correspondence ←<br/>Correspondence Address Proof"]
    D --> E["Entry added: Extracted,<br/>source = that proof ❌"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class E bad
```

## What Changes

- The report only names a document as a field's source when that document is **uploaded** and its upload field is **visible** on the form.
- Applies to new entries only. Entries already saved on a KYC (like KYC 2063's) are left as they are.
- The Extraction Report tab on the KYC show page is now visible to the KYC's own investor (previously fund-side only), so the "View Extraction Report" link on the edit page works for investors.
- No **BREAKING** changes, no settings, no data script.

### Key concepts

```mermaid
flowchart LR
    R["Extraction rule<br/>(field ← document)"] --> E["Report entry<br/>(badge on the form)"]
    D["Uploaded + visible document"] --> E
```

| Concept | What it means for you | Example |
|---|---|---|
| Extraction rule | Which document a field is read from, set on the KYC Doc Extractor agent per form type | Correspondence Address ← Upload Correspondence Address Proof |
| Report entry / badge | The label next to a field and its row in the Extraction Report | "Extracted", "Verified", "Mismatch" |
| Placeholder entry | An entry for a field the agent did not read because it already had a value | Address copied from Permanent Address |
| Uploaded + visible document | A file is attached, and its upload field is not hidden by a form condition | Address Proof ✓; Correspondence Proof — nothing attached |

### Flow Diagram

Before:
```mermaid
flowchart LR
    A["Field has a value,<br/>agent skipped it"] --> B["Entry: Extracted,<br/>source = rule's document"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class B bad
```

After:
```mermaid
flowchart LR
    A["Field has a value,<br/>agent skipped it"] --> Q{"Rule's document<br/>uploaded + visible?"}
    Q -- "yes" --> Y["Entry as today"]
    Q -- "no" --> N["No entry,<br/>no badge"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class Q,N new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Ravi | Investor | Uploads documents, fills and saves the KYC |
| Meera | Fund manager (Growth Fund) | Reviews badges and the Extraction Report |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Extractor rule: Correspondence ←<br/>Correspondence Address Proof"]
    end
    subgraph PB["Every time — investor"]
        B1["B1 Upload Address Proof only"] --> B2["B2 Agent fills Permanent Address"]
        B2 --> B3["B3 Edit Permanent Address<br/>(copies into Correspondence)"]
        B3 --> B4["B4 Save"]
        B4 --> B5{"B5 Correspondence<br/>proof uploaded?"}
        B5 -- "no" --> B6["B6 No badge"]
        B5 -- "yes" --> B7["B7 Badge as today"]
    end
    subgraph PC["Fund manager"]
        C1["C1 Open KYC › Extraction Report"]
    end
    P0 --> B1
    B6 --> C1
    B7 --> C1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class B1,B2,B3,B4,B5,B6,B7,C1 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| KYC Doc Extractor agent with rules | Builds the badges | AI Agents › KYC Doc Extractor |
| KYC sent to the investor | Investor fills it | KYCs › Send KYC |

### Part B — investor, every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Ravi | Upload KYC Documents | Uploads Address Proof only | Starts extraction | Processing |
| B2 | Ravi | KYC form | — | Reads Permanent Address | Permanent Address: Extracted |
| B3 | Ravi | KYC form | Edits Permanent Address | Form copies it into Correspondence | Both filled |
| B4 | Ravi | KYC form › Save | Saves | Builds badges; Correspondence proof not uploaded → no entry | **No badge** on Correspondence address |

### Part C — fund manager

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | KYC › Extraction Report | Opens the tab | — | No Correspondence row crediting a missing document |

### What you see

```
Permanent Address  [Extracted]
  B-801, Jawaharabad, 9th Road, Mumbai, Maharashtra - 400050
Upload Address Proof:  AADHAAR PAN SCANNED.pdf ✓

Correspondence address                       (no badge)
  B-801, Jawaharabad, 9th Road, Mumbai, Maharashtra - 400050
Upload Correspondence Address Proof:  [Choose file]
```

### What goes wrong

- The investor attaches a Correspondence proof later → the badge appears, naming that proof (as today).
- KYCs that already have the wrong badge saved (e.g. KYC 2063) keep it — this change does not touch saved entries.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Upload documents and save the KYC | Investor | Once per KYC |

---

## User Stories

### US-1: Badge only credits a document the KYC has

**As a** fund manager, **I want** a field's badge to name a document only when it was uploaded, **so that** I can trust the badges.

**Acceptance criteria:**
- Correspondence address filled, Correspondence Address Proof not uploaded → no badge, no Extraction Report row.
- The proof's upload field hidden by a form condition → no badge from that rule.
- Field read by the agent from an uploaded document → "Extracted" with that document, as today.
- Entries already saved on a KYC are not changed.

---

## UI Behavior

### KYC form badge

```
┌─────────────────────────────────────────────────────┐
│ Permanent Address   [Extracted]                     │
│ Correspondence address        ← no badge now        │
│ Bank Name   [Verified]                              │
└─────────────────────────────────────────────────────┘
```

**Behavior notes:**
- No new screens, labels or colours. Only which entries exist changes.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Removing wrong entries already saved on KYCs (e.g. KYC 2063) | Not planned |
| New "On Form" label for values already on the form | Not planned; possible follow-up |
| Investor skipping CKYC when a fund manager's lookup was not finished | Separate fix |
| Entries made by cross-verify rules naming a missing document | Follow-up, if reported |
| The form copying Permanent into Correspondence address | Intended behaviour |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| — | No new inputs | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Rule's document not uploaded, field filled | No badge, no report row |
| Rule's upload field hidden by a condition | No badge from that rule |
| Rule's document uploaded, field already filled | Badge as today |
| Agent read the value | "Extracted" with the document |
| Entry already saved on the KYC | Unchanged |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Hide or relabel the entry when the document is missing? | Hide — there is no document to credit |
| 2 | Fix entries already saved on KYCs? | No — new entries only |
| 3 | Add an "On Form" label now? | No — out of scope |

---

## Capabilities

### New Capabilities

- `kyc/doc-extractor-field-indicators`: report entries name a document only when it is uploaded and visible. (This path is also introduced by the in-flight `kyc-doc-extractor-enhancements` change; this change adds one requirement to it.)

### Modified Capabilities

(none)

---

## Impact

- KYC form badges and the Extraction Report tab on KYCs with the document extractor enabled.
- No change to the agent settings page, emails or billing.

---

## Benefits

1. New badges never name a document the KYC does not have.

---

## FAQ

| Question | Answer |
|---|---|
| Who sees the change? | Fund managers and investors on KYCs with the document extractor enabled |
| Do old KYCs change? | No — badges already saved stay as they are; only new entries follow the rule |
| Does this cost extra AI calls? | No |
| Will any existing badge disappear? | No — nothing saved is removed |

---

## Design Principle for the Next Phase

- One guard in the existing report-building loop, reusing the extractor's own "document uploaded" and "field hidden" checks. No new classes, settings or migrations.
