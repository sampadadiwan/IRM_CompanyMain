# US SPV vehicle, SPV template and "IO → SPV" — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)**.
> **Planning phase — no code changes.**

---

## Why

- CapHive has no idea what an SPV is: no type, no SPV facts, nothing that later rules (member cap, filings) can read (gap G6).
- Every SPV is configured by hand, which makes a $2M raise uneconomic (gap G7).
- A finished IO cannot become an SPV: 18 investors are retyped, with typing errors in ownership (gap G8).
- Source: [docs/gtm/us_spv.md](../../../docs/gtm/us_spv.md) stages 6.1 and 6.3, section 10.1.

## What Changes

- An SPV is **a fund with a type**. Calls, statements, documents and the portal work from day one.
- A firm saves an **SPV template** once and creates each SPV from it.
- An IO with final allocations gets **Create SPV**: preview, confirm, done.
- The result can be **undone** while no money has been received.
- Funds that are not SPVs behave exactly as before. The feature is off until CapHive switches it on for a firm.
- While an SPV exists for an IO, that IO's expressions of interest and allocations are frozen.

### Key concepts

```mermaid
flowchart LR
    T["SPV template<br/>chosen once"] --> S["SPV<br/>a fund of type SPV"]
    IO["IO with allocated EOIs"] --> P["Preview"]
    T --> P
    P -- "confirm" --> S
    S --> C["Commitments<br/>+ investor accounts"]
    S -- "undo, no money yet" --> IO
```

| Concept | What it means for you | Example |
|---|---|---|
| SPV | A fund made for one investment | Northstar SPV I, LLC |
| Market | Which country's rules and words apply | US |
| SPV template | The settings every new SPV starts with | "US co-invest · 506(b) · 20% carry" |
| IO | The deal page investors respond to | Northstar Robotics, $2,000,000 raise |
| EOI | An investor's non-binding "I want $X" | Lena Ortiz, $260,000 |
| Allocation | The share of the EOI the investor gets | $200,000 |
| Commitment | The investor's binding amount in the SPV | $200,000 |
| Investor account number | The investor's ID inside the SPV ("folio" in India) | F-0002 |
| Unit class | The kind of units the SPV issues | Member |
| Preview | A list of what will be created, before anything is | 18 rows, 2 warnings |
| Undo | Removes the SPV and its commitments | Allowed until money arrives |

- **Template**
  - Why: a second SPV takes minutes.
  - Does not cover: copying formulas, a formation checklist, filing rules.
  - Changing a template never changes SPVs already made from it.
- **Preview**
  - A **blocker** stops creation (for example too many investors).
  - A **warning** is shown but does not stop it (for example no KYC yet).
- **Undo**
  - Why: a wrong date or wrong list should not need support.
  - Does not cover: an SPV with money received, units, ledger entries or distributions.
  - Investor records and KYCs are kept.

### Flow Diagram

**Before:** the list is retyped.

```mermaid
flowchart LR
    A["Allocate the IO"] --> B["Create a fund<br/>by hand"] --> C["Configure units<br/>and templates"] --> D["Retype each<br/>investor and amount"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D manual
```

**After:** preview and confirm.

```mermaid
flowchart LR
    A["Allocate the IO"] --> B["Choose a template"] --> C["Preview"] --> D{"Blockers?"}
    D -- "yes: fix" --> A
    D -- "no" --> E["Confirm"] --> F["SPV, commitments,<br/>account numbers"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,E,F new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Priya | Company admin of the GP firm | Template, preview, create, undo |
| CapHive support | Staff | Switches the SPV feature on for the firm |
| Lena Ortiz | Investor | Sends an EOI; later sees the SPV in her portal |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z1["SPV feature on"] --> Z2["IO allocated"]
    end
    subgraph PA["Part A: once"]
        A1["A1 Create template"]
    end
    subgraph PB["Part B: every deal"]
        B1["B1 Open IO,<br/>Create SPV"] --> B2["B2 Review preview"]
        B2 --> B3{"B3 Blockers?"}
        B3 -- "yes" --> B4["B4 Fix, reopen"] --> B2
        B3 -- "no" --> B5["B5 Confirm"] --> B6["B6 SPV created"]
    end
    subgraph PC["Part C: a mistake"]
        C1["C1 Undo"] --> C2{"Money<br/>received?"}
        C2 -- "yes" --> C3["Refused"]
        C2 -- "no" --> C4["SPV removed"]
    end
    Z2 --> A1 --> B1
    B6 --> C1
    C4 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1 once
    class B1,B2,B3,B4,B5,B6 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| SPV feature on for the firm | Shows the screens | CapHive support |
| IO with approved, allocated EOIs | The investor list | IO › Allocation (exists today) |
| "Lock allocations" on | Says the figures are final | IO › Allocation › Lock allocations |
| Company admin role | Same rule as creating a fund | Existing roles |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | SPVs › Templates › New | Fills name, market, exemptions, cap, unit class, fees, account prefix, a fund to copy document templates from | Saves the template | Template in the list |

### Part B — every deal

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | IO page › Allocation › Lock allocations | Locks | Marks figures final | "Allocations Locked: Yes" |
| B2 | Priya | IO page › Create SPV | Picks template, SPV name, commitment date | Builds the preview; writes nothing | Cards, rows, blockers, warnings |
| B3 | Priya | Preview | Reads blockers | "Create SPV" disabled while any blocker remains | Red list at the top |
| B4 | Priya | Where the message points | Fixes, reopens preview | Recalculates | Blocker gone |
| B5 | Priya | Preview › Create SPV | Confirms in the popup | Creates SPV, unit class, documents, commitments, account numbers | "Creating SPV…" then a success alert |
| B6 | Priya | SPV page | Opens the SPV | Shows SPV details | 18 commitments, F-0001 to F-0018 |

### Part C — if something is wrong

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | SPV page › Actions › Undo SPV creation | Confirms in the popup | Checks for money, units, ledger, distributions, extra commitments | — |
| C2 | Priya | — | — | Removes SPV and commitments; unfreezes the IO | "SPV creation undone" |

### What you see

```
Create SPV — Northstar Robotics            Template: US co-invest · 506(b)

[18 Investors] [18 Commitments] [$1,999,999.92 Total] [2 Warnings]

 SPV name  Northstar SPV I, LLC    Commitment date 03/01/2027   Unit class Member

 Investor          EOI          Commitment    Account  KYC       Note
 Harbor Family     $130,000     $100,000.00   F-0001   Verified
 Lena Ortiz        $260,000     $200,000.00   F-0002   Verified
 Cedar Ridge LLC   $125,000      $96,153.84   F-0003   Missing   No KYC yet
 Wei Tan            $65,000      $50,000.00   F-0004   Pending   KYC not verified
 14 more rows    $2,020,000   $1,553,846.08   F-0005 to F-0018
                                              [Create SPV]  [Back]
```

- Arithmetic: demand $2,600,000 ÷ raise $2,000,000 = 130%.
- $125,000 ÷ 1.30 = $96,153.84 (rounded down to the cent, as today).
- Total: 100,000 + 200,000 + 96,153.84 + 50,000 + 1,553,846.08 = **$1,999,999.92**.

### What goes wrong

- Template cap is 100; the IO has 101 allocated investors.
- Preview shows: "101 investors, but this SPV allows 100. Over the limit: Zed Capital." **Create SPV** is disabled.
- Fix: set one EOI's allocation to zero or use a template with another exemption, then reopen the preview.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create template | Priya | Once |
| 2 | Lock allocations | Priya | Every deal |
| 3 | Create SPV, choose template | Priya | Every deal |
| 4 | Review and confirm | Priya | Every deal |

---

## User Stories

### US-1: SPV type and facts
**As a** GP admin, **I want** a fund marked as a US SPV with its exemption and cap, **so that** the system knows which rules apply.
- The SPVs list shows only SPVs, with target company, exemption, committed amount and investors against cap.
- The SPV page shows an **SPV details** card. The EIN is shown in full.

### US-2: Template
**As a** GP admin, **I want** a saved template, **so that** a new SPV needs no unit or document setup.
- "New SPV" from a template creates an empty SPV with unit class, fee terms and document templates.

### US-3: IO → SPV
**As a** GP admin, **I want** to turn an allocated IO into an SPV, **so that** nobody retypes investors.
- Preview writes nothing. Confirm creates one commitment per approved, allocated EOI.
- Running it again creates nothing new.

### US-4: Undo
**As a** GP admin, **I want** to undo a creation, **so that** a mistake is cheap.
- Allowed only while no money has been received.

---

## UI Behavior

| Screen | Reached from | Copies |
|---|---|---|
| SPVs list | Sidebar › Funds › SPVs | Funds list |
| SPV templates | SPVs › Templates | Capital calls list |
| New SPV | SPVs › New SPV | Capital call form |
| SPV preview | IO page › Create SPV | Capital call list + action-summary popup |
| SPV details card | SPV page › Overview | Fund details card |

- Mock-ups: [docs/gtm/us_spv_mocks/index.html](../../../docs/gtm/us_spv_mocks/index.html), screens S1, S2, S6 and the details card of S3.
- **Differs from the mocks** (needs your approval):
  - No journey bar, extra tabs or filing columns (later changes).
  - No "Stage" or "Next deadline" column.
  - No yellow cards or badges: only success, info, danger, secondary.
  - No "State missing / W-8BEN needed" rows until the onboarding change adds them.

---

## What This Feature Does NOT Cover

| Excluded | Covered in |
|---|---|
| Form D, Blue Sky, first sale date | `us-spv-filings` |
| Country, state, accreditation, W-9 / W-8 | `us-spv-investor-onboarding` |
| Formation checklist and SPV journey | Later |
| Formation vendor, bank account | Later (G10) |
| Priority allocation, waitlist, keeping overrides | Phase 0 / later (G4, G26, G27) |
| Member cap warnings after creation | Later (G14) |
| Adding late investors to an existing SPV | Later |
| Carry waterfall | Later (G21) |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Template name | Required, unique in the firm | — |
| Market | US or none | US |
| Exemption | 506(b) or 506(c) | 506(b) |
| Investment company exemption | 3(c)(1) or 3(c)(7) | 3(c)(1) |
| Investor cap | Whole number above 0, or blank for no cap | 100 |
| Unit class | Required, up to 40 characters | Member |
| Fees and carry | 0 to 100 percent | 0 |
| Account prefix | Up to 10 characters | F- |
| SPV name | Required, unique in the firm | "<company> SPV" |
| Commitment date | Required | Today |

## Behavior Rules

| Scenario | Message |
|---|---|
| Allocations not locked | "Lock allocations on this opportunity before creating the SPV." |
| Nothing allocated | "No approved expression of interest has an allocation." |
| Over the cap | "101 investors, but this SPV allows 100. Over the limit: Zed Capital." |
| Name taken | "A fund called Northstar SPV I, LLC already exists." |
| Already created | "This opportunity already has an SPV: Northstar SPV I, LLC." |
| Relationship-manager EOI with no investor record | "Approve this expression of interest again so its investor record is created: <name>." |
| Editing a frozen EOI | "This opportunity has an SPV. Undo the SPV to change expressions of interest." |
| Undo after money | "Money has been received, so this SPV cannot be undone." |
| Undo after other records | "This SPV has units, ledger entries, distributions or commitments added by hand, so it cannot be undone." |
| Creation failed | "SPV was not created: <reason>. Nothing was saved." |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | SPV record | A fund with a type; no parallel record |
| 2 | Cap | Counts distinct investors; blocks creation |
| 3 | One commitment per | Each EOI |
| 4 | Missing KYC | Warning; no blank KYC is created |
| 5 | Emails on creation | None |

## Changes to existing things (need your approval)

See the table in [design.md](design.md#changes-to-existing-models-needs-your-approval).

## Open decisions

See [design.md](design.md#risks-and-open-questions).

---

## Capabilities

### New Capabilities
- `funds/spv-vehicle`: fund type and market, SPV facts, SPVs list, unchanged behaviour for other funds.
- `funds/spv-template`: templates and creating an SPV from one.
- `funds/io-to-spv`: preview, creation, freeze and undo.

### Modified Capabilities
- None.

## Impact

- Funds (two new fields), IO page, EOI and allocation actions, fund page, sidebar, firm feature switches.
- No change to commitments, KYCs, investors, account entries, formulas or mailers.

## Benefits

1. 18 investors become 18 commitments with no retyping.
2. A second SPV takes minutes.
3. Later US rules have facts to read.

## FAQ

| Question | Answer |
|---|---|
| Who can create an SPV? | Company admins, the same people who can create a fund |
| Do existing funds change? | No |
| Are investors emailed? | No. They do see the SPV in their portal once committed |
| Is this priced or metered? | No change in this proposal |
| Can India firms use it? | The switch is per firm; the market field is US or none |

## Design Principle for the Next Phase

- Reuse the existing fund, commitment and unit operations. Do not build a second way of creating them.
- Risk: the onboarding wizard looks reusable but is built for one new stakeholder at a time (see design D4).
