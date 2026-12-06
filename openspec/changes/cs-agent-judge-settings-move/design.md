# Move CS Agent Judge Settings to Agent Level — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/ai/cs-agent-judge-config/spec.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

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
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Agent Config UI](#①-agent-config-ui)
  - [② Config Store](#②-config-store)
  - [③ Judge Trigger](#③-judge-trigger)
  - [④ Data Migration](#④-data-migration)
  - [⑤ Entity Page Cleanup](#⑤-entity-page-cleanup)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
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

- Moves the CS Agent judge settings (`judge_enabled`, `judge_model`) from `EntitySetting` to the agent's own `json_fields`, following the same config-in-json_fields pattern used by CashFlowAssistantAgent, KycDocExtractorAgent, DealManagementAgent and KycOnboardingAgent.
- Adds a `_customer_support_config.html.erb` partial to the SupportAgent form, removes the judge section from the Entity form.

### The idea in one picture

```mermaid
flowchart LR
    A["① Config UI<br/>judge toggle + model<br/>on the CS Agent edit page"]
    B["② Config Store<br/>json_fields judge_config<br/>on the agent record"]
    C["③ Judge Trigger<br/>reads the agent's config<br/>before enqueuing the job"]
    D["④ Data Migration<br/>copies entity-level values<br/>to agent-level once"]
    E["⑤ Entity Cleanup<br/>removes judge section<br/>from entity form + show"]

    A -- "saves to" --> B
    B -- "read by" --> C
    D -- "populates" --> B
    E -- "removes old UI" --> A
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph CONFIG["Where the config lives"]
        JC["Judge Config<br/>(json_fields)"]
    end
    subgraph RUNTIME["What reads it"]
        GCA["GenericChatAgent"] --> RJJ["ResponseJudgeJob"]
    end
    JC --> GCA
```

- Judge Config is stored in the agent's `json_fields` JSON column, namespaced under `judge_config`
- GenericChatAgent checks `judge_enabled?` before enqueuing `ResponseJudgeJob`
- ResponseJudgeJob resolves the model via `judge_model_name` from the same config

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Judge Config | The judge-specific section of a CS Agent's json_fields | `{"enabled": true, "model": "gpt-4o"}` | `support_agents.json_fields["judge_config"]` |
| judge_enabled | Boolean flag controlling whether responses are auto-scored | `true` = every response is scored | `json_fields["judge_config"]["enabled"]` |
| judge_model | The LLM model used for scoring (optional, with fallback chain) | `"gpt-4o"` or blank for default | `json_fields["judge_config"]["model"]` |
| Fallback chain | The ordered lookup when no explicit judge model is set | agent judge_model → ENV → agent llm_model → ENV → gpt-4o-mini | Not stored — resolved at runtime |
| Config partial | An ERB partial conditionally rendered for a specific agent type | `_customer_support_config.html.erb` | `app/packs/ai/support_agents/views/support_agents/` |

### Walkthrough: one example, start to finish

**Setup:** Entity "Acme Capital" has one CS Agent (id=30) with the entity-level judge currently enabled, model="gpt-4o". After the migration and code change, the admin visits the CS Agent page.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Deploy | Data migration runs | The migration (④) reads Acme's `entity_setting.cs_judge_enabled=true, cs_judge_model="gpt-4o"` and writes `{"judge_config": {"enabled": true, "model": "gpt-4o"}}` into CS Agent 30's `json_fields` | Agent 30 has judge config in json_fields |
| 2 | Admin opens CS Agent 30 edit page | Sees the new "Response Quality Judge" section | The config UI (①) reads `json_fields["judge_config"]` and renders the toggle (checked) and model dropdown ("gpt-4o" selected) | Admin sees all settings on one page |
| 3 | Admin opens Entity edit page | No judge section visible | The entity cleanup (⑤) removed the "CS Agent — Response Quality Judge" section from the form | Entity form is cleaner |
| 4 | User asks CS Agent a question | Agent responds; judge runs | GenericChatAgent (③) checks `support_agent.judge_enabled?` → true → enqueues `ResponseJudgeJob` with model from `support_agent.judge_model_name` → "gpt-4o" | Response is scored |
| 5 | Admin disables judge on Agent 30 | Unchecks toggle, saves | Config UI (①) writes `{"judge_config": {"enabled": false, "model": "gpt-4o"}}` to json_fields via config store (②) | Judge disabled for Agent 30 |
| 6 | User asks another question | Agent responds; no judge | GenericChatAgent (③) checks `support_agent.judge_enabled?` → false → skips enqueue | No scoring, saves LLM cost |

**What to notice:**
- The admin never needs to visit the Entity page for judge settings
- Existing config is preserved by the migration — zero manual reconfiguration
- Disabling on one agent doesn't affect others

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Config in json_fields | Same pattern as every other agent type | [②](#②-config-store) |
| 2 | Conditional config partial | Only CustomerSupportAgent sees the judge section | [①](#①-agent-config-ui) |
| 3 | Agent reads its own config | GenericChatAgent and ResponseJudgeJob query the agent, not EntitySetting | [③](#③-judge-trigger) |
| 4 | One-time data migration | Copies entity-level values so nothing is lost | [④](#④-data-migration) |

**FAQ**

| Question | Answer |
|---|---|
| Why not add columns to `support_agents` instead of using json_fields? | json_fields is the established pattern for all agent-type-specific config — CashFlow, KycDocExtractor, DealManagement, KycOnboarding all use it. Adding columns would break the pattern. |
| Is the scoring logic changing? | No. The rubric, dimensions (Completeness/Grounding/Actionability), thresholds, and auto-flagging are untouched. Only where the config is read from changes. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000

    A["① _customer_support_config.html.erb<br/><i>renders judge toggle + model dropdown</i>"]:::new
    B["② SupportAgent#judge_enabled?<br/>SupportAgent#judge_model_name<br/><i>reads json_fields judge_config</i>"]:::new
    C["③ GenericChatAgent#persist_conversation<br/>ResponseJudgeJob#perform<br/><i>checks agent config instead of entity</i>"]:::mod
    D["④ MigrateJudgeSettingsToAgent<br/><i>copies entity values to agent json_fields</i>"]:::new
    E["⑤ entities/_form_fields.html.erb<br/>entities/show.html.erb<br/><i>judge section removed</i>"]:::mod

    A -- "json_fields" --> B
    B -- "judge_enabled?<br/>judge_model_name" --> C
    D -- "writes<br/>json_fields" --> B

    click A "#①-agent-config-ui"
    click B "#②-config-store"
    click C "#③-judge-trigger"
    click D "#④-data-migration"
    click E "#⑤-entity-page-cleanup"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged.

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Agent Config UI | `_customer_support_config.html.erb`, `customer-support-config` Stimulus controller | Renders judge toggle + model dropdown on CS Agent edit page | On page load (edit action) | Nothing — displays and serialises | [card ① →](#①-agent-config-ui) |
| ② | Config Store | `SupportAgent#judge_enabled?`, `SupportAgent#judge_model_name` | Reads judge config from json_fields | When called by ③ | Whether to judge and which model | [card ② →](#②-config-store) |
| ③ | Judge Trigger | `GenericChatAgent#persist_conversation`, `ResponseJudgeJob#perform` | Checks agent-level config before enqueuing/running the judge | After every CS Agent response | Whether to enqueue the job; which model to use | [card ③ →](#③-judge-trigger) |
| ④ | Data Migration | `MigrateJudgeSettingsToAgent` migration | Copies entity-level judge values to agent json_fields | Once at deploy | Nothing — a data copy | [card ④→](#④-data-migration) |
| ⑤ | Entity Cleanup | `_form_fields.html.erb`, `show.html.erb` | Removes judge section from Entity pages | On page load | Nothing — just removal | [card ⑤ →](#⑤-entity-page-cleanup) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Admin as Admin
    participant Form as ① Config UI
    participant Agent as ② SupportAgent
    actor User as User
    participant Chat as ③ GenericChatAgent
    participant Job as ③ ResponseJudgeJob

    Admin->>Form: opens CS Agent edit page
    Form->>Agent: reads json_fields["judge_config"]
    Form-->>Admin: shows toggle + model dropdown
    Admin->>Form: checks "Enable LLM-as-Judge", selects model
    Form->>Agent: saves json_fields with judge_config

    User->>Chat: asks a question
    Chat->>Agent: judge_enabled?
    Agent-->>Chat: true
    Chat->>Job: perform_later(message.id)
    Job->>Agent: judge_model_name
    Agent-->>Job: "gpt-4o"
    Job->>Job: calls LLM, scores response
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| CS Agent edit page (`/support_agents/:id/edit`) | Name, description, category, enabled, chat, model | Same + "Response Quality Judge" section with judge toggle and model dropdown | Entity admin |
| Entity edit page (`/entities/:id/edit`) | Shows "CS Agent — Response Quality Judge" section | Section removed | Entity admin, support |
| Entity show page (`/entities/:id`) | Shows "CS Agent Judge" row | Row removed | Entity admin, support |

**Main journey — configuring the judge:**

```
Step 1: Admin navigates to Support Agents → Customer Support Agent → Edit
┌──────────────────────────────────────────────────────────┐
│  ① Name        [Customer Support Agent]                  │
│  ① Description [An AI chatbot for...]                    │
│  ① AI Model    [Claude Haiku 4.5 ▾]                      │
│  ───────────────────────────────────────────────────────  │
│  ② Response Quality Judge                                │
│  ② Enable LLM-as-Judge    [✓]                            │
│  ② Judge Model   [gpt-4o ▾]                              │
│  ③ [Save]                                                │
└──────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| 1 | Opens CS Agent edit page | All agent settings including the new judge section ② |
| 2 | Toggles judge on/off | Checkbox state changes |
| 3 | Selects judge model | Dropdown shows available models from configured providers |
| 4 | Clicks Save | Flash: "Support agent was successfully updated" |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| CS Agent edit | form | `support_agents/_form` (existing) | Support Agents › [name] › Edit | N/A | Standard form submit | N/A | N/A | Save button | N/A — existing form, section added | N/A |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Store in json_fields, not new columns | Matches the established agent config pattern |
| D2 | Config partial, not inline ERB | Follows the conditional-partial pattern used by 4 other agent types |
| D3 | Fallback chain uses agent's llm_model, not entity's default_llm_model | The agent's own model is a more logical fallback than the entity's global default |
| D4 | Drop entity-level columns | Clean schema — no dead columns left behind |

#### D1. Store in json_fields, not new columns

- **Problem:** Where to store judge settings on the SupportAgent record — dedicated columns or json_fields?
- **Decision:** `json_fields["judge_config"]` namespace
- **Why:**
  - CashFlowAssistant, KycDocExtractor, DealManagement, KycOnboarding all store type-specific config in json_fields
  - No schema migration needed for the agent table
  - The controller's `support_agent_params` already merges JSON — zero new permitting logic
- **Not chosen:** New columns on `support_agents` — would require a migration and break the established pattern. Would also add columns that are null for 22 out of 23 agent types.
- **Where:** `SupportAgent#json_fields`

#### D2. Config partial, not inline ERB

- **Problem:** How to render the judge config on the CS Agent form — inline in `_form.html.erb` or a separate partial?
- **Decision:** New partial `_customer_support_config.html.erb`, conditionally rendered for `CustomerSupportAgent`
- **Why:**
  - Matches the pattern: `_cash_flow_config`, `_kyc_doc_extractor_config`, `_deal_management_config`, `_kyc_onboarding_config`
  - Keeps the main form partial clean
- **Not chosen:** Inline ERB in `_form.html.erb` — would break the pattern and clutter the shared form
- **Where:** `app/packs/ai/support_agents/views/support_agents/_customer_support_config.html.erb`

#### D3. Fallback chain uses agent's llm_model

- **Problem:** When no explicit judge model is set, what should the fallback be?
- **Decision:** `judge_model` → `ENV["CS_JUDGE_MODEL"]` → agent's `llm_model` → `ENV["DEFAULT_MODEL"]` → `"gpt-4o-mini"`
- **Why:**
  - The old chain used `entity_setting.default_llm_model`, which is entity-wide
  - The agent's own `llm_model` is a more intuitive fallback — it's the model the admin already chose for this agent
  - ENV fallbacks remain for infrastructure-level defaults
- **Not chosen:** Keeping entity's `default_llm_model` in the chain — would reintroduce a dependency on EntitySetting
- **Where:** `SupportAgent#judge_model_name`

#### D4. Drop entity-level columns

- **Problem:** Should we drop `cs_judge_enabled` and `cs_judge_model` from `entity_settings`?
- **Decision:** Drop them in the same release, after the data migration copies values out
- **Why:**
  - Dead columns add confusion — anyone reading `entity_settings` later will wonder what they're for
  - The data migration is easily reversible (copy values back before re-adding columns)
  - Keeping unused columns is tech debt that never gets cleaned up
- **Not chosen:** Leaving columns unused — adds confusion, no strong rollback benefit since the migration's `down` can re-add them
- **Where:** `entity_settings` table (columns dropped), `EntitySetting` model (methods removed)

**FAQ**

| Question | Answer |
|---|---|
| Why not keep the entity-level config as a default and let agents override? | Unnecessary complexity. The whole point is to remove the split. A default-with-override pattern means two places to check. |
| What if an entity has no CS Agent at deploy time? | The migration skips that entity. If they create a CS Agent later, it defaults to judge enabled (matching the old EntitySetting default). |

---

## 3. One card per box

### ① Agent Config UI

The form partial that renders the judge toggle and model dropdown on the CS Agent edit page.

| Owns | Reads / receives | Produces |
|---|---|---|
| `_customer_support_config.html.erb`, `customer-support-config` Stimulus controller | `support_agent.json_fields["judge_config"]`, `entity_setting.available_llm_models` | Serialised JSON in hidden `json_fields` input |

**Routes and build notes:**
- No new routes — the existing `SupportAgentsController#update` handles the form submission
- The partial is conditionally rendered in `_form.html.erb`:
  ```
  if support_agent.agent_type == "CustomerSupportAgent"
    render "support_agents/customer_support_config", ...
  end
  ```
- The Stimulus controller (`customer-support-config`) serialises the toggle and dropdown into the hidden `json_fields` input, following the same pattern as `cash-flow-config`, `kyc-doc-extractor-config`, etc.
- Model dropdown uses `entity_setting.available_llm_models` (the same grouped list the entity form used)

**Role → access:**

| Role | Can see/edit judge config? | Reason |
|---|---|---|
| Company admin (own entity) | Yes | Same as today's entity-level access — `SupportAgentPolicy#update?` |
| Support | Yes | Support has company_admin equivalent access |
| Other roles | No | Cannot edit support agents |

**Worked examples:** H1, H2, E1, E2

**FAQ**

| Question | Answer |
|---|---|
| Why use a Stimulus controller instead of simple form fields? | The existing pattern uses `form.hidden_field :json_fields` with Stimulus to serialise — the controller already handles the merge in `support_agent_params`. Adding plain form fields would require changing the controller's param handling. |

---

### ② Config Store

Helper methods on `SupportAgent` that read from `json_fields["judge_config"]`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `SupportAgent#judge_enabled?`, `SupportAgent#judge_model_name`, `SupportAgent#judge_config` | `json_fields` | Boolean and string values |

**Methods:**

| Method | What it does |
|---|---|
| `judge_config` | Returns `(json_fields \|\| {}).fetch("judge_config", {})` |
| `judge_enabled?` | Returns `judge_config["enabled"] == true` |
| `judge_model_name` | Returns fallback chain: `judge_config["model"].presence \|\| ENV["CS_JUDGE_MODEL"] \|\| llm_model.presence \|\| ENV["DEFAULT_MODEL"] \|\| "gpt-4o-mini"` |

**Worked examples:** H1, H3, E3, E4

**FAQ**

| Question | Answer |
|---|---|
| Should `judge_enabled?` default to true for new agents? | Yes — the EntitySetting default was `true`. When `judge_config` is absent (new agent, no migration data), `judge_enabled?` returns `false` since `nil != true`. We set `{"enabled": true}` as the initial value in the form partial for new CS Agents. |

---

### ③ Judge Trigger

The two code paths that read judge config: GenericChatAgent (enqueue decision) and ResponseJudgeJob (model resolution).

| Owns | Reads / receives | Produces |
|---|---|---|
| Modified lines in `GenericChatAgent#persist_conversation`, `ResponseJudgeJob#perform`, `ResponseJudgeJob#call_judge` | `support_agent.judge_enabled?`, `support_agent.judge_model_name` | Enqueue decision; LLM model selection |

**Changes (2 lines each):**

| File | Old | New |
|---|---|---|
| `generic_chat_agent.rb:187` | `@support_agent.entity&.entity_setting&.cs_judge_enabled?` | `@support_agent.judge_enabled?` |
| `response_judge_job.rb:20` | `entity.entity_setting.cs_judge_enabled?` | `support_agent.judge_enabled?` (load agent from message) |
| `response_judge_job.rb:46` | `entity.entity_setting.cs_judge_model_name` | `support_agent.judge_model_name` |

**Worked examples:** H3, E3, E4, X1

**FAQ**

| Question | Answer |
|---|---|
| Does ResponseJudgeJob need to load the SupportAgent? | The job receives `message_id`. The message has an `agent_chat_session`, which has a `support_agent`. The chain already exists — just follow a different method on the agent instead of going through entity. |

---

### ④ Data Migration

A one-time data migration that copies entity-level judge settings to agent-level json_fields.

| Owns | Reads / receives | Produces |
|---|---|---|
| `MigrateJudgeSettingsToAgent` migration | `EntitySetting#cs_judge_enabled`, `EntitySetting#cs_judge_model` | Updated `json_fields` on CS Agent records |

**Logic:**
- Find all `EntitySetting` records
- For each, find all `SupportAgent` records with `agent_type: "CustomerSupportAgent"` and `entity_id` matching
- Merge `{"judge_config": {"enabled": cs_judge_enabled, "model": cs_judge_model}}` into existing `json_fields`
- Skip entities with no CS Agent (no error)
- A second migration drops `cs_judge_enabled` and `cs_judge_model` columns from `entity_settings`
- Remove `cs_judge_enabled?` and `cs_judge_model_name` methods from `EntitySetting` model
- Reversible: down migration re-adds the columns and copies back from first CS Agent (best-effort)

**Worked examples:** H4, E5, E6, X2

**FAQ**

| Question | Answer |
|---|---|
| What if an entity has multiple CS Agents? | All get the same entity-level values. After migration, each can be independently configured. |
| What about json_fields that already have data? | The migration merges — it does not overwrite existing json_fields keys. Only `judge_config` is set. |

---

### ⑤ Entity Page Cleanup

Removes the judge-related UI from the Entity edit and show pages.

| Owns | Reads / receives | Produces |
|---|---|---|
| Removed lines in `_form_fields.html.erb`, `show.html.erb` | Nothing | Cleaner entity pages |

**Changes:**
- `_form_fields.html.erb` lines 176-196: remove the entire "CS Agent — Response Quality Judge" section (hr, h5, toggle, dropdown)
- `show.html.erb` lines 265-273: remove the "CS Agent Judge" table row
- `EntityPolicy` ENTITY_SETTING_ATTRIBUTES: remove `:cs_judge_enabled` and `:cs_judge_model` from the array
- `EntitySetting` model: remove `cs_judge_enabled?` and `cs_judge_model_name` methods

**Worked examples:** H2, E2

**FAQ**

| Question | Answer |
|---|---|
| Will removing from ENTITY_SETTING_ATTRIBUTES break anything? | No. The columns are dropped by the migration and no code reads them. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace SupportAgents {
        class SupportAgent {
            <<Model>>
            +json_fields : json
            +llm_model : string
            +judge_config() Hash
            +judge_enabled?() bool
            +judge_model_name() string
        }
    }

    namespace CustomerSupportAgent {
        class GenericChatAgent {
            <<Service>>
            +persist_conversation()
        }
        class ResponseJudgeJob {
            <<Job>>
            +perform(message_id)
            -call_judge(entity, question, response)
        }
    }

    SupportAgent <.. GenericChatAgent : reads judge_enabled?
    SupportAgent <.. ResponseJudgeJob : reads judge_model_name
    GenericChatAgent ..> ResponseJudgeJob : enqueues
```

### Data model and schema changes

Judge config is stored in the existing `json_fields` JSON column on `support_agents` (no new columns). The `cs_judge_enabled` and `cs_judge_model` columns are **dropped** from `entity_settings` after the data migration copies their values out. The `cs_judge_enabled?` and `cs_judge_model_name` methods are removed from `EntitySetting`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① Config UI → ② Config Store | JSON in `json_fields["judge_config"]` with keys `enabled` (bool) and `model` (string or null) | UI writes, model reads |
| ② Config Store → ③ Judge Trigger | `judge_enabled?` returns bool; `judge_model_name` returns a non-nil string | Model provides, service consumes |
| ④ Migration → ② Config Store | Writes `json_fields["judge_config"]` by merging into existing json_fields | One-time write at deploy |

### Notifications

None — this change does not add, modify or suppress any notifications. The judge runs silently in the background and writes scores to `AgentChatMessageFeedback`. No email, in-app alert or WhatsApp message is sent when judging occurs (unchanged from current behavior).

### Cross-cutting concerns

#### Transactions and queries

N/A — no new multi-table writes. The only write is the standard `SupportAgent#update` through the existing controller. The migration updates agents one at a time.

#### Exception handling and monitoring

N/A — no new failure modes. `ResponseJudgeJob` already handles parse failures and LLM errors with its existing retry logic (2 attempts, 5-second wait). The only change is where it reads the model from.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New partial in `ai/support_agents/views/`; new methods on `SupportAgent` model in `ai/support_agents/models/`; modified services in `ai/customer_support_agent/` — all within the ai pack | CashFlowAssistant config partial in same directory | ①② |
| 2 | Thin controllers, skinny models | Controller unchanged — `support_agent_params` already merges json_fields; new logic is in model helper methods | `SupportAgent#chat_config`, `SupportAgent#chat_enabled?` | ② |
| 3 | Single responsibility | Each box has one job: UI renders, model provides, services consume, migration copies | All existing config partials | All |
| 4 | Reuse before you add | Reuses: `json_fields` column, `support_agent_params` merge logic, `available_llm_models`, conditional partial rendering pattern, Stimulus serialisation pattern | `_cash_flow_config.html.erb`, `_kyc_doc_extractor_config.html.erb` | ①② |
| 5 | Configuration as data | Not needed — judge config is per-agent, not entity-override | N/A | — |
| 6 | Explicit state machines | Not needed — no status lifecycle | N/A | — |
| 7 | Append-only audit records | Not needed — config changes tracked via standard `audited` on SupportAgent | SupportAgent has `audited` | ② |
| 8 | Background work | ResponseJudgeJob unchanged (queue: :low, 2 retries) — only reads from a different source | Existing job | ③ |
| 9 | Notifications | Not needed — no notifications in this change | N/A | — |
| 10 | UI | Stimulus controller for form serialisation; standard checkbox + select inputs; follows existing config partial pattern | `cash-flow-config` Stimulus controller | ① |
| 11 | Queries and data | No new queries — `judge_enabled?` and `judge_model_name` read from already-loaded `json_fields` (in-memory Hash access) | `SupportAgent#chat_enabled?` | ② |
| 12 | AI | Not applicable — the judge LLM call itself is unchanged; only the config source changes | Existing `ResponseJudgeJob` | ③ |
| 13 | Rollout | No per-entity flag needed — the migration preserves each entity's existing setting. Deployment is atomic. | — | ④ |
| 14 | YAGNI / DRY | No new abstractions; three simple methods on the model; one partial with two form fields | — | All |

#### Performance

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| CS Agent edit page | 1 agent | ≤ 5 (unchanged — agent load, entity, entity_setting for available_llm_models, form type) | N/A — single record | N/A |
| ResponseJudgeJob | 1 message | ≤ 6 (unchanged — message, session, agent, entity, entity_setting for LlmService, feedback upsert) | Agent loaded via `message.agent_chat_session.support_agent` | No new per-row queries |
| Data migration | All CS Agents across all entities | 1 query for entity_settings + 1 query for CS agents + 1 update per agent | Batch load entity_settings and agents | N/A — runs once |

- No new queries added to any page or job
- `judge_enabled?` and `judge_model_name` read from the already-loaded `json_fields` attribute (in-memory Hash access, zero queries)
- The migration uses batch loading and iterates agents, not entities

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new actions. `SupportAgentsController#update` already calls `authorize @support_agent`. `SupportAgentPolicy#update?` requires `company_admin` on own entity. Unchanged. | `SupportAgentPolicy` | H1 (existing auth) |
| 2 | Tenant isolation | No new queries. Agent loaded via `policy_scope(SupportAgent)` which scopes by `entity_id`. Unchanged. | `SupportAgentPolicy::Scope` | E7 |
| 3 | Mass assignment | `json_fields` is permitted as a flat string in `support_agent_params` (existing). The controller's merge logic prevents overwriting keys not in the form. No new permitted params. | `SupportAgentsController#support_agent_params` | H1 |
| 4 | No code from data | N/A — no eval/send/constantize on judge config values. Model name is passed to `LlmService.ruby_llm_chat` which validates it. | — | — |
| 5 | Injection | N/A — no SQL interpolation. Judge config values are read from JSON, not from user input in SQL. | — | — |
| 6 | Background jobs | ResponseJudgeJob already loads message → session → agent through entity-scoped chain. No change to this. | `ResponseJudgeJob#perform` | H3 |
| 7 | Files and documents | N/A — no file uploads or downloads | — | — |
| 8 | AI / LLM | Unchanged — the judge LLM call uses `LlmService.ruby_llm_chat` with entity's provider. Only the model source changes. | `ResponseJudgeJob#call_judge` | H3 |
| 9 | Webhooks, tokens, links | N/A — no webhooks, tokens or external links | — | — |
| 10 | Rate limiting and cost | Unchanged — judge runs in :low queue with 2 retries. Per-entity cost control now per-agent via the toggle. | `ResponseJudgeJob` | — |
| 11 | Audit and logging | SupportAgent has `audited` — config changes are tracked automatically. ResponseJudgeJob logging unchanged. | `SupportAgent` model | — |
| 12 | Verification | Brakeman and bundler-audit run in CI. Security feature for tenant isolation. | CI pipeline | E7 |
| 13 | Stored paths and merge fields | N/A — no stored paths in this change | — | — |
| 14 | File names from data | N/A — no file name handling | — | — |
| 15 | Hosts and URLs | N/A — no URL construction | — | — |
| 16 | Enforce at the endpoint, not the button | Judge section only appears for CustomerSupportAgent, but no new endpoint is added — uses existing `update` action with existing policy. | `SupportAgentPolicy#update?` | — |
| 17 | Impersonation | N/A — no credential/token creation; support can edit agent config (intentional). | — | — |
| 18 | Second person on money | N/A — no money or payout fields | — | — |
| 19 | Verification flags | N/A — no verified/approved flags | — | — |
| 20 | Security events | N/A — toggling judge config is not a privileged action requiring security event logging (it's admin config, like editing agent name). | — | — |
| 21 | PII and secrets | N/A — judge model name is not PII. No new secrets. | — | — |
| 22 | Emails that carry access | N/A — no emails sent | — | — |
| 23 | Front end | N/A — no innerHTML or CDN scripts. Standard ERB form with checkbox and select. | — | — |
| 24 | Inbound and switch-on | N/A — no inbound webhooks or feature flags to switch on | — | — |

### Worked examples

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Acme Capital (id=1) | `entity_setting.cs_judge_enabled=true, cs_judge_model="gpt-4o"` |
| CS Agent 1 | Customer Support Agent (id=30) | `entity_id=1, agent_type="CustomerSupportAgent", llm_model="claude-haiku-4.5"` |
| CS Agent 2 | Hindi Support Agent (id=31) | `entity_id=1, agent_type="CustomerSupportAgent", llm_model=nil` |
| Entity 2 | Beta Corp (id=2) | No CS Agent |
| Non-CS Agent | KYC Doc Extractor (id=32) | `entity_id=1, agent_type="KycDocExtractorAgent"` |
| Admin user | admin@acme.com | `company_admin` on entity 1 |
| Other entity user | user@beta.com | `company_admin` on entity 2 |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Admin configures judge on CS Agent | CS Agent 30 exists | Admin opens edit page, checks "Enable LLM-as-Judge", selects "gpt-4o", saves | json_fields has `judge_config: {enabled: true, model: "gpt-4o"}`; flash success | Judge settings stored per agent | `features/ai/cs_agent_judge_config.feature` |
| H2 | Entity page no longer shows judge section | Migration has run | Admin opens entity edit page | No "CS Agent — Response Quality Judge" section visible | Judge config removed from entity page | `features/ai/cs_agent_judge_config.feature` |
| H3 | Judge runs using agent-level config | CS Agent 30 has judge enabled with model "gpt-4o" | User asks CS Agent 30 a question | ResponseJudgeJob enqueued; uses "gpt-4o" for scoring | Judge job uses agent-level settings | `features/ai/cs_agent_judge_config.feature` |
| H4 | Data migration copies settings | Entity has `cs_judge_enabled=true, cs_judge_model="gpt-4o"`, CS Agent 30 exists | Migration runs | CS Agent 30 json_fields has `judge_config: {enabled: true, model: "gpt-4o"}` | Migration copies entity settings to agent | `features/ai/cs_agent_judge_config.feature` |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Admin disables judge on one agent, leaves other enabled | Two CS Agents (30, 31) both with judge enabled | Admin disables judge on Agent 31, saves | Agent 30 still judges; Agent 31 does not | Two CS Agents with different judge settings | `features/ai/cs_agent_judge_config.feature` |
| E2 | Entity page after migration shows no judge section | Migration has run | Admin opens entity edit page and show page | Neither page shows judge settings | Entity edit page has no judge section; Entity show page has no judge row | `features/ai/cs_agent_judge_config.feature` |
| E3 | No explicit judge model — falls back to agent's llm_model | CS Agent 30 has `judge_model=nil, llm_model="claude-haiku-4.5"` | User asks a question | Judge uses "claude-haiku-4.5" | Fallback to agent's own LLM model | `features/ai/cs_agent_judge_config.feature` |
| E4 | No judge model and no agent llm_model — falls back to default | CS Agent 31 has `judge_model=nil, llm_model=nil` | User asks a question | Judge uses `ENV["DEFAULT_MODEL"]` or "gpt-4o-mini" | Fallback to default when no model set anywhere | `features/ai/cs_agent_judge_config.feature` |
| E5 | Migration handles entity with multiple CS Agents | Entity 1 has Agents 30 and 31 | Migration runs | Both agents get `judge_config: {enabled: true, model: "gpt-4o"}` | Migration handles entity with multiple CS Agents | `features/ai/cs_agent_judge_config.feature` |
| E6 | Migration handles entity with no CS Agent | Entity 2 (Beta Corp) has no CS Agent | Migration runs | No error; no data written | Migration handles entity with no CS Agent | `features/ai/cs_agent_judge_config.feature` |
| E7 | Other entity user cannot access CS Agent config | user@beta.com (entity 2) | Tries to open `/support_agents/30/edit` | Access denied | Tenant isolation | `features/ai/cs_agent_judge_config.feature` |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Judge disabled — no job enqueued | CS Agent 30 has judge disabled | User asks a question | No ResponseJudgeJob enqueued; response saved normally | Judge job skips when agent judge is disabled | `features/ai/cs_agent_judge_config.feature` |
| X2 | Migration with nil entity_setting | Entity exists but entity_setting is nil | Migration runs | Skipped with no error (entity_setting association is optional in edge cases) | Migration handles edge cases | `features/ai/cs_agent_judge_config.feature` |

### Testing

- **Cucumber only** — one feature file: `features/ai/cs_agent_judge_config.feature`
- **Shared setup:** Factory for entity with entity_setting, support_agent with `agent_type: "CustomerSupportAgent"`, admin user with `company_admin` role
- **Reused steps:** existing `support_agents` steps for form interaction, existing `entities` steps for entity page verification
- **New steps:** steps to verify json_fields content, steps to verify ResponseJudgeJob enqueue behavior

### Risks and open questions

- [Risk] Migration runs before code deploys → old code reads entity-level config (still works, unchanged)
  → Mitigation: Code deploys before migration means new code reads agent-level config that doesn't exist yet
  → Resolution: Deploy code first (it falls back gracefully when judge_config is absent — `judge_enabled?` returns false). Then run migration. Brief window where judge is disabled for existing agents, then migration restores it.

- [Risk] Entity admin doesn't realize settings moved → configures entity page (gone) but can't find the toggle
  → Mitigation: The entity page section is removed, so they can't accidentally configure the old location. The agent edit page is the natural place to look.

No open questions — all decisions resolved in the proposal.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| migrate-judge | all | `bundle exec rails db:migrate` — runs `MigrateJudgeSettingsToAgent` (copies values) then `DropCsJudgeColumnsFromEntitySettings` (drops columns) | Copies entity-level judge settings to agent json_fields, then cleans up old columns | Migration completes without error; `SupportAgent.where(agent_type: "CustomerSupportAgent").all` have `judge_config` in json_fields; `EntitySetting.column_names` no longer includes `cs_judge_enabled` or `cs_judge_model` |
| verify-judge | staging | Open a CS Agent edit page and confirm the judge toggle + model dropdown appear with the migrated values | Confirms migration and UI are working | Settings visible and correct |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Start with the SupportAgent model methods (②), then the two modified lines in GenericChatAgent and ResponseJudgeJob (③), then the migration (④), then the UI partial (①). The entity cleanup (⑤) is just line deletions. |
| What's the rollback plan? | Revert the code and run the migration `down` — it re-adds the `cs_judge_*` columns to `entity_settings` and copies values back from the first CS Agent per entity (best-effort for multi-agent entities). |
