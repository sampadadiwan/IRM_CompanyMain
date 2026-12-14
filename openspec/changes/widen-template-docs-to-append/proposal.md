# Longer "Docs to append" lists on templates — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- A template's **Docs to append** box lists the investor's KYC documents to staple onto every generated document (e.g. PAN, address proof, cancelled cheque).
- Today the box holds at most **255 characters**. About 8–10 document names fill it.
- Typing a longer list makes the save fail with an error page rather than a clear message, so the fund admin can't tell what went wrong.
- Funds with long KYC checklists can't list everything they need appended.

```mermaid
flowchart LR
    A["Admin types 12 document names<br/>(~310 characters)"] --> B["Save"] --> C["Error page<br/>nothing saved"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class C bad
```

## What Changes

- The **Docs to append** box accepts up to **2000 characters** (about 60–80 document names).
- A list longer than 2000 characters is refused with a **clear message on the form**, not an error page.
- The box shows the limit: you can't type past 2000 characters.
- Nothing else changes: how the list is written (comma separated), the order documents are appended in, and which documents are picked up all stay the same.
- Existing templates keep their lists exactly as they are. No re-entry is needed.

### Key concepts

```mermaid
flowchart LR
    T["Template<br/>(e.g. Commitment Agreement)"] -- "has" --> L["Docs to append list<br/>'PAN, Address Proof, Cancelled Cheque'"]
    K["Investor KYC"] -- "holds" --> D["Uploaded documents<br/>named PAN, Address Proof..."]
    L -- "names matched to" --> D
    G["Generated document"] -- "ends with" --> D
```

| Concept | What it means for you | Example |
|---|---|---|
| Template | A document marked "Template", used to generate one document per investor | "Commitment Agreement" |
| Docs to append | Comma-separated names of KYC documents added to the end of each generated document | `PAN, Address Proof, Cancelled Cheque` |
| Character limit | Most characters the box can hold, counting letters, spaces and commas | 2000 (was 255) |

### Flow Diagram

Saving a template with a long Docs to append list:

**Before**

```mermaid
flowchart LR
    A["Type list"] --> B{"Over 255<br/>characters?"}
    B -- "no" --> C["Saved"]
    B -- "yes" --> D["Error page,<br/>nothing saved"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class D bad
```

**After**

```mermaid
flowchart LR
    A["Type list"] --> B{"Over 2000<br/>characters?"}
    B -- "no" --> C["Saved"]
    B -- "yes" --> D["Form shows<br/>'is too long'"]
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D good
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund admin (can edit documents) | Sets up the template and its Docs to append list |
| Ravi | Fund ops | Generates commitment agreements for investors |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Template document uploaded<br/>Investor KYCs have their documents"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Edit template"] --> A2["A2 Type Docs to append list"] --> A3{"A3 Over 2000<br/>characters?"}
        A3 -- "yes: 'is too long'" --> A2
    end
    subgraph PB["Part B — every time"]
        B1["B1 Generate document"] --> B2["B2 KYC documents appended<br/>in listed order"]
    end
    P0 --> A1
    A3 -- "no: saved" --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3 once
    class B1,B2 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A document with **Template** ticked | Only templates show the Docs to append box | Documents › New / Edit |
| Investor KYCs with documents named as in the list | Names are matched to append them | KYC › Documents |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Documents › template › Edit | Open the template | Shows the form; Docs to append box visible because Template is ticked | Form |
| A2 | Meera | Template: Docs to append | Type 12 names (~310 characters) | Box accepts up to 2000 characters | Full list in box |
| A3 | Meera | Save | Save | Saves the list (≤ 2000) or refuses it (> 2000) | Template page shows "Documents to Append" — or form error |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Ravi | Commitment › Generate | Generate the agreement | Finds each listed KYC document by name | Generation runs |
| B2 | — | — | — | Appends them in the listed order | Agreement ends with the KYC documents |

### What you see

```
+--------------------------------------------------------------------+
| Template: Docs to append                                           |
| [PAN, Aadhaar Front, Aadhaar Back, Passport, Address Proof,        |
|  Cancelled Cheque, Bank Statement, FATCA Declaration, ...        ] |
| Comma separated list of documents to append to generate document  |
+--------------------------------------------------------------------+
  12 names, ~310 characters  ->  saved (limit 2000; old limit 255)
```

### What goes wrong

- Meera pastes a list of 2,150 characters (e.g. copied from a spreadsheet with notes).
- The box stops at 2000 characters; if the browser limit is bypassed, saving shows:
  `Template docs to append is too long (maximum is 2000 characters)`.
- Fix: remove unneeded names or notes and save again.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Type the Docs to append list and save | Meera | Once per template |
| 2 | Generate documents | Ravi | Every time (unchanged) |

---

## User Stories

### US-1: Save a long Docs to append list

**As a** fund admin,
**I want** to list more than 255 characters of KYC document names on a template,
**So that** every document my fund needs is appended to generated agreements.

**Acceptance criteria:**
- A list of up to 2000 characters saves and is shown in full on the template page under "Documents to Append".
- Generated documents append the listed KYC documents in the listed order, as today.

### US-2: Clear message when the list is too long

**As a** fund admin,
**I want** a form message when my list is too long,
**So that** I know what to shorten instead of seeing an error page.

**Acceptance criteria:**
- A list over 2000 characters is not saved.
- The form re-shows with `Template docs to append is too long (maximum is 2000 characters)`.

---

## UI Behavior

### Document form › Template section

```
+------------------------------------------------------+
|  [x] Template                                        |
|                                                      |
|  Template: Docs to append                            |
|  [ PAN, Address Proof, Cancelled Cheque          ]   |
|  Comma separated list of documents to append to      |
|  generate document                                   |
+------------------------------------------------------+
```

**Behavior notes:**
- The box stays a single-line input, shown only when Template is ticked (unchanged).
- The box will not take more than 2000 characters.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Changing how names are matched (exact name, comma separated) | Unchanged |
| A multi-line box or picker for choosing documents | Possible later change |
| Unlimited length | Not needed; 2000 is ~60–80 names |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Template: Docs to append | Optional; at most 2000 characters | Blank |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| List ≤ 255 characters (existing templates) | Same as today |
| List 256–2000 characters | Saved; shown in full |
| List > 2000 characters | Form error "is too long (maximum is 2000 characters)"; nothing saved |
| Blank list | Nothing appended (unchanged) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Unlimited text or a fixed limit? | Fixed 2000 characters |
| 2 | Multi-line box? | No — keep the single-line input |
| 3 | Message for too-long lists? | Standard form message |

- **Why 2000, not unlimited:** a fixed-length field can be widened instantly on the live system; switching to unlimited text means rebuilding the documents table, which pauses document saves during the release. 2000 characters is far more than any real list.

---

## Capabilities

### New Capabilities

- `documents/template-docs-to-append`: a template's list of KYC documents to append to generated documents — its length limit, validation, and append order.

### Modified Capabilities

_None._

---

## Impact

- The document form and template page (Template section).
- Saving documents: one new length check on the Docs to append list.
- The documents table: the Docs to append column gets longer during the release. No downtime, and no existing data changes.
- Commitment agreement and KYC document generation: unchanged; they read the same list.

---

## Benefits

1. Funds can append their full KYC checklist to generated agreements.
2. A too-long list shows a clear message instead of an error page.
3. No re-entry: existing templates keep working as they are.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who can edit documents today. |
| What happens to existing templates? | Nothing — their lists stay exactly as typed. |
| Is there downtime on release? | No. See [design](design.md). |
| Does generation change? | No — same documents, same order. |
| Why not unlimited? | 2000 covers any realistic list and avoids pausing document saves during the release. |

---

## Design Principle for the Next Phase

- Keep this a column-width change plus one validation; no new services or components.
- Design must make sure the database change happens in place without rebuilding the table (see the 2000-character reasoning above).
