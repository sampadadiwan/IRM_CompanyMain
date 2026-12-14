# CP/CS Extraction Agent: the daily schedule should send alerts, not re-extract

**Decision (2026-12-05):** the CP/CS agent's scheduled run must **only send due-date alerts**
for approved CP/CS items. It must **never re-run AI extraction**. Extraction stays a manual
action (Run Now, the investment page, the document row).

## Key concepts

- **CP / CS:** a *condition precedent* (something that must happen before closing or
  disbursement, such as board approval) or a *condition subsequent* (something owed after
  closing, such as a quarterly compliance certificate). Both are stored as
  `SideLetterObligation` rows whose `sourceable` is a `PortfolioInvestment`.
- **Extraction:** the AI reads the investment agreement (SHA/SSA/SPA) and creates or refreshes
  obligations that are *pending review*.
- **Approval:** counsel approves an item. Approval creates its `Task` (due date, owner).
- **Enforcement (the alert pass):** `ObligationEnforcement` scans incomplete obligation tasks
  and emails owners about items that are upcoming, due today or overdue. A per-task,
  per-kind, per-day reminder log stops it sending the same alert twice in one day.
- **Scheduled run:** `AgentScheduler::AgentRunnerJob`, fired by the agent's Schedule tab.
  Setup creates CP/CS with **daily 07:00 Asia/Kolkata, enabled**
  (`support_agents_setup_service.rb` ~line 704).

## The bug in one picture

```mermaid
flowchart TD
    S[Daily schedule fires<br/>AgentRunnerJob#execute_agent] --> Q{agent_type ==<br/>&quot;SideLetterObligationAgent&quot;?}
    Q -- yes: side letter agent --> B[execute_agent_batch<br/>process_batch :scheduled]
    B --> E[ObligationEnforcement<br/>due-date alerts]
    Q -- no: CpCsExtractionAgent --> P[process_single_target<br/>for every tagged investment]
    P --> X[AI extraction again<br/>no Closing date]
    X --> D1[AI cost every day]
    X --> D2[pending items refreshed:<br/>counsel edits and Closing-date<br/>due dates overwritten]
    X --> D3[spurious &quot;Changed on<br/>re-extraction&quot; items]
    X -.-> N[no alerts sent]
```

### Where it goes wrong

- `app/packs/ai/support_agents/jobs/agent_scheduler/agent_runner_job.rb:67`

  ```ruby
  return execute_agent_batch(targets) if @support_agent.agent_type == "SideLetterObligationAgent"
  ```

  It compares the **exact type name**. `CpCsExtractionAgent < SideLetterObligationAgent`
  (`cp_cs_extraction_agent.rb:20`), but its `agent_type` is `"CpCsExtractionAgent"`. So it
  falls through to the default loop: `targets(entity_id)` gives every investment with a tagged
  document, and each one runs as a normal (extraction) run.
- The alert branch already exists for CP/CS and is simply never reached:
  `CpCsExtractionAgent.process_batch` (`cp_cs_extraction_agent.rb:341-354`) calls
  `ObligationEnforcement` when `execution_mode == :scheduled`.

## Worked example

Firm **Alpha Capital** has one portfolio investment in **Acme Corp**, with an SHA tagged
"SHA".

1. On 1 Dec, counsel runs extraction and gets "Board approval before closing" (a one-time
   CP). They enter the Closing date, which gives a due date of 20 Dec. They edit the
   description, set the owner to Priya and approve. The task is due 20 Dec.
2. A second item, "Regulatory clearance notice", is still *pending review*. Counsel has
   typed a due date of 15 Dec and an edited description into it.

**Today, before the fix (every day at 07:00):**

| What happens | Result |
|---|---|
| The scheduler sees `agent_type = "CpCsExtractionAgent"` and takes the default loop | Acme's investment is "run" |
| The AI re-reads the SHA (one paid call per tagged investment, per day) | AI cost every day, for nothing |
| The pending "Regulatory clearance notice" is refreshed from the new reading, and the run has no Closing date | Counsel's due date (15 Dec) and edited description are **overwritten** |
| The AI words the approved CP slightly differently | A **"Changed on re-extraction"** item appears for review |
| On 13 Dec, Priya's CP is 7 days from due | **No alert.** CP/CS alerts only go out if the *Side Letter Obligations* agent's own schedule happens to run, and then with *that* agent's notify tag and escalation settings |

**After the fix (every day at 07:00):**

| What happens | Result |
|---|---|
| The scheduler routes CP/CS to `execute_agent_batch` → `process_batch(:scheduled)` | `ObligationEnforcement` runs |
| No AI call, and no investment is touched | Pending items keep counsel's edits |
| 13 Dec: the approved CP is within its 7-day lead time | Priya gets the "upcoming" alert |
| 20 Dec: due today | Priya gets the "due" alert |
| 23 Dec: still open | "Overdue" alert to Priya, copied to the CP/CS agent's **Notify tag** group, repeated every **Overdue escalation cadence** days |
| Extraction | Only when someone clicks Run Now, the investment page action or the document-row action |

## The fix

### 1. Route CP/CS scheduled runs to the alert pass

`agent_runner_job.rb:64-67`: match the class, not the type string, so subclasses count.

```ruby
# Obligation agents (side letters, and CP/CS which subclasses it): a scheduled run IS the
# enforcement pass, never extraction
return execute_agent_batch(targets) if @support_agent.agent <= SideLetterObligationAgent
```

`agent` is `agent_type.constantize` (`support_agent.rb:81`). For the chat-only types with no
class (LP/Portfolio Assistant, Customer Support), use `agent_type.safe_constantize` or check
the type list, because `constantize` raises for them.

### 2. Make each agent alert only its own items, with its own settings

Once both schedules run `ObligationEnforcement`, both runs scan **every** obligation task in the
firm (`obligation_enforcement.rb:36-39`: `owner_type: "SideLetterObligation"` only). Whichever
runs first sends all the alerts, using **its** notify tag and escalation cadence. The second
run then sends nothing, because the reminder log de-duplicates.

Scope the scan by the agent that is running:

- **Side Letter Obligations agent:** obligations with a side letter (`side_letter_id` present
  / `sourceable_type` not `"PortfolioInvestment"`).
- **CP/CS agent:** obligations with `sourceable_type: "PortfolioInvestment"`.

After this, the CP/CS agent's "Overdue escalation cadence" and "Notify tag" settings (shown on
its Edit page today but never read) start to take effect. Firms that run CP/CS but not side
letters also start getting CP/CS alerts.

```mermaid
flowchart LR
    subgraph SLO[Side Letter Obligations agent - daily]
      E1[ObligationEnforcement<br/>side-letter items only<br/>SLO notify tag + cadence]
    end
    subgraph CPCS[CP/CS agent - daily]
      E2[ObligationEnforcement<br/>portfolio-investment items only<br/>CP/CS notify tag + cadence]
    end
    E1 --> M1[alerts to owners]
    E2 --> M2[alerts to owners]
```

### 3. Wording in the alert email (small)

`side_letter_obligation_mailer` / `obligation_reminder.html.erb`: the subject says
"Side Letter Obligations" and the table header says "Investor". For a CP/CS run, use a CP/CS
subject and a "Company" header. The `investor_name` value is already correct; see "Already
fixed" below.

## Already fixed (uncommitted, in the working tree)

- **The alert pass crashed on CP/CS items.**
  `ObligationEnforcement#serialize` read `obligation.investor.investor_name`. A CP/CS item has
  no side letter, so `investor` is nil and it raised `NoMethodError`, failing the whole run
  on the first CP/CS task. It now uses `obligation.source_investor&.investor_name` (the
  portfolio company for CP/CS) and preloads `:sourceable`. Scenario **CPCS-A1** in
  `features/ai/cp_cs_extraction_agent.feature` covers it. **Fix 1 makes this path run every
  day, so this change must ship with it.**

## Tests to add

| ID | Kind | Scenario |
|---|---|---|
| CPCS-S1 | Happy | The CP/CS scheduled run (AgentRunnerJob) with an approved CP due today emails its owner and makes **no** LLM call (assert the LLM stub was not called) |
| CPCS-S2 | Edge | The scheduled run leaves a *pending* item's counsel-edited due date and description unchanged |
| CPCS-S3 | Edge | No "Changed on re-extraction" delta is created by a scheduled run |
| CPCS-S4 | Edge | With both agents scheduled, a CP/CS overdue alert goes to the **CP/CS** notify tag, and a side-letter alert to the **SLO** tag |
| CPCS-S5 | Error | A firm with CP/CS but no Side Letter Obligations agent still gets CP/CS alerts |
| SLO-R1 | Regression | The existing side letter enforcement scenarios still pass (consolidated email, no duplicate on re-run) |

## Other CP/CS issues found in the same review (not part of this fix)

- **Review screens gated on the wrong flag:** `SideLetterObligationPolicy` (matrix,
  Approve/Reject/Fire) checks the `side_letter_obligation_agent` flag, not
  `cp_cs_extraction_agent`. A firm needs both switched on. The feature test turns on both.
- **"Auto-extract on upload" does nothing for CP/CS:** `Document#trigger_side_letter_extraction`
  only handles `CapitalCommitment` documents.
- **The document-row button doesn't read the document you clicked:** a run reads only the
  newest tagged document on the investment. The button also shows on untagged documents.
- **Tag matching is a "contains" test:** "SHA" also matches any longer tag that contains those
  letters.
- **A lead time of 0 falls back to 7:** an agent-level "Default reminder lead time" of 0 becomes
  7, despite the help text. Only the per-item 0 switches the reminder off.
- **CS items hidden after a single-investment run:** the redirect goes to the matrix filtered to
  CP only, so CS items are hidden until the filter is changed.
- **Editing an approved item's due date doesn't move its task.**
- **Fire works once per item:** after that, the matrix offers only Waive. The design doc says
  items can be re-fired.

## Website follow-up

`website_src/pages/agent-cp-cs-extraction.html` (committed in `1d94ff2715`) describes today's
behaviour in its Scheduling section: the daily run re-extracts and sends no alerts, and alerts
come from the Side Letter Obligations agent. Its Configuration table and "Where it can fail"
section say the same. Once the fix ships, update those passages to say that the daily run only
sends alerts, using this agent's own Notify tag and escalation cadence.
