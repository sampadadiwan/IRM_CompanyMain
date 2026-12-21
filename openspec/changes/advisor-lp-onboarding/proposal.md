# Advisor LP Onboarding — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order.

> **Planning phase — no code changes.** This document proposes the change. Nothing is built until the design is approved.

---

## Why

- Advisors bring LPs to a fund. Today the fund's own team has to key in each LP, or the advisor sends a spreadsheet and waits.
- The only way to let an advisor do it themselves is to make them staff of the fund company. That shows them far more than they should see: other LPs, commitments and fund data.
- The fund wants one narrow door: *"you may onboard LPs into Fund X, and see only those LPs."*
- The onboarding screen (`investor_onboardings/new`) and the onboarding import (`import_uploads/new?import_type=InvestorOnboarding`) already do the whole job. They are limited to the fund's own staff.

## What Changes

- The fund team gives an advisor a new fund permission, **Onboard**. It does one thing: it opens the onboarding screen and the onboarding import for that fund.
- The advisor stays in their own firm. A new **Onboard LPs** entry in their menu lists the funds that gave them Onboard.
- Every commitment the advisor onboards makes **them the investor advisor of that LP**, unless they pick someone else on the form or in the sheet.
- After onboarding, the advisor sees only the LPs and commitments they advise. They see nothing else of the fund.
- **Nothing about the existing screens changes for fund staff.** The same two screens, the same fields, the same rules.

### Key concepts

```mermaid
flowchart LR
  F[Fund] -- "grants Onboard" --> A[Advisor]
  A -- "onboards via screen or sheet" --> L[LP + KYC + commitment]
  A -- "becomes investor advisor of" --> L
  A -. "sees only" .-> L
```

| Concept | What it means for you | Example |
|---|---|---|
| **Onboard permission** | A per-fund right that lets one person onboard LPs into that fund and nothing else. Separate from Create, so it never unlocks anything Create allows. | Priya at Wealthwise has *Onboard* on Alpha AIF I |
| **Advisor (here)** | A person at an advisory firm who advises LPs. Not staff of the fund. Never switches into the fund's company. | Priya, of Wealthwise Advisors |
| **Onboarding** | One LP in one go: stakeholder, login, blank KYC, commitment, advisor, KYC email. | Rahul Mehta, ₹50 lakh in Alpha AIF I |
| **Investor advisor of a commitment** | The advisor linked to an LP's commitment. This link is the only thing that lets the advisor see that LP afterwards. | Priya advises Rahul's commitment |
| **Onboard LPs entry** | The advisor's way in. It lists the fund companies and funds that gave them Onboard. | Alpha Capital › Alpha AIF I |

### Flow Diagram

**Before — the fund's team does everything**

```mermaid
flowchart LR
  A1[Advisor emails LP details] --> T1[Fund team keys in the LP]
  T1 --> T2[Fund team adds advisor to commitment]
  T2 --> L1[LP is onboarded]
  style A1 fill:#fde8e8
  style T1 fill:#fde8e8
  style T2 fill:#fde8e8
```

**After — the advisor does it themselves, inside one fund**

```mermaid
flowchart LR
  G[Fund team grants Onboard] --> A2[Advisor opens Onboard LPs]
  A2 --> S[Fills the wizard or uploads a sheet]
  S --> L2[LP is onboarded, advisor is its investor advisor]
  style G fill:#e6f4ea
  style A2 fill:#e6f4ea
  style S fill:#e6f4ea
```

## Workflow Journey

**Who:** a *fund admin* (Meera at Alpha Capital) and an *advisor* (Priya at Wealthwise Advisors).

```mermaid
flowchart TD
  subgraph once["Once per advisor and fund"]
    A1["① Meera opens the fund's Onboarding Partners"] --> A2["② Types the advisor's email, Give Onboard"]
    A2 --> A3["③ Checks the list"]
  end
  subgraph every["Every time Priya onboards"]
    B1["④ Priya opens Onboard LPs"] --> B2["⑤ Picks the fund"]
    B2 --> B3{"One LP or many?"}
    B3 -->|One| B4["⑥ Fills the wizard"]
    B3 -->|Many| B5["⑥ Uploads the sheet"]
    B4 --> B6["⑦ Submit"]
    B5 --> B6
    B6 --> B7{"Valid?"}
    B7 -->|No| B8["Fix the field or row and retry"] --> B6
    B7 -->|Yes| B9["⑧ LP onboarded, Priya is its advisor"]
  end
  subgraph later["Later"]
    C1["⑨ Priya sees her LPs in her usual KYC and commitment lists"]
    C2["Meera removes Onboard: new onboarding stops, existing LPs stay with Priya"]
  end
  A3 --> B1
  B9 --> C1
```

| # | Who | Where | Action | System does | They see |
|---|---|---|---|---|---|
| ① | Meera | Fund › Actions › Onboarding Partners | Opens the screen | Lists who can onboard into the fund | Partner list |
| ② | Meera | Same | Types Priya's email, clicks **Give Onboard** | Gives Onboard and nothing else, records who gave it | Banner: "Priya Nair can now onboard LPs into Alpha AIF I." |
| ③ | Meera | Same | Checks the list | — | Priya is listed |
| ④ | Priya | Menu › **Onboard LPs** | Opens | Lists her funds, grouped by fund company | "Alpha Capital › Alpha AIF I" |
| ⑤ | Priya | Same | Picks the fund | Opens the wizard for that fund company | Wizard with the fund filled in |
| ⑥ | Priya | Wizard or Import | Enters the LP, or uploads the sheet | Checks as it does for fund staff, plus the Onboard check | Same fields as today; **Investor advisor** step pre-filled with Priya |
| ⑦ | Priya | Same | Submits | Creates everything in one go, or nothing | Green result, or errors on the field or row |
| ⑧ | Priya | Result | Reads it | Priya is now advisor of the commitment | "Rahul Mehta onboarded into Alpha AIF I" |
| ⑨ | Priya | KYC list, Commitments | Opens either | Shows only what she advises | Her LPs only |

**Failing path.** A sheet row names a different fund in its Fund column. That row fails with "this upload is for Alpha AIF I"; the other rows import.

**Minimum actions.** The fund admin acts once per advisor and fund. The advisor acts once per LP (wizard) or once per sheet.

## User Stories

- As a **fund admin**, I want to let an advisor onboard LPs into one fund without seeing anything else.
- As a **fund admin**, I want to take that right away at any time.
- As an **advisor**, I want to enter my LPs myself and be their investor advisor straight away.
- As an **advisor**, I want to upload one sheet for many LPs.
- As an **advisor**, I want to hand an LP to a colleague as advisor when I onboard them.

## UI Behavior

| Screen | Change |
|---|---|
| Fund › Actions › **Onboarding Partners** | Add an advisor by email to let them onboard into this fund; remove it any time. |
| Menu (advisors at home) | **Onboard LPs**, shown only to someone holding Onboard on a fund. |
| Onboard LPs | Picks fund company and fund, then opens the wizard or the import for it. |
| Onboard Stakeholder wizard | Same wizard. For an advisor: fund list limited to their Onboard funds; commitment step is on and required; **Investor advisor** step pre-filled with themselves. |
| Import | Same sheet, uploaded for one fund: every row goes into that fund, so the sheet needs no Fund column. A row naming another fund fails. A blank advisor column means the uploader. |

## What This Feature Does NOT Cover

- Seeing, editing or deleting anything of the fund: calls, distributions, other LPs, documents.
- Editing an LP after onboarding. The advisor does that through the usual advisor screens, as today.
- Any change to the emails sent, and any approval of commitments or alert to the fund team.
- Switching into the fund's company. The advisor never does this.
- Other import types. An advisor can use the onboarding import only.

## Validation Rules

- Onboard is required on the chosen fund, every time, for the wizard and for each sheet row.
- A commitment is required for an advisor onboarding. The advisor only ever sees LPs through a commitment.
- The advisor firm must be one the fund company works with, or the advisor's own firm.
- All other wizard rules are unchanged.

## Behavior Rules

- **Default advisor** is the person onboarding. They may choose another advisor, or none. With none, they lose sight of that LP; the screen warns before submit.
- **Removing Onboard** stops new onboarding. LPs already onboarded stay with the advisor.
- **All or nothing** per LP, as today.
- **Fund staff** are unaffected; they keep the wizard exactly as it is.

## Resolved Design Decisions

| # | Decision | Decided |
|---|---|---|
| 1 | Separate **Onboard** permission, not Create | 2026-12-21 |
| 2 | Advisor is an LP-side advisor, not fund staff, and sees only what they advise | 2026-12-21 |
| 3 | Advisor stays at home and enters through **Onboard LPs** (no switching) | 2026-12-21 |
| 4 | The onboarder is the default advisor of each commitment | 2026-12-21 |
| 5 | No approval step for advisor-created commitments | 2026-12-21 |
| 6 | No emails or alerts about commitments; KYC emails are sent as today, including when the KYC is sent to the fund | 2026-12-21 |

## Capabilities

### New Capabilities
- `investors/advisor-lp-onboarding`: the Onboard fund permission, the advisor's entry, the wizard and import for advisors, and the default advisor.

### Modified Capabilities
<!-- none: no existing requirement changes for fund staff -->

## Impact

- The fund's Actions menu: a new Onboarding Partners screen (give, list and remove Onboard).
- The Onboard Stakeholder wizard and the onboarding import (a second kind of user).
- The advisor's menu.
- No change to emails, KYC, commitments, or what an advisor sees afterwards.

## Benefits

- LPs reach the fund faster, with no re-keying.
- The fund gives an advisor exactly one power, and can see who used it.
- The advisor sees their own LPs from the first minute.

## FAQ

| Question | Answer |
|---|---|
| Why not give the advisor Create? | Create allows other things on a fund; Onboard allows exactly one. |
| Can the advisor see other LPs of the fund? | No. Only LPs where they are the advisor. |
| What if the advisor leaves? | The fund removes Onboard. Existing LPs stay with the advisor's firm until the fund changes the advisor, as today. |
| Does the LP get an email? | Yes, the same KYC email the wizard sends today. |
| Who is recorded as having onboarded the LP? | The advisor, on every record, plus the upload for sheets. |
| Can the fund see what the advisor onboarded? | Yes, the LPs are in the fund's normal lists. |

## Design Principle for the Next Phase

- The wizard and import already create everything. Reuse them; add one authority check and one default. Don't build a second onboarding path.
- The risk is the wizard's many internal permission checks, which assume fund staff. The design must replace them with one clear rule, not weaken each.
