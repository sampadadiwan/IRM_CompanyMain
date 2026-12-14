# WhatsApp Interactive Options — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/whatsapp-agent-chat/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- Title limit is chosen by set size (≤3 → 20 for buttons, else 24 for list rows) **once**, so the
  stored title is exactly what WhatsApp showed — see [Method Contracts](#method-contracts).
- Assistant choices go **inside one message**: the formatted answer is the buttons/list body when it
  fits in 1,024 chars; otherwise the answer is sent alone and the options follow with body
  "Choose one:" — see [External Integrations](#external-integrations).
- `from_metadata` reads both the new array shape and today's numbered-hash shape, so menus open
  during a deploy still match — see [Method Contracts](#method-contracts).
- The WATI senders return `true`/`false` and never raise; the dispatcher falls back to numbered
  text on `false` — see [Error Mapping](#error-mapping-and-logging).
- Reply text precedence in the job: tapped reply title → `text` → nothing — see
  [Background Jobs](#background-jobs).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Reply reader | `app/packs/ai/support_agents/jobs/whatsapp_agent_job.rb` | Modified | Text from tapped reply; log raw reply |
| ② Router + ⑥ sender | `app/packs/ai/support_agents/services/whatsapp_chat_dispatcher.rb` | Modified | Menus as `WhatsappOptions`; pending options; `#offer` |
| ③ Choice set + ⑤ splitter | `app/packs/ai/support_agents/services/whatsapp_options.rb` | New | Titles, matching, metadata, `split_answer`, `INSTRUCTIONS` |
| ④ Assistant | `app/packs/ai/support_agents/services/generic_chat_agent.rb` | Modified | Append `WhatsappOptions::INSTRUCTIONS` for `channel == "whatsapp"` |
| ⑥ WATI client | `app/packs/core/users/jobs/whatsapp_general_notification.rb` | Modified | `.send_interactive_list`, `.send_interactive_buttons` |
| Tests | `features/ai/whatsapp_interactive_options.feature` | New | H1–H5, E1–E11, X1–X3 |
| Tests | `features/step_definitions/whatsapp_interactive_options_steps.rb` | New | Stubs and steps |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] `ai/support_agents` already depends on `core/users` for `WhatsappGeneralNotification` (no new Packwerk edge)

---

## Schema Detail

N/A — no tables or columns change. `agent_chat_sessions.wa_metadata` (existing JSON) holds:

| Key | Shape | Written by |
|---|---|---|
| `agent_options` | `[{"text","title","value"=>{"support_agent_id","agent_type"}}]` | `present_agent_menu` |
| `fund_options` | `[{"text","title","value"=>{"fund_id"}}]` | `present_fund_menu` |
| `pending_options` | `[{"text","title","value"=>nil}]` | `handle_message` |
| `selected_fund_id` | Integer (unchanged) | `handle_fund_selection` |

**Reviewer checks**
- [ ] No key holds more than 10 entries except numbered-text fallbacks (≤ fund count)

---

## Method Contracts

**`WhatsappOptions`** (Service, PORO)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.new(choices)` | `Array<{text: String, value: Hash/nil}>` | instance | — | — | Yes |
| `#size` | — | Integer | — | — | Yes |
| `#form` | — | `:buttons` (2–3), `:list` (4–10), `:text` | — | — | Yes |
| `#rows` | — | `[{title:, description:}]`; `description` only when shortened (≤72) | — | — | Yes |
| `#buttons` | — | `[{text: title}]` | — | — | Yes |
| `#numbered_text` | — | `"1 - text\n2 - text…"` | — | — | Yes |
| `#match(reply)` | String | choice Hash (`"text","title","value"`) or nil | — | — | Yes |
| `#to_metadata` | — | `Array<Hash>` (string keys) | — | — | Yes |
| `.from_metadata(data)` | Array (new) or Hash `{"1"=>{…}}` (old) or nil | instance or nil | — | — | Yes |
| `.split_answer(text)` | String | `[String, Array<String>]` | — | — | Yes |
| `INSTRUCTIONS` | — | String | — | — | — |

- **Titles:** limit = 20 when `size <= 3`, else 24. Shorten as `text[0, limit - 1].rstrip + "…"`.
- **De-dup:** for a repeat title, replace the end with `" 2"`, `" 3"`… keeping ≤ limit.
- **Match order:** title (case-insensitive) → number `"1".."n"` → full text (case-insensitive). Reply stripped first.
- **Old hash shape:** `text = entry["label"] || entry["fund_name"]`, `value = entry.except("label", "fund_name")`, order by numeric key.
- **`split_answer`:** finds the **last** heading line matching `/^\s*(#+\s*|\*\*)?options\**:?\s*$/i`; bullets after it (`-`, `*`, `•`, `1.`) up to end of text; any non-bullet, non-blank line after the heading → no split. 2–10 bullets → `[text_before.rstrip, bullets]`, else `[text, []]`. Bullet text has `**`/backticks stripped.

**`WhatsappGeneralNotification`** (class methods)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.send_interactive_list(params, endpoint:, token:)` | `{whatsapp_number:, body:, button_text:, rows:}` | Boolean | Never | 1 HTTP POST | No (sends) |
| `.send_interactive_buttons(params, endpoint:, token:)` | `{whatsapp_number:, body:, buttons:}` | Boolean | Never | 1 HTTP POST | No (sends) |

**`WhatsappChatDispatcher`** (private, listed for review)

| Method | Arguments | Returns | Side effects |
|---|---|---|---|
| `#offer(body, options, button_text:)` | String, `WhatsappOptions`, String ≤20 | nil | Interactive send, or `send_message("#{body}\n\n#{numbered_text}\n\nReply with the number.")` |

**Reviewer checks**
- [ ] `#match` never matches "0", "11" on a 10-set, or partial text
- [ ] `split_answer` on an answer without an Options heading returns the text unchanged
- [ ] Senders rescue `StandardError` and return false (no raise into the dispatcher)

---

## Controllers, Params and Responses

N/A — the webhook action `UsersController#whatsapp_webhook` is unchanged.

---

## Queries and Indexes

N/A — no new queries; `Fund.for_investor(@user).distinct.to_a` and `eligible_agents` are reused and memoised as today.

**Reviewer checks**
- [ ] Building rows does not touch associations of `Fund` (only `id`, `name`)

---

## Transactions, Locking and Concurrency

N/A — one `session.update!` per message, as today; two messages from one investor are processed by
separate jobs, the later one wins `wa_metadata` (unchanged behaviour).

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `WhatsappAgentJob` (existing) | `:default` | WATI webhook | `retry: 0` (unchanged) | — | none (unchanged) | HTTP timeouts below |

- New private `message_text_from(params)`:
  - `reply = params[:listReply] || params[:interactiveButtonReply] || params[:buttonReply]`.
  - String → `JSON.parse` (rescue → treat the string as the title).
  - `title = reply["title"] || reply["text"] || reply["payload"]`.
  - Log `[WhatsApp Webhook] interactive reply id=<params[:id]> reply=<reply.to_json>` (info).
  - Return `title.presence || params[:text].to_s`.

**Reviewer checks**
- [ ] A message with neither reply nor text still dispatches as today (no new early return)
- [ ] No sends are repeated, since the job never retries

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| List | `POST {endpoint}/api/v1/sendInteractiveListMessage?whatsappNumber={n}` | `Authorization: <token>` | open 5s / read 15s | none (WATI) | non-2xx or `ok: false` → `false` |
| Buttons | `POST {endpoint}/api/v1/sendInteractiveButtonsMessage?whatsappNumber={n}` | same | same | none | non-2xx → `false` |

- List body: `{body:, buttonText:, sections: [{title: "Options", rows: [{title:, description:}]}]}`.
- Buttons body: `{body:, buttons: [{text:}]}`.
- `body` ≤ 1,024 chars: the dispatcher passes the formatted answer when it fits, else sends the
  answer first and uses "Choose one:" as the body.
- Endpoint/token: the same `@entity_setting.fetch_whatsapp_endpoint` / `fetch_whatsapp_token` as `send_message`.

**Reviewer checks**
- [ ] Token never logged; only status code and response body (truncated to 300 chars) on failure
- [ ] `whatsappNumber` is `@user.phone_with_call_code` (digits only), URL-encoded

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Net/HTTP error, timeout | Sender | Sender rescue → `false` | Numbered text | warn `[WhatsappChatDispatcher] interactive send failed …` |
| Non-2xx / `ok: false` | Sender | returns `false` | Numbered text | warn with status + body |
| `JSON::ParserError` on reply | Job | treat string as title | As typed | — |
| Anything else in dispatcher | Dispatcher | existing `rescue` in `#call` | Nothing | error log (unchanged) |

**Reviewer checks**
- [ ] Fallback log line carries `user=<id>` and the form (`list`/`buttons`), not the phone

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | N/A — no action; webhook token unchanged |
| Tenant isolation | Fund ids come only from the saved set built from `Fund.for_investor(@user)` |
| Secrets | WATI token from entity setting / credentials (unchanged); never logged |
| Input / output sanitisation | Reply text compared only; model option text length-capped before sending |
| Mass assignment | N/A |

**Reviewer checks**
- [ ] A tapped title that is not in the saved set can never select a fund

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None new |
| Feature flag | None — fallback is numbered text |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert; `wa_metadata` sets in the new array shape expire with the 30-minute session |

**Reviewer checks**
- [ ] Old code reading a new-shape `fund_options` (on rollback) at worst shows "Please reply with a valid number" — acceptable for ≤30 minutes

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/ai/whatsapp_interactive_options.feature` | `allow(WhatsappGeneralNotification).to receive(:send_session_message / :send_interactive_list / :send_interactive_buttons)` recording calls; `allow(GenericChatAgent).to receive(:call)` returning `{ai_response:}` and recording `user_message`; E11 `allow(LlmService).to receive(:ruby_llm_chat)` fake recording `with_instructions` | `:entity`, `:user`, `:fund`, `:investor`, `:investor_access`, `:support_agent`, `:agent_chat_session` | `Given a WhatsApp investor with {int} funds`, `When the investor taps {string}`, `When the investor types {string}`, `Given the assistant answers:`, `Then the investor receives a list with rows:`, `Then the investor receives buttons:`, `Then the assistant receives {string}` |

- WATI refusal: a step makes the interactive stubs return `false` (X1).

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `WhatsappOptions` | Service (PORO, no persistence) | `ai/support_agents` | see Method Contracts | `WhatsappResponseFormatter` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `WhatsappAgentJob` (modified) | N/A — webhook token | `User.find_by(phone:, call_code:)` (unchanged) | N/A | Fund choices from `Fund.for_investor` | H1, E2 |
| LLM call (prompt rule only) | N/A | `GenericChatAgent` (unchanged) | N/A | Same entity's agent | E11 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13–24 | N/A — no stored paths, files, hosts, money, flags, events, PII columns, emails or front end | — | — |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | N/A | Arrays only |
| Dedup in SQL, batch bulk operations | N/A | No bulk work |
| Select only needed columns on `account_entries` | N/A | Not read |
| Screen dates via `l(...)` | N/A | No dates |
| Date inputs | N/A | No forms |
| Every query entity-scoped; Pundit | Applies | Existing `Fund.for_investor`, eligible agents |
| MCP ontology | N/A | No MCP tools |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | One new feature file |
| RuboCop clean | Applies | Changed files |
| No query inside a row loop | Applies | Rows built from loaded `Fund` objects |
| Screen standards | N/A | No screen |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
