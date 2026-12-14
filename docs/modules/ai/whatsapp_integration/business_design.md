# WhatsApp AI Agent Integration — Business Design

## 1. Purpose

Enable investors and fund managers to interact with the platform's AI assistants via WhatsApp — the same agents that power the web chat (LP Assistant and Customer Support Agent) — without requiring users to log into the platform.

This reduces L1 support load, gives investors instant self-service access to fund data and documents, and provides users with 24/7 platform support — all through a channel they already use daily.

## 2. User Personas

| Persona | Agent | Who has access |
|---------|-------|----------------|
| **Investor (LP)** | LP Assistant | Users with approved investor access to a fund |
| **Any user** | Customer Support Agent | Available to all registered users — investors, fund managers, and any other role |

> **Note**: A user with access to both agents (e.g. an LP who is also a fund manager) will see an agent selection menu. A user who only qualifies for one agent is routed directly without a menu.

## 3. How It Works — User Journey

```mermaid
flowchart TD
    A[Investor sends a WhatsApp message] --> B{Registered number?}
    B -- no --> B1["One reply a day: number not linked to an account"]
    B -- yes --> S{"Only 'STOP'?"}
    S -- yes --> S1["Reply: turn off WhatsApp in your CapHive profile"]
    S -- no --> W{"WhatsApp switched on<br/>in a login's profile?"}
    W -- no --> W1["Reply: WhatsApp is turned off in your profile"]
    W -- yes --> C{Text?}
    C -- "voice note / image" --> C1["Please type your question"]
    C -- yes --> D{"Assistants available<br/>(fund manager has WhatsApp on)"}
    D -- none --> D1["No assistant available"]
    D -- one --> F
    D -- several --> E["Menu: one button per fund manager and login<br/>(question held)"]
    E -- tap / number / name --> F[Assistant chosen]
    F -- question held or sent --> G[Answer, in the same conversation]
    F -- "only a greeting" --> H["Welcome + 3 starter questions"]
    H -- tap --> G
    G -- next question --> G
```

Worked examples W1–W18: `features/ai/whatsapp_assistant_flow.feature`; Phase 2 (H/E/X):
`features/ai/whatsapp_assistant_trust.feature` and `openspec/changes/whatsapp-assistant-trust/design.md`.

### 3.1 First Message (New Session)

1. User sends any message to the entity's WhatsApp number.
2. The system finds every login with that phone number. A number on nobody's profile gets one short reply
   a day ("This WhatsApp number isn't linked to an account yet…") instead of silence.
3. **The user's own WhatsApp switch decides.** Only logins with WhatsApp switched on in their CapHive profile
   are answered — WhatsApp is the user reaching their own data, like signing in on the web. The investor
   access's WhatsApp setting is for notices and is not read here. With every login switched off, the reply
   is "WhatsApp is turned off in your CapHive profile. Turn it on under My profile to chat with the
   assistant here."
4. **Several logins on one phone are one person** (two emails, a family office and their own name). The
   assistants offered are pooled across them: those of fund managers that have WhatsApp switched on, where a
   login has approved investor access (LP Assistant), plus the Support Assistant where its switches allow it.
   When two logins have access at the same fund manager, it appears twice, "Alpha Capital · Kumar Family
   Office" and "Alpha Capital · Priya Sharma", and the answer is for the investor picked.
5. **One assistant** — it is picked without a menu. A question is answered straight away; a greeting
   ("hi") gets the welcome: what the assistant can do, and three questions to tap
   (*My commitments*, *Payments due*, *Latest statement*). The welcome ends "*Alpha Capital* can see this
   conversation." — the fund manager's company admins can read WhatsApp conversations with their assistant.
6. **Several assistants** — one button (or list row) per fund manager, named by the fund manager, plus
   *Platform support* where offered:

   > Hi Priya 👋
   > Which fund manager is your question about?
   >
   > • *Alpha Capital*: your investments with them
   > • *Beta Partners*: your investments with them
   >
   > Type *menu* at any time to come back here.

   The question sent first is held and answered as soon as the investor taps a fund manager. Typing
   something other than a choice re-offers the menu and holds the newest question.

### 3.2 LP Assistant — No Fund Picker

There is no fund menu. Like the web chat, the LP Assistant answers about **all** of the investor's funds
with that fund manager; to ask about one fund, the investor names it ("What is my IRR in Fund 1?").

> The fund picker was removed on 2026-12-06: the assistant never used the picked fund (it is scoped to the
> fund manager), the list mixed funds of several fund managers, and picking a fund of another manager gave
> an answer about a different fund.

### 3.3 Customer Support Agent — Immediate Start

The CS Agent is entity-scoped (not fund-scoped), so the conversation starts immediately after selection. No additional step is required.

### 3.4 Ongoing Conversation

- Messages go back and forth naturally — user asks, bot responds.
- The bot uses the **same backend as web chat**: same tools, same data access, same user guides.
- **One conversation per fund manager**: the menu state and the assistant's messages live in one WhatsApp
  session, so a follow-up question continues the same conversation. Switching to another fund manager (or
  investor) with *menu* starts a new conversation, so each fund manager only ever sees what was asked of them.
- **Limits**: questions of up to 2,000 characters, and 50 questions a day per fund manager — as the Support
  Assistant on the web. Menu taps, *STOP* and goodbyes are not counted.
- **STOP**: a message that is only "STOP" is answered "To stop WhatsApp messages, turn off WhatsApp in your
  CapHive profile." Nothing changes until the user does; "stop the reminder for call 3" is a question.
- **One message at a time**: messages sent from a phone while an answer is on its way wait, then are answered
  in the order they were sent (per phone, whichever login they are for). A message WATI posts twice is answered once.
- **Long answers** over WhatsApp's 4,096-character limit arrive as several messages, split between paragraphs.
- **Documents** an answer links (a statement, a notice) arrive as a WhatsApp attachment, just before the answer,
  which names them "📎 *name* (attached above)". The investor never sees the long, 15-minute S3 link the web chat
  uses. An answer listing more than 3 documents sends none as files: each gets a short CapHive link, so a long
  history is not a flood of PDFs. If WhatsApp will not take the file (or it is over 15 MB), the answer gives a short CapHive link to the
  document's page instead, which asks the investor to log in and never expires. A document the investor may not
  open is named only.
- **Errors**: if an answer fails, the user is told to try again rather than left waiting.
- **Session timeout**: after 30 minutes of inactivity the session expires. The next message starts a fresh session.

### 3.5 Returning to the Menu

At any point the user can send **menu**, **main menu** or **back** (as the whole message, any case) to restart the
selection flow — change fund manager or assistant, or start fresh.

> Only those words on their own trigger this. Phrases like "show menu" or "switch" are questions for the assistant.

A button on an **earlier** fund-manager menu, still in the chat, also works: tapping "Beta Partners" there while
talking to Alpha Capital switches to Beta, as "menu" then the tap would. A bare number ("2") in a conversation does
not switch: it answers whatever the assistant last offered.

Suggestion buttons work the same way when tapped later. WhatsApp cuts a button to 20 characters ("Show portfolio
comp…"), so a tap on a suggestion from an earlier answer, or on a welcome starter question, reaches the assistant
as the full question shown in that message ("Show portfolio companies"), not the cut title.

### 3.6 Ending a Conversation

A message that is **only** a goodbye — "thanks", "thank you", "bye", "done" — closes the conversation.
The same words inside a question ("Is my payment done?") do not: the question is answered. For CS Agent sessions, this also triggers a feedback prompt (see below).

### 3.7 Feedback (CS Agent Only)

After the user signals the conversation is over, the bot asks:

> Was this helpful? Reply *YES* or *NO*

- **YES / Y / 👍** → recorded as positive feedback.
- **NO / N / 👎** → bot asks: "What could be improved?" → negative feedback with notes recorded.
- **Any other message** → treated as a new question (feedback skipped).

Feedback flows into the same review dashboard the support team uses for web conversations.

### 3.8 Escalation

If the CS Agent cannot resolve a query, or the user asks to speak to a human:

1. Bot sends: "I've connected you with the support team — they'll review your conversation and respond shortly."
2. Email notification goes to the support team with a conversation summary.
3. Session is marked as escalated.
4. Support team resolves via the web dashboard. Resolution goes back to the user on WhatsApp.

### 3.9 Unrecognised Users

If a message comes from a phone number not registered in the system, one short reply a day is sent from the
platform's own WhatsApp account: "This WhatsApp number isn't linked to an account yet. Please ask your fund
manager to add it to your investor profile." Nothing else is done with the message.

## 4. Key Capabilities by Agent

### 4.1 LP Assistant on WhatsApp

| Capability | Example |
|---|---|
| Fund performance metrics | "What's my current IRR?" |
| Statement of accounts | "Show my latest SOA" |
| Capital calls | "Any upcoming capital calls?" |
| Distributions | "How much have I received in distributions?" |
| Portfolio companies | "How is Company X performing?" |
| Documents | "Send me the Q4 report" → sends download link |

**Documents**: The bot sends a clickable URL rather than the file itself.

**Charts**: On web, the LP Assistant renders interactive charts. On WhatsApp, the bot provides text-formatted summaries with key numbers.

**Answer style on WhatsApp**: the direct answer first, with the key figure in bold; then short
"Label: value" lines; one bold-titled block per fund when several funds are involved (tables become
cards); "•" bullets; exact amounts with the fund's currency (₹12,34,567, $1,234,567); dates as
"Aug 19, 2026"; the fund named in every answer; in the investor's language.

**Trying it without a phone**: `bin/rails whatsapp:chat USER_ID=<id>` (development) runs the same
conversation in a terminal and prints each message as WhatsApp would show it.

### 4.2 Customer Support Agent on WhatsApp

| Capability | Example |
|---|---|
| How-to guidance | "How do I create a capital call?" |
| Feature navigation | "Where do I find investor KYC status?" |
| Data lookups | "How many investors are in Fund II?" |
| Troubleshooting | "Why can't I generate a distribution?" |
| Escalation | "I need to talk to someone" |

## 5. Entity Setup

Each entity that wants WhatsApp AI agents must have:

1. **WhatsApp number configured** — v1 endpoint + token in entity settings (or global credentials).
2. **WhatsApp feature enabled** — `enable_whatsapp` permission on the entity.
3. **Support agents configured** — LP Assistant and/or CS Agent enabled with chat enabled.
4. **WATI v3 endpoint configured** — for template messages and future v3 session APIs.

## 6. What This Does NOT Include (Future Phases)

| Feature | Phase |
|---|---|
| Inline image/chart rendering on WhatsApp | V2.3+ |
| Code-as-context for CS Agent | V3 |
| Proactive bot-initiated conversations (template messages) | V3 |
| Voice message support | V3+ |

## 7. Success Metrics

- **L1 support ticket reduction** — escalation rate (target: <20% of WhatsApp conversations escalate)
- **Response accuracy** — LLM-as-judge scores on WhatsApp CS responses (target: >7/9 average)
- **Adoption** — % of users who have used WhatsApp assistant at least once per quarter
- **Resolution time** — time from first message to issue resolved (compare web vs WhatsApp)

## 8. Risks and Mitigations

| Risk | Mitigation |
|---|---|
| 24-hour session window (WATI policy) | Bot is reactive — user always initiates, so the window is always open |
| User sends message outside business hours | Bot is available 24/7 |
| Sensitive data over WhatsApp | All data gated by existing access controls; WhatsApp is end-to-end encrypted |
| User confusion about which agent they're talking to | Clear menu labels; type *menu* to restart |

---

## 9. Implementation Status

**Status**: ✅ **IMPLEMENTED**

### What's Live

- ✅ WhatsApp message ingestion via WATI webhook (inbound `message` events only)
- ✅ User identification by phone number (`waId`)
- ✅ `conversation_id` passed from webhook through to reply delivery
- ✅ Multi-agent routing with agent selection menu
- ✅ LP Assistant across all of the investor's funds with the fund manager (fund picker removed 2026-12-06)
- ✅ Menu with one choice per fund manager; first question held and answered after the choice
- ✅ CS Agent available to all users — no access restriction
- ✅ Session persistence and state management (30-min timeout)
- ✅ *menu* keyword to restart session
- ✅ Goodbye keywords (`thanks`/`bye`/`done`, as the whole message) to close session
- ✅ Feedback collection for CS Agent (positive/negative with notes)
- ✅ Message formatting for WhatsApp (plain text)
- ✅ Template message API (v3) with `custom_params`
- ✅ File upload API (v3) with binary multipart
- ✅ File via URL API (v3)
- ✅ Graceful error handling — non-JSON WATI responses logged, not raised

### Deployment Checklist

- [ ] Add `WATI_V3_ENDPOINT` credential (bare host, no account-ID path)
- [ ] Run test suite and Cucumber features
- [ ] Manual end-to-end test on staging with WATI webhook
- [ ] Monitor Sidekiq logs post-deploy
- [ ] Deprecate legacy `WhatsappChatJob` after stable in production

### For Support Team

- Session and message data stored in `AgentChatSession` / `AgentChatMessage` tables with `channel: "whatsapp"`
- Feedback from WhatsApp flows into the same dashboard as web chats
- Escalations from WhatsApp appear in the support dashboard with full conversation context
- All access controls from the web platform apply equally to WhatsApp
