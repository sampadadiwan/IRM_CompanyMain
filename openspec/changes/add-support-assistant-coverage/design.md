# Support Assistant Coverage — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Real class, method, table and path names live in the diagrams and tables.

> **Zoom one picture.** Part 1 draws the idea in plain words; Part 2 redraws the SAME picture with
> real names; Part 3 has one card per box; Part 4 is reference. ①②③ mean the same box everywhere.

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
  - [① Lookup catalogue](#-lookup-catalogue)
  - [② Area switches](#-area-switches)
  - [③ Lookup list](#-lookup-list)
  - [④ Lookups](#-lookups)
  - [⑤ Visibility rules](#-visibility-rules)
  - [⑥ Record finder](#-record-finder)
  - [⑦ AI clients](#-ai-clients)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Nineteen new read-only MCP lookups (deals, open-ended funds, side letters, fund fees, fund ledger and
  statements, tasks and notes, email templates), each a YAML entry in the ontology plus a thin call — the
  pattern add-support-assistant set for its twelve lookups.
- An **area** on every lookup, old and new, and one **area switch** check in the single lookup list
  (`McpToolRegistry.for`) that both the in-app Support Assistant and `/mcp` already use.
- Four list rules (policy scopes) tightened so the new lookups inherit no gap.

### The idea in one picture

```mermaid
flowchart LR
    C["① Lookup catalogue<br/>each lookup's description,<br/>inputs and area"]
    S["② Area switches<br/>is this area on for the<br/>firm and the user?"]
    L["③ Lookup list<br/>the lookups this user<br/>is offered now"]
    K["④ Lookups<br/>read the records<br/>a question needs"]
    V["⑤ Visibility rules<br/>what this user may see,<br/>same as the screens"]
    R["⑥ Record finder<br/>one record by type and id,<br/>for notices, history, workflow"]
    A["⑦ AI clients<br/>Support Assistant and<br/>external MCP clients"]
    C -- "area per lookup" --> L
    S -- "on or off" --> L
    L -- "offered lookups" --> A
    A -- "calls one" --> K
    K -- "reads through" --> V
    K -- "one record" --> R
    R -- "type's area" --> S
    R -- "may open it?" --> V
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SW["Switches (set by people)"]
        FF["Firm feature<br/>CapHive switches per firm"] --> MA["Module access<br/>firm admin switches per user"]
        SA["Firm agent switch<br/>e.g. side-letter agent"]
    end
    subgraph CAT["The catalogue"]
        LK["Lookup"] --> AR["Area"]
    end
    AR -- "decided by" --> FF
    AR -- "decided by" --> MA
    AR -- "decided by" --> SA
    LK --> VR["Visibility rule<br/>(policy scope + show?)"]
    LK --> RT["Record type<br/>(record finder)"]
    RT --> AR
```

- The top box is what people switch today — nothing new to configure.
- The middle box is the catalogue: every lookup names one area.
- The bottom: a lookup reads through the screens' visibility rules; a record type carries its area too.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Lookup | One MCP tool an AI client may call | `list_deal_pipeline` | `app/packs/ai/mcp_server/ontology/*.yml` + a tool class |
| Lookup catalogue | All lookups' descriptions, inputs and areas, generated into tool schemas | `deal_investor.yml` | ontology YAML |
| Area | The part of CapHive a lookup reads | `deals` | `area:` key in the ontology |
| Firm feature | A per-firm switch CapHive sets | Deals on for Golden Angels | `entities.permissions` bitflag |
| Module access | A per-user switch the firm admin sets; reading it also requires the firm feature | Kiran: Funds yes, Deals no | `users.permissions` bitflag (`user.enable_deals`) |
| Firm agent switch | A per-firm switch for an AI agent; side letters hang off one | `side_letter_obligation_agent` | `entities.support_agents` bitflag |
| Area switch | The rule "is this area open to this user now" | deals → `user.enable_deals` | `ai/mcp_server/config/mcp_areas.yml` |
| Ungated area | An area with no switch; always open | `none` (notifications, tasks, templates) | `mcp_areas.yml` |
| Lookup list | The lookups offered to one user for one question | Meera: 52, Kiran: 44 | Not stored (worked out per question) |
| Visibility rule | The screen's list rule (policy scope) and open rule (`show?`) | `DealInvestorPolicy::Scope` | Pundit policies |
| Record type | A kind of record the notices / history / workflow lookups accept | `Deal` | `McpRecordLookup::TYPES` |
| Fixed filter | A lookup input with a fixed meaning (fund, dates, status) instead of a free search | `fund_id`, `from_date` | ontology `params:` |
| Search lookup | A lookup that takes a free Ransack query over allowlisted fields | `list_deals` with `name_cont` | ontology `fields:` + model `ransackable_attributes` |

#### Area switch — what decides an area

- **What:** each area names the switch the screens use for that part of CapHive.
- **Why:** the assistant must never offer a lookup for a screen the user cannot open.

| Kind of switch | How it is read | Example area |
|---|---|---|
| Module access | `user.enable_<x>` (user bit AND firm bit) | deals → `enable_deals` |
| Module access + firm feature | `user.enable_<x>` AND `entity.permissions.<y>?` | evergreen → `enable_funds` + `enable_evergreen_funds` |
| Firm feature only | `entity.permissions.<y>?` | workflows → `enable_workflow_templates` |
| Firm agent switch | `entity.support_agents.<z>?` | side_letters → `side_letter_obligation_agent` |
| None | always open | notifications, tasks, templates |

**What it does NOT cover:** which records inside an area the user sees — that is the visibility rule (⑤).

```mermaid
sequenceDiagram
    actor K as Kiran
    participant L as Lookup list
    participant S as Area switches
    K->>L: asks a question
    L->>S: deals open for Kiran?
    S-->>L: no (enable_deals off)
    L->>S: funds open for Kiran?
    S-->>L: yes
    L-->>K: assistant gets fund lookups, no deal lookups
```

**Rules**
- Decided once per question (when the turn starts), never mid-answer.
- A lookup with no `area:` fails catalogue loading (no silent "always on").
- Advisors switched into a firm: `user.enable_<x>` already reads their grant's permissions (`get_permissions`).

#### Fixed filter vs search lookup

- **What:** a search lookup takes a Ransack query over fields the model allowlists; a fixed-filter lookup
  takes a few named inputs (fund, dates, status) and builds the query itself.
- **Why:** many new models have no `ransackable_attributes`; adding them changes existing models (D5).

| Kind | When | Example |
|---|---|---|
| Search | Model already allowlists fields | `list_deals`, `list_tasks`, `list_notes`, `list_side_letter_obligations` |
| Fixed filter | Model has no allowlist | `list_fund_navs(fund_id, from_date, to_date)` |

**What it does NOT cover:** aggregates on fixed-filter lookups (they return rows only).

### Walkthrough: one example, start to finish

Setup: Golden Angels has Deals and Funds on, Open-ended funds off. Meera (company admin) has every module;
Kiran (employee) has Funds only, with access to Golden Angels Fund I. Legend: ✓ done · ● we are here
(working on this, not done yet) · ○ not reached.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:02 | Meera asks "Why is Nova Robotics Series B stuck?" | the lookup list (③) asks the area switches (②) for each lookup in the catalogue (①) | ✓&nbsp;Question&nbsp;saved<br>**●&nbsp;Choose&nbsp;lookups**<br>○&nbsp;Read&nbsp;records<br>○&nbsp;Answer |
| 2 | 10:02 | The assistant calls `list_deals` then `list_deal_pipeline` | the AI client (⑦) calls lookups (④), which read through `DealPolicy`/`DealInvestorPolicy` (⑤) | ✓&nbsp;Question&nbsp;saved<br>✓&nbsp;Choose&nbsp;lookups<br>**●&nbsp;Read&nbsp;records**<br>○&nbsp;Answer |
| 3 | 10:03 | The answer shows 12 investors, 5 idle at "Term sheet sent" | — | ✓&nbsp;Question&nbsp;saved<br>✓&nbsp;Choose&nbsp;lookups<br>✓&nbsp;Read&nbsp;records<br>**✓&nbsp;Answer** |
| 4 | 10:05 | Kiran asks the same question | the area switches (②) say deals are closed for Kiran; the lookup list (③) leaves out every deal lookup | ✓&nbsp;Question&nbsp;saved<br>**●&nbsp;Choose&nbsp;lookups**<br>○&nbsp;Read&nbsp;records<br>○&nbsp;Answer |
| 5 | 10:05 | **Stall:** the assistant has no deal lookup; it says so and offers escalation | the AI client (⑦) answers from guides | ✓&nbsp;Question&nbsp;saved<br>✓&nbsp;Choose&nbsp;lookups<br>✓&nbsp;Read&nbsp;records&nbsp;(none)<br>**✓&nbsp;Answer:&nbsp;can't&nbsp;look&nbsp;up** |
| 6 | 10:07 | Kiran asks for the history of Deal 41 by id | the record finder (⑥) refuses: type `Deal` is in area deals, closed for Kiran (②) | "Deal 41 not found or no access" |
| 7 | 10:10 | **Mistake/undo:** Arjun ticks Deals for Kiran by mistake, then unticks it | nothing cached between questions | Kiran's next question: no deal lookups (same as row 4) |
| 8 | 10:15 | Meera asks which template Capital Call 3's notice used | `explain_notice_template` (④) finds the call through the record finder (⑥), then the call's own template, else the fund's | "Capital Call 3 — Golden Angels" template, subject and first lines |

Key moment (row 4):

```
Kiran's lookups for this question
  funds ........ open   (Funds ✓)        → list_funds, list_capital_calls, …
  deals ........ closed (Deals ✗)        → —
  evergreen .... closed (firm: off)      → —
  none ......... open                    → list_notifications, list_tasks, …
```

**What to notice**
- Nothing new is configured: the switches that hide menus also decide lookups.
- The area is data on the lookup, not a branch in code.
- A closed area and an invisible record read the same to the AI: "not found or no access".
- Nothing is remembered between questions, so an undo takes effect at once.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Area on every lookup | The catalogue names each lookup's area; a missing area fails loading | [①](#-lookup-catalogue) |
| 2 | Same switches as the screens | Areas map to module access, firm features or agent switches | [②](#-area-switches) |
| 3 | One gate, one place | `McpToolRegistry.for` filters by area for both the assistant and `/mcp` | [③](#-lookup-list) |
| 4 | Thin lookups | YAML + a call; search where allowlisted, fixed filters otherwise | [④](#-lookups) |
| 5 | Screens' rules, fixed where wrong | Lookups read through policies; four scopes tightened | [⑤](#-visibility-rules) |
| 6 | Record types carry areas | The record finder refuses a closed area's type like a missing record | [⑥](#-record-finder) |

**FAQ**

| Question | Answer |
|---|---|
| Does any setting change? | No. Existing firm and user switches decide areas |
| Why per question and not per conversation? | A switch change must apply at once; the list is cheap to build (bit checks) |
| Can the AI still call a gated lookup by name? | No. The tool set handed to the AI (and to the MCP server) simply doesn't contain it |
| Do external MCP clients change? | Yes, they see fewer lookups when an area is off — the same gate |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    C["① ontology/*.yml + McpOntology<br/><i>area per entity/tool;<br/>new entity files</i>"]:::mod
    S["② McpAreas + config/mcp_areas.yml<br/><i>is the area open<br/>for this user</i>"]:::new
    L["③ McpToolRegistry.for<br/><i>offered tool classes</i>"]:::mod
    K["④ *Tool classes + McpListToolSupport<br/><i>read and serialise rows</i>"]:::new
    V["⑤ Pundit policies<br/><i>Task/Note/DealingDate/FS scopes fixed</i>"]:::mod
    R["⑥ McpRecordLookup<br/><i>TYPES with area</i>"]:::mod
    A["⑦ McpToolBridge + McpController<br/><i>assistant and /mcp</i>"]:::reuse
    C -- "Tool#area" --> L
    S -- "open?(user, area)" --> L
    L -- "Array of Class" --> A
    A -- "klass.call(server_context:)" --> K
    K -- "policy_scope / show?" --> V
    K -- "find(user, type, id)" --> R
    R -- "open?(user, area)" --> S
    R -- "policy_scope + show?" --> V
    click C "#-lookup-catalogue" "Open card ①"
    click S "#-area-switches" "Open card ②"
    click L "#-lookup-list" "Open card ③"
    click K "#-lookups" "Open card ④"
    click V "#-visibility-rules" "Open card ⑤"
    click R "#-record-finder" "Open card ⑥"
    click A "#-ai-clients" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Lookup catalogue | `ontology/*.yml`, `McpOntology::Entity#area`, `McpOntology::Tool#area` | Holds each lookup's description, inputs and area; fails loading on a missing/unknown area | Boot (memoised; dev reloads) | Which area a lookup is in | [card ①](#-lookup-catalogue) |
| ② | Area switches | `McpAreas`, `config/mcp_areas.yml` | Maps an area to its switches and answers `open?(user, area)` | Per question, per tool | Whether an area is open for a user | [card ②](#-area-switches) |
| ③ | Lookup list | `McpToolRegistry.for(user)` | Keeps tools that are `accessible_by?` AND whose area is open | Per question (assistant); per request (`/mcp`) | The offered tool set | [card ③](#-lookup-list) |
| ④ | Lookups | 19 new tool classes in 6 folders; `McpListToolSupport` | Validate inputs, read through ⑤ / ⑥, return named fields | Per tool call | Nothing — they read | [card ④](#-lookups) |
| ⑤ | Visibility rules | `TaskPolicy`, `NotePolicy`, `DealingDatePolicy`, `FinancialStatementPolicy` (fixed); others reused | What a user may list and open | Every read | Which rows | [card ⑤](#-visibility-rules) |
| ⑥ | Record finder | `McpRecordLookup::TYPES` | One record by type and id, if its area is open and the user may open it | Per record-based call | Found vs "not found or no access" | [card ⑥](#-record-finder) |
| ⑦ | AI clients | `McpToolBridge`, `FmCsChatProvider`, `McpController` | Hand the offered set to the AI / MCP server | Per question / request | — (unchanged) | [card ⑦](#-ai-clients) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant J as SupportAssistantTurnJob
    participant P as FmCsChatProvider
    participant Reg as McpToolRegistry
    participant Ar as McpAreas
    participant T as ListDealPipelineTool
    participant Pol as DealInvestorPolicy
    M->>J: question (web)
    J->>P: tools
    P->>Reg: for(Meera)
    loop each tool class
        Reg->>Ar: open?(Meera, tool.area)
    end
    Reg-->>P: offered classes
    P-->>J: RubyLLM tools (McpToolBridge)
    J->>T: call(deal_id: 41)
    T->>Pol: policy_scope(DealInvestor).where(deal_id: 41)
    Pol-->>T: 12 rows Meera may see
    T-->>J: JSON rows
    J-->>M: answer with pipeline table
```

### Lifecycles

N/A — no stored or derived status is added; lookups only read existing statuses (deal, order, NAV, journal,
statement), which are defined in their own modules.

### What users see

N/A — no screen, email or alert changes. The Support Assistant window is unchanged (proposal › UI Behavior);
four existing lists may show fewer rows (card ⑤), with no layout change.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Area is a key in the ontology YAML, entity-level with a tool-level override | Config as data, next to the description it belongs with |
| D2 | Area → switches mapping is one YAML file read by `McpAreas` | One place, no branches, validated at boot |
| D3 | The gate lives in `McpToolRegistry.for` | The single list both the assistant and `/mcp` already use |
| D4 | Module access via `user.enable_<x>`; firm-only flags via `entity.permissions` | Exactly what screens and policies read |
| D5 | No `ransackable_attributes` added; fixed filters where missing | No change to existing models |
| D6 | Policy gaps fixed in the policies | Authorization lives in policies; screens get the fix too |
| D7 | Rows without a policy are read through their parent | One rule per record; no lookup-only rules |
| D8 | Record types carry an area in `McpRecordLookup::TYPES` | A closed area reads like a missing record |
| D9 | Sensitive text cut or never returned, per field, in the ontology `returns` | Visible in the catalogue, testable by the drift guard |
| D10 | Four phases, each shippable | Smaller reviews; the gate first so new lookups are born gated |

#### D1. Area is a key in the ontology YAML

- **Problem:** every lookup must say which part of CapHive it reads; e.g. `list_account_entries` is Funds +
  account entries, `list_notifications` is ungated.
- **Decision:** `area:` at the top of each `ontology/*.yml` entity; an optional `area:` under a tool overrides
  it. `McpOntology::Tool#area` returns the tool's or the entity's. Loading raises `McpOntology::MissingArea`
  for a tool with neither, and `UnknownArea` for a name not in `mcp_areas.yml`.
- **Why:**
  - The description, inputs and area of a lookup live in one file.
  - The drift guard (`mcp_ontology.feature`) already loads every file — a missing area fails it.
- **Not chosen:** an `area "deals"` call in each tool class — splits the lookup's facts across Ruby and YAML.
- **Where:** `app/packs/ai/mcp_server/ontology/*.yml`, `McpOntology`.

#### D2. One YAML maps areas to switches

- **Problem:** areas need their switches (user flag, firm flags, agent flag) without a `case` statement.
- **Decision:** `app/packs/ai/mcp_server/config/mcp_areas.yml` lists each area with `user_flag`,
  `entity_flags`, `support_agent_flag` (any of them; all must hold). `McpAreas.open?(user, area)` reads it;
  the flag names are validated at boot against `User.permissions`, `Entity.permissions` and
  `Entity.support_agents` keys, so no name from the file is ever sent unchecked.
- **Why:** reviewable in one table; adding an area is a YAML change.
- **Not chosen:** a Ruby hash of lambdas — code, not data; harder to review against the screens.
- **Where:** `McpAreas`, `config/mcp_areas.yml`.

#### D3. The gate lives in `McpToolRegistry.for`

- **Problem:** the assistant (`McpToolBridge.tools_for`) and `/mcp` (`McpController#authorized_tools`) must
  never disagree.
- **Decision:** `McpToolRegistry.for(user)` keeps a tool when `tool.accessible_by?(user) &&
  McpAreas.open?(user, tool.area)`.
- **Why:** both callers already go through it (add-support-assistant D-registry); a hidden tool is "unknown
  tool" on `/mcp` because the MCP server is built with only the offered set.
- **Not chosen:** `accessible_by?` overrides per tool class — 50 copies of one rule.
- **Where:** `McpToolRegistry`.

#### D4. Which switch is read

- **Problem:** some areas have a per-user switch (Deals), some only a firm switch (Open-ended funds).
- **Decision:** `user.enable_<x>` where the user flag exists (it already ANDs the firm bit and follows an
  advisor's grant); `entity.permissions.<y>?` for firm-only features; `entity.support_agents.<z>?` for
  side letters.
- **Why:** these are what the sidebar and the policies read (`_sidebar_fund.html.erb`, `DealPolicy#index?`,
  `EvergreenBasePolicy#entity_enabled?`, `SideLetterPolicy::Scope`).
- **Not chosen:** firm switch only — Kiran (no Deals module) would still be offered deal lookups.
- **Where:** `config/mcp_areas.yml` (table in card ②).

#### D5. No new search fields on existing models

- **Problem:** `DealActivity`, `FundNav`, `DealingOrder`, `DealingDate`, `FundLedgerJournal`,
  `FinancialStatement`, `FundUnitSetting`, `CallFee` have no `ransackable_attributes`.
- **Decision:** their lookups are fixed-filter (`kind: detail` with `params:`), building the `where` from named
  inputs; search lookups only where the model already allowlists (`Deal`, `DealInvestor`, `Task`, `Note`,
  `SideLetter`, `SideLetterObligation`, `CustomNotification`).
- **Why:** no change to existing models (memory rule); fixed inputs can't silently widen (Ransack drops
  unknown conditions).
- **Not chosen:** adding `ransackable_attributes` — changes models and the screens' search surface.
- **Where:** ontology `params:`; tool classes.

#### D6. Policy gaps fixed in the policies

- **Problem:** `TaskPolicy::Scope` lists tasks assigned to the user in other firms; `NotePolicy::Scope` lists
  a non-admin's notes from other firms; `DealingDatePolicy` has no Scope, so investors inherit
  `FundBasePolicy`'s `for_investor` although `show?` is GP-only; `FinancialStatementPolicy`'s inherited Scope is
  firm-wide.
- **Decision:** fix each Scope (card ⑤). Approved 2026-12-06 (proposal D4, D8).
- **Why:** authorization lives in policies; the screens had the same gaps.
- **Not chosen:** extra `where` in the lookups — two rules for one list, screens left open.
- **Where:** `TaskPolicy`, `NotePolicy`, `DealingDatePolicy`, `FinancialStatementPolicy`.

#### D7. Rows without a usable policy are read through their parent

- **Problem:** `FundLedgerJournalLine`, `CallFee`, `DealingFill`, `ObligationFulfillment` have no policy;
  `policy_scope(EvergreenFundSetting)` raises (no ForInvestor scopes).
- **Decision:** read them only through a parent the user may open: lines through a journal in
  `policy_scope(FundLedgerJournal)`; call fees through a `CapitalCall` from the record finder; fulfilments
  through an obligation in scope; the evergreen setting as `fund.evergreen_fund_setting` after
  `EvergreenFundSettingPolicy#show?`.
- **Why:** no lookup-only rule; the parent's rule is the screen's rule.
- **Not chosen:** new policies for child rows — YAGNI; no screen lists them alone.
- **Where:** the tool classes in card ④.

#### D8. Record types carry an area

- **Problem:** `list_record_history(Deal, 41)` must refuse when deals are closed, like a missing record.
- **Decision:** `McpRecordLookup::TYPES` maps `"Deal" => { model: "Deal", area: "deals" }`; `find` returns
  NOT_FOUND when `McpAreas.open?` is false, before any query.
- **Why:** one message for missing, invisible and closed (no existence oracle).
- **Not chosen:** relying on `show?` — `ValuationPolicy#show?` ignores module switches.
- **Where:** `McpRecordLookup`.

#### D9. Sensitive fields per lookup, in the catalogue

- **Problem:** notes, template bodies, reminders, evergreen settings carry PII or bank details.
- **Decision:** the tool serialises named fields only; long text is cut (`notes` 300, template text 500,
  as plain text); `payment_instructions`, reminder `email`, `attachment_password`, `bank_account_number`,
  `ifsc_code`, `json_fields`, `frozen_data` are listed under the entity's `unavailable:` so the drift guard
  and `list_record_history` hide them too.
- **Why:** one list per entity, visible to reviewers; reuses the existing `unavailable:` mechanism.
- **Not chosen:** a global regex only — misses model-specific names (`payment_instructions`).
- **Where:** ontology `unavailable:`; tool serialisers.

#### D10. Four phases

- **Problem:** ~20 lookups plus a gate is a large review.
- **Decision:** Phase 1 gate + areas for existing lookups + record types + policy fixes; Phase 2 deals,
  tasks/notes, templates; Phase 3 open-ended, side letters, fees; Phase 4 ledger and statements.
- **Why:** the gate ships first, so every later lookup is gated from birth.
- **Not chosen:** one release — too much to verify at once.
- **Where:** tasks.md.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| B1 | No `investments` area: portfolio companies, portfolio investments, valuations and the cap-table lookups are in `funds` (card ①, ②, ⑥) | Their policies check `user.enable_funds` (`PortfolioInvestmentPolicy#show?`); gating on `enable_investments` (the startup Investments menu) would have removed them from fund firms |
| B2 | The statements scope fix is a new `FinancialStatementPolicy::Scope`, not a change to `FinancialStatementBasePolicy::Scope` (D6, card ⑤) | The base is shared by accounts, definitions, settings and mapping rules, which are not all per fund |
| B3 | `McpRecordLookup.model_for(type)` added; `SupportAssistantPageRef` uses it (card ⑥) | `TYPES` values became `{model:, area:}` |
| B4 | E23 checks the statements lookup, not the screen; E24/X17 check the dealing screen is unchanged; H25 uses a dealing day's journey | The statements and dealing screens authorize the fund (`show?`) before listing, so the scope fixes change only what lookups return; a dealing day starts its journey on creation, so no order setup is needed |
| B5 | A catalogue file's `unavailable:` lists only what must never be returned (passwords, free-text notes, custom fields) — not fields that are merely unfilterable such as a deal's `amount_cents` or a pipeline row's `status` (card ④) | `list_record_history` hides every `unavailable:` field of the record's model (`ListRecordHistoryTool.unavailable_fields`), so listing them there hid a deal's target change from its history (H24) |
| B6 | `list_notice_templates` works out the visible templates in SQL (an admin: the firm's; anyone else: templates on funds they may open and those funds' calls and distributions), not `select { show? }` in Ruby (card ④, LLD › Queries) | A per-row `show?` is one access-rights query per template; the SQL rule gives the same rows (X11) in one query |
| B7 | `list_deal_pipeline` preloads `deal` and `deal_activity` and reads the step title from `deal_activity`, not `current_deal_activity_id` (LLD › Queries) | `current_deal_activity_id` is one query per row; the row's `deal_activity` is the step the pipeline screen shows |
| B8 | Money in the new lookups is `Money#format` (`₹10,000,000.00`), as every existing lookup returns it | One money format across all lookups; the assistant rewrites amounts in the app's own format when it answers |
| B9 | `list_dealing_orders` budget 8 queries, not 6; it also preloads `dealing_fills` | Dealt units come from the order's fills (`DealingOrder#filled_so_far`), and `Fund#evergreen?` reads the firm and the fund's open-ended setting — each one query, whatever the row count |
| B10 | `list_call_fees` lists `CapitalCall#all_call_fees` (the call's own fees and the fee formulas it picked), with `picked_formula` | That is the list `CapitalRemittance#setup_call_fees` works the remittances' fees out from; `call_fees` alone missed picked formulas |
| B11 | `FundLedgerJournal#preload_line_types(types)` added (one additive method; Financial Statements is not live in prod) | `imbalance_cents` reads its lines' account types with one query per journal; the journals lookup reads them once for the page and hands them in, so 100 journals stay 8 queries |
| B12 | `get_statement_checks` returns each check's `key` and its name from `FinancialStatementCalculator.check_label`, and the cash check's amounts as money | The check's name follows the firm's ledger terms ("Bank reconciliation" / "Cash reconciliation"); the calculator stores amounts in cents |

**FAQ**

| Question | Answer |
|---|---|
| Why not gate in `McpToolBridge`? | `/mcp` would stay ungated; the registry is the one list both use |
| What if `mcp_areas.yml` names a flag that doesn't exist? | Boot (and the drift guard) fails with the area and flag named |
| Does the gate cost queries? | No: flags are bitflag columns already loaded on the user and entity |
| Why keep `accessible_by?`? | It stays the per-tool role hook (all return true today); the area is a separate, data-driven rule |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Lookup catalogue

The ontology YAML files, now each with an `area:`; ten new entity files for the new lookups.

| Owns | Reads / receives | Produces |
|---|---|---|
| `area:` per entity/tool; new entity files | `config/mcp_areas.yml` (names only) | `Tool#area`, generated description + schema |

- Existing entities' areas: `fund`, `fund_ratio`, `event`, `fund_deadline`, `capital_*`,
  `capital_commitment`, `allocation_run`, `fund_formula`, `portfolio_investment` → `funds`;
  `account_entry`, `account_entry_explain` → `account_entries`; `fund_unit` → `units`;
  `portfolio_company`, `valuation`, `investment` (cap table) → `funds`; `kpi` → `kpis`;
  `document` → `documents`; `investor` → `investors`; `investor_kyc` → `kycs`; `approval` → `approvals`;
  `import_upload` → `imports`; `workflow_instance` → `workflows`; `notification`, `email_bounce_event`,
  `record_history` → `none`.
- New entity files: `deal`, `deal_investor`, `deal_activity`, `fund_nav`, `dealing_order`, `dealing_date`,
  `evergreen_terms`, `side_letter`, `side_letter_obligation`, `fee_rate`, `call_fee`, `remittance_fees`,
  `fund_ledger_journal`, `financial_statement`, `task`, `note`, `custom_notification` (tool lists in card ④).

**Worked examples:** H1, E1, X1–X2 ([business-rules § 1](business-rules.md#1-area-gate--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Why entity-level with override? | Most entities have one area; `explain_account_entry` sits in its own file anyway |
| What about the drift guard? | It gains the new entities; fixed-filter lookups are exercised with valid params |

### ② Area switches

`McpAreas` answers one question — is this area open to this user — from `config/mcp_areas.yml`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `mcp_areas.yml`, `McpAreas.open?`, boot validation | `user.enable_<x>`, `user.entity.permissions`, `user.entity.support_agents` | true / false |

| Area | user_flag | entity_flags | support_agent_flag | Screens that agree |
|---|---|---|---|---|
| funds | enable_funds | — | — | Funds sidebar section |
| account_entries | enable_funds | enable_account_entries | — | Fund › Account entries tab |
| units | enable_funds | enable_units | — | Fund › Units tab |
| kpis | enable_kpis | — | — | `KpiReportPolicy` |
| investors | enable_investors | — | — | Stakeholders menu, `NotePolicy#index?` |
| kycs | enable_kycs | — | — | `InvestorKycPolicy` |
| documents | enable_documents | — | — | Documents menu |
| approvals | enable_approvals | — | — | Approvals menu |
| imports | enable_import_uploads | — | — | Imports |
| workflows | — | enable_workflow_templates | — | `WorkflowInstancePolicy` |
| deals | enable_deals | — | — | Deals menu, `DealPolicy` |
| evergreen | enable_funds | enable_evergreen_funds | — | `EvergreenBasePolicy#entity_enabled?` |
| fund_ledger | enable_funds | enable_fund_ledger | — | `FundLedgerSettingPolicy#ledger_available?` |
| statements | enable_funds | enable_account_entries | — | Fund › Financial Statements entry |
| side_letters | — | — | side_letter_obligation_agent | `SideLetterPolicy::Scope` |
| notes | enable_investors | — | — | `NotePolicy#index?` |
| none | — | — | — | always open |

```mermaid
flowchart TD
    A["open?(user, area)"] --> N{"area none?"}
    N -- "yes" --> Y["open"]
    N -- "no" --> U{"user_flag set<br/>and user lacks it?"}
    U -- "yes" --> C["closed"]
    U -- "no" --> E{"any entity_flag<br/>off for firm?"}
    E -- "yes" --> C
    E -- "no" --> G{"agent flag set<br/>and off?"}
    G -- "yes" --> C
    G -- "no" --> Y
```

**Worked examples:** H2–H4, E2–E6, X3–X5 ([business-rules § 1](business-rules.md#1-area-gate--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Group company users? | `user.enable_<x>` reads the group entity's bits, as the sidebar does |
| An advisor switched into a firm? | `user.enable_<x>` uses the grant's permissions (`get_permissions`) — same as screens |
| Why is `tasks` ungated? | The Tasks menu shows for every fund/company firm; no switch exists |

### ③ Lookup list

`McpToolRegistry.for(user)` adds one condition.

| Owns | Reads / receives | Produces |
|---|---|---|
| The filter | Tool classes, `McpAreas` | Offered classes |

- Both callers unchanged: `McpToolBridge.tools_for` and `McpController#authorized_tools`.
- `McpToolRegistry.find(name)` (lookup by name for X16) stays over `all` — the bridge only builds offered tools.

**Worked examples:** H5, E7, X6 ([business-rules § 1](business-rules.md#1-area-gate--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Is the list cached? | No — built per question/request; bit checks only |

### ④ Lookups

Nineteen thin tool classes. Search lookups extend `McpListToolSupport`; fixed-filter ones build a `where` from
their params and share a small `McpFixedListSupport#fixed_list` (limit, order, serialise).

| Owns | Reads / receives | Produces |
|---|---|---|
| Tool classes, serialisers | Params; `server_context[:user]` | JSON rows / one JSON object |

| Lookup | Area | Kind | Reads through | Required input |
|---|---|---|---|---|
| list_deals | deals | search | `DealPolicy::Scope` | — |
| list_deal_pipeline | deals | search | `DealInvestorPolicy::Scope` + `deal_id` | deal_id |
| list_deal_steps | deals | fixed | `DealActivityPolicy::Scope` + deal_id (+ deal_investor_id) | deal_id |
| list_fund_navs | evergreen | fixed | `FundNavPolicy::Scope` + fund_id, date window | fund_id |
| list_dealing_orders | evergreen | fixed | `DealingOrderPolicy` scope + fund_id | fund_id |
| list_dealing_days | evergreen | fixed | new `DealingDatePolicy::Scope` + fund_id, window | fund_id |
| get_evergreen_terms | evergreen | fixed | `EvergreenFundSettingPolicy#show?` on `fund.evergreen_fund_setting` | fund_id |
| list_side_letters | side_letters | search | `SideLetterPolicy::Scope` | — |
| list_side_letter_obligations | side_letters | search | `SideLetterObligationPolicy::Scope` | — |
| list_fee_rates | funds | fixed | `FundUnitSettingPolicy::Scope` + fund_id | fund_id |
| list_call_fees | funds | fixed | record finder `CapitalCall` → `call_fees` | capital_call_id |
| explain_remittance_fees | funds | fixed | record finder `CapitalRemittance` → fee audit in `json_fields` | capital_remittance_id |
| list_ledger_journals | fund_ledger | fixed | `FundLedgerJournalPolicy` scope + fund_id, window; lines via journal | fund_id |
| list_financial_statements | statements | fixed | fixed `FinancialStatementPolicy::Scope` | — |
| get_statement_checks | statements | fixed | record finder `FinancialStatement` | id |
| list_tasks | none | search | fixed `TaskPolicy::Scope` (+ record via finder) | — |
| list_notes | notes | search | fixed `NotePolicy::Scope` (+ record via finder) | — |
| list_notice_templates | none | search | `CustomNotificationPolicy::Scope` | — |
| explain_notice_template | none | fixed | record finder → `record.custom_notification(email_method)` → `CustomNotificationPolicy#show?` | record_type, record_id, email_method |

- Every list is capped (default 50, max 100) and ordered newest-first unless the lookup says otherwise.
- Fixed date windows: at most 366 days; default last 90 days.
- `list_deal_pipeline` reports `days_idle` from `last_interaction_date` and the deal's `stagnant_days`
  (not `DealInvestor#stagnant?`, which hard-codes 7).
- `explain_notice_template` uses the model's own `custom_notification` (CapitalCall/CapitalDistribution
  fall back to the fund) — the exact rule the mailers use; it never re-implements template choice.

```mermaid
sequenceDiagram
    participant AI as AI client
    participant T as ExplainNoticeTemplateTool
    participant RF as McpRecordLookup
    participant CC as CapitalCall
    participant Pol as CustomNotificationPolicy
    AI->>T: call(CapitalCall, 3, notify_capital_remittance)
    T->>RF: find(user, CapitalCall, 3)
    RF-->>T: call (area funds open, show? true)
    T->>CC: custom_notification(email_method)
    CC-->>T: fund's template (call has none)
    T->>Pol: show?(template)
    Pol-->>T: true
    T-->>AI: name, subject, enabled, first 500 chars, from "fund"
```

**Worked examples:** H6–H20, E8–E20, X7–X16 ([business-rules § 2–5](business-rules.md#2-deals-tasks-notes-templates--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| Why no aggregate on fixed lookups? | YAGNI; rows are capped and few |
| Why not kanban boards? | The pipeline steps carry the same stages; kanban scopes ignore deal access |
| Why `json_fields` for remittance fees when it is "unavailable"? | Only the fee audit keys are read and named; the rest of `json_fields` is never returned |

### ⑤ Visibility rules

Every lookup reads through the screens' rules; four are fixed.

| Owns | Reads / receives | Produces |
|---|---|---|
| Fixed scopes | user, curr_role, roles | Relations |

| Policy | Today | After | Screens affected |
|---|---|---|---|
| `TaskPolicy::Scope` (employee branch) | `… .or(where(assigned_to_id: user.id))` — any firm | the `or` branch also requires `entity_id = user.entity_id` | Tasks › Assigned to me: never another firm's |
| `NotePolicy::Scope` (non-admin) | `where(user_id: user.id)` — any firm | `where(user_id: user.id, entity_id: user.entity_id)` | Notes list |
| `DealingDatePolicy` | no Scope → `FundBasePolicy` (`for_investor`) | Scope: `none` for investor persona and RM, else `super` | Dealing days (GP screens unchanged) |
| `FinancialStatementPolicy::Scope` (new, on the base's) | `where(entity_id: user.entity_id)` | also `fund_id IN policy_scope(Fund)` | Statements list (FS not live in prod) |

- Role → access (lookups follow screens): company admin — whole firm; employee — funds/deals they have
  access rights to; investor persona / RM — refused by the Support Assistant (X64 of add-support-assistant),
  and on `/mcp` only what their screens show.
- entity_id scoping: every list starts from `policy_scope`; every single record from the record finder (⑥).

**Worked examples:** H21–H22, E21–E24, X17–X20 ([business-rules § 6](business-rules.md#6-list-rules--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Could the Task fix hide a legitimate task? | Only tasks of another firm assigned to the user; they see them when working in that firm |
| Why also RM for dealing days? | RMs are investor-side; `show?` already refuses them |

### ⑥ Record finder

`McpRecordLookup::TYPES` becomes type → model + area; 13 new types.

| Owns | Reads / receives | Produces |
|---|---|---|
| TYPES, the area check | type, id, user | record or NOT_FOUND |

| Type | Area | Notices | History | Workflow |
|---|---|---|---|---|
| Deal | deals | — | ✓ | — |
| DealInvestor | deals | ✓ (`DealActivityMoveNotifier`) | ✓ | — |
| Valuation | funds | — | ✓ | — |
| PortfolioInvestment | funds | — | ✓ | — |
| InvestorAccess | investors | ✓ | ✓ | — |
| CapitalRemittancePayment | funds | ✓ | ✓ | — |
| DealingOrder | evergreen | ✓ | ✓ | ✓ |
| DealingDate | evergreen | ✓ | — | ✓ |
| SideLetterObligation | side_letters | — | — | — |
| Task | none | ✓ | — | — |
| FundLedgerJournal | fund_ledger | — | ✓ | — |
| FinancialStatement | statements | — | — | — |
| CustomNotification | none | — | ✓ | — |

- Existing types gain areas: Fund, CapitalCommitment, CapitalCall, CapitalRemittance, CapitalDistribution,
  CapitalDistributionPayment, AllocationRun, FundFormula → funds; Investor → investors; InvestorKyc → kycs;
  Document → documents; Approval → approvals; ImportUpload → imports.
- A "—" means the lookup returns an empty list or "keeps no history", never an error.

**Worked examples:** H23–H25, E25–E27, X21–X23 ([business-rules § 7](business-rules.md#7-record-finder-and-ai-clients--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| `InvestorAccess` for non-admins? | `InvestorAccessPolicy#show?` is admin-only — non-admins get NOT_FOUND, as on screen |

### ⑦ AI clients

Unchanged: `McpToolBridge.tools_for` (assistant) and `McpController#authorized_tools` (`/mcp`) call
`McpToolRegistry.for`. `FmCsChatProvider#progress_label` already labels `list_/get_/explain_` names.

| Owns | Reads / receives | Produces |
|---|---|---|
| — | Offered classes | Chat tools / MCP server |

- System prompt: one line added — "If you have no lookup for the records a question needs, say you can't
  look those up here and offer escalation" (proposal D3).

**Worked examples:** H26, X24 ([business-rules § 7](business-rules.md#7-record-finder-and-ai-clients--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| Does the prompt list closed areas? | No — naming them would explain access |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Catalogue {
        class McpOntology {
            <<Service>>
            +tool(name) Tool
        }
        class McpOntologyTool {
            <<Value>>
            +area() String
        }
    }
    namespace Gate {
        class McpAreas {
            <<Service>>
            +open?(user, area) Boolean
            +names() Array
        }
        class McpToolRegistry {
            <<Service>>
            +for(user) Array
        }
        class McpRecordLookup {
            <<Service>>
            +find(user, type, id) Array
        }
    }
    namespace Lookups {
        class ApplicationMcpTool {
            <<Tool>>
            +area() String
        }
        class McpFixedListSupport {
            <<Concern>>
            +fixed_list(scope, params) Response
        }
        class ListDealPipelineTool { <<Tool>> }
        class ExplainNoticeTemplateTool { <<Tool>> }
        class ListLedgerJournalsTool { <<Tool>> }
    }
    namespace Policies {
        class TaskPolicy { <<Policy>> }
        class NotePolicy { <<Policy>> }
        class DealingDatePolicy { <<Policy>> }
        class FinancialStatementPolicy { <<Policy>> }
    }
    McpOntology --> McpOntologyTool
    ApplicationMcpTool --> McpOntologyTool : ontology
    McpToolRegistry --> McpAreas
    McpToolRegistry --> ApplicationMcpTool
    McpRecordLookup --> McpAreas
    ListDealPipelineTool --|> ApplicationMcpTool
    ExplainNoticeTemplateTool --|> ApplicationMcpTool
    ListLedgerJournalsTool --|> ApplicationMcpTool
    ListLedgerJournalsTool ..> McpFixedListSupport
    ExplainNoticeTemplateTool --> McpRecordLookup
```

### Data model and schema changes

N/A — no table or column changes. Models are unchanged (D5); four policies change (card ⑤).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | `Tool#area` → String (a key of `mcp_areas.yml`) | Catalogue never calls the gate |
| ② → ③ | `McpAreas.open?(user, area)` → Boolean | Pure: no queries beyond loaded user/entity |
| ③ → ⑦ | `McpToolRegistry.for(user)` → `Array<Class>` | Callers never filter again |
| ⑦ → ④ | `klass.call(server_context: {user:, entity:}, **args)` → `MCP::Tool::Response` | Same as today |
| ④ → ⑤ | `Pundit.policy_scope(user, Model)`, `Pundit.policy(user, rec).show?` | Lookups never scope by hand |
| ④ → ⑥ | `McpRecordLookup.find(user, type, id)` → `[record, nil]` / `[nil, msg]` | Single record by id only through ⑥ |
| ⑥ → ② | `McpAreas.open?(user, TYPES[type][:area])` | Checked before any query |
| ⑥ → ⑤ | `policy_scope(...).find_by(id:)` + `show?` | Unchanged |

### Notifications

No notification is sent, added, changed or suppressed:

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| — (none) | — | Investors: none — lookups only read; internal users: none — escalation is add-support-assistant's existing `CustomerSupportEscalation` | — | — | — | — |

- `explain_notice_template` reads templates; it never renders or sends one.

### Cross-cutting concerns

#### Transactions and queries

- Reads only; no transactions.
- Large tables: `account_entries` untouched by new lookups; `tasks` lists capped and indexed
  (`entity_id, completed, due_date`); `notes` capped; journals require `fund_id` + window.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Lookup raises | Nobody (logged) | `McpToolBridge` returns `{error: "lookup failed"}`; read log records `error` | Existing behaviour |
| Missing/unknown area at boot | Engineers | Boot error, drift guard red | Names tool and area |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `app/packs/ai/mcp_server`; policies stay in their packs | add-support-assistant tools | ①–④, ⑥ |
| 2 | Thin controllers, skinny models | No controllers; tools are thin calls; no model changes | `ListApprovalsTool` | ④ |
| 3 | Single responsibility | Gate = `McpAreas`; list = registry; reading = tools | `McpGovernance` | ②③ |
| 4 | Reuse before you add | `McpListToolSupport`, `McpRecordLookup`, `custom_notification`, policies; model changes: none | add-support-assistant | ④⑥ |
| 5 | Configuration as data | Areas in ontology YAML; area → switch in `mcp_areas.yml` | Ontology YAML | ①② |
| 6 | Explicit state machines | not needed — no status added | — | — |
| 7 | Append-only audit records | not needed — nothing written (read log is add-support-assistant's) | `SupportAssistantRead` | ⑦ |
| 8 | Background work | Runs inside the existing `SupportAssistantTurnJob`; `/mcp` requests are short reads | `SupportAssistantTurnJob` | ⑦ |
| 9 | Notifications | not needed — none sent | — | — |
| 10 | UI | not needed — no screens | — | — |
| 11 | Queries and data | Ransack only on allowlisted fields; fixed filters elsewhere; caps; money via `_cents` formatted | `McpListToolSupport` | ④ |
| 12 | AI | Lookups are deterministic reads; no LLM call inside a lookup | — | ④ |
| 13 | Rollout | Four shippable phases; gate first | — | tasks.md |
| 14 | YAGNI / DRY | One `fixed_list` helper (13 callers); no kanban, no aggregates on fixed lookups | `McpListToolSupport` | ④ |

#### Performance

- Gate: bit checks on loaded rows — zero queries.
- Each lookup has a fixed query budget independent of rows; asserted by a Cucumber step
  ("the MCP call runs at most N database queries") on 30+ rows.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| `McpToolRegistry.for` | ~55 tool classes | 0 | user/entity already loaded | no per-tool query |
| list_deals | ≤100 | ≤ 4 | — | — |
| list_deal_pipeline | ≤100 | ≤ 6 | `includes(:deal_activity)` | step title per row |
| list_deal_steps | ≤100 | ≤ 5 | — | — |
| list_fund_navs / list_dealing_days | ≤100 | ≤ 5 | — | no `stale?` per row |
| list_dealing_orders | ≤100 | ≤ 8 | `includes(:investor, :dealing_date, :dealing_fills)` | investor name, day, dealt units |
| get_evergreen_terms | 1 | ≤ 6 | `includes(:evergreen_class_terms)` | — |
| list_side_letters / obligations | ≤100 | ≤ 6 | `includes(capital_commitment: :investor)`; fulfilments grouped count | per-row fulfilment count |
| list_fee_rates / list_call_fees | ≤50 | ≤ 6 | — | — |
| explain_remittance_fees | 1 | ≤ 6 | — | — |
| list_ledger_journals | ≤100 journals | ≤ 8 | `includes(lines: :financial_statement_account)` | lines and account per row |
| list_financial_statements / get_statement_checks | ≤50 | ≤ 6 | — | no `frozen_data` load (select) |
| list_tasks | ≤100 | ≤ 6 | `includes(:assigned_to, :owner)` | assignee, owner per row |
| list_notes | ≤100 | ≤ 7 | `includes(:user, :reminder, :rich_text_details)` | author, reminder, text per row |
| list_notice_templates / explain_notice_template | ≤100 / 1 | ≤ 6 | `includes(:owner)` | owner per row |
| record finder (13 new types) | 1 | ≤ 3 | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every list from `policy_scope`; every single record through the record finder (scope + `show?`); child rows only through an authorized parent | ④⑤⑥ | X7–X16 |
| 2 | Tenant isolation | Four scope gaps fixed; area gate; another firm's ids read as missing | ⑤⑥ | X17–X20, X21 |
| 3 | Mass assignment | N/A — no forms or writes | — | — |
| 4 | No code from data | Record types and areas from allowlists; flag names validated at boot against bitflag keys; no `constantize`/`send` on AI input | ②⑥ | X1, X22 |
| 5 | Injection | Ransack only on allowlisted fields (ontology validates); fixed filters bound params | ④ | X9 |
| 6 | Background jobs | Runs in `SupportAssistantTurnJob` as the asking user; gate re-decided per question | ⑦ | E7 |
| 7 | Files and documents | N/A — no files read or served | — | — |
| 8 | AI / LLM | Lookups only read; document/template text returned as data, cut; no write tools | ④⑦ | H11, E12 |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting and cost | Existing 50 questions/day and 25 tool calls/turn; lists capped at 100 | ⑦ | E14 |
| 11 | Audit and logging | Every call recorded in the read log (add-support-assistant); no PII in summaries beyond args | ⑦ | H26 |
| 12 | Verification | Brakeman/bundler-audit clean; `features/security/support_assistant_coverage_isolation.feature` | all | X17–X24 |
| 13 | Stored paths and merge fields | `attachment_password` (a stored attribute path) never returned or read | ④ | H11 |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | `view_link` values are relative paths built from ids | ④ | H6 |
| 16 | Enforce at the endpoint | Gate at the registry: hidden tools are absent from the MCP server, not just the prompt | ③ | X6 |
| 17 | Impersonation | Support using "Login as" never gets the assistant (support's own login in the firm does, since 2026-12-14); `/mcp` tokens unchanged | ⑦ | — (existing X7) |
| 18 | Second person on money | N/A — nothing approved or changed | — | — |
| 19 | Verification flags | N/A — none written | — | — |
| 20 | Security events | N/A — no role, credential or export change | — | — |
| 21 | PII and secrets | `payment_instructions`, reminder emails, `bank_account_number`, `ifsc_code`, `attachment_password` unavailable; notes/templates cut | ①④ | X14, H10, H11, E12 |
| 22 | Emails that carry access | N/A — no email sent | — | — |
| 23 | Front end | Answers render through the existing answer check and layout | ⑦ | — (existing) |
| 24 | Inbound and switch-on | N/A — no flag to switch on; gate is on from deploy | — | — |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and feature —
lives in [business-rules.md](business-rules.md) (H1–H26, E1–E27, X1–X24). The cards above cite the IDs;
the QA checklist and tasks reuse them.

### Testing

- Cucumber only. API-style lookups in `features/api/mcp_domain_tools.feature` and
  `features/api/mcp_feature_gating.feature` (bearer token, `McpHttpClient`); isolation in
  `features/security/support_assistant_coverage_isolation.feature`; screens' list fixes in
  `features/security/list_scope_fixes.feature`.
- Reused steps: `mcp_coverage_tools_steps.rb`, `support_assistant_steps.rb`; new step file
  `mcp_domain_tools_steps.rb`. Every scenario carries an `# ID — kind: …` comment; code names the IDs of
  the paths it implements.

### Risks and open questions

- Gating removes lookups from firms whose data exists but whose flag is off (e.g. portfolio data with
  `enable_investments` off) → apply-phase check on the prod dump counts such firms per area before
  shipping Phase 1; adjust the area map, not the gate.
- Evergreen scopes don't check `enable_evergreen_funds` → the area gate does; `show?` still checks it.
- `DealInvestor#stagnant?` hard-codes 7 days → the lookup reports raw `days_idle` and the deal's
  `stagnant_days`; it does not call `stagnant?`.
- Template choice ignores `latest` (it is `.last` of enabled) → the lookup reports what the mailer would
  pick, by calling the same method.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| — | None | — | — |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| area-check | production | On each region, run `bundle exec rake mcp:area_check` (read-only report; no EXECUTE needed) and send the list to the PM | Firms with data in an area whose switch is off lose those lookups | List reviewed; switches fixed by CS where intended |
| none-else | all | None else — no flags, migrations or rake tasks | Gate is on from deploy | — |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ② (the area table) and card ⑤ (the four scope fixes) |
| What changes for external MCP clients? | They see only lookups whose area is open for the token's user |
| Why no new policies for child rows? | D7: read through the parent the user may open |
