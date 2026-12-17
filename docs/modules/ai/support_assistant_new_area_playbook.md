# Support Assistant: a playbook for teaching it a new area

For any agent (or developer) asked to make the Support Assistant good at one area of CapHive: distributions, KYC,
commitments, deals, fund units, and so on. It distils two builds:

| Build | Commit(s) | Code |
|---|---|---|
| Allocation runs and account entries | `5d6d83deed`, `2d4c5df736`, `ebb528d637`, `9b42263542` | `app/packs/funds/funds/services/allocation_review/` |
| Capital calls, from planning to units | `7217b9b1fc` | `app/packs/funds/capital_calls/services/call_review/` |

Read [support_assistant.md](support_assistant.md) first for how the assistant works as a whole; §18 (allocation) and
§20 (capital calls) are the two finished examples this playbook generalises.

---

## 1. Key concepts

- **Support Assistant**: the "Need help? Ask Customer Support" chat for fund-side (GP) users. `FmCsChatProvider` on
  `GenericChatAgent`; a question is answered in `SupportAssistantTurnJob`.
- **Lookup**: an MCP tool the model calls (`ApplicationMcpTool` subclass). The same class serves the `/mcp` server and
  the chat (in process, through `McpToolBridge`).
- **Ontology**: one YAML file per entity in `app/packs/ai/mcp_server/ontology/`. A lookup's name, description and JSON
  input schema are **generated** from it, and the client's arguments are validated against it (`McpOntology`). A tool
  class only says `ontology "name"`.
- **Topic**: a group of lookups in `app/packs/ai/support_assistant/config/lookup_topics.yml`. Only the open topics'
  definitions are sent to the model (all of them would be ~200 KB per request). Open before the model is asked: the
  topic of the page the user asked from, the lookups used in the conversation's last two questions, and `list_funds`
  (always). Opened while it works: topics a guide lists it under (`guides:`), lookups the guide names, topics the
  model picks with the open-lookups tool (`SupportAssistantOpenLookupsTool`, chosen by each topic's `about:` line; its
  first 3 calls do not count towards the lookup limit, `FREE_OPENS`), and a lookup's topic when the model calls it by
  name.
- **Guide** (skill): a markdown file in `app/packs/ai/customer_support_agent/skills/`, loaded with `load_skill`. It
  tells the model which lookup answers which question, in what order to read the result, and how to answer. When it
  loads, every topic that lists it under `guides:` opens, and so does every lookup it names in backticks holding the
  bare name only (`` `diagnose_capital_call` ``, matched by `` /`([a-z_]+)`/ `` in
  `SupportAssistantLookups#open_for_guide`; `` `diagnose_capital_call(id)` `` would not open anything).
- **Review namespace**: the plain-Ruby services behind an area's lookups (`AllocationReview::`, `CallReview::`). All
  the reasoning and arithmetic live here; the tool class is three lines.
- **H / E / X**: worked examples. H = happy path, E = edge case, X = not allowed. Each has an ID, and the code and the
  Cucumber scenario name it, so a reader can go from rule → code → test.

---

## 2. The shape of it, in one picture

```mermaid
flowchart TD
  U["GP user asks in the chat"] --> P["FmCsChatProvider prompt:<br/>'X question → load_skill x first'"]
  P --> G["Guide skills/x.md<br/>(routing table, read order, answer format)"]
  G -- "names lookups in backticks → opens them" --> T["Lookup tools<br/>(ontology YAML → name, schema, validation)"]
  T --> A{"accessible_by?(user)<br/>McpRecordLookup / Pundit scope"}
  A -- "no / not visible" --> NF["'… not found or no access'"]
  A -- yes --> S["XReview:: services<br/>(reuse the screen's own code,<br/>read stored data, do the arithmetic)"]
  S --> J["JSON: counts, money, names (≤5 + more),<br/>view_links, what_to_do"]
  J --> M["Model writes the answer<br/>(copies figures, links records)"]
  M --> F["SupportAssistantAnswerFilter<br/>(access reply, code, secrets)"]
  F --> U
```

The layers, from what the user sees down:

| Layer | File(s) | Owns |
|---|---|---|
| Prompt | `customer_support_agent/services/fm_cs_chat_provider.rb` | `SKILL_DESCRIPTION` (one paragraph of "name — when to use it." sentences) and the "your first call is load_skill with x" rule |
| Guide | `customer_support_agent/skills/<area>.md` | Which lookup for which question; how to read and answer |
| Topic | `support_assistant/config/lookup_topics.yml` | Which lookups open from which pages and guides |
| Ontology | `mcp_server/ontology/<area>_review.yml` | Lookup names, summaries, params, returns |
| Tool | `mcp_server/tools/support_tools/<name>_tool.rb` | Access gate, record lookup, call into the service |
| Registry | `mcp_server/services/mcp_tool_registry.rb` | `TOOL_CLASS_NAMES` (nothing is offered unless listed) |
| Service | `<domain pack>/services/<area>_review/*.rb` | Reasoning, arithmetic, wording of facts |
| Tests | `features/ai/support_assistant/<area>_*.feature` + `features/step_definitions/ai/<area>_answer_steps.rb` | H/E/X scenarios with a scripted model |
| Docs | `docs/modules/ai/support_assistant.md` new §, `docs/release_notes/V*.md` | Key concepts, diagrams, example, FAQ |

---

## 3. One example, start to finish (capital calls)

Golden Angels Fund I. Ravi Shah has ₹50,00,000 committed, ₹45,80,000 already called.

1. **Map the user's journey first, not the code.** Before → during → per investor → after:
   planning a call, its steps (remittances, notices, approval, sending, payments, units), and the per-investor
   questions ("why this amount", "why not in it", "why no units").
2. **Turn each question type into one lookup** and say which existing code already knows the answer:

   | Question | Lookup | The code that already decides it |
   |---|---|---|
   | "If we call 10%, who is capped?" | `preview_capital_call` | `CapitalCallAllocation` (the New Call form's preview) on an unsaved `CapitalCall` |
   | "What's left on Drawdown 3?" | `diagnose_capital_call` | `WorkflowEvaluator.call(instance:, persist: false)`: the step bar's own evaluation |
   | "Why can't it be approved?" | (same) | `ValidationRuleEvaluator`, as `CapitalCallApproval` runs it |
   | "Why is Ravi called ₹4,20,000?" | `explain_remittance_amount` | the `allocation_breakdown` the call stored on the remittance |
   | "Why isn't Priya in it?" | `why_no_remittance` | `CapitalCall#participating_commitments` order; the upload's `row_errors` |
   | "Why no units?" | `why_no_units` | `DefaultUnitAllocationEngine#allocate_skip_reasons` |

3. **Write the services** in `CallReview::` (one class per lookup, plus `Formatting`, `InvestorFinder`,
   `StepInvestors`), checking each on the dev DB with a read-only runner script.
4. **Wire it**: ontology YAML, five tool classes, registry, guide, topic, prompt line.
5. **Test it**: 67 scenarios, one per H/E/X row, with the scripted model.
6. **Answer**: the model loads the guide, calls `explain_remittance_amount` and copies the lines:

   | Line | Amount |
   |---|---|
   | 10% of ₹50,00,000 committed (First Close) | ₹5,00,000 |
   | Cut to what is left uncalled (₹4,20,000 left) | −₹80,000 |
   | Capital called | ₹4,20,000 |

---

## 4. The recipe

### Step 0. Research (before any design)

- [ ] Read the finished examples: `allocation_review/`, `call_review/`, `skills/allocation_runs.md`,
      `skills/capital_calls.md`, and their ontology files.
- [ ] List the area's screens and buttons, and for each: the class that decides what it shows (a policy, a check, an
      engine's skip rule, a validation, a journey). **These are what you will call, not copy.**
- [ ] Find what is **stored** when the area does its work (breakdown JSON, summaries, import `row_errors`, audits). An
      explanation can only be as good as what was stored at the time.
- [ ] Check what lookups already exist for the area (`grep -l <Model> app/packs/ai/mcp_server/ontology/*.yml`) and
      which guides already cover parts of it (notices, payments, imports, KYC, documents). Route to them; do not
      duplicate them.
- [ ] Decide with the user: **read-only or acting?** Both finished builds are read-only (explain, never act). Acting
      needs its own design (confirmation cards, audit, undo) and is not covered here.

### Step 1. Design (get it approved before code)

- [ ] One lookup per **question type**, not per model. Five is a good number; more dilutes the model's choice.
- [ ] Each lookup's result is a small JSON the model can copy: no arithmetic left for the model.
- [ ] Write the H/E/X table: for each lookup, the happy paths, every edge you can think of (zero amounts, other
      currency, imported/legacy records, nothing created yet, two folios with one name, unknown name), and the X rows
      (another firm's record, the investor role, asked to act, an access question).
- [ ] A query budget per lookup (e.g. diagnosis ≤ 60, preview ≤ 25) that does not grow with the number of rows.

### Step 2. Services: `<Area>Review::` in the domain pack

- [ ] Put them under the domain pack (`app/packs/funds/<area>/services/<area>_review/`), not under `ai/`. They are
      domain reasoning that happens to be read by an assistant.
- [ ] **Autoloading:** `config/application.rb` makes every `app/packs/**/` directory an autoload root. A namespace
      directory must be excluded in the reject block, or Zeitwerk expects `Diagnosis`, not `CallReview::Diagnosis`:
      ```ruby
      # call_review/ is the CallReview:: namespace (CallReview::Diagnosis) in the capital_calls pack
      path_str.match?(%r{/call_review(/|$)})
      ```
      The symptom of forgetting it: `uninitialized constant CallReview`.
- [ ] A `Formatting` module shared by the namespace: `money(cents, currency)` (minus sign **before** the symbol:
      `Money#format` gives `₹-80,000.00`), `date` (`I18n.l`), link helpers (`/capital_calls/:id`), and
      `first_names(scope, link)` → `{ investors: [{investor, folio_id, view_link}], more: N }` with `MAX_NAMES = 5`
      (count in SQL, then `order(...).limit(5).pluck(...)`).
- [ ] An `InvestorFinder` (or the area's equivalent): the model rarely holds an id. Accept an id, or a parent id plus a
      name or folio. Folio is exact; the name is a `LIKE '%…%'` with `sanitize_sql_like`. Several matches →
      `{ candidates: [...] }` (no amounts, so the model asks which); none → `{ not_found:, closest_names: }` (names
      starting with the first 3 letters, else the first 10, blanks left out). Everything inside
      `Pundit.policy_scope`.
- [ ] One class per lookup with a single `#call` returning a Hash. Comment each step with its H/E/X ID.

### Step 3. Tool classes

```ruby
class WhyNoRemittanceTool < ApplicationMcpTool
  ontology "why_no_remittance"

  # Never offered to an investor: how a fund runs its calls is the fund team's business
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, capital_call_id:, investor_name: nil, folio_id: nil)
    finder = CallReview::InvestorFinder.new(server_context[:user])
    call, message = finder.call_for(capital_call_id)       # McpRecordLookup: policy_scope + show?
    return error(message) unless call                      # missing and forbidden read the same

    commitment, other = finder.commitment(call, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless commitment

    json(CallReview::MissingRemittance.new(call, commitment).call)
  end
end
```

- [ ] `McpRecordLookup.find(user, "Type", id)` for any record by id: "… not found or no access" for both missing
      and not visible, so the reply never confirms another firm's record exists. It only accepts the types in
      `McpRecordLookup::TYPES`, each with its area: **add your area's record types there**, or `find` answers
      "record_type must be one of: …" (the page chip resolves its record through the same `find`).
- [ ] **Check the model's Pundit scope really returns rows** for a GP user. `AllocationRunPolicy::Scope` does not,
      which is why `McpRecordLookup.allocation_runs_for` exists; a broken scope makes every record "not found".
- [ ] A fund given by id: `Pundit.policy_scope(user, Fund).find_by(id:)`.
- [ ] Anything that shows what a **form** would show (a preview) asks the **form's** permission
      (`Pundit.policy(user, Model.new(...)).create?`), not just `show?`.
- [ ] `accessible_by?` defaults to `true` (`ApplicationMcpTool`). The capital call tools return
      `!user.curr_role_investor?`; the allocation tools keep the default and rely on `allocation_runs_for` returning
      nothing for investors, plus the area gate. Decide which applies, and say so in the tool's comment.
- [ ] **Arguments:** the chat bridge (`McpToolBridge#execute`) refuses unknown and missing arguments from the ontology
      schema, then passes the rest as keywords. Every YAML param needs a matching keyword in `self.call`; a mismatch
      surfaces to the model only as `{ error: "lookup failed" }` (the bridge rescues any raise into that).
- [ ] **Errors:** the tool rescues the few named errors that are an answer (`Date::Error` → "must be a date as
      YYYY-MM-DD"; `FxRateResolver::MissingRate` → `{ missing_rate:, what_to_do: }`), never `StandardError`. The
      *service* may rescue `StandardError` per step into a `could_not_check` row (§5.6), so one broken check does not
      lose the answer.
- [ ] **Resolving the record** can be more than a name finder: `AllocationRunLookup#find_run` takes an id, or a fund
      plus a period end (plus a figure name) and picks the run; `AllocationReview::TypedAmount` reads "2.31 crore" as
      cents. Accept what a user would actually type.

### Step 4. Ontology YAML

```yaml
entity: capital_call_review
label: Capital Call Review
model: CapitalCall
area: funds              # required; must be a key of mcp_server/config/mcp_areas.yml
description: >-
  … All arithmetic is done for you: copy the amounts, counts and reasons as returned.
tools:
  why_no_remittance:
    kind: detail
    summary: >-
      Use it when the user asks why an investor is not in a call or has no remittance in it.
    params:
      capital_call_id: { type: integer, required: true, description: The call's ID, from list_capital_calls. }
      investor_name:   { type: string, description: All or part of the investor's name. }
    returns:
      reason: has_remittance, excluded, close_not_in_call, …
```

- [ ] **`area:` is required** and must be a key of `mcp_server/config/mcp_areas.yml` (`funds`, `account_entries`,
      `units`, `kpis`, `investors`, `kycs`, `documents`, `approvals`, `imports`, `workflows`, `deals`, `evergreen`,
      `fund_ledger`, `statements`, `side_letters`, `notes`); a missing or unknown one raises `MissingArea` /
      `UnknownArea` when the catalogue loads. It decides which firm and module switches hide the lookup. The
      allocation lookups use `account_entries`, not `funds`. A module with no key needs one added: a design decision.
- [ ] `summary` starts with **"Use it …"** and quotes the user's own phrases ("Use it when the user asks why …",
      "Use it before a call exists: …"). Mark exactly one lookup per area **"Use it first for any question about …"**:
      the model chooses by these lines.
- [ ] **The tool's name sets its progress label.** `FmCsChatProvider#progress_label` turns
      `list_|get_|explain_|search_|count_|aggregate_<thing>` into "Looking up <thing>"; every other prefix
      (`diagnose_`, `why_`, `preview_`, `trace_`, `compare_`) shows "Looking up records". Choose the prefix knowingly,
      or add a case there.
- [ ] `returns` explains every key and every enum value the guide will refer to.
- [ ] Arrays: `type: array` with `items:`; dates `format: date`.
- [ ] `detail` tools are not queryable; you do not need ransack attributes. If you also change a **list** tool's
      attributes, run `features/ai/mcp_server/mcp_ontology.feature` (the drift guard).
- [ ] Add every class name to `McpToolRegistry::TOOL_CLASS_NAMES`.

### Step 5. Guide, topic and prompt

- [ ] **Guide** `skills/<area>.md`, in the shape of `allocation_runs.md` / `capital_calls.md`:
  1. "Use this guide for …" (the questions, in the user's words).
  2. How the area works: a table of stages / steps as the **screen** names them.
  3. Step 1, pick the lookup: a table "the user says → lookup", including **routes to other guides**
     ("why one investor did not get the notice → load_skill notices_not_sent").
  4. Step 2, read the result in this order (overall → current step → findings by severity → the rest).
  5. How to answer: Summary sentence; one line per check (✓ ✗ ⚠); at most two actions, each with the **button name**
     and the record as a link; never add or estimate; "you cannot create/approve/send …, name the button".
  6. **The words to say for every enum value** the lookup returns ("mode stored_only: say this call is older than the
     stored working"). The answer filter removes snake_case words, backticked code and `Foo::Bar` from the answer
     (§5.8), so `close_not_in_call` copied into an answer leaves a gap.
  - Name every lookup in backticks (bare name only): loading the guide opens them, even from a page whose topic is
    closed.
- [ ] **Topic** in `lookup_topics.yml`: add the lookups to the area's topic, the guide to `guides:`, and the new
      question types to `about:` (the model picks topics by it). `record_types` / `paths` decide which pages open it.
      Order inside `lookups:` has no effect; if a lookup sits in several topics, the **first topic in the file** is the
      one opened when it is called by name. A misspelt lookup name stops development and tests
      (`SupportAssistantLookups.load_config`).
- [ ] **Prompt** in `FmCsChatProvider`: one sentence in `SKILL_DESCRIPTION` ("capital_calls — what is left or next
      on a call, why …"), and one rule in the routing list: "**A capital call** (…): your first call is load_skill with
      capital_calls. Follow it. Do not count remittances or work out amounts yourself."
      The rule has two halves, and both matter: the guide to load, and **the fallback to forbid**, named concretely
      (the allocation rule: "Do not read formulas one by one or search the code for the cause of a figure"). Without
      the second half the model falls back to the generic list lookups or the code tools.

### Step 6. Verify on the dev DB (read-only), then tests

- [ ] A scratchpad runner script per service: pick real records, print the JSON, count queries
      (`ActiveSupport::Notifications.subscribe("sql.active_record")`), and assert nothing was written (counts before
      and after). The dev DB holds a prod dump; never write to it.
- [ ] Call each tool as a firm user **and** as another firm's user; try a bad argument of each kind.
- [ ] Then Cucumber (Step 7), then rubocop on your own files only, then docs.
- [ ] **Then ask a real model.** The scripted model tests everything but the model's *choice*; only a real one shows
      whether it picks the right lookup, reads the result in order and words the answer well. There is no exam
      harness in the repo; do it by hand: on the dev server (`localhost:3001`), as a GP user of a dev-DB firm, ask
      10–20 of the area's questions in the user's own words (one per H row, plus a few E rows), with the firm's
      default model. For each, check the lookups it called (Admin › Support Assistant Reads lists every call), that
      the figures in the answer are the lookup's, and the wording. Both builds needed this: `2d4c5df736` is a second
      review that fixed wrong reasons (360/365 day-counts reversed); `9b42263542` records "checked once against
      Gemini 3.8 Flash". Fix the guide or the result's wording, not the model.

### Step 7. Cucumber with a scripted model

The model is replaced by `ScriptedLlm` (`features/support/scripted_llm.rb`, active under `@support_assistant`): it
runs the lookups the scenario lists **through the real tools**, the real gate, topics, read log and answer filter,
then answers with the scenario's text. So a scenario tests everything but the model's choice.

- *Read log*: the bridge records every lookup call (arguments, ok / error), shown in Admin › Support Assistant Reads.
  Nothing to add for a new lookup.
- *Answer judge*: `ResponseJudgeJob` scores an answer **after** it is given; it is not a gate.

```gherkin
@support_assistant @ai @capital_call_answers
Scenario: Capped investor                                   # H4
  Given the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=on" was made
  And the model will explain the amount of "Ravi" in "Drawdown 3"
  And the model will answer "Ravi Shah is called ₹4,20,000: his share was cut to what he had left uncalled."
  When Meera asks the Support Assistant "Why is Ravi called ₹4,20,000 in Drawdown 3?"
  Then the Support Assistant answers "cut to what he had left uncalled"
  And the amount is worked out as:
    | label                          | amount |
    | Cut to what is left uncalled   | -80000 |
```

- [ ] Reuse `"<name>" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant
      on`, `Meera asks the Support Assistant`, `the Support Assistant answers`, `the lookup {string} returned
      {string}`, `the model will load the guide {string}`, `the model was offered {string}`.
- [ ] Ids exist only when the scenario runs: queue the call with a **lambda**
      (`@scripted_llm.calls << [tool, -> { { "capital_call_id" => call.id } }]`); `ScriptedLlm` calls it.
- [ ] Read a lookup's result with `JSON.parse(@scripted_llm.last_results.rfind { |n, _| n == tool }.last.to_s)`.
- [ ] Set up data through the domain's own services (`CapitalCommitmentCreate`, `CapitalCallCreate`,
      `CapitalRemittanceCreate`), as the screens do, so the stored working is real.
- [ ] One feature file per lookup group (keeps `pcuc` workers balanced); a shared step file
      `features/step_definitions/ai/<area>_answer_steps.rb` with a `World` module and a short prefix (`cca_`).
- [ ] An `After("@<area>_answers")` hook deleting `account_entries` you created (`env.rb` does not truncate them).
- [ ] X rows: another firm (`… not found or no access`), the investor persona (`McpToolRegistry.for(user)` excludes
      the lookups), asked to act (answer names the button; record unchanged), access question (the model's
      explanation is replaced by `SupportAssistantAnswerFilter::ACCESS_REPLY`).

---

## 5. Principles (the insights)

### 5.1 Call the code that decides; never re-implement it

The screen, the button and the assistant must say the same thing. A copied rule drifts the first time someone edits
the original.

| Needed | Called, not copied |
|---|---|
| Which step a record is on | `WorkflowEvaluator.call(instance:, persist: false)`: a dry run that saves and emails nothing |
| Without a journey | the seeded step list + `WorkflowChecks::Registry.fetch(key).call(record)` per step |
| Why approval is blocked | `ValidationRuleEvaluator.call(record:, entity:)`, as the approval service calls it |
| Warnings before sending | `WorkflowChecks::CapitalCallWarnings` |
| What a new call would ask | `CapitalCallAllocation.call(unsaved_call)`, as `CapitalCallsController#allocation_preview` |
| Why units were skipped | `DefaultUnitAllocationEngine#allocate_skip_reasons` |
| Who a step is waiting on | the check's own `Support` helpers (`notifiable_remittances`, `generated_notices`), so names and count share one definition |

### 5.2 Explain what was stored; never work it out again

Commitments, rates and other records change after the fact. A fresh calculation explains a number the user was never
shown. Read the stored working (`allocation_breakdown`, `allocation_summary`, `row_errors`). When nothing was stored
(an old record), give the record's own figures **and say so** (`mode: "stored_only"` + a note). A "changed since" block
(then vs now) answers "why didn't it change when …".

### 5.3 All arithmetic in Ruby; the model copies

Counts with `COUNT`/`SUM` in SQL, money formatted, percentages rounded, lines with zero amounts dropped. The ontology
`description` and the guide both say "copy, never add or estimate": a figure the model computes is one nobody can
trace back to a record.

### 5.4 Read-only, and say which button

A lookup never creates, approves, sends, verifies or allocates. When asked to act, the answer names the **button**
and the **page** ("Press Approve on Drawdown 3's page"). Every finding that has a fix carries
`action: { label:, view_link: }` or `what_to_do:`.

### 5.5 Access is never explained

- Missing and forbidden read the same ("… not found or no access").
- Investor (LP) role: the lookup must be absent rather than refused, either by `accessible_by?` returning false (the
  capital call tools) or by a record scope that returns nothing for an investor plus the area gate (the allocation
  tools). Test it with an X row either way.
- A question about the user's own role gets `ACCESS_REPLY` (prompt rule + `SupportAssistantAnswerFilter` backstop).
- Never look at the asking user's own permissions in a diagnosis; the record's state is the answer.

### 5.6 Shape results for a model

- `overall` + `current_step` first, then `findings` sorted **problem → check → note**; steps after the current one
  are `to_do` ("not a problem"); `not_tracked` and `could_not_check` are explicit states, never omissions.
- Explain the **first** reason only, in the order the domain decides (has it → excluded → not in scope → zero →
  none yet → not generated). The model otherwise lists every conceivable cause.
- Names: at most 5 plus "N more". Ids as `view_link`s, so the guide can tell the model to link records.
- Several matches → candidates without amounts; none → closest names.
- **When the user gives their own figure, return the verdict, not just the facts.** The allocation lookups return a
  conclusion (`same_figure`, `check_record`, `basis_differs`, `cannot_tell`, …) plus `rule_in_words`, and the guide
  says "use it; never choose another". Otherwise the model weighs the evidence itself, and differently each time.
- Rescue **per step** (log, `could_not_check`), so one broken check does not lose the whole answer.

### 5.7 Cost

- Budget per lookup that does not grow with rows (the capital call diagnosis: 5 queries on a 275-remittance call with a
  journey, ~40 without).
- `JourneyReadCache.around` around anything that runs several journey checks.
- CLAUDE.md large-table rules apply: no `blank?`/`present?` on relations, `distinct.pluck` in SQL, select only needed
  columns from `account_entries`, `unscope(:order)` before an aggregate or `distinct` (SQLite hides the MySQL error).
- Heavy whole-run checks belong in a job with stored results (the allocation build's "Check this allocation run"
  button); the lookup reads what was stored.
- The chat allows 50 lookups per question, and 5 minutes per question (`SupportAssistantTurnJob::TIMEOUT`); at
  either limit it asks for an answer from what was found (`answer_at_limit`).

### 5.8 Results are worded for the answer filter

`SupportAssistantAnswerFilter` runs on every answer, so a lookup's result must be wordable without code:

- **Identifiers are removed** (`IDENTIFIERS`: snake_case words, backticked code, `Foo::Bar`, `Foo#bar`). Enum values in
  the result are for the guide to interpret; the guide gives the words to say. Facts the model should copy (messages,
  `detail`, `what_to_do`, labels) are in screen wording. Backticked *amounts and names* survive (`` `₹24,00,000` ``,
  `` `Management Fees` ``); `ebb528d637` changed the filter for that.
- **Access-shaped wording turns the whole answer into the access reply.** `ACCESS_EXPLAINED` matches phrases such as
  "access is not approved", "doesn't have permission", "only visible to". A service message worded that way (for an
  investor's contact, say) would make the filter replace a correct answer with `ACCESS_REPLY`. Word facts as the
  record's state ("nobody is subscribed to Capital Call emails", not "his access is not approved").
- After changing a guide's or a result's wording, run `features/ai/support_assistant/answer_check.feature`.

---

## 6. Gotchas met on the way (save yourself the run)

| Symptom | Cause | Fix |
|---|---|---|
| `uninitialized constant CallReview` | namespace dir not excluded from autoload roots | add it to the reject block in `config/application.rb` |
| Cut shows `₹-80,000.00` | `Money#format` puts the sign after the symbol | format the absolute value, prefix `-` |
| Preview "4 investors" for 3 who pay | zero-share participants counted | count `final_cents.positive?` |
| ICP call creates **no** remittances | a foreign-currency folio needs the fund→folio rate (e.g. INR→USD) too, even if excluded | existing engine behaviour; the test adds the rate; the diagnosis shows "Create remittances" waiting |
| "Review custom notification: This step is not waiting for a review" | journey evaluated before the notices existed, or notices already all sent (review steps skip then) | evaluate after the data; mark reviewed only while notices are pending |
| "Remittance upload failed" never shows | the check finds uploads **through** remittances' `import_upload_id` | link the uploaded remittances to the upload |
| `ImportUpload#save!` → `undefined method 'url' for nil` | the upload's broadcast partial reads its file | attach `import_file` in the test |
| Another firm's call cannot be created in a test | calls need commitments | `save!(validate: false)`: only its id matters |
| "not_generated" scenario gets `has_remittance` | a new commitment creates its remittances in open calls by itself | delete it in the setup step |
| `uninitialized constant CALL_DATE` in a step | constants in a `World` module are not visible inside step blocks | `Module::CONST` |
| A step "passes" with the wrong definition | exact duplicate step text elsewhere (`the call is approved` existed in integrations) | grep step text before adding; `--dry-run` misses ambiguity |
| `.aic-window-toggle` not found on a record page | the bubble is on the dashboard; elsewhere the window opens with `s` | `When Meera presses "s"` then ask |
| A summary/memory said a column did not exist | it did (`import_uploads.row_errors`) | always `grep db/schema.rb` before trusting a recollection |

---

## 7. Checklist before you say done

- [ ] Every H/E/X row has a scenario, and its ID is in the code comment that implements it.
- [ ] `pcuc -n 4` on the new features, in the background, with no other pcuc running; all green.
- [ ] Each lookup tried on the dev DB as a firm user and as another firm's user; query counts within budget; nothing
      written.
- [ ] The area's questions asked of a real model on the dev server; lookups chosen and figures checked (Step 6).
- [ ] Rubocop clean on your own files (`-a` only on files you wrote).
- [ ] `support_assistant.md` new section: key concepts, a mermaid picture, one example start to finish, the parts
      table, what it cannot do, FAQ. A release-notes entry in the current `V*.md` "What's New".
- [ ] The guide routes to existing guides instead of duplicating them.
- [ ] No change to the domain engine. If a test shows an engine gap (like the ICP rate), report it; do not fix it inside
      the assistant work.

---

## 8. FAQ

**Q: Why not let the model call the list lookups and work it out?**
Working from list lookups, the model has to pick the right rows, apply the skip rules and add the amounts itself:
three places to go wrong, and many lookups per question. A review lookup does what the screen does, once, in Ruby,
and returns the answer.

**Q: Why one lookup per question type rather than one "explain_X" that does everything?**
The model chooses by the `summary`. Five clear "use it when the user asks …" lines are chosen correctly. One broad tool
returns a large result the model then summarises badly.

**Q: Why are the services in the domain pack and not in `ai/`?**
They are domain reasoning (what blocks a call, why an amount is what it is). Screens can reuse them later, and they
change with the domain code beside them.

**Q: How do I pick a default model for a new area?**
By hand, as in Step 6's last item: ask the area's question set of each candidate on the dev data and compare the
lookups chosen, the accuracy and the speed. There is no harness for it in the repo. The allocation build did this and
kept Gemini 3.8 Flash as the default (as accurate as the larger Gemini models, and the fastest).

**Q: The area has no stored working. What then?**
Explain what is stored, say plainly what is not, and propose storing the working at the moment it is computed (as
`allocation_breakdown` was added) as a separate, approved change.
