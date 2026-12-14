# WhatsApp AI Agent Integration — Technical Design

## 1. Overview

Route inbound WhatsApp messages (via the WATI webhook) through a dispatcher that identifies the user, resolves the correct AI agent (LP Assistant or Customer Support Agent), invokes `GenericChatAgent`, formats the response for WhatsApp, and sends it back via the WATI API.

**Goal**: One dispatcher service, minimal modifications to existing code, identical agent behaviour across web and WhatsApp channels.

---

## 2. Architecture

### 2.1 Webhook Ingestion

```
WATI Webhook POST /users/whatsapp_webhook
  → UsersController#whatsapp_webhook
  → WhatsappAgentJob.perform_later(params.to_json)   ← returns 200 immediately
  → WhatsappAgentJob#perform(params_json)
      ├── Parse JSON
      ├── Filter: eventType == "message" AND owner == false (inbound only)
      ├── Look up every login on waId (WhatsappLogins, index users(call_code, phone))
      ├── "STOP" alone → fixed reply pointing to the profile switch (nothing stored)
      ├── no login with users.whatsapp_enabled on → "WhatsApp is turned off in your CapHive profile…"
      ├── Check enable_whatsapp permission on the logins' fund managers / own entities
      └── WhatsappInbox.deliver(wa_id:, message_text:, conversation_id:)
```

**Webhook events handled**: only `eventType: "message"` with `owner: false` (inbound user messages).

**Webhook events ignored**: `sessionMessageSent`, `templateMessageSent`, `templateMessageFailed`, and any event with `owner: true`.

**Key webhook fields used**:

| Field            | Usage                                                  |
|------------------|--------------------------------------------------------|
| `eventType`      | Must be `"message"` to proceed                         |
| `owner`          | Must be `false` (inbound from user)                    |
| `waId`           | Sender's phone number — used to look up every login (User) on it |
| `text`           | Message content passed to the dispatcher               |
| `conversationId` | WATI conversation ID — passed through for reply targeting |

### 2.2 Dispatcher Flow

```
WhatsappAgentJob.perform(params_json)
  ├── ignore non-inbound events; drop a message id already seen (W17)
  ├── unknown waId → one "not linked" reply a day from the default account (W18)
  ├── "STOP" / every login switched off → fixed reply from the default account
  └── WhatsappInbox.deliver(wa_id:, message_text:, conversation_id:)
        ├── RPUSH the message on the number's Redis queue
        └── drain: SET lock NX → LPOP each message → WhatsappChatDispatcher.call → release (W13, E13)

WhatsappChatDispatcher.call(wa_id:, message_text:, conversation_id:)
  ├── logins = the number's logins with WhatsApp on; choices = WhatsappAssistants.choices_for(logins)
  ├── empty text (voice note, image) → "Please type your question" (W11)
  ├── find_or_create_wa_session
  │     ├── Find active session of any of the logins (updated within 30 min) → its analyst acts
  │     └── Create new skeleton session with the first choice as placeholder
  ├── active session whose choice is gone (access revoked) → start over (X5)
  ├── Route by wa_state:
  │     nil                      → handle_new_session
  │     awaiting_agent_selection → handle_agent_selection
  │     active                   → handle_active_session
  │     awaiting_fund_selection  → (left by older releases) reset → handle_new_session (W14)
  └── rescue StandardError → log + "Sorry, something went wrong…" (W15)
```

### 2.3 State Machine

```mermaid
stateDiagram-v2
    [*] --> new: first message
    new --> active: one assistant (question answered, or welcome for a greeting)
    new --> awaiting_agent_selection: several assistants (question held)
    awaiting_agent_selection --> awaiting_agent_selection: not a choice (newest question held)
    awaiting_agent_selection --> active: tap / number / name (held question answered)
    active --> active: question → answer (same session)
    active --> new: "menu" / "main menu" / "back"
    active --> active: an earlier menu's button (switches choice, E17)
    active --> active: an earlier suggestion's cut title (full text from the last 10 answers or the welcome, E20)
    active --> [*]: goodbye as the whole message / 30 min idle
```

**One session per conversation (W3).** When an assistant is chosen the session's `chattable` is set to
what the assistant answers about — the user for the LP Assistant (as the web chat panel does), the agent
for the Support Assistant — and every question passes `session_id:` to `GenericChatAgent`.
`GenericChatAgent.session_for` uses a named session only when its chattable, agent, analyst and channel
match, so this keeps the assistant's messages in the dispatcher's session. Before, the operation created
its own session (chattable: the picked fund), and the next message found that session — with no
`wa_state` — and went back to the menu.

### 2.4 Who is writing, and one session per choice (Phase 2)

Chatting on WhatsApp is the user reaching their own data, like signing in on the web — so the only switch
read is the user's own `users.whatsapp_enabled`; `investor_accesses.whatsapp_enabled` governs notices only.
One person can have several logins on one phone: they are pooled.

```mermaid
flowchart LR
    N["Number +91 98765 43210"] --> L1["login 1<br/>WhatsApp on"]
    N --> L2["login 2<br/>WhatsApp on"]
    N --> L3["login 3<br/>WhatsApp off: left out"]
    L1 --> C1["Alpha Capital<br/>(as login 1)"]
    L2 --> C2["Beta Partners<br/>(as login 2)"]
    C1 --> M["one menu"]
    C2 --> M
```

- A choice is an assistant and the login it answers as; an assistant two logins reach becomes two choices,
  "Alpha Capital · Kumar Family Office" / "Alpha Capital · Priya Sharma" (buttons show the investor name).
- A session is one assistant and one login. Picking a different one after questions were answered moves the
  conversation to a new session, so each fund manager's conversations hold only what was asked of them.

```mermaid
sequenceDiagram
    actor P as Priya
    participant D as Dispatcher
    participant S1 as Session: Alpha, login 1
    participant S2 as Session: Beta, login 2
    P->>D: "What is my commitment?", taps Alpha
    D->>S1: question and answer
    P->>D: "menu", taps Beta
    D->>S2: new session takes the menu state
    P->>D: question
    D->>S2: answer
```

- Limits (`SupportAssistantLimits`): 2,000 characters a question and 50 questions a day per login and
  assistant, for both assistants. Menu taps, STOP and goodbyes never reach the check.

### 2.5 Key Design Principle

The dispatcher handles **channel-specific concerns** (menus, held questions, feedback, response formatting). The agent layer (`GenericChatAgent`, providers, tools) remains **channel-agnostic**.

---

## 3. Components

### 3.1 WhatsappAgentJob

**File**: `app/packs/ai/support_agents/jobs/whatsapp_agent_job.rb`

- Receives the full webhook params JSON from the controller
- Parses and validates: filters to `eventType == "message"` and `owner == false`
- Looks up every login on `waId` (`WhatsappLogins.on_number`): last 10 digits as `phone`, remainder as `call_code`
- Answers "STOP" (whole message) and an all-switched-off number itself, from the default WhatsApp account
- Checks `enable_whatsapp` permission via the logins' entity chains
- Delivers to `WhatsappInbox` by number; `retry: 0`

### 3.2 WhatsappChatDispatcher

**File**: `app/packs/ai/support_agents/services/whatsapp_chat_dispatcher.rb`

**Constructor params**:

| Param             | Type    | Description                                      |
|-------------------|---------|--------------------------------------------------|
| `wa_id`           | String  | Sender's number (country code + phone)           |
| `message_text`    | String  | Stripped inbound message text                    |
| `conversation_id` | String  | WATI conversation ID from webhook (optional)     |

**Agent eligibility** (`WhatsappAssistants.choices_for`, per login with WhatsApp on; the assistant enabled,
chat on, its fund manager's `enable_whatsapp` on):

| Agent type           | Accessible by                                                          |
|----------------------|------------------------------------------------------------------------|
| `LpAssistantAgent`   | Logins with an approved `InvestorAccess` record for the agent's entity |
| `CustomerSupportAgent` | Logins passing `SupportAgentPolicy#support_assistant?`; offered once |

**Session**: stored in `AgentChatSession` with `channel: "whatsapp"`, `status: "active"`, and state tracked in `wa_state` / `wa_metadata`.

**Session timeout**: 30 minutes of inactivity. Next message creates a new session.

**Keywords**:

| Keyword         | Regex                          | Effect                          |
|-----------------|--------------------------------|---------------------------------|
| `menu`          | `/\A\s*(menu)\s*\z/i`         | Resets session, shows menu again |
| `STOP`          | `/\A\s*stop[\s.!]*\z/i` (job)  | "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile." |
| `thanks/bye/done` | `/\b(thanks\|bye\|done)\b/i` | Ends conversation, triggers feedback prompt (CS Agent only) |

**send_message**: passes `conversation_id` and `whatsapp_number` to `WhatsappGeneralNotification.send_session_message`. Entity settings (endpoint, token) resolved from the agent's entity, falling back to the user's entity.

### 3.3 WhatsappGeneralNotification

**File**: `app/packs/core/users/jobs/whatsapp_general_notification.rb`

Two endpoint constants:

| Constant               | Credential key           | Used for             |
|------------------------|--------------------------|----------------------|
| `WHATSAPP_V1_ENDPOINT` | `WHATSAPP_API_ENDPOINT`  | v1 API methods       |
| `WHATSAPP_V3_ENDPOINT` | `WATI_V3_ENDPOINT`       | v3 ext API methods   |

**Note**: v1 endpoint includes the account ID path (e.g. `https://live-mt-server.wati.io/104710`). v3 endpoint is the bare host (e.g. `https://live-mt-server.wati.io`) — the v3 ext API does not include the account ID in the URL path.

**Methods**:

| Method                     | API endpoint                                         | Auth         | Notes                                              |
|----------------------------|------------------------------------------------------|--------------|----------------------------------------------------|
| `send_message`             | `POST /api/v1/sendTemplateMessage`                   | Raw token    | Legacy v1 template; used from `perform`            |
| `send_template_message`    | `POST /api/ext/v3/messageTemplates/send`             | Bearer token | v3; `custom_params: [{name:, value:}]` per recipient |
| `send_session_message`     | `POST /api/v1/sendSessionMessage/{phone}?messageText=` | Raw token  | v1; used by dispatcher; URL-encoded message        |
| `send_session_message_new` | `POST /api/ext/v3/conversations/messages/text`       | Bearer token | v3; `target` = `conversation_id`                   |
| `send_session_document`    | `POST /api/v1/sendSessionFile/{phone}?caption=`      | Raw token    | v1; base64-encoded file; URL-encoded caption       |
| `send_session_document_new`| `POST /api/ext/v3/conversations/messages/file`       | Bearer token | v3; binary multipart; `target` = `conversation_id` |
| `send_file_via_url`        | `POST /api/ext/v3/conversations/messages/fileViaUrl` | Bearer token | v3; JSON body `{target, file_url, caption?}`       |

**Auth token format**: The stored token (`WHATSAPP_ACCESS_TOKEN`) is a JWT that already includes the `Bearer ` prefix. v1 methods use it as-is; v3 methods also use it as-is (no additional `"Bearer "` prepended).

**`send_template_message` body shape**:

```json
{
  "template_name": "code_verification",
  "broadcast_name": "General Notification Broadcast",
  "recipients": [
    {
      "phone_number": "917721046692",
      "custom_params": [
        { "name": "1", "value": "112233" }
      ]
    }
  ]
}
```

`name` in `custom_params` must match the variable name defined in the WATI template (e.g. `"1"` for `{{1}}`).

### 3.3a Documents in answers (E21, E22, X6)

The LP Assistant links a document as `[name](url)`, where `DocumentUrlTool` made `url`: a presigned S3 URL of
~800 characters, valid for 15 minutes. WhatsApp shows link text and URL both, so on WhatsApp the dispatcher sends
the file instead, before the answer.

```mermaid
flowchart LR
    A["answer text<br/>[SOA 2025](https://s3…/Documents/11440/…)"] --> F["WhatsappDocumentLinks.find<br/>path ends in the document's own file key"]
    F --> C{"DocumentUrlTool#accessible_document<br/>(same check as the link)"}
    C -->|refused, X6| N["*SOA 2025*<br/>no file, no link"]
    C -->|allowed| S["WhatsappGeneralNotification.send_session_file<br/>POST /api/v1/sendSessionFile (multipart)"]
    S -->|accepted, E21| OK["📎 *SOA 2025* (attached above)"]
    S -->|refused or > 15 MB, E22| L["📎 *SOA 2025*: https://host/documents/11440"]
    S --> R[("whatsapp_out row '📎 SOA 2025'<br/>kind=document, document_id, attached")]
```

- **Which links:** a link is a document only when its URL path ends `Documents/<id>/<file>` (FileUploader's
  location) **and** equals document `<id>`'s own file key. The id comes from answer text, so the dispatcher asks
  `DocumentUrlTool#accessible_document` (owner scope + `DocumentPolicy#show?`, as the URL was made) before
  attaching.
- **Transcript:** the `📎` row is a file card (`_document_card`: `document_file_icon`/`document_file_summary`,
  documents loaded in one query scoped to the fund manager's entity) linking to `/documents/<id>`; inside saved
  answers a document link is rewritten to `/documents/<id>` (`whatsapp_transcript_text`), because the S3 URL is
  dead after 15 minutes. Answers sit in primary-outlined bubbles with their Options as chips; the investor's
  questions get a success outline (scoped to `.whatsapp-conversation-page`).

### 3.4 WhatsApp Conversations screen (read-only)

**Files**: `app/packs/ai/support_agents/controllers/whatsapp_conversations_controller.rb`,
`views/whatsapp_conversations/{index,show}.html.erb`, `helpers/whatsapp_conversations_helper.rb`.

A lazy **WhatsApp Conversations** tab on an LP Assistant's page lists that assistant's WhatsApp sessions. Clicking
an investor's name opens the transcript. Both actions check `SupportAgentPolicy#whatsapp_conversations?`
(`update?`, so a company admin of the agent's entity, and `agent_type == "LpAssistantAgent"`). The tab is hidden by
the same rule.

```mermaid
flowchart LR
    T["support_agents/show<br/>WhatsApp Conversations tab"] -->|"lazy turbo frame"| I["#index<br/>period + search + page"]
    I -->|"click investor"| S["#show<br/>transcript"]
    I --> P{"policy_scope(SupportAgent)<br/>+ whatsapp_conversations?"}
    S --> P
    P -->|"no"| D["Access Denied<br/>(redirect / frame alert)"]
    P -->|"yes"| Q["AgentChatSession<br/>support_agent_id = agent, channel = whatsapp"]
```

| Part | What it does |
|---|---|
| Period | `updated_at` within 7 / 30 (default) / 90 days, or all |
| Search | user first or last name, or the investor name of that user's access at this fund manager (`sanitize_sql_like`, bound) |
| Cards | Conversations, Messages, Investors, totalled across every page |
| Row figures | message counts and last message in two grouped queries per page (`GROUP BY` count, `MAX(id)`), never per row |
| Transcript | every row in id order; content escaped; the phone number masked to `+<code> ••••••<last 4>`; a row with `metadata.kind == "agent_menu"` shows only "Fund-manager menu · <name> chose <this fund manager>" |

A session is one assistant and one login, so another fund manager's conversation is never in this assistant's
list, and its id under this assistant's URL is not found (X1, X4).

---

## 4. Data Model

No new tables. One index is added, `index_users_on_call_code_and_phone`, which finds every login on a WhatsApp
number. Existing tables used with `channel: "whatsapp"`:

| Table                | Relevant fields                                                         |
|----------------------|-------------------------------------------------------------------------|
| `agent_chat_sessions`| `channel`, `wa_state`, `wa_metadata` (JSON), `analyst_id`, `status`    |
| `agent_chat_messages`| `channel`, `role` (see below), `metadata` (`kind`, `choices` on bot menus) |
| `agent_message_feedbacks` | `channel`, `rating`, `notes`                                       |

**`agent_chat_messages.role` values** (`AgentChatMessage::ROLES`):

| Role | Saved for | Sent to the model as history? |
|---|---|---|
| `user` | a question the assistant answered | yes |
| `assistant` | the assistant's answer | yes |
| `whatsapp_in` | an inbound message that was not a question: a menu tap, "menu", a goodbye, a refused question | no |
| `whatsapp_out` | a bot message: welcome, menus (`kind: "agent_menu"`), refusals, errors | no |

`AgentChatMessage.model_history` (user + assistant) is the only history `GenericChatAgent` loads. A question asked
before the menu is saved once as `whatsapp_in` and relabelled `user` when it is answered. STOP and the "WhatsApp is
turned off" reply are not saved.

**`wa_state` values**:

| Value                      | Meaning                                  |
|----------------------------|------------------------------------------|
| `nil`                      | Brand new session, no interaction yet    |
| `"awaiting_agent_selection"` | Menu sent, waiting for user's number   |
| `"awaiting_fund_selection"` | No longer entered (fund picker removed); started over if found |
| `"active"`                 | Assistant chosen, open conversation      |

**`wa_metadata` keys**:

| Key                    | Type    | Meaning                                             |
|------------------------|---------|-----------------------------------------------------|
| `agent_options`        | Array   | The menu's choice set (`WhatsappOptions#to_metadata`), one per assistant and login; each value holds `support_agent_id` and `user_id` |
| `held_question`        | String  | The question sent before the assistant was chosen; answered after (W2, W7) |
| `held_question_id`     | Integer | The `whatsapp_in` row saved for the held question; relabelled `user` when answered |
| `menu_message_ids`     | Array   | The rows of the open menu round; moved to the new session when a choice splits one off |
| `pending_options`      | Array   | Choices offered by the last answer, or the welcome's starter questions (W4) |
| `awaiting_feedback`    | Boolean | Feedback prompt was sent                            |
| `awaiting_feedback_notes` | Boolean | Waiting for negative feedback detail             |

---

## 5. Configuration

### 5.1 Credentials / Environment

| Key                    | Where set       | Used for                                      |
|------------------------|-----------------|-----------------------------------------------|
| `WHATSAPP_API_ENDPOINT`| Rails credentials| v1 endpoint (includes account ID path)        |
| `WATI_V3_ENDPOINT`     | Rails credentials| v3 ext API base URL (bare host, no path)      |
| `WHATSAPP_ACCESS_TOKEN`| Rails credentials| Auth token (JWT with `Bearer ` prefix already)|
| `CAPHIVE_NOTIFICATION` | ENV             | v1 template name for general notifications    |

Per-entity overrides: `EntitySetting#whatsapp_endpoint`, `EntitySetting#whatsapp_token` — when set, these take precedence over global credentials.

### 5.2 Entity Permissions

The `enable_whatsapp` permission must be set on the entity (or its investor entities) for the job to proceed.

---

## 6. Error Handling

| Scenario                                 | Behaviour                                                        |
|------------------------------------------|------------------------------------------------------------------|
| Unknown `waId`                           | Job logs the last 4 digits; one "not linked" reply a day (W18)    |
| Same message id delivered again          | Dropped (Redis key, 1 day) (W17)                                  |
| Voice note / image (no text)             | "I can only read text messages for now…" (W11)                    |
| `enable_whatsapp` not set                | Job returns silently                                             |
| "STOP" (whole message)                   | Fixed reply pointing to the profile switch; nothing stored        |
| Every login on the number switched off   | "WhatsApp is turned off in your CapHive profile…"                 |
| Access revoked mid-conversation          | Session starts over; with nothing left, "no assistant available" (X5) |
| Question over 2,000 characters / 51st today | `SupportAssistantLimits` refusal; the assistant is not asked     |
| No login switched on by the time it is answered | Dispatcher logs a warning, sends nothing                   |
| No eligible agents for user              | Sends "no AI assistants available" message, returns nil session  |
| `@entity_setting` nil                    | Logs error in `send_message`, returns without sending            |
| Non-JSON WATI response                   | `parse_response` logs HTTP code + body, returns error hash       |
| `StandardError` in `call`                | Rescue logs `user_id`, class, message, first 5 backtrace lines, and tells the user to try again (W15) |

---

## 7. Testing

```bash
TEST_ENV_NUMBER=$RANDOM pcuc -n 4 features/ai/whatsapp_assistant_flow.feature \
  features/ai/whatsapp_interactive_options.feature features/ai/whatsapp_response_formatting.feature \
  features/ai/whatsapp_assistant_trust.feature
```

**Chat in a terminal** (development; real LLM, WATI sends printed instead of sent; goes through
`WhatsappAgentJob` from USER_ID's number, so every login on it takes part):

```bash
bin/rails whatsapp:chat USER_ID=49                     # interactive
bin/rails whatsapp:chat USER_ID=49 MESSAGE="What is my commitment?" RESET=1
```

**Manual webhook test** (Rails console):

```ruby
# Simulate inbound message
WhatsappAgentJob.new.perform({
  "eventType" => "message",
  "owner" => false,
  "waId" => "917721046692",
  "text" => "hello",
  "conversationId" => "642aa45abf5ae9401489c69c"
}.to_json)
```

**Test template message**:

```ruby
WhatsappGeneralNotification.send_template_message(
  { recipients: [{ phone_number: "917721046692", custom_params: [{ name: "1", value: "112233" }] }] },
  template_name: "code_verification"
)
```

---

## 8. Deployment Checklist

- [ ] Add `WATI_V3_ENDPOINT` to Rails credentials (bare host, no path)
- [ ] Run test suite and Cucumber features
- [ ] Manual end-to-end test with staging WATI webhook
- [ ] Monitor Sidekiq logs for `WhatsappAgentJob` errors post-deploy
- [ ] Verify `EntitySetting#fetch_whatsapp_endpoint` / `fetch_whatsapp_token` per entity
- [ ] Deprecate legacy `WhatsappChatJob` after 1-2 weeks stable
