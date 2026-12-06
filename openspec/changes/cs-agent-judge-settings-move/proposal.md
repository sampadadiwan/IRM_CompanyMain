# Move CS Agent Judge Settings to Agent Level — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Judge settings are buried in the wrong place** — today, the "Enable LLM-as-Judge" toggle and "Judge Model" dropdown live on the Entity edit page. An admin configuring the CS Agent has no idea these settings exist there.
- **The judge only runs for the CS Agent** — it scores CustomerSupportAgent responses and nothing else. Placing it on the Entity page implies it affects the whole firm, but it doesn't.
- **Other agents already have their own config sections** — CashFlowAssistant, KycDocExtractor, DealManagement, and KycOnboarding all have dedicated config partials on their edit pages. The CS Agent is the only one missing its own config section.
- **Per-agent control is blocked** — if a firm has multiple CS Agent instances, they all share the same judge toggle. You cannot enable judging on one and disable it on another.

---

## What Changes

- The "Enable LLM-as-Judge" toggle and "Judge Model" dropdown move from the Entity edit page to the **CS Agent's own edit page**, in a new config section below the existing fields.
- Judge settings are stored in the CS Agent's `json_fields` JSON column (same pattern as every other agent-type-specific config), not in `EntitySetting`.
- The Entity edit page no longer shows the "CS Agent — Response Quality Judge" section.
- The Entity show page no longer shows the "CS Agent Judge" row.
- The `ResponseJudgeJob` reads the judge config from the `SupportAgent` record instead of from `EntitySetting`.
- Existing judge settings are **migrated automatically** — a data migration copies each entity's current `cs_judge_enabled` / `cs_judge_model` values into the corresponding CS Agent's `json_fields`.
- The `cs_judge_enabled` and `cs_judge_model` columns are **dropped from `entity_settings`** — no dead columns left behind.

### Key concepts

```mermaid
flowchart LR
    subgraph BEFORE["Before (Entity-level)"]
        E1["Entity Settings"] --> J1["cs_judge_enabled"]
        E1 --> J2["cs_judge_model"]
    end

    subgraph AFTER["After (Agent-level)"]
        A1["CS Agent json_fields"] --> J3["judge_enabled"]
        A1 --> J4["judge_model"]
    end

    BEFORE -- "data migration" --> AFTER

    classDef old fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class E1,J1,J2 old
    class A1,J3,J4 new
```

| Concept | What it means for you | Example |
|---|---|---|
| LLM-as-Judge | An automated quality scorer that grades every CS Agent response on three dimensions (Completeness, Grounding, Actionability) and flags low-quality answers for human review | A CS Agent response scores 3/9 → auto-flagged as "needs review" in the Feedback Reviews dashboard |
| Judge Model | The AI model used for scoring — separate from the CS Agent's own response model | CS Agent responds using Claude Haiku 4.5; the judge scores using GPT-4o-mini |
| json_fields | The standard config store for all agent-type-specific settings — a JSON column on the agent record | KYC Doc Extractor stores extraction rules here; Cash Flow Assistant stores fund thresholds here |

### Flow Diagram

**Before — admin must visit two pages to fully configure the CS Agent:**

```mermaid
flowchart LR
    A["Admin opens CS Agent edit page"] --> B["Configures name, model, enabled"]
    C["Admin opens Entity edit page"] --> D["Scrolls to 'CS Agent — Response Quality Judge'"]
    D --> E["Toggles judge on/off, picks judge model"]
    B -.->|"must remember to visit"| C

    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,D manual
```

**After — all CS Agent settings are on one page:**

```mermaid
flowchart LR
    A["Admin opens CS Agent edit page"] --> B["Configures name, model, enabled"]
    B --> C["Scrolls to 'Response Quality Judge' section"]
    C --> D["Toggles judge on/off, picks judge model"]
    D --> E["Save"]

    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Admin | Entity admin — configures agents | Toggles the judge on/off and selects the judge model on the CS Agent edit page |
| CS Team | Support / operations team | Reviews flagged responses in the Feedback Reviews dashboard (unchanged) |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Entity has a Customer Support Agent created"]
        Z2["Agent is enabled"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Admin opens CS Agent edit page"]
        A1 --> A2["A2 Admin scrolls to Response Quality Judge section"]
        A2 --> A3{"A3 Enable judge?"}
        A3 -- "yes" --> A4["A4 Admin toggles Enable LLM-as-Judge on"]
        A4 --> A5{"A5 Use default model?"}
        A5 -- "no" --> A6["A6 Admin selects judge model from dropdown"]
        A5 -- "yes" --> A7["A7 Save"]
        A6 --> A7
        A3 -- "no" --> A7
    end
    subgraph PB["Part B — automatic (every CS response)"]
        B1["B1 User asks CS Agent a question"]
        B1 --> B2["B2 Agent responds"]
        B2 --> B3{"B3 Judge enabled on this agent?"}
        B3 -- "yes" --> B4["B4 Judge scores response (background job)"]
        B4 --> B5{"B5 Score < 5/9?"}
        B5 -- "yes" --> B6["B6 Response auto-flagged as needs-review"]
        B5 -- "no" --> B7["B7 Score recorded silently"]
        B3 -- "no" --> B8["B8 No judging — response saved as-is"]
    end
    P0 --> A1
    A7 --> B1

    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef auto fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4,A5,A6,A7 once
    class B1,B2,B3,B4,B5,B6,B7,B8 auto
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Customer Support Agent created for the entity | The judge is a per-agent setting | Entity admin creates it in Support Agents |
| Agent enabled | Disabled agents do not respond, so the judge has nothing to score | Enabled toggle on the agent edit page |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Admin | Support Agents › Customer Support Agent › Edit | Opens the CS Agent config page | Loads the agent edit form with the new judge config section | Agent edit page with all settings in one place |
| A2 | Admin | CS Agent edit page › Response Quality Judge section | Views the judge settings | — | Toggle for "Enable LLM-as-Judge" and dropdown for "Judge Model" |
| A3 | Admin | CS Agent edit page › Enable LLM-as-Judge | Toggles judging on | Enables automatic scoring for this agent's responses | Checkbox checked |
| A4 | Admin | CS Agent edit page › Judge Model | Optionally picks a model | Sets the LLM model used for scoring | Dropdown shows available models; "Default" uses the fallback chain |
| A5 | Admin | CS Agent edit page › Save | Saves config | Stores judge settings in agent's json_fields | Success flash: "Support agent was successfully updated" |

### Part B — automatic (every CS response)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | User | CS Agent chat | Asks a question | Agent generates a response | Chat response appears |
| B2 | — | Background | — | ResponseJudgeJob checks `judge_enabled` on this agent's json_fields | — |
| B3 | — | Background | — | If enabled, calls the judge LLM to score the response (Completeness, Grounding, Actionability) | — |
| B4 | — | Background | — | Stores scores in AgentChatMessageFeedback; if total < 5, flags as "needs_review" | — |
| B5 | CS Team | Feedback Reviews dashboard | Reviews flagged responses | — | Low-scoring responses appear in the review queue (unchanged) |

### What you see

**CS Agent edit page — with new Response Quality Judge section:**

```
┌──────────────────────────────────────────────────────────────────┐
│  Support Agents : Customer Support Agent                    [📋] │
│                                                                  │
│  Name        [  Customer Support Agent            ]              │
│                                                                  │
│  Description [  An AI chatbot for Fund Manager... ]              │
│                                                                  │
│  Category    [  ───────────────────────── ▾  ]                   │
│                                                                  │
│  Enabled                  [✓]                                    │
│  Enable on Demand Run     [ ]                                    │
│  Enable Chat Assistant    [✓]                                    │
│                                                                  │
│  AI Model    [  Claude Haiku 4.5          ▾  ]                   │
│                                                                  │
│  ─────────────────────────────────────────────────────────────── │
│                                                                  │
│  Response Quality Judge                                          │
│  Automatically score every response using an LLM judge           │
│  (Completeness, Grounding, Actionability).                       │
│                                                                  │
│  Enable LLM-as-Judge    [✓]                                      │
│  When enabled, every response is auto-scored.                    │
│  Disable to save LLM costs.                                     │
│                                                                  │
│  Judge Model   [  Default (gpt-4o-mini)   ▾  ]                  │
│  Choose the model for scoring. Leave blank to use                │
│  the default.                                                    │
│                                                                  │
│         [ Save ]                                                 │
└──────────────────────────────────────────────────────────────────┘
```

**Entity edit page — judge section removed:**

```
┌──────────────────────────────────────────────────────────────────┐
│  Entity Settings                                                 │
│                                                                  │
│  ... (other entity settings remain unchanged) ...                │
│                                                                  │
│  ─────────────────────────────────────────────────────────────── │
│  AI Client Integration (MCP)                                     │
│  ... (MCP settings remain on entity page — they are entity-wide) │
│                                                                  │
│  ⓧ "CS Agent — Response Quality Judge" section is gone           │
│                                                                  │
│  Enable support   [✓]                                            │
│         [ Save ]                                                 │
└──────────────────────────────────────────────────────────────────┘
```

### What goes wrong

**Scenario: Entity has multiple CS Agent instances, wants different judge settings**

Today, one entity with two CS Agent instances (e.g., one for English, one for Hindi) cannot enable judging on one and disable it on the other — they share the same entity-level toggle.

After the move: each CS Agent instance has its own judge toggle and model selection. The English CS Agent can run judging with GPT-4o while the Hindi CS Agent has judging disabled.

**Scenario: Admin cannot find judge settings**

Today: Admin opens the CS Agent edit page, sees no judge config, searches Entity settings → eventually finds it.

After: Admin opens the CS Agent edit page → judge config is right there below the AI Model dropdown. No second page needed.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Open CS Agent edit page | Admin | Once |
| 2 | Toggle judge on/off and pick model | Admin | Once (or when changing) |
| 3 | Save | Admin | Once |

---

## User Stories

### US-1: Configure Judge on the Agent Page

**As an** entity admin,
**I want** to toggle the response quality judge and select the judge model on the CS Agent's own edit page,
**So that** I can find and manage all CS Agent settings in one place.

**Acceptance criteria:**
- The CS Agent edit page shows a "Response Quality Judge" section below the AI Model dropdown
- The section contains: "Enable LLM-as-Judge" checkbox and "Judge Model" select dropdown
- The model dropdown shows the same list of available models as the existing entity-level dropdown
- The default option shows the resolved default model name (fallback chain)
- Saving persists the values in the agent's `json_fields`
- The Entity edit page no longer shows the "CS Agent — Response Quality Judge" section
- The Entity show page no longer shows the "CS Agent Judge" row

### US-2: Per-Agent Judge Control

**As an** entity admin with multiple CS Agent instances,
**I want** each CS Agent to have its own judge toggle and model,
**So that** I can enable judging on some agents and disable it on others to control costs.

**Acceptance criteria:**
- Each CS Agent instance has independent `judge_enabled` and `judge_model` settings in its `json_fields`
- Enabling the judge on CS Agent A does not affect CS Agent B
- The ResponseJudgeJob reads the judge config from the specific agent that produced the response
- Different CS Agents can use different judge models

### US-3: Automatic Migration of Existing Settings

**As an** entity admin who already configured judge settings at the entity level,
**I want** my existing settings to appear on the CS Agent edit page after the upgrade,
**So that** I don't have to reconfigure anything.

**Acceptance criteria:**
- A data migration copies each entity's `cs_judge_enabled` and `cs_judge_model` from `EntitySetting` to the corresponding CS Agent's `json_fields`
- If an entity has multiple CS Agents, all inherit the entity-level settings
- After migration, the entity-level columns remain in the database (not dropped) but are no longer read by any code path
- If an entity has no CS Agent, nothing is migrated (no error)

---

## UI Behavior

### CS Agent Edit Page — New Config Section

```
┌──────────────────────────────────────────────────────────────────┐
│  ...existing fields (name, desc, category, etc.)...              │
│                                                                  │
│  AI Model    [  Claude Haiku 4.5          ▾  ]                   │
│                                                                  │
│  ─────────────────────── hr ─────────────────────────────────── │
│                                                                  │
│  Response Quality Judge                                          │
│  Automatically score every response using an LLM judge           │
│  (Completeness, Grounding, Actionability).                       │
│                                                                  │
│  Enable LLM-as-Judge    [✓]                                      │
│  When enabled, every response is auto-scored.                    │
│  Disable to save LLM costs.                                     │
│                                                                  │
│  Judge Model   [  Default (gpt-4o-mini)   ▾  ]                  │
│  Choose the model for scoring. Leave blank to use                │
│  the default.                                                    │
│                                                                  │
│         [ Save ]                                                 │
└──────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Section appears only when `agent_type == "CustomerSupportAgent"`
- The config partial follows the same pattern as `_cash_flow_config`, `_kyc_doc_extractor_config`, etc.
- Judge settings are serialised into `json_fields` via the existing hidden-field + Stimulus pattern
- When the judge is disabled (unchecked), the Judge Model dropdown can still be shown (pre-configured for when it's re-enabled)
- The model dropdown uses the same `available_llm_models` grouped list that the entity form used

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Moving MCP settings from Entity to Agent level | MCP is entity-wide policy — stays on the Entity form |
| Moving `enable_support` from Entity to Agent level | Product entitlement flag — stays on Entity |
| Dropping other unused EntitySetting columns | Only `cs_judge_enabled` and `cs_judge_model` are dropped — other columns are unrelated |
| Changing the judge scoring rubric or dimensions | Out of scope — scoring logic is unchanged |
| Adding judge settings to other agent types | The judge is specific to CustomerSupportAgent — no other agent types are affected |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| judge_enabled | Boolean — true or false | true (matches current entity-level default) |
| judge_model | Must be a valid model identifier from `available_llm_models`, or blank for default | Blank (uses fallback chain) |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| CS Agent edit page, agent_type is CustomerSupportAgent | Response Quality Judge section appears below AI Model |
| CS Agent edit page, agent_type is NOT CustomerSupportAgent | No judge section — form looks exactly as today |
| Admin saves with judge enabled | Every future CS response from this agent triggers the ResponseJudgeJob |
| Admin saves with judge disabled | No judging runs for this agent's responses — no LLM cost for judging |
| Admin selects a specific judge model | That model is used for scoring; the agent's own AI Model (for responses) is unaffected |
| Admin leaves judge model blank | Fallback chain: `ENV["CS_JUDGE_MODEL"]` → agent's `llm_model` → `ENV["DEFAULT_MODEL"]` → `gpt-4o-mini` |
| Entity has two CS Agents, one with judge enabled, one disabled | Only the enabled agent's responses are scored |
| Data migration runs, entity had judge enabled with model "gpt-4o" | CS Agent's json_fields gets `{"judge_config": {"enabled": true, "model": "gpt-4o"}}` |
| Data migration runs, entity has no CS Agent | Nothing migrated, no error |
| Entity edit page after migration | "CS Agent — Response Quality Judge" section is gone |
| Entity show page after migration | "CS Agent Judge" row is gone |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Store in `json_fields` or add columns to `support_agents`? | `json_fields` — matches the established pattern for all agent-type-specific config (CashFlow, KycDocExtractor, DealManagement, KycOnboarding). No migration for schema changes needed. |
| 2 | Drop `cs_judge_*` columns from `entity_settings`? | Yes — drop them in the same release after the data migration copies values out. No dead columns left behind. Rollback would require re-adding the columns (straightforward migration). |
| 3 | What happens to the model fallback chain? | Adjusted: `judge_model` from json_fields → `ENV["CS_JUDGE_MODEL"]` → agent's own `llm_model` → `ENV["DEFAULT_MODEL"]` → `gpt-4o-mini`. The entity's `default_llm_model` is replaced by the agent's `llm_model` in the chain. |
| 4 | Config partial naming? | `_customer_support_config.html.erb` — consistent with `_cash_flow_config`, `_kyc_doc_extractor_config`, etc. |
| 5 | json_fields key structure? | `json_fields["judge_config"]["enabled"]` and `json_fields["judge_config"]["model"]` — namespaced under `judge_config` to avoid collisions. |
| 6 | Migration strategy for entities with multiple CS Agents? | All CS Agents under the entity inherit the entity-level values. Each can then be independently configured. |

---

## Capabilities

### New Capabilities

- (none — no new user-facing feature; existing capability is relocated)

### Modified Capabilities

- `ai/cs-agent-judge-config`: Response Quality Judge settings move from Entity edit page to CS Agent edit page. Per-agent control replaces entity-wide toggle.

---

## Impact

- **CS Agent edit form** — new config partial `_customer_support_config.html.erb` with judge toggle and model dropdown
- **SupportAgent form partial** — new conditional render for `CustomerSupportAgent` (same pattern as other agents)
- **Entity form** — remove the "CS Agent — Response Quality Judge" section from `_form_fields.html.erb`
- **Entity show** — remove the "CS Agent Judge" row from `show.html.erb`
- **EntityPolicy** — remove `cs_judge_enabled` and `cs_judge_model` from `ENTITY_SETTING_ATTRIBUTES`
- **SupportAgent model** — add `judge_enabled?` and `judge_model_name` helper methods that read from `json_fields`
- **GenericChatAgent** — change judge check from `entity.entity_setting.cs_judge_enabled?` to `support_agent.judge_enabled?`
- **ResponseJudgeJob** — read model from `support_agent.judge_model_name` instead of `entity.entity_setting.cs_judge_model_name`
- **Data migration** — one-time migration copying entity-level values to agent-level json_fields, then dropping the old columns

---

## Benefits

1. **All settings in one place** — admins configure the CS Agent entirely from its own edit page, no second page needed
2. **Per-agent control** — entities with multiple CS Agents can enable/disable judging and choose models independently per agent
3. **Consistency** — follows the same config pattern as every other agent type (CashFlow, KycDocExtractor, DealManagement, KycOnboarding)
4. **Clean schema** — old entity-level columns are dropped after migration; no dead columns left behind

---

## FAQ

| Question | Answer |
|---|---|
| Will existing judge settings be lost? | No. A data migration copies them from EntitySetting to the CS Agent's json_fields before the old UI is removed. |
| What if an entity has no CS Agent? | Nothing is migrated. The columns are dropped regardless — their data is no longer needed. |
| Will the old columns be dropped? | Yes, in the same release. The data migration copies values first, then a second migration drops the columns. Rollback requires re-adding them (a simple migration). |
| Does this affect MCP settings? | No. MCP settings remain on the Entity edit page — they are entity-wide access policy, not agent-specific. |
| Does this affect the judge scoring logic? | No. The scoring rubric, dimensions, thresholds, and auto-flagging behavior are completely unchanged. Only where the config is stored and displayed changes. |
| What about the Feedback Reviews dashboard? | Unchanged. It still shows flagged responses the same way. |
| Can I still disable judging to save costs? | Yes. The toggle is now on the CS Agent page instead of the Entity page. Same toggle, different location. |

---

## Design Principle for the Next Phase

- **Keep agent-specific config on the agent** — if future CS Agent features need configuration (e.g., tone settings, escalation rules, response templates), they go in `json_fields` under their own namespace, not on EntitySetting.
- **Entity-level settings are for entity-wide policy** — MCP access, product entitlements, default LLM model, API keys. If a setting only applies to one agent type, it belongs on the agent.
- **json_fields namespacing** — each config group gets its own key (`judge_config`, `chat_config`, etc.) to avoid collisions and keep the JSON structure clean.
