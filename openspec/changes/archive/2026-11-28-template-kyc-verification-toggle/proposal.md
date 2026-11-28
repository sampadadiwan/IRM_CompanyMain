# Template setting: generate without verified KYC — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Today CapHive generates an investor's documents only once that investor's KYC is verified. This holds for every
  template: commitment agreements, investor statements (SOA), KYC documents, call notices and distribution notices.
- Some documents are meant to reach the investor **before** KYC is done. The main one is the PPM (Private Placement
  Memorandum): the investor reads it before committing, often before sending any KYC papers.
- To generate a PPM for an unverified investor today, the team either verifies a KYC that isn't ready (wrong) or
  builds the PPM outside CapHive (slow, and nothing is tracked).
- The rule is right for most templates and wrong for a few, so the choice belongs on the template itself.

## What Changes

- Every template document gets one new setting: **"Generate only when KYC is verified"**.
- It is **ticked by default**, for new templates and for every template that already exists, so nothing changes until
  someone unticks it.
- When it is unticked, CapHive generates that template's documents even if the investor's KYC is not verified yet.
- An investor with **no KYC at all** still gets no documents. The documents need the investor's details.
- On a commitment whose KYC is not verified, the Generate menu now lists the templates that can still be generated
  (the unticked ones) instead of being hidden.
- No breaking changes: with the default left ticked, every template behaves as it does today.

### Key concepts

```mermaid
flowchart LR
    T["Template<br/>a Word file CapHive fills in"] -- "has" --> S["KYC setting<br/>ticked / unticked"]
    K["Investor KYC<br/>verified or not"] --> G{"Generate?"}
    S --> G
    G -- "yes" --> D["Generated document<br/>for one investor"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Template | A document marked "Template" that CapHive fills in per investor | "PPM — Horizon Growth Fund II" on the fund |
| Verified KYC | The KYC an approver has clicked Verify on | Farah Ali's KYC: Verified |
| KYC setting | The new tick box on a template | "Generate only when KYC is verified" ☑ |
| Generated document | The filled-in PDF saved on the commitment, KYC, call or distribution | "PPM — Horizon Growth Fund II - Farah Ali" |

**The KYC setting**
- **What:** one tick box on each template, ticked by default.
- **Why:** some documents (a PPM, a teaser, an information memorandum) go out before KYC is done.
- **Does NOT cover:** an investor with no KYC record (still refused), or who may click Generate (permissions unchanged).
- **Example:** untick it on the PPM, leave it ticked on the Contribution Agreement. Farah (unverified) gets the PPM;
  she gets the Contribution Agreement only after her KYC is verified.

### Flow Diagram

Generating documents for one commitment, before:

```mermaid
flowchart LR
    A["Open commitment"] --> B{"KYC verified?"}
    B -- "no" --> C["Generate menu hidden<br/>nothing can be generated"]
    B -- "yes" --> D["Generate any template"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C manual
```

After:

```mermaid
flowchart LR
    A["Open commitment"] --> B{"KYC verified?"}
    B -- "yes" --> D["Generate any template"]
    B -- "no" --> E{"Template ticked?"}
    E -- "ticked" --> F["Skipped:<br/>'is not verified'"]
    E -- "unticked" --> G["Generated"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class E,G new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund admin, Horizon Capital | Sets up the PPM template and generates it |
| Ravi | KYC approver | Verifies Farah's KYC later |
| Farah Ali | Investor | Receives the PPM before her KYC is verified |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund Horizon Growth Fund II<br/>Farah's commitment + KYC (not verified)"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Upload PPM as a<br/>Commitment Template"] --> A2["A2 Untick 'Generate only<br/>when KYC is verified'"] --> A3["A3 Save"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Open Farah's commitment"] --> B2["B2 Generate PPM"] --> B3{"B3 Generated?"}
        B3 -- "yes" --> B4["B4 PPM on the commitment"]
        B3 -- "no: setting still ticked" --> A2
    end
    subgraph PC["Part C — later"]
        C1["C1 Ravi verifies the KYC"] --> C2["C2 Meera generates the<br/>Contribution Agreement"]
    end
    P0 --> A1
    A3 --> B1
    B4 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3 once
    class B1,B2,B3,B4 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A fund with commitments | Documents are generated per commitment | Funds › New Fund, commitment import |
| An investor KYC on the commitment | Its details fill the document | Investor KYCs, or the KYC journey |
| The PPM as a Word file with merge fields | It is the template | The fund's legal team |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Fund › Documents › New Document | Upload the PPM, owner tag "Commitment Template", turn **Template** on | Shows the Template card | "Generate only when KYC is verified" ☑ |
| A2 | Meera | Same form, Template card | Untick "Generate only when KYC is verified" | — | Box unticked |
| A3 | Meera | Save | Save | Saves the setting | Document page: "KYC verification required: No" |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Farah's commitment | Open the Actions menu | Lists the templates allowed for an unverified KYC | "Generate All Documents", "Generate PPM — Horizon Growth Fund II" |
| B2 | Meera | Actions › Generate PPM — Horizon Growth Fund II › Proceed | Confirm | Generates in the background | "Document generation started…" then a link to the new PPM |
| B3 | Meera | Actions › Generate All Documents | Confirm | Generates the PPM; skips the Contribution Agreement | Alert: "Farah Ali is not verified" for the agreement |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Ravi | Farah's KYC › Verify | Verify | KYC verified | "Verified" badge |
| C2 | Meera | Commitment › Generate All Documents | Confirm | Generates every commitment template | Both documents on the commitment |

### What you see

```
 Farah Ali — Horizon Growth Fund II            KYC Verified: [Not Verified]
 +------------------------------------------------------------+
 | Actions v                                                   |
 |   Generate All Documents                                    |
 |   ---------------------------------------------------       |
 |   Generate PPM — Horizon Growth Fund II     (unticked)      |
 |   (Contribution Agreement not listed: needs verified KYC)   |
 +------------------------------------------------------------+

 Template card on the PPM document
 +------------------------------------------------------------+
 | [x] Template                                                |
 | [ ] Generate only when KYC is verified  (i)                 |
 +------------------------------------------------------------+
```

### What goes wrong

- Meera forgets step A2 and clicks Generate on an unverified commitment.
- The PPM is not in the menu. "Generate All Documents" reports "Farah Ali is not verified" for every template.
- Fix: open the PPM template, untick the setting, save, generate again.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Untick the setting on the PPM template | Meera | Once per template |
| 2 | Generate the PPM for an investor | Meera | Every investor |

---

## User Stories

### US-1: Send the PPM before KYC is verified

**As a** fund admin,
**I want** to generate the PPM for an investor whose KYC is not verified,
**So that** they can read it before committing.

**Acceptance criteria:**
- A template with the setting unticked generates for a commitment whose KYC is not verified.
- A template with the setting ticked does not, and the alert says "<investor name> is not verified".

### US-2: Existing templates keep working as before

**As a** compliance officer,
**I want** every existing template to stay KYC-gated,
**So that** nothing goes out unverified because of a release.

**Acceptance criteria:**
- After the release, every existing template shows the setting ticked.
- Generation results for existing templates are unchanged.

### US-3: Same rule everywhere a template is generated

**As a** fund admin,
**I want** the setting to work for commitment, investor statement, KYC, call notice and distribution notice templates,
**So that** I don't have to remember which screens honour it.

**Acceptance criteria:**
- Each of those generation paths generates an unticked template for an unverified KYC.
- Each of them still refuses an investor with no KYC: "No Investor KYC found" (wording per screen, as today).

---

## UI Behavior

### Document form — Template card

```
┌─────────────────────────────────────────────────────┐
│  3. Template                                        │
│  [x] Template               Docs to append [______] │
│  [x] Generate only when KYC is verified  ⓘ          │
└─────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The setting shows only while **Template** is on (same rule as "Docs to append").
- Tooltip: "When ticked, documents from this template are generated only for investors whose KYC is verified. Untick
  for documents such as a PPM that investors receive before their KYC is done."
- Shown on every template, whatever it is attached to.

### Document page

- The template details show "KYC verification required: Yes" or "No".

### Commitment page — Actions menu

- KYC verified: unchanged.
- KYC not verified: the generate section shows "Generate All Documents" plus one entry per unticked template.
  Nothing shows if every template is ticked (as today).
- "Generate Investor Statement" shows when at least one statement template is unticked, and its form lists only those.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Generating for an investor with no KYC | Not planned: documents need KYC details |
| Who may click Generate | Unchanged permissions |
| Approving or e-signing generated documents | Unchanged; the existing rules apply |
| Sending emails with the generated document | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Generate only when KYC is verified | Yes / No | Yes (ticked) |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Ticked template, KYC not verified | Skipped: "<investor name> is not verified" (or "InvestorKyc not verified" on call and distribution notices, as today) |
| Unticked template, KYC not verified | Document generated |
| Any template, no KYC | Skipped: "No Investor KYC found" |
| Any template, KYC verified | Generated, as today |
| Call or distribution journey, notice template unticked | Unverified investors get notices; "Generate notices" passes once every notice exists |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Where does the setting live? | On each template document |
| 2 | Which templates show it? | Every template document |
| 3 | Default | Ticked, for new and existing templates |
| 4 | Which generation paths honour it? | Commitment, investor statement (per commitment and per investing entity), KYC, call notice, distribution notice, EOI |
| 5 | Investor with no KYC | Still refused |

---

## Capabilities

### New Capabilities

- `documents/template-kyc-verification`: per-template choice of whether documents generate only for a verified KYC.

### Modified Capabilities

- `funds/capital-call-journey`: "Generate notices" no longer always skips unverified investors; that depends on the
  call notice template's setting.

---

## Impact

- The document form and document page (Template card).
- The commitment page's Actions menu and the investor statement form.
- Document generation for commitments, investor statements, KYCs, capital calls, distributions and EOIs.
- The call and distribution journeys' "Generate notices" step text.

---

## Benefits

1. The PPM goes out from CapHive, tracked on the commitment, before KYC is done.
2. No more verifying a KYC early just to get a document out.
3. Safe by default: nothing changes until someone unticks a template.

---

## FAQ

| Question | Answer |
|---|---|
| Who can change the setting? | Anyone who can edit the template document today |
| What happens to existing templates? | They all start ticked, so they behave as before |
| Does unticking send anything to investors? | No. It only allows generating; sending is unchanged |
| Can a call or distribution notice go to an unverified investor? | Only if someone unticks that notice template. Those notices show bank details that verification has not checked, so leave them ticked unless there is a clear reason |
| Is the change recorded? | Not in an audit trail. Documents have none today. The setting shows on the document page |

---

## Design Principle for the Next Phase

- One shared rule for every generation path, not six copies.
- Reuse the existing template loop: it already checks each investor once per template.
- The commitment page's menu and the jobs must agree, so the decision lives in one place they both call.
