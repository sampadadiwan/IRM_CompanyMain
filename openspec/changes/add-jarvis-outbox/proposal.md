# Jarvis Outbox (Phase 2a) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [LLD](lld.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Builds on:** Phase 0 [`add-jarvis-voice-spike`](../add-jarvis-voice-spike/proposal.md) (built) and Phase 1 [`add-jarvis-console`](../add-jarvis-console/proposal.md) (being built; treated as existing). Roadmap: [Jarvis design note](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.5, §3, §4.2, §5 row 2a, FAQ "What stops Jarvis sending an email by mishearing?".

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Jarvis can only look things up. A GP who hears "seven LPs are late on Call 4" must leave Jarvis, open each remittance and click **Send Reminder** seven times.
- The roadmap's demo moment is **"Send five, hold Bluepeak"** — and the promise that nothing reaches an investor without a person's tap.
- Speech is misheard and the browser can be tampered with. A spoken "send" must never be enough: the decision must be confirmed by the person, on screen, and checked by the server against exactly what they saw.
- Today no AI agent writes to investors. KYC, e-sign, data-quality, cash-flow, deal and RTA agents email **GP staff**; the portfolio agent emails **portfolio companies**; the LP WhatsApp assistant **replies** to an investor's own question. So this is the moment to set the rule before any agent starts: **agents draft, people send.**

```mermaid
flowchart LR
    A["Jarvis hears<br/>'remind the late LPs'"] --> B{"Today"}
    B --> C["Says it can only read"]
    C --> D["GP opens 7 remittances,<br/>clicks Send 7 times"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class D manual
```

---

## What Changes

- A new **Outbox** screen: every investor message an agent drafts waits there until a GP approves it.
- Jarvis gains **draft** abilities (capital call reminders, KYC reminders). It still has **no send ability** of any kind.
- Jarvis can read the drafts out and **propose** a decision by voice ("send five, hold Bluepeak"). The proposal appears on screen; only a tap confirmed with the GP's **passkey** (Touch ID, Windows Hello, a security key) — or their existing **two-factor code** if they have no passkey — sends anything.
- Just before sending, CapHive re-checks every draft: the figures, the recipients, the template and whether the reminder is still needed. A draft that changed is not sent; the rest go.
- Emails go out through the **existing** reminder emails and templates, with an optional short note written by Jarvis or the GP.
- Drafts nobody decides on expire after 72 hours. Drafts that stop being needed (the LP paid) are withdrawn automatically.
- New **Passkeys** section in My profile to add or remove a passkey.
- Off for every firm until CapHive switches it on; daily limits per firm.
- **Not breaking:** every existing Send Reminder button keeps working exactly as today.

### Key concepts

```mermaid
flowchart TB
    subgraph DRAFT["Drafting (agent)"]
        J["Jarvis"] --> B["Batch<br/>7 drafts"]
        B --> M["Draft<br/>one LP, one reminder"]
        M --> N["Note<br/>optional short text"]
    end
    subgraph DECIDE["Deciding (person)"]
        P["Proposal<br/>send 5, hold 1"] --> C["Confirmation<br/>passkey or code"]
    end
    subgraph SEND["Sending (CapHive)"]
        R["Re-check<br/>figures, recipients"] --> S["Existing reminder email"]
    end
    M --> P
    C --> R
```

| Concept | What it means for you | Example |
|---|---|---|
| Outbox | The screen where drafted investor messages wait | 6 pending, 1 held |
| Draft | One message to one investor about one record, not sent | Reminder to Arora Holdings, Call 4, ₹62,00,000.00 outstanding |
| Kind | What the draft is; always an email the app already sends | Capital call reminder · KYC reminder |
| Batch | The drafts made by one request | "Call 4 reminders" — 7 drafts |
| Note | Optional plain text above the firm's template, max 600 characters | "We'd be grateful if you could arrange this week." |
| Hold | Keep the draft, don't send it now | Bluepeak held |
| Discard | Throw the draft away | Duplicate KYC reminder discarded |
| Withdrawn | CapHive removed the draft because it's no longer needed | Nair Family Trust paid at 08:12 |
| Expired | Nobody decided within 72 hours | Drafted Dec 18, expired Dec 21 |
| Proposal | A decision waiting for confirmation — from voice or from ticking rows | Send 5, hold 1 |
| Confirmation | The tap that proves it is you: passkey, or a two-factor code | Touch ID ✓ |
| Passkey | A sign-in key held by your laptop or phone, unlocked by fingerprint/face/PIN | "MacBook Touch ID" |
| Re-check | CapHive compares each draft with what you saw before sending | Outstanding still ₹62,00,000.00 ✓ |

#### Draft

- **What:** a reminder CapHive already knows how to send, addressed by CapHive (never by the AI) to the investor's contacts subscribed to that kind of notice.
- **Why:** the AI chooses *who needs a reminder*; the app decides *what the email says and who gets it*.
- **Not covered:** free-form emails, new templates, emails to non-investors.
- **Example:** Bhavna Shah, Call 4, ₹28,00,000.00 outstanding, due Dec 06, 2026, to 2 contacts.

#### Note

- **What:** a short paragraph shown above the firm's usual reminder text.
- **Why:** a personal touch without letting the AI rewrite the email.
- **Rules:** plain text, ≤ 600 characters, **no links, email addresses, phone numbers, bank details or amounts** — figures in the email always come from CapHive's records.
- **Example refused:** "Please pay ₹62 lakh to account 50100234567890" → "Notes cannot contain amounts or bank details."

#### Confirmation

- **What:** a passkey tap, or the two-factor code you already use to sign in.
- **Why:** proves a person is present and agrees to **this exact list** of drafts; a voice or a tampered browser cannot produce it.
- **Not covered:** a typed password, a click alone, a voice "yes".
- **Example:** Meera taps Touch ID; CapHive checks the tap was made for her proposal of 5 drafts.

### Flow Diagram

*Sending reminders for an overdue call — before and after.*

```mermaid
flowchart LR
    A["GP sees 7 late LPs"] --> B["Opens a remittance"] --> C["Clicks Send Reminder"] --> D{"More?"}
    D -- "yes" --> B
    D -- "no" --> E["Done"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["GP asks Jarvis:<br/>remind the late LPs"] --> B["Jarvis drafts 7<br/>into the Outbox"]
    B --> C["GP: send five,<br/>hold Bluepeak"]
    C --> D["Proposal on screen"]
    D --> E{"Passkey tap?"}
    E -- "no" --> F["Nothing sent"]
    E -- "yes" --> G["Re-check each draft"]
    G --> H["5 reminders sent<br/>Bluepeak held"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D,E,G new
```

*Who can stop a message — before and after (unchanged buttons stay unchanged).*

```mermaid
flowchart LR
    A["Send Reminder button"] --> B["Email sent at once"]
```

```mermaid
flowchart LR
    A["Send Reminder button<br/>(unchanged)"] --> B["Email sent at once"]
    C["Agent draft"] --> D["Outbox"] --> E["GP confirms"] --> F["Email sent"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D,E,F new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Sam | CapHive super admin | Switches the Outbox on for Demo Capital |
| Meera Iyer | GP, can send capital call reminders | Adds a passkey; asks Jarvis; approves |
| Arjun Rao | Company admin | Reviews the Outbox later; discards a stale KYC draft |
| Kiran Shah | GP, read-only on remittances | Sees drafts but cannot approve them |
| Nair Family Trust | Investor | Pays during the morning; its draft is withdrawn |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Jarvis on (Phase 0/1)"]
        Z2["Call 4 notices sent;<br/>reminder template set"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Sam switches<br/>Outbox on"] --> A2["A2 Meera adds<br/>a passkey"]
        A2 --> A3{"A3 Passkey<br/>works?"}
        A3 -- "no" --> A4["A4 Uses two-factor<br/>code instead"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 'Remind the late<br/>LPs on Call 4'"] --> B2["B2 7 drafts"]
        B2 --> B3["B3 'Read them out'"]
        B3 --> B4["B4 'Send five,<br/>hold Bluepeak'"]
        B4 --> B5{"B5 Tap<br/>Approve + Touch ID"}
        B5 -- "cancel" --> B4
        B5 -- "yes" --> B6["B6 Re-check"]
        B6 --> B7["B7 5 sent, 1 held"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Nair pays:<br/>draft withdrawn"]
        C2["C2 Held draft<br/>approved Monday"]
        C3["C3 Untouched drafts<br/>expire at 72 h"]
    end
    P0 --> A1
    A3 -- "yes" --> B1
    A4 --> B1
    B2 -.-> C1
    B7 --> C2
    B7 --> C3
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4,B5,B6,B7 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Jarvis on for the firm | Drafting by voice | Admin › Entities › Permissions › Jarvis (Phase 0) |
| Call notices already sent | A reminder follows a notice | Capital call › Send notices |
| Reminder template | The email text the investor receives | Capital call › Notifications (existing) |
| Contacts subscribed to "Capital Call" | Who receives it | Investor › Access (existing) |
| Two-factor or a passkey | To confirm sending | My profile |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Sam | Admin › Entities › Demo Capital › Permissions | Ticks **Agent outbox**; leaves daily limits blank (defaults 200/200) | Saves the switch | "Entity was successfully updated." |
| A2 | Meera | My profile › Passkeys › **Add a passkey** | Names it "MacBook Touch ID", touches the sensor | Stores the public key; records a security event; emails Meera | "Passkey added." and a row "MacBook Touch ID · added Dec 18, 2026" |
| A3 | Meera | — | — | — | — |
| A4 | Meera (no passkey) | — | Skips A2 | Her WhatsApp two-factor is used at approval | Approval button reads "Approve with code" |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Jarvis panel (Alt+J) | "Draft reminders for everyone late on Call 4" | Jarvis finds Call 4, asks CapHive to draft; CapHive picks the 7 remittances with money outstanding that Meera may send for | Jarvis: "I've put seven reminders in the outbox. Nothing is sent yet." |
| B2 | — | Panel | — | Draws the batch card from the server | Card "Call 4 reminders · 7 drafts · ₹4,20,00,000.00" |
| B3 | Meera | Panel | "Read them out" | Jarvis reads the stored drafts | Names and amounts spoken; table on screen |
| B4 | Meera | Panel | "Send five, hold Bluepeak" | CapHive records a **proposal**: 5 to send, Bluepeak to hold; nothing changes in the outbox | Approval card with 5 ticked, Bluepeak "Hold"; Jarvis: "It's on your screen — tap Approve to send." |
| B5 | Meera | Approval card › **Approve and send 5** | Clicks; Touch ID prompt; touches sensor | Verifies the passkey tap was made for this proposal | Spinner "Checking…" |
| B6 | — | — | — | Re-checks each draft's figures, contacts and template | — |
| B7 | — | — | — | Queues the 5 existing reminder emails; holds Bluepeak | "5 reminders sent · 1 held." Jarvis: "Done — five sent, Bluepeak is held." |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Nair Family Trust | — | Pays ₹50,00,000.00 at 08:12 | Next re-check marks its draft **Withdrawn — paid** | Outbox › Other: "Withdrawn · Paid in full" |
| C2 | Meera | Outbox › Held › Bluepeak › **Approve** | Confirms with Touch ID on Monday | Re-check, send | "1 reminder sent." |
| C3 | — | — | Nobody acts for 72 h | Draft becomes **Expired** | Outbox › Other: "Expired Dec 21, 2026" |

### What you see

```
┌ Jarvis ─────────────────────────────────────────── ● Listening ─ [End] ┐
│ ┌ Call 4 reminders · Demo Fund II · due Dec 06, 2026 ───────────────┐  │
│ │ ☑ Anil Kulkarni        ₹70,00,000.00   2 contacts                  │  │
│ │ ☑ Arora Holdings       ₹62,00,000.00   1 contact                   │  │
│ │ ☑ Bhavna Shah          ₹28,00,000.00   2 contacts                  │  │
│ │ ☐ Bluepeak Capital   ₹1,10,00,000.00   Hold                        │  │
│ │ ☑ Iyer Ventures        ₹45,00,000.00   1 contact                   │  │
│ │ ☑ Mehta & Sons         ₹55,00,000.00   3 contacts                  │  │
│ │ – Nair Family Trust    withdrawn: paid in full 08:12               │  │
│ │ Send 5 · ₹2,60,00,000.00        Hold 1 · ₹1,10,00,000.00           │  │
│ │                       [ Review ]  [ 🔒 Approve and send 5 ]        │  │
│ └────────────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────────┘
```

- 70 + 62 + 28 + 45 + 55 = ₹260 lakh = ₹2,60,00,000.00 to send.
- 110 lakh held. 260 + 110 = 370 lakh = what is still outstanding after Nair's ₹50 lakh: 420 − 50 = 370 ✓.

```
┌ Approve 5 reminders ─────────────────────────────────────────────── ✕ ┐
│ Immediate Actions                                                      │
│ The following will happen immediately when you click Approve:          │
│ ● (green) 5 reminder emails go to 9 investor contacts                  │
│      Anil Kulkarni, Arora Holdings, Bhavna Shah, Iyer Ventures, Mehta… │
│ ● (amber) Bluepeak Capital is held — it stays in the Outbox            │
│ ● (blue)  2 contacts also get the firm's WhatsApp reminder (no note)   │
│ ● (grey)  Figures are re-checked just before sending                   │
│                         [ Cancel ]  [ 🔒 Approve with passkey ]        │
│                                      Use a code instead                │
└────────────────────────────────────────────────────────────────────────┘
```

### What goes wrong

- **A figure changed between review and tap.** Arora Holdings pays ₹30,00,000.00 at 10:05; Meera taps at 10:06.
  - CapHive's re-check finds outstanding now ₹32,00,000.00 ≠ ₹62,00,000.00 she saw.
  - Arora is **not** sent; the other 4 are.
  - Message: "4 reminders sent. 1 not sent because it changed after you reviewed it: Arora Holdings (outstanding is now ₹32,00,000.00). Review it again in the Outbox."
  - Fix: Meera opens the Outbox, checks the refreshed draft, approves it.
- **Passkey prompt cancelled** → nothing sent; "Approval cancelled. Nothing was sent."
- **No passkey and no two-factor** → "Add a passkey or switch on two-factor in My profile to approve outbox messages."

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch the Outbox on | CapHive super admin | Once per firm |
| 2 | Add a passkey (or have two-factor) | Each approving GP | Once per device |
| 3 | Ask Jarvis to draft | GP | Every time |
| 4 | Say or tick what to send / hold | GP | Every time |
| 5 | Approve with passkey or code | GP | Every time |

---

## User Stories

### US-1: Draft reminders by voice

**As a** GP, **I want** Jarvis to draft reminders for every LP late on a call, **so that** I don't open each remittance.

**Acceptance criteria:**
- "Draft reminders for everyone late on Call 4" creates one draft per remittance with money outstanding that I may send for.
- Jarvis says the count and "Nothing is sent yet."
- An LP who already has an open draft for the same call is skipped and named.
- A call whose notices were never sent gives no drafts: "The call notice has not been sent yet — send it from the capital call first."

### US-2: Decide by voice, confirm by touch

**As a** GP, **I want** to say "send five, hold Bluepeak", **so that** I decide in one sentence.
- The approval card shows exactly what will happen; nothing is sent until I confirm with my passkey or code.
- Saying "yes, send" again does not send.

### US-3: Review on screen

**As a** GP, **I want** an Outbox with preview, note editing, hold and discard, **so that** I can check the exact email.
- Preview shows the real email the first contact will get, including the note.
- Editing the note changes the draft; any open proposal containing it no longer sends it.

### US-4: Only what I saw gets sent

**As a** compliance officer, **I want** sending bound to the exact drafts approved, **so that** a change after approval cannot slip through.
- A changed draft is skipped and named; the rest send.

### US-5: Nothing stale

**As a** GP, **I want** drafts that are no longer needed to disappear, **so that** I never chase an LP who paid.
- Paid / submitted records are withdrawn; undecided drafts expire after 72 hours.

### US-6: Passkeys

**As a** GP, **I want** to add and remove passkeys in My profile, **so that** approving is one touch.
- Adding and removing are recorded on Security Events and emailed to me.

### US-7: Firm control

**As** CapHive, **I want** the Outbox off by default with daily limits per firm, **so that** a runaway loop cannot email every investor.

---

## UI Behavior

### Outbox (company menu › Outbox)

```
┌ Outbox ⓘ ────────────────────────────────────────── [Approve selected] [Actions ▾] ┐
│ [Pending 6] [Held 1] [Sent today 0] [Failed 0]                                      │
│ Pending · Held · Sent · Other                                                       │
│ Fund ▾  Kind ▾  Batch ▾  Requested by ▾  [Search investor]                          │
│ ☐ Investor          Kind              Record        Outstanding     Expires  Note   │
│ ☐ Anil Kulkarni     Capital call rem. Call 4        ₹70,00,000.00   Dec 21   Jarvis │
│ ☐ Arora Holdings    Capital call rem. Call 4        ₹62,00,000.00   Dec 21   —      │
│ ...                                                         [Preview] [⋯]           │
└─────────────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Tabs load lazily; Pending/Held rows have checkboxes; Approve selected opens the approval card for the ticked rows (≤ 50).
- Row ⋯: Preview, Edit note, Hold / Release, Discard (discard confirms in an action-summary popup).
- Hold / Discard update the row and cards without reloading.
- Users without send permission for a record see the row with Approve disabled and a tooltip "You can't send reminders for this remittance."

### Draft page (Outbox › draft)

- Facts: kind, investor, record link, quoted figures, contacts (names, masked emails), channels, requested by, source (Jarvis, turn link), expires.
- Note: shown with "Written by Jarvis" or "Edited by Meera Iyer"; **Edit note** opens a form.
- Email preview: the real rendered reminder for the first contact.
- History: drafted, edited, held, proposals, approval (who, passkey/code), sent / failed.

### Approval card

- Action-summary popup (as above). Buttons: **Approve with passkey** (if the user has one), **Use a code instead** (if two-factor on), otherwise disabled with the set-up message.
- Code path: "We sent a code to +91 xxxxxxx805" / "Enter the code from your authenticator app"; 3 attempts.

### Jarvis panel

- Batch card after drafting; approval card after a voice proposal. The **Approve** button opens the same popup.

### My profile › Passkeys

- List: nickname, added, last used, **Remove** (action-summary popup). **Add a passkey** with a nickname field.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Free-form emails written by the AI | Not planned |
| Notes on WhatsApp (WhatsApp templates are pre-approved) | Not planned |
| LP WhatsApp assistant replies to investors' own questions | Unchanged (revisit) |
| KPI reminders to portfolio companies | Unchanged (revisit) |
| Agents drafting on a schedule or on events (the overnight chaser) | Phase 3 (briefings) |
| First call notices, distribution notices, any other email kind | Later, one kind at a time |
| Approving by voice alone, or by password | Never |
| Passkeys for signing in | Not planned in this change |
| Editing subject or template from the Outbox | Capital call › Notifications |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Note | ≤ 600 characters, plain text | blank |
| Note | No links, email addresses, phone numbers, bank/IFSC/IBAN/SWIFT patterns, digit runs ≥ 9 | — |
| Note | No amounts (currency symbols or codes, lakh/crore/million, numbers ≥ 1,000) | — |
| Drafts per request | ≤ 50 | — |
| Drafts per approval | ≤ 50 | — |
| Drafts per firm per day | 1–1,000 | 200 |
| Sends per firm per day | 1–1,000 | 200 |
| Passkey nickname | 1–60 characters | "Passkey" |
| Two-factor code at approval | 3 attempts per approval | — |
| Draft lifetime | 72 hours from drafting | — |
| Proposal lifetime | 5 minutes to confirm | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Drafted | "I've put 7 reminders in the outbox. Nothing is sent yet." |
| Nobody qualifies | "No one on Call 4 has money outstanding." |
| Notice not sent | "The call notice has not been sent yet — send it from the capital call first." |
| Already drafted | "Arora Holdings already has a reminder waiting in the outbox." |
| Note refused | "Notes cannot contain links, contact details, bank details or amounts." |
| Daily draft limit | "Your firm has reached today's limit of 200 drafts." |
| Daily send limit | "Your firm can send 3 more outbox messages today. Select 3 or fewer." |
| Voice "send" | "It's on your screen — tap Approve to send. I can't send messages myself." |
| Approved | "5 reminders sent · 1 held." |
| Some changed | "4 reminders sent. 1 not sent because it changed after you reviewed it: Arora Holdings (outstanding is now ₹32,00,000.00). Review it again in the Outbox." |
| Some no longer needed | "Nair Family Trust not sent: paid in full." |
| Passkey cancelled | "Approval cancelled. Nothing was sent." |
| Proposal too old | "This approval expired. Review the drafts again." |
| No confirmation method | "Add a passkey or switch on two-factor in My profile to approve outbox messages." |
| Wrong code | "Invalid code. 2 attempt(s) remaining." |
| Out of attempts | "Too many wrong codes. Nothing was sent. Start the approval again." |
| No permission | "You can't send reminders for this remittance." |
| Support signed in as client | "Outbox messages can't be approved while signed in as another user." |
| Send failed | Row "Failed — email could not be queued"; bell alert to the approver |
| Uncertain send | Row "Failed — may have been sent; check the remittance's notifications before drafting again" |
| Outbox off | Menu item hidden; direct link: "The outbox is not available for your firm." |
| Passkey added | "Passkey added." + email "A passkey was added to your CapHive account" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which agents? | None writes to investors today; Jarvis is the first producer. Every future agent must draft through the Outbox (enforced by a code check). |
| 2 | Which messages? | The two existing reminders: capital call reminder, KYC reminder. |
| 3 | Who writes the email? | The firm's existing template; the AI adds only an optional note. |
| 4 | Confirmation | Passkey first; the user's existing two-factor code as fallback; nothing weaker. |
| 5 | Who may approve? | Anyone who may send that reminder today (same permission as the Send Reminder button), acting as themselves. The person who asked Jarvis may approve — the agent is the drafter. |
| 6 | What if something changed? | That draft is skipped and named; the rest of the approval goes. |
| 7 | Channels | Email (with note). WhatsApp and app push go out exactly as the firm's reminder already does, without the note. |
| 8 | Expiry | 72 hours. |
| 9 | Switch | CapHive super admin per firm, off by default; daily limits per firm. |
| 10 | Double send? | Never: a send that may have happened is marked failed for a person to check, not retried. |

---

## Capabilities

### New Capabilities

- `ai/agent-outbox`: drafts held for approval, the Outbox screen, bound approvals with strong confirmation, re-check, sending through existing reminders, expiry, limits, switch.
- `identity/passkeys`: users add, use and remove passkeys to confirm sensitive actions.

### Modified Capabilities

- `ai/jarvis-voice`: Jarvis may draft into the Outbox and propose decisions; it still never sends (modifies Phase 1's "Jarvis says it only reads").
- `identity/security-event-trail`: passkey added / removed are recorded.

---

## Impact

- New Outbox screens and a Passkeys section in My profile.
- Jarvis panel: batch and approval cards; four new Jarvis abilities.
- Existing capital call and KYC reminder emails: can carry a note; otherwise unchanged.
- Admin › Entities: a new permission and two daily limits.
- New dependency: a WebAuthn (passkey) library.
- Security Events: two new event types.

---

## Benefits

1. Seven reminders in one sentence and one touch, instead of fourteen clicks.
2. No investor email can go out on a misheard word or a tampered page.
3. Reminders never reach an LP who has just paid.
4. A full record: who asked, what was drafted, who approved, with what, and what was sent.
5. Sets the house rule for every future agent: agents draft, people send.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use the Outbox? | GP staff of firms where CapHive has switched it on. Approving needs the same permission as the record's Send Reminder button. |
| Can Jarvis send an email? | No. It has no send ability. It drafts and proposes; you confirm on screen. |
| Is this the same as the "Approvals" module? | No — that is investors voting on resolutions. This is GP approval of drafted messages. |
| What if I don't have a passkey? | Your existing two-factor code works. Without either you can review but not approve. |
| Do investors see anything new? | Only the optional note above the usual reminder. |
| Does it change the Send Reminder button? | No. |
| What happens to drafts nobody approves? | They expire after 72 hours; nothing is sent. |
| Can someone change a draft after I approve? | A change after your review stops that draft from sending; see [design D28–D33](design.md#design-decisions). |
| Is there a cost? | Emails go through the existing channel; daily limits per firm. |
| Rollout? | Demo firm first; off for every firm by default. |

---

## Design Principle for the Next Phase

- **Reuse the senders.** Sending must call the existing reminder methods and notifiers; no new mailer, no copy of recipient rules.
- **One draft entry point** for every producer, with the eligibility and permission rules per kind in one registry.
- **Risk of complexity:** the approval binding (proposal, challenge, re-check). Keep it one record and one digest; no signing of email bodies.
- **Risk:** passkeys are a new dependency and a new credential type — keep them to confirmation only (not sign-in) in this change.
- **Risk:** eligibility checked per row on list pages — check only at draft, confirm, send and in an hourly job, never per row on display.
