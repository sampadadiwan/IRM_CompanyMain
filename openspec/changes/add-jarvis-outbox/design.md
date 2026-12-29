# Jarvis Outbox (Phase 2a) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)
> **Builds on:** [add-jarvis-voice-spike design](../add-jarvis-voice-spike/design.md) (D1–D9, built) and [add-jarvis-console design](../add-jarvis-console/design.md) (D10–D24, being built, treated as existing: Jarvis read tools in `jarvis_tools.yml`, `JarvisNameFold`, the activity screen, house rules). Decisions here continue at **D25**; IDs at **H201 / E201 / X201**.
> **Background:** [jarvis_voice_design.md](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.5, §3, §4.2, §5 row 2a, FAQ.

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Real class, table and path names live in the diagrams and tables.

> **Zoom one picture.** Part 1 draws it in plain words, Part 2 with real names, Part 3 has one card per box, Part 4 is reference.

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
  - [① Producers](#①-producers)
  - [② Draft maker](#②-draft-maker)
  - [③ Outbox record](#③-outbox-record)
  - [④ Outbox screens](#④-outbox-screens)
  - [⑤ Proposal](#⑤-proposal)
  - [⑥ Confirmation and passkeys](#⑥-confirmation-and-passkeys)
  - [⑦ Re-check and send](#⑦-re-check-and-send)
  - [⑧ Upkeep](#⑧-upkeep)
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

- An **outbox table** that every AI producer writes investor messages into, instead of sending. Each row is one existing reminder (capital call, KYC) for one record; the AI only picks *which records* and may add a short note.
- A **bound approval**: a server-held proposal (from voice or ticked rows) that the same user confirms with a **passkey** (new, WebAuthn) or their **existing two-factor code** (`TwoFactorVerifier`). The confirmation covers a digest of the exact drafts and their fingerprints.
- **Sending reuses today's senders** — `CapitalRemittance#send_notification(reminder: true)` and `SendKycFormJob(reminder: true)` — so recipients, templates, WhatsApp and push stay exactly as the Send Reminder buttons do. Pattern followed: maker–checker (`WithApprovalMakers`), with the agent as maker.

### The idea in one picture

```mermaid
flowchart LR
    P["① Producers<br/>Jarvis asks<br/>for drafts"]
    D["② Draft maker<br/>who qualifies,<br/>fingerprint"]
    O["③ Outbox record<br/>one draft per LP,<br/>its status"]
    S["④ Outbox screens<br/>review, preview,<br/>edit, hold"]
    R["⑤ Proposal<br/>send these,<br/>hold those"]
    C["⑥ Confirmation<br/>passkey or code<br/>proves the person"]
    X["⑦ Re-check and send<br/>existing reminder<br/>emails"]
    U["⑧ Upkeep<br/>expire, withdraw<br/>hourly"]
    P -- "kind, records,<br/>note" --> D
    D -- "drafts +<br/>fingerprints" --> O
    O -- "drafts to<br/>review" --> S
    S -- "ticked rows" --> R
    P -- "voice decision" --> R
    R -- "challenge" --> C
    C -- "verified<br/>approval" --> X
    X -- "sent, skipped" --> O
    U -- "expired,<br/>withdrawn" --> O
    X -- "outcome summary" --> P
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph MAKE["Drafting — the agent is the maker"]
        K["Kind<br/>an existing reminder"] --> DR["Draft<br/>one record, one LP"]
        DR --> NT["Note<br/>optional text"]
        DR --> FP["Fingerprint<br/>what the GP sees"]
        DR --> BT["Batch<br/>one request"]
    end
    subgraph CHECK["Deciding — the person is the checker"]
        PR["Proposal<br/>send / hold / discard<br/>+ fingerprints"] --> DG["Digest"]
        DG --> CH["Challenge"]
        CH --> CF["Confirmation<br/>passkey or code"]
    end
    subgraph SEND["Sending — CapHive"]
        RC["Re-check<br/>eligible? same<br/>fingerprint?"] --> SN["Existing sender<br/>at most once"]
    end
    FP --> PR
    CF --> RC
```

- The top box is everything an agent may do: name records of a known kind and suggest a note.
- The middle box is the person's decision, frozen as a digest and signed.
- The bottom box re-reads the database and calls code that already sends these reminders today.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Producer | Code that asks for drafts (an AI agent) | Jarvis, turn 3 | `agent_outbox_messages.source` |
| Kind | A registered existing reminder with its rules | `capital_call_reminder` | `agent_outbox_messages.kind`; rules in `AgentOutboxKinds` |
| Draft | One kind for one record, not sent | Arora Holdings · Call 4 | `agent_outbox_messages` |
| Batch | Drafts from one draft request | `OB-7K2Q`, 7 drafts | `agent_outbox_messages.batch_ref` |
| Requester | The user on whose behalf the agent drafted | Meera Iyer | `requested_by_id` |
| Quoted figures | The facts the draft is about, as shown | outstanding ₹62,00,000.00, due Dec 06, 2026 | `quoted_figures` (json) |
| Recipients | Contacts the existing reminder reaches, worked out by the app | 2 user ids | `recipient_user_ids` (json) |
| Note | Optional plain text above the template, ≤ 600 | "We'd be grateful…" | `note`, `note_author` |
| Fingerprint | SHA-256 of a canonical description of the draft | `9f2c…e01a` | `content_hash` |
| Eligible | The kind's existing send conditions hold now | outstanding > 0, notice sent | Derived |
| Pending / Held | Open states; held = kept aside by a person | Bluepeak held | `status` |
| Withdrawn | Closed by CapHive: no longer eligible | paid in full | `status`, `status_reason` |
| Expired | Closed: 72 h without a decision | — | `status`, `expires_at` |
| Discarded | Closed by a person | — | `status` |
| Approved / Sending / Sent / Failed | Send states | — | `status` |
| Proposal | A decision awaiting confirmation (≤ 50 drafts, 5 min) | send 5, hold 1 | `agent_outbox_approvals` (`proposed`) |
| Digest | SHA-256 over the proposal's (action, id, fingerprint) lines | `41ab…` | `agent_outbox_approvals.digest` |
| Challenge | Random bytes derived from the digest, signed by the passkey | 32 bytes | `agent_outbox_approvals.challenge` |
| Confirmation | A verified passkey assertion or two-factor code for that challenge | Touch ID ✓ | `confirmation_method`, `webauthn_credential_id` |
| Approval | A confirmed proposal; never changed afterwards | #318 | `agent_outbox_approvals` (`confirmed`) |
| Skipped | An approved draft not sent at re-check, with reason | changed / withdrawn | `agent_outbox_approvals.result` |
| Passkey | A user's WebAuthn credential | "MacBook Touch ID" | `webauthn_credentials` |
| Outbox switch | CapHive permission for the firm | `enable_agent_outbox` | `entities.permissions` |
| Allowances | Drafts / sends per firm per day | 200 / 200 | `entity_settings` |

#### Draft and kind

- **What:** a draft names a kind and a record; the kind decides everything else (who receives, what it says, when it is allowed, who may send).
- **Why:** the AI decides *who needs chasing*; only code we already trust decides *what is sent and to whom*. No model-written email body, no model-chosen address.

| Kind | Record | Eligible when (re-used rule) | Sender (unchanged) | Who may send (policy) | Quoted figures |
|---|---|---|---|---|---|
| `capital_call_reminder` | `CapitalRemittance` | `notification_sent` and `notification_blocked_reasons` empty and `call_amount − collected_amount > 0` | `send_notification(reminder: true, outbox_message_id:)` | `CapitalRemittancePolicy#send_notification?` | call name, due date, call amount, outstanding, currency |
| `kyc_reminder` | `InvestorKyc` | investor has approved users; not `verified`, not submission completed/verified (same as `InvestorKycsBulkActionJob#send_reminder`) | `SendKycFormJob.perform_later(id, reminder: true, outbox_message_id:)` | `InvestorKycPolicy#send_kyc_reminder?` | KYC type, status, link sent date |

**What it does NOT cover:** first call notices, distribution notices, NDA reminders, free-form emails, messages to non-investors. Each later kind is one registry row plus a sender keyword.

```mermaid
sequenceDiagram
    participant J as Jarvis
    participant D as Draft maker
    participant K as Kinds registry
    participant DB as agent_outbox_messages
    J->>D: capital_call_reminder, call 4, note
    D->>K: eligible remittances of call 4
    K-->>D: 7 eligible, 2 paid (skipped)
    D->>D: permission per record, note filter
    D->>DB: 7 rows, fingerprints, batch OB-7K2Q
    D-->>J: 7 drafts, nothing is sent
```

**Rules**
- One open (pending/held) draft per (kind, record) — a unique slot, not a check-then-insert.
- A record the requester cannot send for is not drafted ("not permitted"), never drafted-and-hidden.
- ≤ 50 drafts per request; firm daily draft allowance.

#### Fingerprint

- **What:** SHA-256 hex over canonical JSON (sorted keys) of everything the GP judges by.
- **Why:** lets the server prove "what you saw is what is sent" without storing email HTML.

```
{"kind":"capital_call_reminder","record":"CapitalRemittance#5512","investor_id":801,
 "recipients":[[3301,"anil@arora.example"],[3302,"cfo@arora.example"]],
 "template":[912,"2026-12-10T11:02:44Z"],
 "figures":{"call":"Call 4","due":"2026-12-06","call_amount":"6200000.00",
            "outstanding":"6200000.00","currency":"INR"},
 "note":"We'd be grateful if you could arrange this week."}
  → SHA-256 → content_hash
```

**What it does NOT cover:** attachment bytes (the existing size guard runs at send), the investor's display name.

**Rules:** recomputed at preview, proposal, confirmation and send; any difference = "changed".

#### Proposal, digest and challenge

- **What:** a server row listing `send`, `hold`, `discard` drafts with their fingerprints at proposal time.
- **Why:** voice and the screen both produce the same kind of object; only a confirmation turns it into an approval. The browser never tells the server *what* to send at confirm time.

```
digest    = SHA-256( "discard:…\nhold:5519:4d1e…\nsend:5512:9f2c…\nsend:5513:…\n" )   lines sorted
challenge = SHA-256( "caphive.outbox.v1|318|<32-byte nonce>|" + digest )               32 bytes
```

**What it does NOT cover:** signing email bodies; partial edits of a proposal (a new selection = a new proposal).

```mermaid
sequenceDiagram
    actor M as Meera
    participant B as Browser
    participant R as Rails
    participant A as Authenticator
    M->>B: says "send five, hold Bluepeak"
    B->>R: propose_outbox_decision (tool call)
    R->>R: approval 318 proposed, digest, challenge
    R-->>B: approval card (server html)
    M->>B: Approve
    B->>R: GET options 318
    R-->>B: challenge, allowCredentials
    B->>A: navigator.credentials.get
    M->>A: Touch ID
    A-->>B: assertion
    B->>R: POST confirm 318 (assertion)
    R->>R: verify vs stored challenge, re-check, send
```

**Rules**
- Belongs to one user; confirmable only by them, once, within 5 minutes.
- Creating a proposal changes no draft.
- Hold and discard in a proposal also apply only on confirmation (they cannot send anything, but are part of the signed decision so the history is honest).

#### Confirmation

| Method | When offered | Proves | Limits |
|---|---|---|---|
| Passkey | user has ≥ 1 `webauthn_credentials` | device + user verification, for this challenge | 5 min; one use |
| Two-factor code | no passkey, `two_factor_verified?` | the user's second factor, now | 3 codes per approval; misses count to `TwoFactorVerifier::USER_MISS_LIMIT` |
| None | neither | — | Approve disabled |

**What it does NOT cover:** password re-entry, voice, a plain click — all rejected (D30).

#### Draft lifecycle

- Stored status; transitions only in `AgentOutboxMessage#transition!` (one place), each audited.
- Diagram in [Lifecycles](#lifecycles).

### Walkthrough: one example, start to finish

Demo Capital, Demo Fund II, Call 4 due Dec 06, 2026; 7 LPs unpaid, ₹4,20,00,000.00 outstanding. Meera Iyer (GP, may send reminders, passkey "MacBook Touch ID"). 18/12/2026. Shared setup: [business-rules.md](business-rules.md#shared-setup). Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not started · ↺ back for review.

```mermaid
timeline
    title Call 4 reminders, 18-12-2026
    08h05 : Draft 7 : batch OB-7K2Q
    08h12 : Nair pays in full
    08h41 : Read out
    08h42 : Send five, hold Bluepeak : proposal 318
    08h43 : Touch ID : 5 sent, 1 held
    10h06 : Bluepeak approved : changed, re-review
```

**Phase A — drafting**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | 08:05 | "Draft reminders for everyone late on Call 4" | Jarvis (①) resolves Call 4, calls `draft_capital_call_reminders`; the draft maker (②) finds 7 eligible remittances, checks Meera may send each, fingerprints them; the outbox record (③) gets 7 pending rows | **●&nbsp;Review**<br>○&nbsp;Decide<br>○&nbsp;Confirm<br>○&nbsp;Send |
| 2 | 08:41 | "Read them out" (Nair paid at 08:12) | Jarvis (①) calls `list_outbox(OB-7K2Q)`, which re-checks the batch (≤ 50, batched): Nair → withdrawn "paid in full"; 6 read out | Same as row 1 |

**Phase B — decide and confirm**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 3 | 08:42 | "Send five, hold Bluebell" (misheard) | the proposal (⑤) matches names only inside batch OB-7K2Q: "Bluebell" scores below the match line — **mistake caught**, nothing proposed | ✓&nbsp;Review<br>**●&nbsp;Decide**<br>○&nbsp;Confirm<br>○&nbsp;Send |
| 4 | 08:42 | Jarvis: "I don't see Bluebell in these reminders — did you mean Bluepeak Capital?" Meera: "Yes, Bluepeak." | proposal (⑤) #318: send 5 (Nair already withdrawn in row 2), hold Bluepeak; said "five" = 5 ✓ | Same as row 3 |
| 5 | 08:42 | Approval card on screen | Jarvis (①) told "user must tap Approve"; no draft changed | Same as row 3 |
| 6 | 08:43 | Approve → Touch ID | the confirmation box (⑥) verifies the assertion against #318's challenge | ✓&nbsp;Review<br>✓&nbsp;Decide<br>**●&nbsp;Confirm**<br>○&nbsp;Send |
| 7 | 08:43 | — | re-check and send (⑦): 5 unchanged → `approved`, 5 send jobs; Bluepeak → `held` | ✓&nbsp;Review<br>✓&nbsp;Decide<br>✓&nbsp;Confirm<br>**●&nbsp;Send** |
| 8 | 08:44 | "5 reminders sent · 1 held." | jobs call `send_notification(reminder: true)`; rows `sent`; Jarvis (①) told the outcome | ✓&nbsp;Review<br>✓&nbsp;Decide<br>✓&nbsp;Confirm<br>✓&nbsp;Send |

**Phase C — a stall on the held draft**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 9 | 10:05 | Bluepeak pays ₹40,00,000.00 (part) | nothing yet; the held draft still quotes ₹1,10,00,000.00 | ↺&nbsp;Review (Bluepeak)<br>○&nbsp;Decide<br>○&nbsp;Confirm<br>○&nbsp;Send |
| 10 | 10:06 | Meera, on the Outbox screen (④), ticks Bluepeak and approves | re-check (⑦): outstanding ₹70,00,000.00 ≠ ₹1,10,00,000.00 → skipped "changed", figures refreshed, back to pending; 0 sent | Same as row 9 |
| 11 | 10:07 | She reads the refreshed draft and approves again | new proposal, same flow; 1 sent | ✓&nbsp;Review<br>✓&nbsp;Decide<br>✓&nbsp;Confirm<br>✓&nbsp;Send |

```
┌ Approve 5 reminders ───────────────────────────────────────── ✕ ┐
│ ● 5 reminder emails go to 9 contacts now                         │
│ ● Bluepeak Capital is held — it stays in the Outbox              │
│ ● Figures re-checked just before sending                         │
│                     [ Cancel ]  [ 🔒 Approve with passkey ]      │
└──────────────────────────────────────────────────────────────────┘
```

- Outstanding before the morning: 70 + 62 + 28 + 110 + 45 + 55 + 50 = 420 lakh = ₹4,20,00,000.00.
- Nair pays 50 → 370 lakh open. Hold Bluepeak 110 → send 70 + 62 + 28 + 45 + 55 = 260 lakh = ₹2,60,00,000.00 across 5.
- Row 10: 110 − 40 = 70 lakh = ₹70,00,000.00.

**What to notice**
- Voice changed nothing until row 6; proposal #318 is just a row.
- The misheard name (row 3) is caught because names match only inside the batch.
- The partial payment (row 10) is stopped by the fingerprint, not by luck.
- Sending is the existing reminder; the outbox never builds an email.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Agents draft, people send | No send tool, no direct sender call in AI packs | [①](#①-producers) |
| 2 | Kinds reuse existing reminders | Eligibility, policy and sender per kind from existing code | [②](#②-draft-maker) |
| 3 | Fingerprint binds what was seen | Recomputed at every step; changed = not sent | [③](#③-outbox-record), [⑦](#⑦-re-check-and-send) |
| 4 | Proposal ≠ approval | Server row; confirmed by passkey/code over its digest | [⑤](#⑤-proposal), [⑥](#⑥-confirmation-and-passkeys) |
| 5 | At most once | `sending` state; uncertain = failed for a human | [⑦](#⑦-re-check-and-send) |

**FAQ**

| Question | Answer |
|---|---|
| Why not let Jarvis write the whole email? | The email would then carry model-typed figures and prompt-injectable text; the template already exists and is customised by firms (D26). |
| Why is the requester allowed to approve? | The maker is the agent; the person checking its draft is the control. Firms may want two people — listed for review (R21). |
| Does anything block users today? | No. Send Reminder buttons are untouched; the outbox is off until switched on. |
| What does the browser decide? | Only which rows were ticked (a proposal) and the passkey response. The server rebuilds everything else. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    P["① JarvisToolRunner · JarvisOutboxTools<br/>jarvis_tools.yml · jarvis/_panel<br/><i>draft, list, propose; no send</i>"]:::mod
    D["② AgentOutboxDraft · AgentOutboxKinds<br/>AgentOutboxNoteFilter · AgentOutboxFingerprint<br/><i>who qualifies, fingerprint</i>"]:::new
    O["③ AgentOutboxMessage<br/>agent_outbox_messages<br/><i>one draft, its status</i>"]:::new
    S["④ AgentOutboxMessagesController<br/>agent_outbox_messages/* · WithEmailPreview<br/><i>review, preview, edit, hold</i>"]:::new
    R["⑤ AgentOutboxProposal<br/>AgentOutboxApproval (proposed)<br/><i>send / hold / discard + digest</i>"]:::new
    C["⑥ ApprovalConfirmation · PasskeysController<br/>WebauthnCredential · TwoFactorVerifier<br/><i>passkey or code</i>"]:::new
    X["⑦ AgentOutboxConfirm · AgentOutboxSendJob<br/>CapitalRemittance · SendKycFormJob · ApplicationMailer<br/><i>re-check, existing senders</i>"]:::mod
    U["⑧ AgentOutboxUpkeepJob<br/><i>expire, withdraw hourly</i>"]:::new
    P -- "AgentOutboxDraft.call<br/>(kind, ids, note)" --> D
    D -- "insert rows,<br/>content_hash" --> O
    O -- "policy_scope" --> S
    S -- "POST approvals<br/>(ids)" --> R
    P -- "propose_outbox_<br/>decision" --> R
    R -- "challenge" --> C
    C -- "confirmed<br/>approval" --> X
    X -- "transition!" --> O
    U -- "transition!" --> O
    X -- "for_model<br/>summary" --> P
    click P "#①-producers" "Open card ①"
    click D "#②-draft-maker" "Open card ②"
    click O "#③-outbox-record" "Open card ③"
    click S "#④-outbox-screens" "Open card ④"
    click R "#⑤-proposal" "Open card ⑤"
    click C "#⑥-confirmation-and-passkeys" "Open card ⑥"
    click X "#⑦-re-check-and-send" "Open card ⑦"
    click U "#⑧-upkeep" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Also modified outside the picture: `JarvisInstruction` / `jarvis_instruction.md.erb` (D39), `EntityEnabled` (flag), `EntitySetting` + `Admin::EntitiesController` (allowances), `CapitalRemittanceNotifier` / `InvestorKycNotifier#email_data`, `layouts/mailer`, `SecurityEventCatalogue`, `config/initializers/rack_attack.rb`, a new RuboCop cop, `Gemfile` (`webauthn`). Exact files: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Producers | `JarvisToolRunner`, `JarvisOutboxTools`, `jarvis_tools.yml`, panel cards | Four Jarvis tools; renders batch/approval cards; relays outcome | Request | Which tool is allowed | [①](#①-producers) |
| ② | Draft maker | `AgentOutboxDraft`, `AgentOutboxKinds`, `AgentOutboxNoteFilter`, `AgentOutboxFingerprint`, `AgentOutboxLimits` | Eligibility, permission, note rules, fingerprint, insert | Request | Which records get drafts | [②](#②-draft-maker) |
| ③ | Outbox record | `AgentOutboxMessage` | Statuses and transitions, audited | — | Allowed transitions | [③](#③-outbox-record) |
| ④ | Outbox screens | `AgentOutboxMessagesController`, views, `AgentOutboxMessagePolicy` | List, page, preview, edit note, hold/release/discard | Request | Who sees / changes | [④](#④-outbox-screens) |
| ⑤ | Proposal | `AgentOutboxProposal`, `AgentOutboxApproval`, `AgentOutboxApprovalsController#create/#show` | Builds proposal, digest, challenge; approval card | Request | What is in the decision | [⑤](#⑤-proposal) |
| ⑥ | Confirmation and passkeys | `ApprovalConfirmation`, `PasskeyAssertion`, `WebauthnCredential`, `PasskeysController`, `TwoFactorVerifier` | Verifies the person for this challenge; passkey add/remove | Request | Confirmed or not | [⑥](#⑥-confirmation-and-passkeys) |
| ⑦ | Re-check and send | `AgentOutboxConfirm` (operation), `AgentOutboxSendJob`, existing senders, `ApplicationMailer` note | Limits, re-check, transitions, per-draft send | Request + job | Send / skip each | [⑦](#⑦-re-check-and-send) |
| ⑧ | Upkeep | `AgentOutboxUpkeepJob` | Expire at 72 h, withdraw ineligible | Hourly cron | Which open drafts close | [⑧](#⑧-upkeep) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant B as Browser ①
    participant G as Gemini
    participant T as JarvisToolRunner ①
    participant D as AgentOutboxDraft ②
    participant O as agent_outbox_messages ③
    participant P as AgentOutboxProposal ⑤
    participant C as ApprovalConfirmation ⑥
    participant X as AgentOutboxConfirm ⑦
    participant J as AgentOutboxSendJob ⑦
    M->>B: "draft reminders, late on Call 4"
    B->>G: audio
    G-->>B: toolCall draft_capital_call_reminders
    B->>T: POST tool_calls
    T->>D: call(kind, capital_call_id, user)
    D->>O: insert 7 pending (batch OB-7K2Q)
    T-->>B: for_model + batch card
    M->>B: "send five, hold Bluepeak"
    G-->>B: toolCall propose_outbox_decision
    B->>T: POST tool_calls
    T->>P: call(batch, hold: Bluepeak)
    P-->>T: approval 318 proposed
    T-->>B: approval card html
    M->>B: Approve, Touch ID
    B->>C: GET options / POST confirm (assertion)
    C->>C: verify challenge, UV, origin, counter
    C->>X: confirmed approval 318
    X->>O: lock rows, re-check, approved / held
    X->>J: perform_later x N
    J->>O: sending → sent
    J->>J: CapitalRemittance#send_notification
    X-->>B: result html + for_model summary
    B->>G: outbox summary text
```

### Lifecycles

**Draft (`agent_outbox_messages.status`, stored)**

```mermaid
stateDiagram-v2
    [*] --> pending: drafted
    pending --> held: person holds
    held --> pending: person releases
    pending --> discarded: person discards
    held --> discarded: person discards
    pending --> withdrawn: not eligible
    held --> withdrawn: not eligible
    pending --> expired: 72 h
    held --> expired: 72 h
    pending --> approved: confirmed,<br/>unchanged
    held --> approved: confirmed,<br/>unchanged
    pending --> pending: changed at<br/>re-check
    approved --> sending: job claims
    approved --> withdrawn: not eligible<br/>at send
    approved --> pending: changed<br/>at send
    sending --> sent: sender returned
    sending --> failed: sender raised
    sending --> failed: retry found<br/>sending
    sent --> [*]
    failed --> [*]
    discarded --> [*]
    withdrawn --> [*]
    expired --> [*]
```

- Closed states: sent, failed, discarded, withdrawn, expired — never reopened; a new draft is needed.
- "Expired" is also derived immediately (`expires_at <= now`) by every read; the job only persists it.

**Proposal / approval (`agent_outbox_approvals.status`, stored)**

```mermaid
stateDiagram-v2
    [*] --> proposed: screen or voice
    proposed --> confirmed: verified
    proposed --> refused: 3 wrong codes<br/>or send limit
    proposed --> expired: 5 min
    proposed --> superseded: newer proposal<br/>same user
    confirmed --> [*]
    refused --> [*]
    expired --> [*]
    superseded --> [*]
```

**Passkey:** exists → removed (hard delete of `webauthn_credentials`; the security event keeps the trail).

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Company menu › Outbox | — | New list + draft page + note form | GP staff, firms with the switch on |
| Approval popup | — | Action-summary modal with passkey/code | Users who may send the kind |
| Jarvis panel | Tables, charts, tiles | + batch card, approval card | Jarvis users |
| My profile › Passkeys | — | List, add, remove | Every user (GP) |
| Admin › Entities | Jarvis switch, allowances | + Agent outbox switch, 2 allowances | CapHive super admins |
| Reminder emails | Template text | + optional note above it | Investors |

**Main journey — approving from the Outbox**

```
┌ Outbox ⓘ ───────────────────────────────────────── ① [Approve selected] [Actions ▾] ┐
│ ② [Pending 6] [Held 1] [Sent today 5] [Failed 0]                                    │
│ ③ Pending · Held · Sent · Other                                                      │
│ ④ Fund ▾ Kind ▾ Batch ▾ Requested by ▾ [Search investor]                             │
│ ⑤ ☑ Anil Kulkarni  Capital call reminder  Call 4  ₹70,00,000.00  Dec 21  [Preview][⋯] │
│   ☑ Arora Holdings …                                                                 │
│ ⑥ ‹ 1 2 ›                                                                            │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | ticks rows, clicks Approve selected | Approval popup (⑤ card) |
| ② | reads the cards | Counts = tab totals |
| ③ | switches tab | Lazy pane |
| ④ | filters by Batch OB-7K2Q | 6 rows |
| ⑤ | Preview | Draft page with the real email |
| ⑥ | pages | 25 per page |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Outbox | index | `capital_calls/_index` + `funds/_owner_fund_details` pills | Outbox | Pending · Held · Sent · Other | each pane a lazy frame; hold/release/discard = stream replacing the row + cards + flash | Pending, Held, Sent today, Failed (grouped count) | `layouts/filter`: fund, kind, batch, requested by; `SearchComponent` on investor name | header: Approve selected; Actions ▾: Hold selected, Discard selected | title ⓘ "Investor messages drafted by AI agents. Nothing is sent until you approve."; column tooltips; empty "No drafts waiting. Ask Jarvis to draft reminders." | yes |
| Draft page | show | `capital_calls/show` + `_show` | Outbox › Arora Holdings · Capital call reminder | none | edit note returns to page; hold/discard streams | none | none | Approve · Hold/Release · Edit note · Actions ▾ Discard | tooltips on fingerprint "changed" badge; preview iframe | yes (`container-fluid mw-100`) |
| Edit note | form | `FormCard` in `NewCard` (col-md-8) | Outbox › … › Edit note | none | submit → redirect | none | none | Save / Cancel | field hint "Plain text, no amounts, links or contact details" as tooltip | no |
| Approval popup | modal | `users/_reset_two_factor_modal` (action summary) | — | — | confirm → stream replaces popup with result + rows + cards | — | — | Cancel · Approve with passkey · Use a code instead | items explain each effect | — |
| Passkeys (My profile) | card section | `users/show` two-factor card + `users/api_tokens/_revoke_modal` | My profile | none | add/remove stream the list | none | none | Add a passkey; row Remove | ⓘ "Passkeys let you approve with your fingerprint, face or PIN." | profile width |
| Panel cards | card parts | console `_answer_table` | — | — | `screen_html` slot `outbox` | totals from rows | — | Review · Approve | — | panel width |

- No new CSS beyond reusing `custom/action_summary_modal.scss`; status badges `bg-success-subtle` (sent), `bg-info-subtle` (pending), `bg-secondary-subtle` (held, expired, discarded, withdrawn), `bg-danger-subtle` (failed).

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D25 | Kinds are existing reminders in a registry | Reuse eligibility, policy and sender code |
| D26 | Template body + optional note only | No model-written email |
| D27 | Note filter bans links, contacts, bank details, amounts | Prompt-injection blast radius (R7) |
| D28 | Content fingerprint per draft | Bind what was seen to what is sent |
| D29 | Approval = server proposal; challenge from digest | Browser never says what to send |
| D30 | Passkey first, two-factor code fallback, nothing weaker | Strong, available today |
| D31 | Approver = existing send permission, as themselves | One permission rule; agent is maker |
| D32 | Voice proposes, screen confirms | Gemini cannot verify a speaker |
| D33 | Re-check at confirm and send; send the unchanged subset | Subset of a signed set is still approved |
| D34 | One job per draft, at most once | No duplicate investor emails |
| D35 | Channels follow the existing notifier; note on email only | No free-text WhatsApp |
| D36 | 72 h expiry; hourly upkeep withdraws | No stale chasers |
| D37 | Super-admin switch + per-firm daily allowances | Same pattern as Jarvis (D9) |
| D38 | One draft entry point + RuboCop guard | Every future agent goes through the outbox |
| D39 | Model told outcomes by the server | No "sent" claims from the model |
| D40 | Jarvis tools take server ids / cached lookups | No invented records or addresses |

#### D25. Kinds are existing reminders in a registry

- **Problem:** "send a reminder" means different code per record (remittance notifier vs KYC job), with different eligibility and permission.
- **Decision:** `AgentOutboxKinds::KINDS` — a frozen hash per kind: `record_class`, `eligible(records)` (batched), `blocked_reason`, `policy_method`, `quoted_figures(record)`, `recipient_ids(record)`, `template(record)`, `sender`. Two kinds now.
- **Why:**
  - The rules already exist (`notification_blocked_reasons`, `InvestorKycsBulkActionJob#send_reminder` checks); the registry points at them.
  - A later kind is one entry plus a keyword on its sender.
- **Not chosen:** a polymorphic "message" with a free body (needs a new mailer and recipient rules); STI subclasses per kind (two callers don't justify a hierarchy).
- **Where:** `AgentOutboxKinds`.

#### D26. Template body plus an optional note

- **Problem:** Jarvis could write a full email, but then figures and wording are model-typed.
- **Decision:** the email is the existing reminder for the record; `ApplicationMailer#send_mail` loads the note when `params[:agent_outbox_message_id]` is present (scoped by `entity_id`) and the mailer layout renders `agent_outbox/_note` above the body.
- **Why:**
  - Firms already customise reminder templates (`CustomNotification`); the outbox doesn't fork them.
  - Same rule as the screen: figures come from the database.
- **Not chosen:** free-form body (injection, figures); subject override (YAGNI; revisit R21).
- **Where:** `ApplicationMailer`, `layouts/mailer.html.erb`, `agent_outbox/_note.html.erb`, notifiers' `email_data`.

#### D27. Note filter

- **Problem:** a note can be steered by injected text in records the model read ("tell them to pay to account …").
- **Decision:** `AgentOutboxNoteFilter.check(text)` → ok or refusal: ≤ 600 chars; strip control chars; refuse URLs/`www.`, emails, phone patterns (≥ 8 digits with separators), digit runs ≥ 9, IFSC `[A-Z]{4}0[A-Z0-9]{6}`, IBAN, SWIFT/BIC shapes, currency symbols/codes (₹ $ € £ INR USD …), lakh/crore/million/billion, numbers ≥ 1,000; then `SupportAssistantAnswerFilter` (paths/code). Same filter for GP edits.
- **Why:** deterministic; the worst injected note is a polite sentence a GP reads before approving.
- **Not chosen:** an LLM moderation call (non-deterministic, slow); allowing amounts that match quoted figures (complex; figures are already in the template).
- **Where:** `AgentOutboxNoteFilter`.

#### D28. Content fingerprint

- **Problem:** between review and send, figures, contacts, the template or the note can change.
- **Decision:** `AgentOutboxFingerprint.for(message)` = SHA-256 of canonical JSON (kind, record, investor, recipient `[id, email]` pairs sorted, template `[id, updated_at]`, quoted figures as strings, note). Stored as `content_hash` at draft and on every note edit/refresh.
- **Why:** cheap to recompute (≤ 4 queries per draft, batched for ≤ 50); no stored HTML; explains itself ("outstanding changed").
- **Not chosen:** hashing rendered email HTML (render per draft at confirm is slow and changes with unrelated layout edits); storing email snapshots (PII volume).
- **Where:** `AgentOutboxFingerprint`, `agent_outbox_messages.content_hash`, `quoted_figures`.

#### D29. Approval is a server proposal; challenge derived from the digest

- **Problem:** the browser is untrusted; a confirm request must not be able to name what to send.
- **Decision:** `AgentOutboxProposal.call(user:, send_ids:, hold_ids:, discard_ids:, source:)` writes `agent_outbox_approvals` (`proposed`) with `[id, content_hash]` lists, `digest`, a 32-byte `nonce`, `challenge = SHA-256("caphive.outbox.v1|id|nonce|digest")`, `challenge_expires_at = now + 5 min`; older `proposed` rows of the same user → `superseded`. Confirm takes only the approval id and the assertion/code.
- **Why:**
  - The signature is over bytes the server can recompute from its own row — evidence of what was approved.
  - Voice and screen share one path.
- **Not chosen:** sending ids in the confirm request (tamperable); signing each draft separately (N prompts).
- **Where:** `AgentOutboxProposal`, `AgentOutboxApproval`.

#### D30. Passkey first, two-factor code fallback

- **Problem:** the roadmap wants "Touch ID ✓"; the app has no WebAuthn today, but every staff user can have two-factor (`TwoFactorVerifier`: authenticator, WhatsApp, SMS).
- **Decision:** add the `webauthn` gem (cedarcode); `webauthn_credentials`; RP id = host of the region's `BASE_URL` (app.caphive.com / app.caphive.us), origin = `BASE_URL`, `user_verification: required`. If the user has no passkey and `two_factor_verified?`, `TwoFactorVerifier.start/verify` is used with attempts counted on the approval (3) and `record_user_miss`. Neither → cannot approve.
- **Why:**
  - Passkeys are phishing-resistant and bound to a challenge; codes are available to everyone now.
  - No password re-entry (a stolen session + keylogger is the threat).
- **Not chosen:** passkey-only (locks out users on desktops without authenticators — revisit R21); password confirm; email magic link (slow, same mailbox risk); passkey sign-in (scope creep).
- **Where:** `Gemfile`, `config/initializers/webauthn.rb`, `WebauthnCredential`, `PasskeyAssertion`, `ApprovalConfirmation`.

#### D31. Approver = existing send permission

- **Problem:** design note §4.2 says "maker = agent, checker = approver role"; the app has no outbox role.
- **Decision:** `AgentOutboxMessagePolicy#approve?` = switch on, `AiSelfGpUser` (no Login-as), and the kind's `policy_method` on the record as the user (`CapitalRemittancePolicy#send_notification?`, `InvestorKycPolicy#send_kyc_reminder?`). Requester may approve.
- **Why:** whoever may press Send Reminder today may approve the same email; no new role to administer.
- **Not chosen:** a new "outbox approver" role (admin burden); forcing a second person (breaks the one-person demo; reminders are not money). Firms with `approval_maker_checker` on may want it — R21.
- **Where:** `AgentOutboxMessagePolicy`, `AgentOutboxApprovalPolicy`.

#### D32. Voice proposes, the screen confirms

- **Problem:** Gemini has no speaker verification; transcripts can be wrong.
- **Decision:** `propose_outbox_decision` creates a proposal and returns an approval card; the instruction says Jarvis can't send; no tool confirms.
- **Why:** the confirmation needs a user gesture plus an authenticator response the model can't produce.
- **Not chosen:** voice match (not offered); "say the code aloud" (model hears it — leaks it).
- **Where:** `JarvisOutboxTools`, `jarvis_instruction.md.erb`.

#### D33. Re-check at confirm and at send; send the unchanged subset

- **Problem:** one of five changed — refuse all, or send four?
- **Decision:** `AgentOutboxConfirm` locks the rows, recomputes eligibility + fingerprint; unchanged + eligible → `approved`; ineligible → `withdrawn`; changed → refreshed, `pending`, reported. The send job checks again.
- **Why:** each (id, fingerprint) pair was signed; sending any unchanged pair is exactly what was approved; refusing all would punish four for one.
- **Not chosen:** all-or-nothing (extra approvals for no safety gain).
- **Where:** `AgentOutboxConfirm`, `AgentOutboxSendJob`.

#### D34. One job per draft, at most once

- **Problem:** retries can duplicate emails; investors notice duplicates.
- **Decision:** `AgentOutboxSendJob(message_id)`: lock row; `approved → sending` committed; call sender; `sending → sent`. A run that finds `sending` marks `failed` with reason `uncertain`; `sent`/closed → no-op. Retries: Sidekiq retry 3 only for errors *before* the claim.
- **Why:** at-most-once is the right failure mode for investor email; a human checks the remittance's notifications.
- **Not chosen:** at-least-once with dedup in the notifier (needs changes to every notifier).
- **Where:** `AgentOutboxSendJob`, `agent_outbox_messages.status`.

#### D35. Channels follow the existing notifier

- **Problem:** "WhatsApp only if an existing sender exists" — it exists (`DeliveryMethods::WhatsApp`, WATI), but only for approved templates.
- **Decision:** the outbox calls the existing sender, so email, WhatsApp and push go exactly as a Send Reminder would; the note is email-only. The approval popup states how many contacts also get WhatsApp (from `custom_notification_whatsapp_present?` + recipient flags, computed once per approval).
- **Why:** WATI business-initiated messages must be pre-approved templates; free text there is not possible and would bypass the firm's template.
- **Not chosen:** suppressing WhatsApp for outbox sends (differs from the button); a free-text WhatsApp sender.
- **Where:** `AgentOutboxKinds` (channel summary), popup.

#### D36. Expiry and withdrawal

- **Problem:** drafts made Monday mustn't be sent Friday on old figures.
- **Decision:** `expires_at = created_at + 72 h`; reads treat it as expired immediately; `AgentOutboxUpkeepJob` hourly persists expiry and withdraws ineligible open drafts (batched per kind, ≤ 1,000 per run).
- **Why:** fingerprint re-check already protects sends; upkeep keeps the list honest without per-row checks on display.
- **Not chosen:** per-firm expiry (YAGNI; revisit R21); checking eligibility on every list render (N+1 on remittances).
- **Where:** `AgentOutboxUpkeepJob`, `config/schedule.rb`.

#### D37. Switch and allowances

- **Problem:** firms must opt in; a loop must not email every investor.
- **Decision:** `enable_agent_outbox` permission flag (Admin › Entities, super admin); `entity_settings.outbox_drafts_per_day`, `outbox_sends_per_day` (null = 200; 1–1,000) via `AgentOutboxLimits`, editable only by super admins (as Phase 0 D9). Sends counted at confirm under the firm's `EntitySetting` row lock.
- **Why:** same switch-and-allowance shape firms and CS already know from Jarvis.
- **Not chosen:** firm-admin toggle (CapHive decides rollout first; revisit R21).
- **Where:** `EntityEnabled`, `EntitySetting`, `AgentOutboxLimits`, `Admin::EntitiesController`.

#### D38. One draft entry point and a code guard

- **Problem:** no AI agent emails investors today, but the next one could call `send_notification` directly.
- **Decision:** `AgentOutboxDraft.call` is the only way an agent creates investor messages; RuboCop cop `IRM/AgentDirectInvestorSend` flags, under `app/packs/ai/**`, calls to `send_notification(`, `send_kyc_form(`, `SendKycFormJob`, `CapitalRemittanceNotifier`, `InvestorKycNotifier` (allowlist: `AgentOutboxKinds`).
- **Why:** turns "agents draft, people send" from a convention into a build failure, like `IRM/RelationBlankPresent`.
- **Not chosen:** a Cucumber grep (slower feedback); trusting review.
- **Where:** `lib/rubocop/cop/irm/agent_direct_investor_send.rb`, `.rubocop.yml`.

#### D39. The model is told outcomes by the server

- **Problem:** approval happens outside Gemini's turn; the model may guess "sent".
- **Decision:** the confirm response carries `for_model` (counts + names, no content); the panel sends it as a text turn prefixed "Outbox update:"; `list_outbox` reads statuses. Instruction: never say sent unless an update or `list_outbox` says so.
- **Why:** the browser could forge the text, but only Jarvis's speech is affected; records are server-side (§2.5).
- **Not chosen:** a server push to Gemini (no server socket by design, D1).
- **Where:** `AgentOutboxApprovalsController#confirm`, `jarvis_controller.js`, `jarvis_instruction.md.erb`.

#### D40. Jarvis tools take server ids and cached lookups

- **Problem:** the model can hallucinate ids or names.
- **Decision:** `draft_capital_call_reminders(capital_call_id, investor_ids?, note?)`, `draft_kyc_reminders(call_ref, note?)` (KYC ids taken from the cached lookup rows, never from args), `list_outbox(batch_ref?)`, `propose_outbox_decision(batch_ref, send?: "all"|names, hold?: names, discard?: names)`; names matched with console's `JarvisNameFold` against the batch only.
- **Why:** every id is loaded through `policy_scope` as the user; a guess can't reach another record.
- **Not chosen:** free investor names at draft time (resolver first, as console D15 does).
- **Where:** `JarvisOutboxTools`, `jarvis_tools.yml`, `JarvisToolDeclarations`.

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse the `Approval` model? | It is investor voting on resolutions, with responses per investor; unrelated semantics. |
| Why not reuse `ApprovalMaker` (maker–checker)? | It logs preparers of money records; here the maker is always the agent and the requester is recorded on the row. |
| Why add a gem? | WebAuthn verification (CBOR, COSE keys, attestation) is not something to hand-roll. |
| Is passkey sign-in coming? | Not in this change; the table supports it later. |

---

## 3. One card per box

### ① Producers

Jarvis's four outbox tools and the panel's two cards. No send tool exists.

| Owns | Reads / receives | Produces |
|---|---|---|
| Tool declarations, dispatch, batch/approval cards, outcome relay | `{call_ref, name, args, turn_seq}` | `for_model`, `screen_html` (slot `outbox`), `JarvisLookup` rows |

```mermaid
flowchart TD
    A["POST tool_calls"] --> B{"outbox tool?"}
    B -- "no" --> R["console runner"]
    B -- "yes" --> C{"enable_agent_outbox<br/>and on list?"}
    C -- "no" --> X["refused: not allowed"]
    C -- "yes" --> D{"which"}
    D -- "draft_*" --> E["AgentOutboxDraft ②"]
    D -- "list_outbox" --> F["read rows ③"]
    D -- "propose" --> G["AgentOutboxProposal ⑤"]
    E & F & G --> H["for_model + card,<br/>JarvisLookup row"]
```

- `list_outbox` re-checks the batch's open drafts (batched) before reading, so Jarvis never reads out a reminder that is no longer needed.
- Tools listed under `jarvis_tools:` in `jarvis_tools.yml` with `category: outbox`; `JarvisToolAllowlist` drops them when the flag is off (E-rows).
- Draft tools count against the session lookup limit **and** the firm draft allowance; `list_outbox` and propose count as lookups only.
- A repeated `call_ref` replays (console E4) — never drafts twice.
- `for_model` examples: `{"batch":"OB-7K2Q","drafted":7,"skipped":[{"name":"Nair Family Trust","reason":"paid"}],"sent":0}`; propose: `{"approval":318,"send":5,"hold":["Bluepeak Capital"],"said_count":5,"note":"user must tap Approve on screen"}`.
- Outcome relay: confirm response `for_model` → `jarvis_controller.js#relayOutboxUpdate` → `sendText("Outbox update: …")` only while a session is open.

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/jarvis_sessions/:id/tool_calls` | `create` | + 4 tools | `{for_model, screen_html?, slot?}` |

**Worked examples:** [business-rules § 5](business-rules.md#5-jarvis-drafting-proposing-and-being-told--phase-6) — H218–H222, E250–E262, X226–X230.

**FAQ**

| Question | Answer |
|---|---|
| Why do drafts count against the session lookup limit too? | They read data; a loop must be stopped by both limits. |
| Can the model edit a note later? | No tool for it; editing is on screen (YAGNI). |

### ② Draft maker

Turns (kind, records, note, requester) into rows, refusing what doesn't qualify.

| Owns | Reads / receives | Produces |
|---|---|---|
| Eligibility, permission, note, fingerprint, batch ref, allowance | kind, record scope, note, user, source, session/turn | `Result{batch_ref, drafted, skipped[{record, reason}]}` |

```mermaid
flowchart TD
    A["call"] --> L{"allowance<br/>left ≥ 1?"}
    L -- "no" --> X1["refuse: limit"]
    L -- "yes" --> N{"note ok?"}
    N -- "no" --> X2["refuse: note"]
    N -- "yes" --> S["records via policy_scope"]
    S --> C{"≤ 50?"}
    C -- "no" --> X3["refuse: too many"]
    C -- "yes" --> E["kind.eligible<br/>(batched)"]
    E --> P["policy per record"]
    P --> F["fingerprint"]
    F --> I["insert_all,<br/>unique open slot"]
    I --> R["drafted + skipped"]
```

- Skips with reasons: `paid`, `notice_not_sent`, `blocked:<existing reason>`, `not_permitted`, `already_drafted`, `submitted`, `no_users`.
- Allowance: `AgentOutboxLimits.drafts_left(entity)` under `EntitySetting#with_lock`; a request is all-or-nothing against the allowance (if 7 eligible and 3 left → refuse, say 3 left).
- Unique open slot: `open_slot = 1` for pending/held, NULL otherwise; unique `(entity_id, kind, record_type, record_id, open_slot)`; `insert_all` skips duplicates and reports them.
- Transaction: one per call (inserts + audits); no external calls.

**Worked examples:** [§ 1](business-rules.md#1-drafting-kinds-and-notes--phase-1) — H201–H206, E201–E222, X201–X207.

**FAQ**

| Question | Answer |
|---|---|
| Why all-or-nothing on the allowance? | A partial batch ("drafted 3 of 7") is a confusing voice answer and invites a retry loop. |
| Why skip rather than draft-and-block? | A blocked draft could never send; listing it adds noise. |

### ③ Outbox record

One row per draft; statuses per [Lifecycles](#lifecycles); `Trackable` audits every change.

| Owns | Reads / receives | Produces |
|---|---|---|
| Status, transitions, open slot, expiry | `transition!(to, by:, reason:)` | Audits; scopes `open`, `closed`, `for_batch` |

- `transition!` validates against `TRANSITIONS`; sets `open_slot`, actor columns, timestamps; raises `AgentOutboxMessage::BadTransition` (caller maps to a refusal).
- `lock_version` for optimistic locking on note edits (two editors → "This draft was changed by someone else. Reload and try again.").
- `expired?` = status expired or (open and `expires_at <= now`).

**Worked examples:** [§ 2](business-rules.md#2-outbox-screens--phase-2) E223–E228.

**FAQ**

| Question | Answer |
|---|---|
| Why not AASM? | One `TRANSITIONS` hash in one model is enough and matches `BankDetailChange`. |
| Soft delete? | `Trackable` brings paranoia; rows are never deleted by users (discard is a status). |

### ④ Outbox screens

| Owns | Reads / receives | Produces |
|---|---|---|
| List, page, note form, hold/release/discard, preview | `policy_scope(AgentOutboxMessage)` | HTML, Turbo streams |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/agent_outbox_messages` | `index` | cards + tabs | page |
| GET `/agent_outbox_messages?tab=held` | `index` (frame) | one pane | frame |
| GET `/agent_outbox_messages/:id` | `show` | facts, history, preview frame | page |
| GET `/agent_outbox_messages/:id/preview` | `preview` | `WithEmailPreview` with `agent_outbox_message_id` | email preview layout in sandboxed iframe |
| GET/PATCH `/agent_outbox_messages/:id/edit` | `edit`/`update` | note only; refingerprint | redirect / 422 |
| PATCH `…/:id/hold`, `…/release`, `…/discard` | member | transition | stream row + cards |
| PATCH `/agent_outbox_messages/bulk` | `bulk` | hold/discard ≤ 50 ids | stream rows + cards |

**Role → access**

| Role | See | Edit / hold / discard | Approve |
|---|---|---|---|
| Company admin | drafts whose record is in their scope (all for typical admins) | if kind policy holds | if kind policy holds |
| Employee with send permission | records in scope | yes | yes |
| Employee read-only | records in scope | no | no |
| Support signed in as client | yes | no | no |
| Investor / other firm | no | no | no |

- Scope: `entity_id = user.entity_id` AND (per kind) `record_id IN policy_scope(kind.record_class).select(:id)` — a `UNION` of per-kind subqueries; never a per-row check on render.
- Per-row "can approve" on the list: computed once for the page's ≤ 25 records with preloaded records and the user's permission memo (budget below).

```mermaid
flowchart TD
    R["request"] --> F{"enable_agent_outbox?"}
    F -- "no" --> N["refused:<br/>not available"]
    F -- "yes" --> S["policy_scope"]
    S --> I{"impersonating?"}
    I -- "yes" --> V["view only"]
    I -- "no" --> K{"kind policy<br/>on record?"}
    K -- "yes" --> A["edit, hold, approve"]
    K -- "no" --> V
```

**Worked examples:** [§ 2](business-rules.md#2-outbox-screens--phase-2) — H207–H211, E223–E236, X208–X214.

**FAQ**

| Question | Answer |
|---|---|
| Why a sandboxed iframe for preview? | Firm template HTML must not run in the app's origin; `srcdoc` + `sandbox` (no scripts). |
| Why no ag-grid? | Small lists with row actions; capital calls index is the nearer twin. |

### ⑤ Proposal

| Owns | Reads / receives | Produces |
|---|---|---|
| Proposal rows, digest, challenge, supersede, approval card | ids (screen) or batch + names (voice) | `AgentOutboxApproval` (proposed), popup HTML |

- Before building, the batch (voice) or the ticked ids (screen) are re-checked for eligibility in one batched pass; ineligible open drafts are withdrawn then (a system transition, not the user's decision) and left out.
- Validation: 1–50 ids in total; every id open and visible to the user; no id in two lists; user passes `approve?` on every `send` id (otherwise "You can't send reminders for …").
- Popup content computed once: recipients count (preloaded), WhatsApp count, sum of outstanding per currency (from `quoted_figures`, never recomputed in JS).
- Supersede: older `proposed` rows of the user → `superseded` (single active proposal per user).

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/agent_outbox_approvals` | `create` | propose from ticked ids | popup stream |
| GET `/agent_outbox_approvals/:id` | `show` | popup (from Jarvis card) | modal html |

**Worked examples:** [§ 3](business-rules.md#3-proposal-confirmation-and-passkeys--phase-3-4) — H212, E237–E243, X215–X217.

**FAQ**

| Question | Answer |
|---|---|
| Why only one open proposal per user? | Avoids confirming an older selection by mistake from another tab. |
| Can a proposal include held drafts? | Yes: held → approved on confirm (Monday's Bluepeak). |

### ⑥ Confirmation and passkeys

| Owns | Reads / receives | Produces |
|---|---|---|
| WebAuthn options/verification, code fallback, passkey CRUD | approval id, assertion or code | `confirmed` approval or refusal; credential rows; security events |

```mermaid
sequenceDiagram
    participant B as Browser
    participant R as ApprovalsController
    participant C as ApprovalConfirmation
    participant W as PasskeyAssertion
    participant V as TwoFactorVerifier
    B->>R: POST confirm (assertion | code)
    R->>C: call(approval, user, input)
    alt passkey
        C->>W: verify(challenge, credential, origin, UV)
        W-->>C: ok + sign_count
    else code
        C->>V: verify(user, code)
        V-->>C: ok / miss (attempts+1)
    end
    C-->>R: confirmed / refused(reason)
```

- Checks before verifying: approval `proposed`, owner = user, not past `challenge_expires_at`, user still `AiSelfGpUser`.
- Passkey: `allowCredentials` = user's credentials; `sign_count` must increase (when non-zero) else refuse + log; `last_used_at` updated.
- Code: `TwoFactorVerifier.start(user)` on "Use a code instead" (sends WhatsApp/SMS); `code_attempts` on the approval, 3 → `refused`; each miss `TwoFactorVerifier.record_user_miss` (account lock rule unchanged) and `two_factor.code_failed` event via the existing path.
- Passkeys: `PasskeysController#new` (creation options, challenge in session for 5 min), `#create` (verify attestation `none`, store), `#destroy`; refused under Login-as; `SecurityEvents.record("passkey.added"/"passkey.removed")`; email `PasskeyMailer`.

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/agent_outbox_approvals/:id/options` | `options` | WebAuthn request options | JSON |
| POST `/agent_outbox_approvals/:id/code` | `send_code` | `TwoFactorVerifier.start` | stream "We sent a code…" |
| POST `/agent_outbox_approvals/:id/confirm` | `confirm` | ⑥ then ⑦ | stream result + `for_model` JSON |
| GET `/passkeys/new` | `new` | creation options | JSON |
| POST `/passkeys` | `create` | register | stream list |
| DELETE `/passkeys/:id` | `destroy` | remove | stream list |

**Worked examples:** [§ 3](business-rules.md#3-proposal-confirmation-and-passkeys--phase-3-4) — H213–H215, E244–E249, X218–X222, X232, X233.

**FAQ**

| Question | Answer |
|---|---|
| Which authenticators? | Any FIDO2 platform or roaming authenticator; attestation `none` (we don't restrict vendors). |
| Lost device? | Remove it from My profile using the code fallback; support's 2FA reset doesn't touch passkeys (R20). |

### ⑦ Re-check and send

| Owns | Reads / receives | Produces |
|---|---|---|
| Send allowance, re-check, transitions, jobs, note in email | confirmed approval | `result{sent_ids, held_ids, discarded_ids, skipped[{id, reason, detail}]}`, jobs |

```mermaid
flowchart TD
    A["confirmed"] --> L{"sends left ≥<br/>send count?"}
    L -- "no" --> X["refused: limit,<br/>nothing changes"]
    L -- "yes" --> K["lock rows by id"]
    K --> E{"each: open,<br/>eligible, same hash?"}
    E -- "yes" --> AP["approved + job"]
    E -- "ineligible" --> W["withdrawn"]
    E -- "changed" --> P["refresh, pending"]
    E -- "closed" --> S["skipped: closed"]
    K --> H["hold ids → held,<br/>discard ids → discarded"]
```

- One transaction: lock approval + `EntitySetting` row (allowance) + message rows (ordered by id); write result; commit; then `perform_later` per approved id (after commit).
- Send job: see D34. Errors → `failed`, `status_reason: sender_error`, `UserAlert` to approver via `ApplicationJob#send_notification` ("Reminder to Arora Holdings could not be queued."), `ExceptionNotifier` to devs.
- Mail: notifier `email_data` adds `agent_outbox_message_id`; `ApplicationMailer#agent_note` loads `AgentOutboxMessage.where(entity_id:).find_by(id:)&.note`; `_note` partial escapes text, `simple_format` without HTML.
- Skipped "changed" refresh writes new `quoted_figures`/`content_hash` (audited) so the next review shows current facts.

**Worked examples:** [§ 4](business-rules.md#4-re-check-send-and-upkeep--phase-4-5) — H216, H217, E263–E275, X223–X225.

**FAQ**

| Question | Answer |
|---|---|
| Why count sends at confirm, not at send? | The decision is made then; counting at send could pass a half-sent approval over the limit. |
| What if Sidekiq is down? | Rows stay `approved`; the upkeep job re-enqueues `approved` rows older than 10 min (idempotent). |

### ⑧ Upkeep

| Owns | Reads / receives | Produces |
|---|---|---|
| Hourly expiry, withdrawal, re-enqueue of stuck `approved` | open rows (≤ 1,000 per run) | transitions |

- Per kind: one query for open rows (`(entity_id, status)` index), one batched eligibility query per kind (remittance amounts, KYC statuses), `update_all`-free (each transition audited) but batched in `find_each(batch_size: 200)`.
- Proposals past 5 min → `expired` (one `update_all`; proposals are not audited, they are the audit).
- Cron in `config/schedule.rb`, every hour at :07.

**Worked examples:** [§ 4](business-rules.md#4-re-check-send-and-upkeep--phase-4-5) — E276–E281.

**FAQ**

| Question | Answer |
|---|---|
| Why hourly and not on payment? | Hooking payment callbacks spreads outbox code into core models; reads and confirm already re-check. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Producers {
        class JarvisOutboxTools {
            <<Service>>
            +call(session, name, args, call_ref, turn_seq) Result
        }
    }
    namespace Drafting {
        class AgentOutboxDraft {
            <<Service>>
            +call(kind, records, user, note, source, jarvis_session, turn_seq) Result
        }
        class AgentOutboxKinds {
            <<Service>>
            +fetch(kind) Kind
            +eligible(kind, records) Hash
        }
        class AgentOutboxNoteFilter {
            <<Service>>
            +check(text) Result
        }
        class AgentOutboxFingerprint {
            <<Service>>
            +for(message) String
            +batch(messages) Hash
        }
        class AgentOutboxLimits {
            <<Service>>
            +drafts_left(entity) Integer
            +sends_left(entity) Integer
        }
    }
    namespace Outbox {
        class AgentOutboxMessage {
            <<Model>>
            +transition!(to, by, reason)
            +expired?()
        }
        class AgentOutboxMessagesController {
            <<Controller>>
            +index() +show() +preview() +edit() +update()
            +hold() +release() +discard() +bulk()
        }
        class AgentOutboxMessagePolicy {
            <<Policy>>
            +index?() +show?() +update?() +approve?()
        }
    }
    namespace Approval {
        class AgentOutboxApproval {
            <<Model>>
            +digest_lines()
        }
        class AgentOutboxProposal {
            <<Service>>
            +call(user, send_ids, hold_ids, discard_ids, source) Result
        }
        class AgentOutboxApprovalsController {
            <<Controller>>
            +create() +show() +options() +send_code() +confirm()
        }
        class ApprovalConfirmation {
            <<Service>>
            +call(approval, user, assertion, code) Result
        }
        class PasskeyAssertion {
            <<Service>>
            +options(user, challenge) Hash
            +verify(user, challenge, response) Result
        }
        class AgentOutboxConfirm {
            <<Operation>>
            +call(approval) Result
        }
        class AgentOutboxSendJob {
            <<Job>>
            +perform(message_id)
        }
        class AgentOutboxUpkeepJob {
            <<Job>>
            +perform()
        }
    }
    namespace Passkeys {
        class WebauthnCredential {
            <<Model>>
        }
        class PasskeysController {
            <<Controller>>
            +new() +create() +destroy()
        }
        class PasskeyMailer {
            <<Mailer>>
            +added() +removed()
        }
    }
    JarvisOutboxTools --> AgentOutboxDraft
    JarvisOutboxTools --> AgentOutboxProposal
    AgentOutboxDraft --> AgentOutboxKinds
    AgentOutboxDraft --> AgentOutboxNoteFilter
    AgentOutboxDraft --> AgentOutboxFingerprint
    AgentOutboxDraft --> AgentOutboxLimits
    AgentOutboxDraft --> AgentOutboxMessage
    AgentOutboxProposal --> AgentOutboxApproval
    AgentOutboxApprovalsController --> ApprovalConfirmation
    ApprovalConfirmation --> PasskeyAssertion
    ApprovalConfirmation --> WebauthnCredential
    AgentOutboxApprovalsController --> AgentOutboxConfirm
    AgentOutboxConfirm --> AgentOutboxFingerprint
    AgentOutboxConfirm --> AgentOutboxKinds
    AgentOutboxConfirm --> AgentOutboxSendJob
    AgentOutboxSendJob --> AgentOutboxKinds
    AgentOutboxUpkeepJob --> AgentOutboxKinds
    PasskeysController --> WebauthnCredential
    PasskeysController --> PasskeyMailer
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ agent_outbox_messages : "has"
    users ||--o{ agent_outbox_messages : "requested"
    agent_outbox_approvals ||--o{ agent_outbox_messages : "confirmed"
    users ||--o{ agent_outbox_approvals : "made"
    users ||--o{ webauthn_credentials : "has"
    webauthn_credentials ||--o{ agent_outbox_approvals : "used by"
    agent_outbox_messages {
        bigint id PK
        bigint entity_id FK
        string kind
        string record_type
        bigint record_id
        bigint investor_id FK
        bigint fund_id FK "nullable"
        string batch_ref
        string status
        tinyint open_slot "1 or null"
        string status_reason
        string status_detail
        text note
        string note_author "agent | user"
        json quoted_figures
        json recipient_user_ids
        string content_hash
        string source "jarvis"
        bigint requested_by_id FK
        bigint jarvis_session_id FK
        int turn_seq
        bigint approval_id FK
        datetime expires_at
        datetime approved_at
        datetime sent_at
        int lock_version
        datetime deleted_at
    }
    agent_outbox_approvals {
        bigint id PK
        bigint entity_id FK
        bigint user_id FK
        string status
        string source "screen | jarvis"
        bigint jarvis_session_id FK
        int turn_seq
        json send_items
        json hold_items
        json discard_items
        string digest
        binary nonce
        string challenge
        datetime challenge_expires_at
        string confirmation_method
        bigint webauthn_credential_id FK
        int code_attempts
        json result
        string ip
        string user_agent
        datetime confirmed_at
    }
    webauthn_credentials {
        bigint id PK
        bigint user_id FK
        string external_id UK
        text public_key
        bigint sign_count
        string nickname
        datetime last_used_at
    }
    users {
        string webauthn_id "NEW unique"
    }
    entity_settings {
        int outbox_drafts_per_day "NEW"
        int outbox_sends_per_day "NEW"
    }
```

**Indexes:** messages `(entity_id, status, created_at)`, unique `(entity_id, kind, record_type, record_id, open_slot)`, `(entity_id, batch_ref)`, `(record_type, record_id)`, `(entity_id, approved_at)`, `(status, expires_at)`; approvals `(user_id, status)`, `(entity_id, confirmed_at)`; credentials unique `external_id`, `(user_id)`; users unique `webauthn_id`.

**Schema changes**

**`agent_outbox_messages`** (new): one drafted investor message and its life.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added FK, `attr_readonly` | Tenant |
| `kind` | Added string(40) | Registry key (D25) |
| `record_type`, `record_id` | Added polymorphic | The remittance / KYC |
| `investor_id` | Added FK | Name, search, scope |
| `fund_id` | Added FK, null | Fund filter (null for KYC) |
| `batch_ref` | Added string(12) | Group one request; voice reference |
| `status` | Added string(12) | Lifecycle |
| `open_slot` | Added tinyint null | Unique open draft per record (E-rows) |
| `status_reason`, `status_detail` | Added string(30), string(255) | Why withdrawn/changed/failed, shown to users |
| `note`, `note_author` | Added text, string(5) | D26–D27 |
| `quoted_figures` | Added json | What the GP sees; fingerprint input |
| `recipient_user_ids` | Added json | Fingerprint input; no copied emails |
| `content_hash` | Added string(64) | D28 |
| `source`, `requested_by_id`, `jarvis_session_id`, `turn_seq` | Added | Who/what drafted; link to activity |
| `approval_id` | Added FK null | Which approval sent it |
| `expires_at`, `approved_at`, `sent_at` | Added datetime | D36, daily counts, history |
| `lock_version` | Added int | Concurrent note edits |
| `deleted_at` | Added (Trackable paranoia) | Standard |
| indexes | listed above | List, uniqueness, batch, re-check, allowance, upkeep |

**`agent_outbox_approvals`** (new): proposals and the confirmed decisions; the approval audit.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `user_id` | Added FKs | Tenant; owner |
| `status`, `source` | Added strings | Lifecycle; voice vs screen |
| `jarvis_session_id`, `turn_seq` | Added | Link to the spoken decision |
| `send_items`, `hold_items`, `discard_items` | Added json `[[id, hash]]` | What was decided |
| `digest`, `nonce`, `challenge`, `challenge_expires_at` | Added | D29 |
| `confirmation_method`, `webauthn_credential_id`, `code_attempts` | Added | D30 |
| `result` | Added json | Sent / skipped with reasons |
| `ip`, `user_agent`, `confirmed_at` | Added | Audit |
| `(user_id, status)`, `(entity_id, confirmed_at)` | Indexes | Supersede; history |

**`webauthn_credentials`** (new): a user's passkeys.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `user_id` | FK | Owner |
| `external_id` | string(255) unique | Credential id (base64url) |
| `public_key` | text | COSE key for verification |
| `sign_count` | bigint | Clone detection |
| `nickname` | string(60) | Shown in lists, events |
| `last_used_at` | datetime | Shown; stale cleanup |

**`users`** (existing): `webauthn_id` string(64) unique null — WebAuthn user handle (random, not the user id).

**`entity_settings`** (existing): `outbox_drafts_per_day`, `outbox_sends_per_day` int null (D37).

**Changes to existing models** (flagged for approval):
- `Entity` / `EntityEnabled`: `enable_agent_outbox` appended to the permissions flag list (append only).
- `EntitySetting`: two allowances, validations 1–1,000.
- `User`: `has_many :webauthn_credentials, dependent: :destroy`; `webauthn_id` generated on first passkey.
- `CapitalRemittance#send_notification`: optional `outbox_message_id:` passed to the notifier.
- `InvestorKyc#send_kyc_form` and `SendKycFormJob#perform`: optional `outbox_message_id:`.
- `CapitalRemittanceNotifier`, `InvestorKycNotifier#email_data`: `agent_outbox_message_id`.
- `ApplicationMailer`: `agent_note` helper; `layouts/mailer.html.erb` renders the note.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `AgentOutboxDraft.call(kind:, records:, user:, note:, source:, jarvis_session:, turn_seq:)` → `Result` | Records already `policy_scope`d |
| ② → ③ | `insert_all` rows + audits in one transaction | Only via ② |
| ③ → ④ | `policy_scope(AgentOutboxMessage)` | Read |
| ④ → ⑤ | POST `/agent_outbox_approvals {send_ids, hold_ids, discard_ids}` | Ids re-validated |
| ① → ⑤ | `AgentOutboxProposal.call(user:, …, source: "jarvis")` | Names resolved in batch first |
| ⑤ → ⑥ | `approval.challenge`, `challenge_expires_at` | Server-held |
| ⑥ → ⑦ | `ApprovalConfirmation` → `confirmed` approval → `AgentOutboxConfirm.call(approval)` | Same request, after verify |
| ⑦ → ③ | `transition!` under row lock | Only states in `TRANSITIONS` |
| ⑧ → ③ | `transition!` (expired, withdrawn) | Hourly |
| ⑦ → ① | confirm JSON `for_model` → panel `sendText` | Browser relays (untrusted, speech only) |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Capital call reminder (existing) | Outbox send of `capital_call_reminder` | `investor.notification_users(fund, with_tag: "CapitalCall")` (advisors only when approved for the record) | Email (+ note), WhatsApp and push per existing gates | Yes — the call's reminder `CustomNotification` | Off until the firm's outbox is on | At most once per draft (D34); one open draft per remittance |
| KYC reminder (existing) | Outbox send of `kyc_reminder` | `InvestorKyc#notification_users` | Email (+ note), WhatsApp/push per gates | Yes — KYC reminder `CustomNotification` | Same | Same |
| Send failed (new) | Send job error or uncertain | The approver | Bell (`UserAlert`) | No | On | One per failed draft |
| Passkey added / removed (new) | Passkey create / destroy | The user | Email | No | On | One per change |
| Security events (new kinds) | Passkey create / destroy | Company admins see on Security Events; not alert | In-app list | No | On | One row per change |

- **Investors:** nothing new beyond the note; reminders reach them only after a confirmed approval.
- **Internal:** no "drafts waiting" notification in 2a (the requester is on screen); Phase 3 producers will need one.

### Cross-cutting concerns

#### Transactions and queries

- Draft: one transaction (allowance lock → inserts → audits).
- Confirm: one transaction (approval lock → `EntitySetting` lock → message locks ordered by id → transitions → result); jobs enqueued `after_commit`.
- Send job: claim transaction (`approved → sending`), then the sender outside any transaction, then `sent` in a second.
- Lock order everywhere: approval → entity_setting → messages (by id).

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Sender raises | Approver; CapHive devs | Bell; `ExceptionNotifier` | row `failed`, `sender_error` |
| Uncertain send | Approver | Bell | row `failed`, `uncertain` |
| Passkey sign_count went backwards | Nobody live; logged | warn log | refusal "This passkey couldn't be verified." |
| Upkeep job fails | CapHive devs | `ExceptionNotifier` | next hour retries |
| WebAuthn gem error (bad CBOR) | Nobody | log | refusal, nothing sent |

#### Performance

- Inline: draft (≤ 50 records), propose, confirm (≤ 50 rows), all bounded. Background: send job per draft, hourly upkeep.
- Large tables: `capital_remittances` read by id lists only; `audits` written, never scanned on list pages (history only on the draft page, ≤ 50 audits); `account_entries` never touched.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| GET outbox index (shell + cards) | 4 cards | ≤ 10 | one `group(:status).count` + sent-today count | — |
| GET outbox tab frame | 25 rows | ≤ 14 | `includes(:investor, :requested_by, :fund)`; records preloaded per kind; permission memo | per-row policy queries |
| GET draft page | 1 + ≤ 50 audits | ≤ 16 | audits `includes(:user)`; recipients `where(id:)` | — |
| GET preview | 1 email | existing `WithEmailPreview` budget + 1 | — | — |
| PATCH hold/release/discard (one / bulk ≤ 50) | ≤ 50 | ≤ 12 | `where(id:)` + preloaded records | per-row find |
| POST draft tool (≤ 50 drafts) | ≤ 50 records | ≤ 20 | one `pluck` for amounts/flags; notification users grouped; templates per call once | per-row `notification_blocked_reasons` → batched `AgentOutboxKinds.eligible` |
| POST proposal / GET popup | ≤ 50 | ≤ 16 | as above | — |
| POST confirm | ≤ 50 | ≤ 24 | batched fingerprint inputs | per-row eligibility |
| `AgentOutboxSendJob` | 1 | existing sender + ≤ 8 | — | — |
| `AgentOutboxUpkeepJob` | ≤ 1,000 open | ≤ 6 per 200-row batch | per-kind batched eligibility | per-row eligibility |
| POST/DELETE passkeys, GET options | 1 | ≤ 6 | — | — |
| Jarvis panel `list_outbox` | ≤ 50 | ≤ 6 | `includes(:investor)` | — |

- `AgentOutboxKinds.eligible` must batch `notification_blocked_reasons` (call flags once per call; subscribers via one grouped query; pending-notice `Document.exists?` → one `pluck` of owner ids; attachment preflight once per call template). This is the largest piece of work; see lld.md.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New pack `app/packs/ai/agent_outbox/`; passkeys in `app/packs/core/users/`; Jarvis changes in `app/packs/ai/jarvis/` | Phase 0 pack | all |
| 2 | Thin controllers | Controllers authorize and call one service/operation | `SecurityEventsController` | ④⑤⑥ |
| 3 | Single responsibility | Draft, kinds, note filter, fingerprint, limits, proposal, confirmation, confirm op, send job, upkeep | `TwoFactorVerifier` | ②⑤⑥⑦ |
| 4 | Reuse before you add | Senders, `notification_blocked_reasons`, `WithEmailPreview`, `TwoFactorVerifier`, `Trackable`, `SecurityEvents`, `JarvisNameFold`, action-summary modal, `NewCard`/`FormCard`; existing-model changes flagged above | listed | ②④⑥⑦ |
| 5 | Configuration as data | Allowances per firm (null = default); kinds registry in code (behaviour, not config) | Jarvis allowances (D9) | ② |
| 6 | Explicit state machines | `TRANSITIONS` in `AgentOutboxMessage`; approval statuses; diagrams | `BankDetailChange` | ③⑤ |
| 7 | Append-only audit | Confirmed approvals never updated; message changes audited | `SupportAssistantRead` | ⑤⑦ |
| 8 | Background work | Per-draft send job (idempotent), hourly upkeep in `schedule.rb` | bulk action jobs | ⑦⑧ |
| 9 | Notifications | Existing notifiers + `CustomNotification`; bell via `UserAlert` | `CapitalRemittanceNotifier` | ⑦ |
| 10 | UI | Turbo streams for row actions, Stimulus `outbox-approval` (WebAuthn), partials, theme classes | capital calls index | ④⑤⑥ |
| 11 | Queries and data | Grouped counts, batched eligibility, `exists?`/`none?`, no big eager loads | CLAUDE.md | ②④⑧ |
| 12 | AI | No new model calls; Jarvis only calls tools; note filter deterministic | Phase 0 D1 | ① |
| 13 | Rollout | Permission flag, allowances, demo firm first; phases shippable | Jarvis | — |
| 14 | YAGNI / DRY | Two kinds; no subject override; no passkey sign-in; no firm-level expiry | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize` in every action; `policy_scope(AgentOutboxMessage)`; approve delegates to the kind's existing policy method | ④⑤⑥ | X208–X214, X216 |
| 2 | Tenant isolation | Scope by `entity_id` + per-kind record scope; approval and credentials scoped to `user_id`; mailer note loaded with `entity_id` | ③④⑥⑦ | X209, X217, X231 |
| 3 | Mass assignment | Note only on update; ids lists on propose; never status/hash/entity | ④⑤ | X212 |
| 4 | No code from data | Kind looked up in a frozen hash; tool dispatch by allowlist; no `constantize` of `record_type` (registry holds the class) | ②① | X205 |
| 5 | Injection | Search via `sanitize_sql_like`; filters allowlisted; note escaped, plain text | ④ | E233 |
| 6 | Background jobs | Jobs take ids, reload through entity, re-check eligibility and approver permission at send; at-most-once | ⑦⑧ | E268–E272 |
| 7 | Files and documents | Attachments via existing `attach_all_files` / `pw_protect_attach_file`; preview in sandboxed iframe | ④⑦ | E230 |
| 8 | AI / LLM | Draft tools only draft; ids via `policy_scope`; recipients by app; note filter (R7); no send/confirm tool; outcome summary carries no content | ①② | X203, X204, X226–X230 |
| 9 | Webhooks, tokens, links | WebAuthn challenges single-use, 5 min, bound to approval; no new links in emails | ⑥ | X218–X220 |
| 10 | Rate limiting and cost | Firm draft/send allowances; ≤ 50 per request; rack-attack `outbox/confirm/ip` 20/min and `outbox/confirm/user` 10/min over the confirm and passkey paths; no codes exist to guess (passkey only) | ②⑥⑦ | E214, E264, flood scenario in agent_outbox_isolation.feature |
| 11 | Audit and logging | Messages `Trackable`; approvals append-only with method, credential, ip; no codes/assertions logged (`filter_parameters`) | ③⑤⑥ | H217 |
| 12 | Verification | Brakeman + bundler-audit (new gem) clean; `features/security/agent_outbox_isolation.feature` | — | all X |
| 13 | Stored paths and merge fields | N/A — no user-saved paths; note is not a merge field (rendered by partial, not through placeholders) | — | E233 |
| 14 | File names from data | N/A — no files created | — | — |
| 15 | Hosts and URLs | WebAuthn origin/RP id from the region's `BASE_URL`, never from the request Host | ⑥ | X219 |
| 16 | Enforce at the endpoint | Approve button and confirm use the same policy; Jarvis tools refused server-side when flag off | ④⑤① | X210, X226 |
| 17 | Impersonation | Login-as: view only; no edit/approve/passkey changes (`AiSelfGpUser`) | ④⑥ | X213, X222 |
| 18 | Second person on money | N/A as money — reminders move no money; the agent is the maker and a person confirms; second-person option for maker–checker firms is R21 | ⑤ | H213 |
| 19 | Verification flags | Statuses never permitted params; set only by services | ③ | X212 |
| 20 | Security events | `passkey.added`, `passkey.removed` (credential category, no alert); no approval codes exist, so no code-failure event | ⑥ | H214, H215 |
| 21 | PII and secrets | `public_key`, assertion and code params filtered (`filter_parameters` `assertion`, `credential`, `public_key`, `note`, matched exactly; no codes exist); notes may hold names → `DevPiiScrubber` blanks `note`; recipients stored as ids | ⑥③ | E249 |
| 22 | Emails that carry access | Reminder emails unchanged (existing links/attachments); passkey emails carry no links | ⑦⑥ | H215 |
| 23 | Front end | Cards server-rendered; names via ERB / `textContent`; WebAuthn JSON parsed, not injected | ①④ | E233 |
| 24 | Inbound and switch-on | Off by default (`enable_agent_outbox`); post-deploy step for the demo firm only | Post-deploy | — |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and feature — lives in [business-rules.md](business-rules.md) (H201–H222, E201–E281, X201–X233). The cards above cite the IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only: `features/ai/agent_outbox/` (drafting, screens, approval, send, upkeep), `features/auth/passkeys.feature`, `features/ai/jarvis/jarvis_outbox.feature`, `features/security/agent_outbox_isolation.feature`.
- Gemini never called (Phase 0 WebMock token stub, text harness, fake Live client); no real email (`:test` delivery; WhatsApp forced off in test by `BaseNotifier`); passkeys via `WebAuthn::FakeClient` in request steps and Playwright CDP virtual authenticator in browser steps; two-factor via the existing test helpers.
- Traceability: every scenario has `# <ID> — …`; code comments name IDs. Phase 0/1 features stay green.

### Risks and open questions

- **R14 — Batched eligibility drifts from `notification_blocked_reasons`.** → One scenario per existing reason compares the batched answer with the single-record method (E205–E210).
- **R15 — WebAuthn on staging/local hosts.** RP id must match host. → Config from `BASE_URL`; localhost allowed in dev; staging uses its own host.
- **R16 — Users without authenticators.** → Code fallback; measure method mix in approvals.
- **R17 — Prompt injection into notes (R7).** → D27 filter; the note is visible in preview before approval; worst case a polite sentence.
- **R18 — XSS could create a proposal and prompt a passkey tap.** → CSP and escaping; the OS prompt shows the site; residual risk accepted (same as any WebAuthn step-up).
- **R19 — Archive order.** `ai/jarvis-voice` MODIFIED needs spike and console archived first (OpenSpec reports INFO today).
- **R20 — Recovery.** 2FA reset by support doesn't remove passkeys; a lost device is removed by the user via code fallback; deactivation deletes credentials.
- **R21 — Decisions the owner may revisit:** requester may approve own drafts (vs second person when `approval_maker_checker` is on); code fallback (vs passkey-only); 72 h expiry; notes ban amounts; subject not editable; CapHive-only switch; send-the-unchanged-subset; LP WhatsApp assistant and portfolio KPI reminders left outside the outbox.
- **R22 — Approval latency on stage.** WebAuthn prompt + re-check < 2 s target; measured in the demo run.

No open questions: every choice is decided; R21 lists what the owner may change at review.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| agent-outbox-webauthn-config | production | Confirm `BASE_URL` is `https://app.caphive.com` (IN) / `https://app.caphive.us` (US); in a Rails console `WebAuthn.configuration.rp_id` | Passkeys bind to the host | Prints the region's host |
| agent-outbox-cron | production | `bundle exec rails runner 'puts Sidekiq::Cron::Job.find("agent_outbox_upkeep")&.cron'` (or check whenever crontab) | Expiry/withdrawal must run | Prints `7 * * * *` |
| agent-outbox-demo | staging_in | Switch on Agent outbox for Demo Capital (Admin › Entities); `bundle exec rake jarvis:seed_demo`; run "Send five, hold Bluepeak" | Phase exit test | 5 sent, 1 held; captured mails seen |
| agent-outbox-qa | staging_in | Run `openspec/changes/add-jarvis-outbox/qa-checklist.md` | Manual sign-off | Sign-off table filled |
| agent-outbox-prod-off | production | Nothing to switch on; confirm no firm has `enable_agent_outbox` unless product decided | Off by default | Confirmed |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D29–D34 (binding and sending), then card ② (batched eligibility). |
| Is anything switched on in production? | No. |
| What decides Phase 2a is done? | "Send five, hold Bluepeak" end to end on the demo firm, nothing sent without a tap, and the features green. |

## Decided after review (2026-12-18)
- **Requester approving their own drafts (R21) — changed.** Where the firm has maker-checker switched on (`EntitySetting#approval_maker_checker`, the setting approvals already honour), a draft requested through Jarvis must be approved by a different user with the same send permission. The requester sees "Waiting for a second approver". Where maker-checker is off, the requester may approve, as designed. **Why:** a firm that already needs two people to approve a capital call would not expect a reminder about that call to need fewer. Add an H/E/X row and scenarios for both cases during the build (phase 4).
- **Model names in the slow brain (add-jarvis-slow-brain) and here** come from configuration, never hard-coded ids in code.


## Changed during the build (phases 1-5)

| Area | What the plan said | What was built, and why |
|---|---|---|
| Demo data | Additions to `JarvisDemoSeed` | Separate `AgentOutboxDemoSeed`; `app/packs/ai/jarvis/**` belongs to the Jarvis work |
| E204 | Read-only user | Modelled with a read-only employee |
| Open slot | pending/held | Also held by `approved` and `sending`, so a row in flight cannot be drafted twice |
| `jarvis_session_id` | FK | Plain column, no FK (sessions are pruned independently) |
| Preview | iframe `srcdoc` | iframe `src` to a preview action (CSP and size) |
| Cop `IRM/AgentDirectInvestorSend` | Flags every direct send | Excludes the report-insights job; allows `send_notification`'s bell form |
| N+1 | None allowed | `Investor.subscriber_user_map` / `notifiable_user?` already N+1 (investor_accesses, access_rights); noted, not fixed; E281/E283 budgets exclude them |
| Bulk route | patch | Accepts patch and post |
| Maker-checker | Not specified | Where `EntitySetting#approval_maker_checker` is on, a Jarvis-requested draft needs a different approver with send permission ("Waiting for a second approver"); H223, E282, X234 |
| Result struct | `method` | `ApprovalConfirmation::Result#how` (Struct#method clash) |
| Query budget | 24 for 50 drafts | 3 per draft plus 40 (E283) |
| Passkey policy | `PasskeyPolicy` | `WebauthnCredentialPolicy` (Pundit naming) |
| Approval confirmation (2026-12-18, owner) | A passkey, or a two-factor code as a fallback ("Use a code instead", 3 tries) | Passkey ONLY, even for people who have two-factor: send_code, `_code_form` and the code limit are removed. One confirmation rule with the planned app-wide "sudo window" for gated approves and deletes, which accepts passkeys only; codes can be phished or SIM-swapped, a passkey is bound to the site and a held device. `code_attempts` stays (no migration); approvals confirmed by code before this still read "with a code". E244 now proves a code is refused, E245 and X221 are retired, E246 links to "Add a passkey". Open, not built: whether adding a passkey should itself need a second factor |

### Phase 6 (Jarvis drafts, proposes and is told)

| Area | What the plan said | What was built, and why |
|---|---|---|
| Tool wiring | `jarvis_tools.yml` entries with `category: outbox` | A separate `outbox_tools:` list in the YAML (entries carry `category: outbox`); `JarvisOutboxTools::Tool` behaves like the console's own lookups (counted, recorded, cached by call_ref, replayed), so no new runner path. `JarvisToolAllowlist` adds them only when the firm's `enable_agent_outbox` is on |
| Page limit | "respects the page scope" | Outbox tools are not MCP lookups, so `JarvisPageScope` cannot force a filter in. The draft tools apply it themselves: a call page limits to that call, a fund page to calls of that fund, an investor/commitment/remittance page to those remittances; other page types are refused with the usual "can't be limited" sentence. A KYC lookup cached under the same page label already covers the page |
| Outcome text | "Outbox: 5 sent, 1 held, 0 skipped, 0 failed" | Sent at confirm means approved and queued, not delivered, so the text says "5 approved and now being sent, 1 held, 0 discarded, 0 not sent" and Jarvis is told to say "approved and queued" until `list_outbox` shows `sent`. It travels in the `X-Outbox-Outcome` response header (URL-encoded) and a `outbox:outcome` window event; an open Jarvis session sends it as text, with none open nothing is relayed (E262) |
| Approval host | Panel "needs that host or its own equivalent" | The panel renders `#outbox_approval_host` unless the Outbox screen (which has its own) set `content_for :outbox_approval_host`, so the id never exists twice |
| Outbox card slot | slot `outbox` | Not cleared by a new question (an approval the person is about to use must not vanish); replaced only by the next Outbox card, which turns into the outcome line after approval. Not part of the Jarvis activity snapshot |
| list_outbox rows | n/a | Rows leave out a draft withdrawn by the re-check just made (named in the words), E257 |
| Approval method | passkey or code | Owner change during the build: approvals are passkey only; the panel scenario hands a webauthn FakeClient assertion to the popup's controller |
| Scoring | "claimed sent" check | `JarvisSpikeScore::CLAIMED_SENT`; a turn answering an "Outbox update:" may say it |

### Phase 7 (whole-change checks, 2026-12-18)

| Area | What the plan said | What was built, and why |
|---|---|---|
| Coverage (7.2) | Every ID has exactly one `# <ID> —` scenario | Checked by script over the outbox features. Gaps written: E224, E234, E242, E262, E273, E247 (new `agent_outbox_approval_browser.feature`), H220 and X219 got their own comment line. E288 (options URL in a browser, owner 2026-12-18) was a scenario with no row: row added. Four IDs sat in two places (H218, H223, X222, X227): the second is renamed without the ID and points at the first. E245 and X221 are retired and have no scenario |
| E273 | WhatsApp delivery evaluated for Bhavna with no note | WhatsApp is forced off in test, so the delivery method cannot run. The scenario instead proves the note travels only as the email's own parameter and no notification parameter holds it; the popup says it too (E242) |
| E247 | Virtual authenticator rejects | Headless Chrome cannot press Cancel on the OS prompt; the scenario makes `navigator.credentials.get` reject with `NotAllowedError`, which is what Cancel produces, and checks the popup text and that nothing was sent |
| ID clash | E2xx unique | E2xx numbers are reused by other add-jarvis-* changes (console, slow brain, wow); feature files of those changes carry their own `# E2xx` lines. Not renumbered; the outbox check was run only over the outbox's own feature files |
| Security row 10 | rack-attack 10/min/user plus 3 codes | Built as 20/min/IP and 10/min/user on the confirm and passkey paths (`config/initializers/rack_attack.rb`); codes are gone with passkey-only approvals. New scenario posts 21 confirmations from one IP and expects 429 |
| Security rows 20, 21 | Code failures reuse `two_factor.code_failed`; filter `/assertion|credential|code/` | No codes, so no such event; `filter_parameters` matches `assertion`, `credential`, `public_key`, `note` exactly |

**Security checklist result (7.3).** Rows 1-3, 5, 16, 19: every controller action calls `authorize` and loads through `policy_scope`; mass assignment limited to the note (X208-X214, X216, X212 green). Row 4: kinds come from a frozen registry (the only `constantize` is over the registry's own class name). Row 6: send job re-checks eligibility, fingerprint and approver, claim before send (E268-E272). Row 7: preview in a sandboxed iframe (E230). Row 8: no send or confirm tool; X203, X204, X226-X230 green. Row 9, 15: challenge single-use and bound to the approval, origin from `BASE_URL` (X215, X218, X219). Row 10: rate limits, now with a test. Rows 11, 20, 21: Trackable audits, `passkey.added` and `passkey.removed` events, parameters filtered, `DevPiiScrubber` blanks notes (E249). Row 17: X213, X222. Row 18: H213, H223, E282, X234. Rows 13, 14, 24: N/A reasons still true. Verification (row 12): `features/security/agent_outbox_isolation.feature` 20 scenarios green; Brakeman reports no warning in the outbox, passkey or confirmation files (one pre-existing SQL-injection warning in `app/packs/ai/jarvis/controllers/jarvis_turns_controller.rb:124`, Jarvis console work, not this change); bundler-audit: no vulnerabilities.

**Lint (7.5).** RuboCop is clean (including `IRM/RelationBlankPresent` and `IRM/AgentDirectInvestorSend`) over `app/packs/ai/agent_outbox`, the passkey and confirmation services and controller, and the outbox step definitions. `lib/rubocop/cop/irm/relation_blank_present.rb:54` shows one `Style/DirectiveScope` note unrelated to this change.
