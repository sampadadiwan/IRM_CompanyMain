# AI Coworkers: What OpenBot Has That CapHive Lacks, and How to Bridge It

- **Date:** 2026-12-01
- **Status:** Decision note. No code. Each bridge below needs its own design approval before any work starts.
- **Decision:** Do **not** adopt OpenBot. Build "AI coworkers" on CapHive's own support agents and assistants, and close the gaps listed here.
- **Related:** [ai_agents_roadmap.md](ai_agents_roadmap.md) · [paperclip_integration_plan.md](paperclip_integration_plan.md) · [../framework/agent_scheduler_framework.md](../framework/agent_scheduler_framework.md) · [../mcp_server/](../mcp_server/)

---

## TL;DR

- OpenBot ([CopilotKit/openbot](https://github.com/CopilotKit/openbot)) is a self-hosted "desk" where AI Bots work next to people.
- We ran it locally against the CapHive dev MCP server. It worked, but only after six workarounds (see [§7](#7-what-the-openbot-experiment-showed)).
- Everything it showed for **fund work inside CapHive** we already have, or can build, with `SupportAgent`, `AgentSchedule`, the assistants and Pundit.
- Seven real gaps remain. Three of them matter now:
  1. **G1 — Agents can't be started by events.** Schedules are calendar-only.
  2. **G2 — Nothing outgoing waits for approval.** Agents email straight from a run; there's no draft → review → send step.
  3. **G3 — Users can't write their own coworkers.** `AssistantTask` already stores free-text instructions, but nothing ever runs them.

---

## Key concepts

| Term | Meaning in this note |
|---|---|
| **Coworker** | An AI agent with a standing job that does work for fund staff: on a schedule, on an event, or when asked. |
| **Standing role** | The coworker's permanent instructions ("you chase overdue remittances; never say default"). Sent with every run. |
| **Trigger** | What starts a run: a **schedule** (time), an **event** (something happened to a record), or **manual** (a person clicks Run). |
| **Approval (gate)** | A stop before an outgoing action (send, share, post, change). A person allows it or denies it. Same idea as maker–checker. |
| **Maker–checker** | One actor prepares (the maker; here the AI), a different one approves (the checker; here a person). |
| **House rules** | Per-entity facts a coworker should always respect: signatory, tone, cc list, currency format. OpenBot calls this "memory". |
| **Activity / run audit** | The record of what a run read, what it produced, what it sent and who approved it. |
| **Support agent** | `SupportAgent` (`app/packs/ai/support_agents/models/support_agent.rb`): one configured instance of a fixed agent type (`CallNoticeAgent`, `EsignMonitorAgent`, …). |
| **Assistant** | A chat assistant with tools (`app/packs/ai/assistants/`): Fund, Specific Fund, Commitment, Portfolio, Portfolio Company. |
| **Assistant task** | `AssistantTask`: a user's saved free-text instructions for one assistant type and period (Week/Month/Quarter/Year). |
| **MCP server** | CapHive's door for *outside* AI clients (Claude.ai, ChatGPT). OAuth, per-user Pundit scope, read-only tools. |

---

## 1. The picture

How a CapHive coworker works today. The red boxes are the gaps.

```mermaid
flowchart LR
    subgraph Start["What starts a run"]
        S1["Schedule<br/>AgentSchedule<br/>daily…half-yearly"]
        S2["Manual<br/>Run Now button"]
        S3["Event<br/>'call passed due date'"]:::gap
    end

    subgraph Agent["The coworker"]
        R1["Fixed agent type<br/>SupportAgent::AGENT_TYPES"]
        R2["User-written coworker<br/>instructions + tools"]:::gap
        HR["House rules<br/>tone · signatory · cc"]:::gap
    end

    subgraph Work["Does the work"]
        T["Reads CapHive data<br/>Pundit-scoped tools<br/>(shared MCP ontology)"]
    end

    subgraph Out["Output"]
        O1["Report / chat answer<br/>SupportAgentReport · AgentChatSession"]
        O2["Email sent directly<br/>deliver_later"]
        AP["Approval card<br/>draft → review → send"]:::gap
    end

    subgraph Record["Record"]
        L["AgentExecutionLog<br/>status · result_summary"]
        AU["Per-run read audit<br/>which records/tools"]:::gap
    end

    S1 --> R1
    S2 --> R1
    S3 -.-> R2
    R1 --> T
    R2 -.-> T
    HR -.-> T
    T --> O1
    T --> O2
    T -.-> AP
    O1 --> L
    O2 --> L
    AP -.-> AU

    classDef gap fill:#fde2e1,stroke:#c0392b,color:#000;
```

Two more gaps sit outside this loop: **G5, chat channels** (web + WhatsApp only) and **G7, work in systems other than CapHive**.

---

## 2. Capability map: OpenBot's eight parts against CapHive

| OpenBot part | What it is there | CapHive today | Where | Status |
|---|---|---|---|---|
| Bot + standing role | Named coworker with permanent instructions | `SupportAgent` instances of about 25 fixed types; each type's prompt lives in code | `support_agents/models/support_agent.rb` | ✅ Have (fixed types) |
| Conversations | Chat with a coworker | `GenericChatAgent` + `AgentChatSession` / `AgentChatMessage`; assistants chat | `support_agents/services/generic_chat_agent.rb`, `assistants/` | ✅ Have |
| Routines (time) | Runs on a schedule | `AgentSchedule`: daily, weekly, monthly, bimonthly, quarterly, half-yearly; retries; notifications | `support_agents/models/agent_schedule.rb` | ✅ Have |
| Routines (event) | "When X happens, do Y" | Time and manual only (`AgentExecutionLog.trigger_type` = `scheduled` / `manual`). One hard-wired exception: a side-letter upload runs `SideLetterObligationAgent` | `core/documents/models/document.rb` (~line 280) | ❌ **G1** |
| Approvals | Stop before send/share/post/delete | No approval step. Several agents and scheduler services call `deliver_later`/`deliver_now` directly | e.g. `kyc_onboarding_agent.rb`, `data_quality_agent.rb`, `deal_management_agent.rb`, `rta_reconciliation_agent.rb`, `agent_scheduler/agent_notification_service.rb` | ❌ **G2** |
| User-made Bots | Anyone writes a new Bot in plain English | Fixed type list. `AssistantTask` stores `instructions` and `AssistantReportJob` would run them, **but nothing enqueues that job** | `assistants/models/assistant_task.rb`, `assistants/jobs/assistant_report_job.rb` | ⚠️ **G3** (half built) |
| Memory | Facts about you and your work | No per-entity agent memory or house-rules store found | — | ❌ **G4** |
| Skills | Recorded "how to do task X" | Each agent type's code *is* its skill. Not user-editable | — | ➖ Not needed (see [§6](#6-not-doing)) |
| Apps | Gmail, Drive, Slack… | CapHive data only. Outbound email via own mailers; WhatsApp | `support_agents/mailers/`, `whatsapp_chat_dispatcher.rb` | ⚠️ **G7** (out of scope) |
| Computer | Sandboxed browser and shell | None | — | ➖ Not doing |
| Surfaces | Web, mobile, Slack, Teams | `AgentChatSession::CHANNELS = %w[web whatsapp]` | `support_agents/models/agent_chat_session.rb:19` | ⚠️ **G5** |
| Activity | What it read, changed, sent | `AgentExecutionLog` (status, attempts, `result_summary`); chat messages keep `tool_calls_summary`. Scheduled runs don't record which records were read | `agent_execution_log.rb`, `agent_chat_message.rb` | ⚠️ **G6** |
| Who may see what | Per-user token from OpenBot's sign-in | **Pundit, next to the data.** Stronger than OpenBot, which only gets data second-hand | policies | ✅ Better |

---

## 3. The gaps, one card each

Each card follows the same order: **what OpenBot does → what CapHive has → the gap → how to bridge it (no code) → worked example**.

### G1 — Agents can't be started by events

- **OpenBot:** a routine can start "when something happens" (a new email, a pull request), as well as on a timer.
- **CapHive today:**
  - `AgentSchedule` is calendar-only: daily up to half-yearly.
  - `AgentExecutionLog.trigger_type` is `scheduled` or `manual`; there is no `event` value.
  - The one event-driven run is hard-coded: uploading a document labelled as a side letter runs `SideLetterObligationAgent`, if the agent's `auto_extract_on_upload` setting is "yes".
- **Gap:** a GP can't say "when a capital call passes its due date, run the chaser" or "when a KYC expires, run the KYC agent". They must wait for the next daily run, or click Run Now.
- **Bridge (approach):**
  - Add **event triggers as configuration data** next to `AgentSchedule`: a short, fixed list of supported events per agent type. For example: *call due date passed*, *remittance marked paid*, *KYC expired*, *document uploaded with label X*.
  - Fire them from places that already exist: model callbacks and the nightly jobs that already notice these states. Queue the same `SupportAgentJob` that manual runs use.
  - Record `trigger_type = event` and the event name in `AgentExecutionLog`, so the run history says *why* it ran.
  - Replace the side-letter special case with the general mechanism.
  - Guardrails: one run per record per event (no loops); runs go in Sidekiq jobs, never in the web request.
- **Worked example — "Call #4 for Demo Fund was due 3 days ago":**

  | Step | Today | After G1 |
  |---|---|---|
  | Due date passes | Nothing happens | Nightly job sees `due_date < today` and fires the "call due date passed" event |
  | Chaser runs | Next scheduled time (maybe weekly), or when someone remembers | Within the night's run, for Call #4 only |
  | Run history | "scheduled" | "event: call due date passed — Call #4" |

  **Still works when the event doesn't apply:** if Call #4 is fully paid before its due date, the event fires but the agent finds zero outstanding remittances and records an empty result. No email goes out.

### G2 — Nothing outgoing waits for approval

- **OpenBot:** sending, sharing, posting and deleting always stop on an approval card (*Allow once / Allow for this conversation / Always / Deny*), and every answer is audited.
- **CapHive today:**
  - Agents and scheduler services send email directly from the run.
  - The only "approval" in the support-agents pack is `CallNoticeAgent` *checking* that call documents are approved. That checks the input; it doesn't gate the output.
- **Gap:** a coworker that writes to investors can't be put in "draft, a person sends" mode. A wrong figure goes straight out.
- **Bridge (approach):**
  - Add an **outbox** for agent-produced messages. A run creates *pending* messages (recipient, subject, body, the figures quoted, links to the source records) instead of delivering them.
  - Show them in a review screen, using the existing confirm-popup style: the action-summary cards from Request Updates, as Bootstrap modals.
  - Actions per message: Send, Edit then send, Discard, or **Send all** for a batch.
  - **Maker–checker:** the AI is the maker and a named role (for example IR head) is the checker. Who may approve is a Pundit rule, like every other permission.
  - **Per agent setting:** `auto-send` (today's behaviour) or `review first`. Investor-facing agents default to *review first*.
  - Notify the checker that drafts are waiting, using the existing notification stack (Noticed).
- **Worked example — 7 overdue LPs on Call #4:**

  | Step | Today | After G2 |
  |---|---|---|
  | Run finishes | 7 emails delivered at once | 7 *pending* messages; IR head notified "7 reminders to review" |
  | One LP paid yesterday but ops hasn't recorded it yet | That LP gets a wrong reminder | IR head spots it, clicks **Discard** on that one |
  | Others | — | **Send all** (6) → delivered; approver and time recorded |

  **Still works for internal digests:** the "e-sign stuck documents" digest to staff stays on `auto-send`, so its behaviour doesn't change.

### G3 — Users can't write their own coworkers (half built)

- **OpenBot:** anyone writes a new Bot in plain English (name, role, apps) and gives it a schedule.
- **CapHive today:**
  - `SupportAgent::AGENT_TYPES` is a fixed list; users configure instances but can't define new behaviour.
  - **`AssistantTask` is most of the way there:** a user saves `instructions` for an assistant type (Fund, Specific Fund, Commitment, Portfolio, Portfolio Company) and a period.
  - `AssistantReportJob` reads those instructions and calls `run_report`, **but no code enqueues `AssistantReportJob`.** Saved tasks never run on their own.
- **Gap:** "every Monday, tell me which portfolio companies haven't sent Q3 KPIs" needs a developer, even though the assistant tools to answer it already exist.
- **Bridge (approach):**
  - **Wire `AssistantTask` to the scheduler:** let an assistant task carry an `AgentSchedule` (and, after G1, an event trigger) and run through `AssistantReportJob`.
  - Deliver the result like other agent output: a `SupportAgentReport`-style page plus a notification. If it emails anyone outside the firm, it goes through G2's outbox.
  - Keep the **tool set fixed per assistant type.** Assistant tools already share the MCP ontology (`McpOntology.tool(...)` in `fund_assistant_tools.rb`), so a user-written task can only ask questions those tools can answer, and Pundit limits what it sees.
  - Show the run history (G6) so a user can see exactly what their instructions produced.
- **Worked example — a Monday KPI check:**

  | Step | Today | After G3 |
  |---|---|---|
  | User writes "List portfolio companies with no Q3 KPI submission" as a Portfolio assistant task | Saved, never runs | Saved with schedule "weekly, Monday 09:00" |
  | Monday 09:00 | — | `AssistantReportJob` runs the instructions with the Portfolio assistant's tools |
  | Output | — | Report page + notification: "3 companies missing Q3 KPIs" with links |

  **Still works when the question can't be answered:** if the instructions ask for something outside the assistant's tools (for example a bank balance), the run says it has no source for that figure. It must not guess, the same rule the assistants follow today.

### G4 — No house rules for coworkers

- **OpenBot:** memory holds facts shared by all Bots ("Meera is head of IR; numbers in lakhs; formal tone").
- **CapHive today:** each agent's prompt is fixed in code. There's no per-entity place for "sign reminders as Meera, cc ops@, formal tone, amounts in ₹ lakh".
- **Bridge (approach):**
  - Add **entity-level house rules as configuration**: a short structured form (signatory, reply-to, cc, tone, number format) plus one free-text box. Admins edit it; it's versioned.
  - Include it in the prompt of every agent and assistant run for that entity.
  - Deliberately **no learned memory** (nothing the AI writes to itself). Admins must be able to read and audit everything that shapes output.
- **Worked example:** the chaser's drafts come out signed "Meera Rao, Investor Relations", cc `ops@…`, with amounts in ₹ lakh. Nobody has to say it in each run.

### G5 — Chat channels: web and WhatsApp only

- **OpenBot:** the same coworker in web, mobile, Slack and Teams.
- **CapHive today:** `AgentChatSession::CHANNELS = %w[web whatsapp]`. Slack appears only in ops jobs (for example DB backup freshness alerts), not as an agent channel.
- **Bridge (approach):** wait for customers to ask. When they do, add Teams/Slack as a **notification-and-approval** channel first: "7 reminders waiting" with Approve/Review buttons that deep-link into G2's review screen. Full chat there comes later. Reuse the WhatsApp dispatcher's pattern (channel-specific formatter + session state).
- **Priority:** low.

### G6 — Scheduled runs don't record what they read

- **OpenBot:** Activity records each read, change, send and refusal.
- **CapHive today:** `AgentExecutionLog` keeps status, attempts, error and `result_summary`. Chat messages keep `tool_calls_summary`. Scheduled runs don't list *which records or tools* they used.
- **Bridge (approach):**
  - Give each run a **read audit**: tools called, filters used, record counts, plus links to the key records quoted in the output.
  - Show it on the run's detail page, next to the G2 approval trail (who approved what, when).
  - Store summaries, not full rows (large-table hygiene in CLAUDE.md, especially `account_entries`).
- **Worked example:** run #812 shows "`list_capital_calls` (due < today) → 1 call; `list_capital_remittances` (Call #4, outstanding > 0) → 7 rows; 7 drafts created; 6 sent by IR head 10:14, 1 discarded."

### G7 — Work in systems other than CapHive

- **OpenBot:** Bots use Gmail, Drive, Slack and a browser for bank portals, all in one place.
- **CapHive's position:** that's the **fund's** choice of AI workspace, not a CapHive feature.
- **Bridge (already in place):** the MCP server (`app/packs/ai/mcp_server/`). A fund using Claude.ai, ChatGPT or OpenBot connects to CapHive over OAuth, as the signed-in user, with Pundit applied.
- **Open item:** the MCP tools are **read-only** (scope `read`). Write tools (for example "create a draft capital call") would be a separate design with maker–checker built in. Not proposed here.

---

## 4. The running example, end to end: "Capital Call Chaser"

Today, then with G1 + G2 + G4 + G6 in place.

```mermaid
sequenceDiagram
    autonumber
    participant N as Nightly job
    participant A as Chaser agent (SupportAgent)
    participant D as CapHive data (Pundit-scoped)
    participant O as Outbox (G2)
    participant IR as IR head (checker)
    participant LP as Investors

    N->>A: Event "call due date passed — Call #4" (G1)
    A->>D: Overdue calls, outstanding remittances
    D-->>A: Call #4, 7 LPs with amounts
    A->>A: Apply house rules: signatory, tone, ₹ lakh (G4)
    A->>O: 7 pending reminders + figures + source links
    O-->>IR: Notification "7 reminders to review"
    IR->>O: Discard 1 (paid yesterday), Send all 6
    O->>LP: 6 emails delivered
    A->>A: Run audit: tools, counts, approvals (G6)
```

| # | Today | After the bridges |
|---|---|---|
| Start | Weekly schedule, or someone clicks Run Now | Due date passing fires the run (G1) |
| Data | Same Pundit-scoped reads | Same |
| Wording | Fixed template in code | House rules applied (G4) |
| Sending | Delivered directly | Drafts wait for the IR head (G2) |
| Mistake (LP paid yesterday) | Wrong reminder goes out | Caught and discarded at review |
| Record | Status + summary | Tools, counts, approver, time (G6) |

---

## 5. Suggested order

```mermaid
flowchart TD
    G2["G2 Approval outbox<br/>(safety for investor-facing output)"] --> G1["G1 Event triggers<br/>(timely runs)"]
    G3["G3 Wire AssistantTask to the scheduler<br/>(half built, cheapest win)"] --> G6["G6 Run read audit"]
    G1 --> G6
    G2 --> G4["G4 House rules"]
    G6 --> G5["G5 Teams/Slack approval pings<br/>(only on customer demand)"]
    G7["G7 MCP write tools<br/>(separate decision)"]:::later

    classDef later fill:#eee,stroke:#999,color:#555;
```

| Priority | Gap | Why this order | Rough size |
|---|---|---|---|
| P1 | **G2 Approval outbox** | Every investor-facing coworker needs it before it can be trusted; it also makes G1 and G3 safe to switch on | Medium |
| P1 | **G3 Wire `AssistantTask`** | The model and job already exist; only scheduling and delivery are missing | Small |
| P1 | **G1 Event triggers** | Turns calendar agents into coworkers that react on time | Medium |
| P2 | **G6 Run read audit** | Needed once users write their own tasks (G3) and approve drafts (G2) | Small–medium |
| P2 | **G4 House rules** | Better drafts, fewer edits at review | Small |
| P3 | **G5 Teams/Slack** | Only when a customer asks | Medium |
| — | **G7 MCP write tools** | Separate product decision | — |

Every row still goes through the normal OpenSpec flow: approved design, screen mocks for any UI, Cucumber scenarios per worked example.

---

## 6. Not doing

| Problem | Decision | Why | Not chosen |
|---|---|---|---|
| Funds want AI coworkers | Build on `SupportAgent` / assistants | Data, Pundit, scheduler, mailers and audit are already here; no second system to secure | **Adopting OpenBot**: extra infrastructure, a separate licence (CopilotKit Intelligence), a second copy of fund data, and the workarounds in §7 |
| Bots that operate websites | Not building | Bank-portal or browser automation is fragile and a security risk | OpenBot "Computer", Playwright agents |
| User-recorded "skills" | Not building | Agent types and assistant tools already define *how*; G3 covers *what to ask* | OpenBot skills / Teach-a-Bot |
| Learned AI memory | Not building | Admins must be able to read and edit everything that shapes output | OpenBot automatic learning; replaced by G4 house rules |
| Cross-vendor workspace | Leave it to the fund's own AI tool via MCP | Not CapHive's product | Embedding OpenBot in CapHive |

---

## 7. What the OpenBot experiment showed

Run on 2026-12-01 on a Linux dev box: OpenBot server image `main`, local CopilotKit Intelligence, Gemini, CapHive dev MCP on `127.0.0.1`. It connected and found all 24 CapHive MCP tools, but only after these workarounds:

| # | Obstacle | Workaround used |
|---|---|---|
| 1 | Local Intelligence listens on `127.0.0.1`; Linux containers can't reach it | socat relays on the Docker bridge address |
| 2 | OpenBot's server rewrites `127.0.0.1` to `host.docker.internal`, and CapHive builds OAuth discovery URLs from the Host header | Turned the rewrite off in a compose override |
| 3 | OpenBot uses container port 3001, the same as CapHive dev | A relay sidecar + a second CapHive server on 3002 |
| 4 | CapHive's OAuth issuer comes from `BASE_URL` (`localhost`), and OpenBot only accepts `127.0.0.1` | `BASE_URL=http://127.0.0.1:3002` for the second server only |
| 5 | OpenBot needs a public URL for OAuth callbacks, and the browser needs a one-time install token | `OPENBOT_PUBLIC_URL=http://localhost:3010` + the install-enter link |
| 6 | A stale ghcr.io Docker login blocked image pulls | `docker logout ghcr.io` |

In production, CapHive would also need:
- an `openbot` client kind in `config/mcp_clients.yml`, with a callback host per customer (OpenBot is self-hosted, so a wildcard would reopen security finding M2);
- a rule that funds connect CapHive per person, never as an admin-granted Team Bot app, because OpenBot then runs every teammate on the owner's account.

**Cleanup state:**
- **Removed:** OpenBot's containers, volumes and images, and the local Intelligence stack.
- **Left in place:** the `~/work/openbot` clone, Bun (via mise), the `docker-compose-v2` package, and the ghcr.io logout.

---

## FAQ

**Q: Why not just use OpenBot for the coworker UI and keep CapHive as the data source?**
It adds a second system that holds copies of fund data (conversations, memory) under a separate licence. CapHive would also have to support another OAuth client per customer. Everything that system would show (role, schedule, chat, audit) already exists in `support_agents/` and `assistants/`.

**Q: What happens to a fund that already uses Claude.ai or ChatGPT?**
Nothing changes. They connect to CapHive's MCP server as today: read-only, as the signed-in user, limited by the entity's MCP settings and Pundit.

**Q: Is G3 safe, given users write the instructions?**
Yes, because the instructions only choose *questions*. The tools are fixed per assistant type and Pundit-scoped. Output that leaves the firm goes through G2's outbox, and every run is recorded (G6).

**Q: Why does G2 come before G1?**
Event triggers make agents run more often and without anyone watching. Investor-facing output should wait for review before that happens.

**Q: Does G4 mean the AI learns from conversations?**
No. House rules are written and edited by admins. Nothing is learned automatically.
