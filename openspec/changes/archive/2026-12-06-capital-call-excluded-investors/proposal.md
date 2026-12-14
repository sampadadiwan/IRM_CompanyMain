# Excluded Investors in a Capital Call — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md)
> **Background:** [docs/modules/funds/capital_call_excluded_investors.md](../../../docs/modules/funds/capital_call_excluded_investors.md) — the brainstorm this proposal is built from.
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- A fund manager sometimes has to leave investors out of one call: an LP with excuse rights
  for a deal, or an LP barred from a sector.
- Today there is no way to do that. The only workaround is an **Upload** call where the
  team works out every investor's amount in a spreadsheet by hand.
- For an **Investable Capital %** call the hand calculation is easy to get wrong: the
  remaining investors' shares no longer add up to 100%, so either the call collects less
  than intended or someone has to rescale every share by hand.
- Nothing stops a call asking an investor for **more than they have left to draw** of their
  commitment. That becomes more likely once others cover an excluded investor's share.

```mermaid
flowchart LR
    A["₹10 cr call<br/>A 40% · B 30% · C 20% · D 10%"] --> B{"C excluded"}
    B --> C["Shares left: 80%"]
    C --> D["Call collects only ₹8 cr<br/>unless someone rescales by hand"]
```

## What Changes

- On a new capital call, the manager can **pick investors to exclude**. Excluded investors
  get no remittance and no notice in that call.
- A single checkbox, **"Other investors make up any shortfall"**, decides whether the others
  cover the money the call can't collect from excluded or capped investors.
- **No one is ever called above their undrawn commitment** on calls created after this
  ships. An investor who would be is **capped**; what is cut is either spread to others (box
  ticked) or reported as a **shortfall** (box unticked).
- A **breakdown** shows exactly how every investor's amount was worked out: base share,
  share of excluded investors, cap cut, share of capped investors, final amount. It appears
  as a live preview on the call form, on a new **Allocation** tab of the call, and in a
  "How this amount was worked out" box on each remittance.
- **BREAKING (new calls only):** a call created after release caps every investor at their
  undrawn commitment, even with nobody excluded. Calls that exist on release day keep
  today's amounts, even when recomputed.

### Key concepts

```mermaid
flowchart TD
    Call["Capital call"] --> Base["Base share<br/>(each investor's normal amount)"]
    Call --> Excl["Excluded investors"]
    Excl --> Gap1["Excluded share"]
    Base --> Cap["Cap at undrawn commitment"]
    Cap --> Gap2["Cap cut"]
    Gap1 --> Box{"Make up<br/>any shortfall?"}
    Gap2 --> Box
    Box -- "ticked" --> Spread["Spread to investors<br/>with room"]
    Box -- "unticked" --> Short["Shortfall<br/>(not called)"]
    Spread --> Final["Final amount + breakdown"]
    Short --> Final
```

| Concept | What it means for you | Example |
|---|---|---|
| **Base share** | What an investor pays with nobody excluded and nobody capped | 10% of B's ₹30 cr commitment = ₹3.00 cr |
| **Excluded investor** | An investor left out of this one call | C, who has excuse rights for this deal |
| **Excluded share** | The base share an excluded investor would have paid | C's ₹2.00 cr |
| **Undrawn commitment** | Commitment minus everything called from it in other calls | D: ₹10 cr − ₹9.45 cr called = ₹0.55 cr |
| **Cap / cap cut** | Lowering an amount to the undrawn commitment; the cut is the difference | D asked ₹1.25 cr, capped at ₹0.55 cr → cut ₹0.70 cr |
| **Make up any shortfall** | The one checkbox: do the others cover excluded shares and cap cuts? | Ticked → total stays ₹10.00 cr |
| **Shortfall** | Money the call wanted but does not call | ₹2.45 cr: ₹2.00 cr excluded (C), ₹0.45 cr capped (D) |
| **Pass** | One round of capping and spreading; spreading can push someone else over their cap | Pass 2 caps C after C covered part of D's cut |
| **Own %** | The final amount as a % of the investor's own commitment | A pays ₹5.40 cr on ₹40 cr = 13.5% |
| **Breakdown** | The step-by-step lines that add up to the final amount | Base ₹3.00 + excluded ₹0.75 + capped ₹0.30 = ₹4.05 cr |

**Excluded investor**
- What: an investor (folio) picked on the call form who is left out of that call only.
- Why: excuse rights, sector restrictions, or a side-letter carve-out.
- Does NOT cover: excusing them from the *investment*. The portfolio investment's Excused
  Folios list is still set by hand.
- Example: C is excluded from "Q4 2026 — Acme deal"; C still appears in every other call.

**Make up any shortfall (the checkbox)**
- What: one switch for both kinds of gap — excluded shares and cap cuts.
- Why one switch: of the four combinations, only "cover both" and "cover neither" make sense
  (see [Resolved Design Decisions](#resolved-design-decisions)).
- Default: ticked for Investable Capital % calls, unticked for Percentage of Commitment.
- Example: unticked on a 10% call → A, B and D still pay exactly 10%.

**Cap at undrawn commitment**
- What: nobody is called above their undrawn commitment, whatever the checkbox says.
- Why: an investor cannot be asked for money beyond their commitment.
- Does NOT cover: recallable distributions — CapHive does not track them as a figure, so they
  are not added back.
- Example: D has ₹0.55 cr left, so D's amount never goes above ₹0.55 cr.

### Flow Diagram

Creating a call — before:

```mermaid
flowchart LR
    A["Pick basis, closes, %"] --> B["Save"] --> C["Every investor in the closes<br/>gets a remittance"]
    D["Need to leave someone out?"] --> E["Build an Upload sheet by hand"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class E manual
```

Creating a call — after:

```mermaid
flowchart LR
    A["Pick basis, closes, %"] --> X["Pick excluded investors"]
    X --> P["Preview breakdown<br/>+ shortfall checkbox"]
    P --> B["Save"] --> C["Remittances for everyone<br/>not excluded, capped and spread"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class X,P new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund admin (can create calls) | Creates the call, picks excluded investors, checks the preview |
| Ravi | Approver | Reviews the Allocation tab and approves the call |
| Investors A, B, D | LPs | Receive call notices with their own amounts |
| Investor C | Excluded LP | Receives nothing for this call |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund with commitments<br/>A, B, C, D"]
    end
    subgraph PB["Part B — every call with exclusions"]
        B1["B1 New Call › Classic Form"] --> B2["B2 Pick basis, closes, %"]
        B2 --> B3["B3 Pick excluded investors"]
        B3 --> B4{"B4 Preview shows<br/>a shortfall?"}
        B4 -- "yes" --> B5["B5 Tick or untick<br/>make up shortfall"]
        B4 -- "no" --> B6
        B5 --> B6["B6 Save"]
        B6 --> B7{"B7 Saved?"}
        B7 -- "refused" --> B3
        B7 -- "yes" --> B8["B8 Remittances generated"]
        B8 --> B9["B9 Ravi checks Allocation tab"]
        B9 --> B10["B10 Approve and notify"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Recompute Call"] --> C2["C2 Same exclusions,<br/>fresh breakdown"]
    end
    P0 --> B1
    B10 --> C1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B10 every
    class C1,C2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A fund with commitments | Investors to call and exclude | Commitments screen or import |
| For Investable Capital % calls: an "Investable Capital Percentage" account entry per folio | The base share | Fund formulas / allocation run |
| Create rights on capital calls | To make the call | Fund access |

There is no Part A: nothing needs setting up once. The feature is on the call form for every
firm.

### Part B — every call with exclusions

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Fund › Calls › New Call › Classic Form | Start a call | Opens the form | Step 1 of the call wizard |
| B2 | Meera | Step 3 Call Basis & Amounts | Choose "Percentage of Commitment", closes "All", 10% | Preview recalculates | Breakdown with ① Base and ⑥ Final only |
| B3 | Meera | Step 3 › Excluded investors | Pick "Investor C – F-003" | Preview recalculates | C shows "Excluded"; a shortfall line appears |
| B4 | — | Step 3 › Preview | — | Works out gaps and caps | Checkbox appears because there is a shortfall |
| B5 | Meera | Step 3 › "Other investors make up any shortfall" | Tick it | Preview spreads C's share and D's cap cut | "Total stays ₹10.00 cr" |
| B6 | Meera | Form › Save | Save | Validates exclusions; saves the call | Call page |
| B7 | — | — | (refusal path) | e.g. every investor excluded | "At least one investor must remain in the call" |
| B8 | System | Call › Remittances tab | — | Creates remittances for A, B, D only, with the breakdown stored | Live progress "Generating remittances… 3 of 3" |
| B9 | Ravi | Call › Allocation tab | Open the tab | Shows the stored breakdown | Table ① to ⑥ with totals and any shortfall |
| B10 | Ravi | Call › Approve, then Send Notification | Approve and send | Existing approval and notices | A, B and D receive notices; C receives nothing |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Call › Recompute Call | Recompute after a commitment changes | Rebuilds the allocation with the same exclusions | "Recompute Call job started." |
| C2 | — | Call › Allocation tab | — | Every remittance gets a fresh breakdown | Updated amounts; approval withdrawn if maker–checker is on and figures moved |

### What you see

The call form preview (Percentage of Commitment, 10%, C excluded, D has ₹0.55 cr undrawn, box ticked):

```
┌─ 3. Call Basis & Amounts ────────────────────────────────────────────────────────────────────┐
│ Call Basis      [Percentage of Commitment ▾]   Applicable To [All ×]   All closes: [10] %   │
│ Excluded investors  [Investor C – F-003 ×]                                                   │
│ ☑ Other investors make up any shortfall        Total stays ₹10.00 cr                         │
│                                                                                              │
│ Allocation preview                                                                           │
│ Investor  Commitment  Undrawn   ①Base   ②Excluded  ④Cap cut  ⑤Capped  ⑥Final    Own %       │
│ A         ₹40.00 cr   ₹20.00    ₹4.00   +₹1.00     —         +₹0.40   ₹5.40 cr  13.5%       │
│ B         ₹30.00 cr   ₹15.00    ₹3.00   +₹0.75     —         +₹0.30   ₹4.05 cr  13.5%       │
│ C         ₹20.00 cr   —         ₹2.00   −₹2.00     —         —        Excluded  —           │
│ D         ₹10.00 cr   ₹0.55     ₹1.00   +₹0.25     −₹0.70    —        ₹0.55 cr  5.5%        │
│ Total                           ₹10.00  ₹0.00      −₹0.70    +₹0.70   ₹10.00 cr             │
└──────────────────────────────────────────────────────────────────────────────────────────────┘
```

The arithmetic:
- ① Base = 10% × commitment: 4.00 + 3.00 + 2.00 + 1.00 = ₹10.00 cr
- ② C's ₹2.00 cr spread 40 : 30 : 10 → A +1.00, B +0.75, D +0.25
- ④ D's 1.25 is above its ₹0.55 cr undrawn → cut 0.70
- ⑤ 0.70 spread over A and B, 40 : 30 → +0.40, +0.30
- ⑥ 5.40 + 4.05 + 0.55 = ₹10.00 cr

The same call with the box unticked:

```
│ ☐ Other investors make up any shortfall   Total drops to ₹7.55 cr.                          │
│                                           Shortfall ₹2.45 cr: ₹2.00 cr excluded (C),        │
│                                           ₹0.45 cr capped (D)                               │
│ A ₹4.00 · B ₹3.00 · C Excluded · D ₹0.55 (capped −₹0.45)                                     │
```

B's remittance page:

```
┌─ How this amount was worked out ───────────────────────────┐
│ Base: 10% of ₹30.00 cr commitment ............. ₹3.00 cr   │
│ + Share of excluded investors (C) .............. ₹0.75 cr  │
│ + Share of capped investors (D) ................ ₹0.30 cr  │
│ = Capital called ............................... ₹4.05 cr  │
│                                   (13.5% of commitment)    │
└────────────────────────────────────────────────────────────┘
```

### What goes wrong

- **Every investor excluded.** Meera excludes A, B, C and D. Save is refused with "At least
  one investor must remain in the call". She removes one exclusion and saves.
- **Nobody has room left.** Box ticked, but every non-excluded investor is already at their
  cap. The preview and the Allocation tab show "Shortfall ₹0.30 cr: no investor has
  undrawn commitment left". Meera can save the call as it is, or cancel and raise the cut
  another way. Nobody is ever called above their commitment.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Pick excluded investors on the call form | Meera | Every call that needs it |
| 2 | Tick or untick "make up any shortfall" (default is usually right) | Meera | Only when a shortfall shows |
| 3 | Check the Allocation tab before approving | Ravi | Every call with exclusions or caps |

---

## User Stories

### US-1: Exclude investors from a call

**As a** fund admin,
**I want** to pick investors to leave out of a new capital call,
**So that** an LP with excuse rights is never called for that deal.

**Acceptance criteria:**
- Step 3 of the new-call form has an "Excluded investors" multi-select listing the fund's
  folios as "Investor name – Folio".
- Excluded investors get no remittance, no notice, no reminder and no generated document
  for that call.
- On edit, the excluded investors are shown read-only, like the call basis and closes.
- Upload calls do not show the field.

### US-2: Decide who covers the gap

**As a** fund admin,
**I want** one checkbox that decides whether the others make up the shortfall,
**So that** an Investable Capital % call still collects the amount I typed in.

**Acceptance criteria:**
- "Other investors make up any shortfall" shows only when the preview finds a shortfall.
- Ticked by default for Investable Capital % calls, unticked for Percentage of Commitment.
- A choice the user made by hand is kept when they switch the call basis.
- The line beside it reads "Total stays ₹X" when ticked, or "Total drops to ₹Y. Shortfall
  ₹Z: …" with each source named, when unticked.

### US-3: Never call above commitment

**As a** fund admin,
**I want** the call to cap any investor at their undrawn commitment,
**So that** no LP is asked for money they did not commit.

**Acceptance criteria:**
- On calls created after release, no remittance's capital amount exceeds the investor's
  undrawn commitment (commitment minus amounts called in other calls).
- The cut is spread to investors with room when the box is ticked, otherwise it is shown as
  a shortfall.
- Spreading repeats in passes until nobody is over their cap, or nobody has room left.

### US-4: See how every amount was worked out

**As an** approver,
**I want** a breakdown of every investor's amount,
**So that** I can check the call before approving it.

**Acceptance criteria:**
- The call has an "Allocation" tab, shown only when the call has excluded investors or a cap
  was applied.
- The tab shows Investor, Commitment, Undrawn, ① Base, ② Share of excluded, ④ Cap cut, ⑤
  Share of capped (one pair per pass), ⑥ Final, Own %, a totals row and any shortfall row.
- Columns that did not apply are hidden.
- Each remittance page has a "How this amount was worked out" box that adds up to its
  capital called.

---

## UI Behavior

### New call form — step 3

```
┌─ 3. Call Basis & Amounts ─────────────────────────────────────────────────┐
│ Call Basis        [Investable Capital Percentage ▾]                       │
│ Applicable To     [All ×]                                                 │
│ Amount To Be Called [10,00,00,000]                                        │
│ Excluded investors [Investor C – F-003 ×]  ⓘ                              │
│ ☑ Other investors make up any shortfall  ⓘ   Total stays ₹10.00 cr       │
│ ┌ Allocation preview ───────────────────────────────────────────────────┐ │
│ │ (table as in What you see)                                            │ │
│ └───────────────────────────────────────────────────────────────────────┘ │
└───────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The preview reloads about half a second after any change to basis, closes, close
  percentages, amount to be called, call date or exclusions. The rest of the form is not
  reloaded.
- The preview lists up to 50 investors, largest first, plus the totals and shortfall rows. A
  line "Showing 50 of 312 investors — totals cover all" appears when there are more.
- The checkbox and its total line hide when there is no shortfall.
- ⓘ on Excluded investors: "Investors left out of this call. They get no remittance, notice or
  reminder for it."
- ⓘ on the checkbox: "When ticked, investors with undrawn commitment cover the share of
  excluded investors and of investors capped at their commitment."

### Call page — Allocation tab

- A new pill tab "Allocation" after "Remittances", loaded lazily.
- Shown only when the call has excluded investors or any remittance was capped.
- Lists every investor in the call with the stored breakdown, the Excluded investors as rows
  marked "Excluded", a totals row, and the shortfall row.

### Remittance page

- A "How this amount was worked out" card under Remittance Details, only on remittances
  whose amount was adjusted (share of excluded, cap cut, or share of capped).
- Fees appear on their own lines below "Capital called", as the remittance already shows.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Adding or removing exclusions after the call is created | Later; create a new call today |
| Excluding an investor from fees only | Later; exclusion removes the whole remittance |
| Copying exclusions onto the portfolio investment's Excused Folios | Manual, as today |
| Recallable distributions in the undrawn amount | Not tracked as a figure in CapHive |
| LPA limits on how much extra one LP may cover | Later; the cap mechanism allows it |
| Upload calls | The upload already decides who pays |
| Rescaling Investable Capital % calls limited to some closes when nobody is excluded or capped | Unchanged; behaves as today |
| Calls that exist on release day | Unchanged; never capped |
| Excluded investors in the call importer | Later |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Excluded investors | Each must be a folio of this fund: "Excluded investors must be commitments of this fund" | None |
| Excluded investors | Each must be in a close the call applies to: "Excluded investors must be in the closes this call applies to" | None |
| Excluded investors | Not every investor in the call: "At least one investor must remain in the call" | None |
| Excluded investors | Not on Upload calls: "Excluded investors can't be used with Upload calls — the upload decides who pays" | None |
| Excluded investors | Can't be changed after the call is created | Read-only on edit |
| Make up any shortfall | Yes / No | Yes for Investable Capital % (and other account-entry bases); No for Percentage of Commitment |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Investor excluded, box ticked | Others pay more; "Total stays ₹10.00 cr" |
| Investor excluded, box unticked | Others pay their base share; "Total drops to ₹8.00 cr. Shortfall ₹2.00 cr: ₹2.00 cr excluded (C)" |
| An investor's amount exceeds undrawn | Capped; "Capped at undrawn commitment (₹0.55 cr)" line on their breakdown |
| Spreading pushes another investor over | A second pass; extra "Pass 2" columns on the Allocation tab |
| Box ticked, nobody has room | "Shortfall ₹0.30 cr: no investor has undrawn commitment left" |
| No exclusions, nobody capped | No checkbox, no Allocation tab, amounts exactly as today |
| Call created before release, recomputed | Amounts exactly as today; never capped |
| Excluded investor | No remittance, no notice, no reminder, no document; the journey's "Create remittances" does not wait for them |
| Approval with maker–checker on, Recompute Call changes amounts | Approval withdrawn, as for any figure change today |
| Rounding | The total equals the target exactly; any cent left over goes to the largest investor with room, shown as a "Rounding" line |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | One checkbox or two (excluded / capped)? | One. "Cover excluded but not capped" and the reverse have no sensible meaning |
| 2 | Spread over the whole call or per close? | One factor across the whole call; ratios between closes are kept |
| 3 | Rescale close-limited Investable Capital % calls with nobody excluded? | No — behaves as today (brainstorm Option B, the safer choice) |
| 4 | Do excluded investors keep their fees? | No — exclusion removes the whole remittance. Fees are never spread |
| 5 | Record for the excluded investor? | No remittance at all; the call keeps the list and the Allocation tab shows them as Excluded |
| 6 | Which calls are capped? | Calls created after release. Existing calls keep today's amounts |
| 7 | Copy exclusions onto the investment's Excused Folios? | No — manual, as today |
| 8 | Recallable distributions in "undrawn"? | Not added — not tracked as a figure in CapHive (brainstorm 5.1 assumed they were) |
| 9 | Change exclusions after creation? | No — locked, like call basis and closes |

---

## Capabilities

### New Capabilities

- `funds/capital-call-excluded-investors`: excluding investors from a call, the "make up any
  shortfall" checkbox, capping at undrawn commitment, and the allocation breakdown.

### Modified Capabilities

- `funds/capital-call-journey`: "Create remittances" no longer expects a remittance for
  investors excluded from the call.

---

## Impact

- The capital call form (step 3) and its read-only edit summary.
- The capital call page: a new Allocation tab.
- The remittance page: a breakdown card.
- How remittance amounts are worked out when remittances are generated or the call is
  recomputed.
- The capital call journey's "Create remittances" step.
- The approval figures watched by maker–checker.
- The AI tools (MCP) are unchanged: the new fields are not exposed as filters.

---

## Benefits

1. Excuse rights are handled in the call itself, not in a side spreadsheet.
2. Investable Capital % calls collect exactly the amount entered, even with exclusions.
3. No LP is ever called above their commitment on new calls.
4. Every amount comes with its working, so approvers and LPs can check it.

---

## FAQ

| Question | Answer |
|---|---|
| Who can exclude investors? | Anyone who can create a capital call in that fund. |
| Do excluded investors get an email? | No. They have no remittance in that call, so no notice or reminder is sent. |
| Can I exclude someone after creating the call? | No. Create the call again with the right exclusions. |
| What happens to calls we already have? | Nothing. They keep today's amounts, even if recomputed. |
| Will normal calls change? | A call created after release with nobody over their commitment comes out exactly as today. Only an investor who would be over their undrawn commitment is capped. |
| Does the call notice show the new %? | Each remittance stores the investor's own % of commitment, so notices that use the remittance % show it. Notices that print the call-level % still show the call's %. |
| What about fees? | Excluded investors pay no fees in that call. Others' fees are worked out as today and never spread. |
| Does this change billing or notifications? | No new notifications; no billing change. |
| How is the shortfall funded? | It isn't, by this call. It is shown so the manager can decide (another call, GP, co-investor). See [design.md](design.md). |

---

## Design Principle for the Next Phase

- Keep one call-level calculation that every path (generate, recompute, preview, a commitment
  added later) reads, instead of per-remittance logic that has to agree with itself.
- Leave the existing per-remittance formulas untouched for unadjusted rows, so old calls and
  ordinary new calls give exactly today's numbers.
- Risk of complexity: multi-currency folios and the pass loop. The design must state the
  currency the calculation runs in and bound the number of passes.
- Risk of slowness: the ICP lookup and "called in other calls" totals over large tables. The
  design must load them in a fixed number of grouped queries per call.
