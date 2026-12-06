# Support Console: no personal data to the AI — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The Support Console lets a CapHive support user ask the AI assistant (Claude) why something looks
  wrong for one client. It is used almost entirely for **troubleshooting**.
- Today **personal data reaches the AI** through three routes:
  - every row a lookup returns goes to the AI whole — investor names, emails, phone numbers, PAN,
    bank account numbers, addresses and the raw replies from PAN / bank / CKYC checks;
  - the question is sent word for word, so a typed name, email or PAN goes too;
  - both stay in the AI's conversation file on the support machine for 90 days and are sent again
    with every follow-up.
- The earlier tenant-scope change keeps the AI inside **one client**. It deliberately left "hiding
  sensitive columns of the client's own data" for a later change — this one.
- Real lookups (37 recorded, one client, Oct–Nov 2026) show the pattern: ~22 read only figures and
  statuses, ~12 read a name / email / PAN only as a **label** next to figures, 2–3 compared PANs to
  find duplicate KYCs.

```mermaid
flowchart LR
    Q["Question<br/>'Why did Anil Mehta's<br/>PAN check fail?'"] --> AI["AI assistant"]
    DB[("Client data<br/>read-only copy")] -- "Anil Mehta, ABCPM1234K,<br/>anil@gmail.com, reply JSON" --> AI
    AI --> T["Conversation file<br/>kept 90 days,<br/>re-sent on follow-ups"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class Q,DB,T bad
```

## What Changes

- **Personal values are swapped for stand-ins before the AI sees them.** A name becomes
  `‹NAME·3f9a21c4›`, a PAN `‹PAN·a91c0b7e›`. The AI still learns what it needs to troubleshoot:
  whether the value is there, its length, whether its format is valid, and whether it equals another
  value (same PAN on two KYCs).
- **Figures, statuses, dates, ids and the code are untouched.** Most troubleshooting reads only these.
- **Lookups that would reveal a value bit by bit are refused** — "names starting with A", "the first
  five letters of the PAN", "sorted by email". The AI is told to compare, count or use ids instead.
- **Names stay readable on your screen.** Beside each linked investor, KYC or commitment the page shows the person's name.
  CapHive adds it; the AI never gets it.
- **The published code is cleaned too:** real-looking emails and PANs written in it become placeholders.
- **Typed personal details are cleaned out of the question.** "Anil Mehta" becomes "KYC #501" when
  the client has exactly one such KYC. The support user sees what was replaced.
- **Free-text fields are sorted into three groups:** safe to show (e.g. the ledger's explanation),
  shown with personal values blanked (e.g. an import's error text), never shown (e.g. the raw reply
  from a PAN check, which holds name and date of birth).
- **A last check scans everything going to the AI** for anything that still looks like an email,
  PAN, phone, bank number or a known name of this client, and blanks it. In a "cleaned" field that is
  expected; anywhere else it means the list of personal fields has a gap, so super users are alerted.
- **A "Hide personal data" switch, per conversation.** It is shown when a support user starts a
  conversation and is **on by default**. Any support user may switch it off for that conversation.
  Once the first question is asked the choice is fixed and shown in the conversation's header. With
  the switch off, the console works exactly as it does today.
- **Conversations started before this release** count as switched off and carry on exactly as today,
  including the AI's memory of them.
- **BREAKING (small, needs approval):** in conversations with personal data hidden (the default) the AI
  can no longer quote a personal value in an answer. An answer says "KYC [501] — name on the PAN does
  not match", and the support user clicks 501 to see the name. A **misspelling** inside a name or email
  can be pointed to, not shown — for that, start a conversation with the switch off.

### Key concepts

```mermaid
flowchart TD
    PF["Personal field<br/>(name, email, PAN…)"] -- "value replaced by" --> SI["Stand-in<br/>‹PAN·a91c0b7e›"]
    SI -- "comes with" --> FA["Facts<br/>present · length · format ok ·<br/>same as another"]
    FT["Free-text field"] --> TI{"Group"}
    TI --> S1["Safe — shown"]
    TI --> S2["Cleaned — personal values blanked"]
    TI --> S3["Never shown"]
    QC["Question cleaning"] -- "names, emails, PAN →" --> RID["Record id<br/>KYC #501"]
    LC["Last check"] -- "anything missed →" --> AL["Blanked + super users alerted"]
    HS["Hide personal data switch<br/>per conversation, on by default"] -- "on: all of the above" --> PF
    HS -- "off: as today" --> TD["Values go to the AI<br/>(recorded)"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Personal field | A field that identifies a person: name, email, phone, PAN, Aadhaar, bank account, IFSC, address, date of birth | KYC full name, investor email |
| Stand-in | What the AI sees instead of the value. Same value → same stand-in within one conversation | `ABCPM1234K` → `‹PAN·a91c0b7e›` |
| Facts | Small, non-identifying truths about a value, given beside the stand-in | present, 10 characters, valid PAN format |
| Same-after-tidying | Two values that differ only by spaces or capitals get the same "tidy" stand-in | `" abcpm1234k"` and `ABCPM1234K` |
| Free-text group | How a long text field is treated: safe, cleaned, or never shown | import error text = cleaned |
| Question cleaning | Personal details typed in a question are swapped for record ids before sending | "Anil Mehta" → "KYC #501" |
| Last check | A scan of everything going to the AI for anything that still looks personal | catches an email inside a note |
| Personal-fields list | CapHive's list of which fields are personal, kept with the code and checked on every release | "investor_kycs full name: name" |
| Hide personal data switch | Chosen when a conversation starts; on unless switched off; fixed after the first question | Meera starts "PAN failures" with it on; Ravi starts "Bank file check" with it off |

**Stand-in** — what, why, limits, example:
- **What:** a short code that stands for one personal value inside one conversation.
- **Why:** the AI can still say "these two KYCs share a PAN" or "this KYC has no bank account" without
  knowing either.
- **Not covered:** the AI cannot read it back, spell it, or tell how two different names differ.
- **Example:** KYC 501 and KYC 502 both show `‹PAN·a91c0b7e›` → "KYCs 501 and 502 share a PAN".

**Question cleaning** — what, why, limits, example:
- **What:** before the question leaves CapHive, emails, PAN, phone and bank numbers, and the names of
  this client's investors, KYCs and users are replaced by the record they belong to.
- **Why:** a question is the easiest way for a personal detail to reach the AI.
- **Not covered:** a name that belongs to no record of this client (e.g. a spouse mentioned in passing)
  is not recognised. The question box asks support users to paste the record link instead.
- **Example:** "why can't anil@gmail.com log in?" → "why can't User #344 log in?"

**Hide personal data switch** — what, why, limits, example:
- **What:** a switch beside the question box of a **new** conversation, on by default. After the first
  question the header shows "Personal data hidden" or "Personal data visible to the AI — chosen by Ravi".
- **Why:** some troubleshooting needs the real value (a misspelt name in an import file); the support user
  can choose that knowingly, for one conversation.
- **Why fixed per conversation:** the AI re-reads the whole conversation on every follow-up. Values it saw
  with the switch off would be sent again even after switching it on, so a switch that changes mid-way
  would protect nothing.
- **Not covered:** switching a running conversation. Start a new conversation instead.
- **Example:** Ravi starts a conversation with the switch off, asks about a misspelt investor name in an
  import, and the AI sees "Anil Metha" as typed. Every lookup in that conversation is recorded as
  "visible".

**Free-text groups** — what, why, limits, example:
- **What:** every long text field is in one group. A field nobody has grouped yet is **never shown**
  until someone places it.
- **Why:** text fields can hold anything; troubleshooting needs some of them (error messages).
- **Not covered:** a personal name inside a "cleaned" field that is not a known name of this client.
- **Example:** an import error "Row 14: investor Anil Mehta not found" reaches the AI as
  "Row 14: investor ‹NAME› not found".

### Flow Diagram

A lookup — before:

```mermaid
flowchart LR
    A["AI writes<br/>a lookup"] --> B{"inside this<br/>client?"}
    B -- "no" --> R["refused"]
    B -- "yes" --> C["runs"] --> D["every value<br/>goes to the AI"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class D manual
```

A lookup — after:

```mermaid
flowchart LR
    A["AI writes<br/>a lookup"] --> B{"inside this<br/>client?"}
    B -- "no" --> R["refused"]
    B -- "yes" --> P{"uses a personal field<br/>only in a safe way?"}
    P -- "no" --> R2["refused, told to<br/>compare or use ids"]
    P -- "yes" --> C["runs"] --> M["personal values →<br/>stand-ins + facts"] --> L{"last check:<br/>anything left?"}
    L -- "no" --> D["goes to the AI"]
    L -- "yes" --> F["blanked; super<br/>users alerted"] --> D
    classDef added fill:#d4edda,stroke:#2e7d32,color:#000
    class P,R2,M,L,F added
```

A question — before and after:

```mermaid
flowchart LR
    Q1["Meera types<br/>'Why did Anil Mehta's<br/>PAN check fail?'"] --> S1["sent<br/>word for word"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class S1 manual
```

```mermaid
flowchart LR
    Q2["Meera types<br/>'Why did Anil Mehta's<br/>PAN check fail?'"] --> C2{"personal<br/>details?"}
    C2 -- "no" --> S2["sent as typed"]
    C2 -- "yes" --> R2["replaced:<br/>'Why did KYC #501's<br/>PAN check fail?'"] --> S3["sent; Meera sees<br/>what was replaced"]
    classDef added fill:#d4edda,stroke:#2e7d32,color:#000
    class C2,R2,S3 added
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | CapHive support user, mapped to Golden Angels | Asks troubleshooting questions with personal data hidden |
| Ravi | CapHive support user, mapped to Golden Angels | Starts one conversation with the switch off |
| Claude | The AI assistant on the support machine | Reads code, writes lookups, answers |
| Arjun | CapHive super user | Gets the alert when the last check catches something; places new fields in the list |
| Developer | CapHive engineer | Groups a new personal or text field when a release adds one |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Meera is mapped to<br/>Golden Angels"]
    end
    subgraph PA["Part A — once (go-live)"]
        A1["A1 replay past lookups<br/>under the new rules"] --> A2{"A2 troubleshooting<br/>lookups still work?"}
        A2 -- "no" --> A3["A3 place the field<br/>in the right group"] --> A1
        A2 -- "yes" --> A4["A4 release goes live"]
    end
    subgraph PB["Part B — every conversation and question"]
        B0{"B0 new conversation:<br/>hide personal data?<br/>(on by default)"} -- "off" --> BX["BX works as today;<br/>recorded as visible"]
        B0 -- "on" --> B1["B1 Meera asks"]
        B1 --> B2{"B2 personal details<br/>in the question?"}
        B2 -- "yes" --> B3["B3 replaced by<br/>record ids"] --> B4
        B2 -- "no" --> B4["B4 Claude writes<br/>a lookup"]
        B4 --> B5{"B5 personal field<br/>used safely?"}
        B5 -- "no" --> B6["B6 refused: compare<br/>or use ids"] --> B4
        B5 -- "yes" --> B7["B7 runs; values →<br/>stand-ins + facts"]
        B7 --> B8{"B8 last check<br/>finds anything?"}
        B8 -- "no" --> B9["B9 Meera gets the answer,<br/>clicks ids for names"]
        B8 -- "yes" --> B10["B10 blanked;<br/>Arjun alerted"] --> B9
    end
    subgraph PC["Part C — if a release adds a field"]
        C1["C1 new personal-looking<br/>or text field"] --> C2["C2 treated as personal /<br/>never shown until placed"] --> C3["C3 developer places it;<br/>check fails until then"]
    end
    P0 --> A1
    A4 --> B0
    B10 -.-> C3
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4 once
    class B0,BX,B1,B2,B3,B4,B5,B6,B7,B8,B9,B10 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A support mapping to the client | Only mapped clients can be asked about | Admin › Support mappings (exists today) |
| The Support Console running | Answers questions | Exists today |
| The personal-fields list | Says which fields are personal and how text fields are grouped | Ships with this change, published with every release |
| Past lookups from production | To prove troubleshooting still works before go-live | The lookup record (Admin › Support Console queries) |

### Part A — once (go-live)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Developer | the replay tool | Replays every recorded production lookup under the new rules | Reports, per lookup: unchanged / stand-ins added / refused | A count, e.g. "412 unchanged · 131 with stand-ins · 9 refused" |
| A2–A3 | Developer | the personal-fields list | Reviews each refused lookup; places a needed text field in "cleaned" if troubleshooting needs it | — | Refused count goes down to only lookups that really pulled personal values |
| A4 | — | the release | Nothing to do | Conversations started before the release keep working exactly as today (switch off) | Old conversations show "Personal data visible to the AI — started before this option existed" |

### Part B — every conversation and question

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B0 | Meera | Support Console › Golden Angels › New conversation | Leaves "Hide personal data from the AI" switched on (the default) | Records the choice with her first question | The switch beside the question box |
| BX | Ravi | Same, another conversation | Switches it off, then asks "Why didn't import 77 match Anil Metha?" | Works exactly as today; every lookup recorded as "visible" | Header: "Personal data visible to the AI — chosen by Ravi"; no notice, no badges |
| B1 | Meera | Support Console › Golden Angels | Asks "Why did Anil Mehta's PAN verification fail?" | Starts an answer | Header: "Personal data hidden"; "Working…" |
| B2–B3 | — | — | — | Finds exactly one KYC named Anil Mehta (#501); sends "Why did KYC #501's PAN verification fail?" | Under her question: "Sent with 1 personal detail replaced: Anil Mehta → KYC #501" |
| B4–B6 | Claude | — | Tries `… WHERE full_name LIKE 'Anil%'` | Refused: "personal field used to search; compare it, count it, or use the record id" | One more "Looking up data" step |
| B7 | Claude | — | Looks up KYC 501 by id | Runs; PAN arrives as `‹PAN·a91c0b7e›` with "present, 10 characters, valid format"; status "name mismatch" | — |
| B8–B9 | — | — | — | Nothing personal left | The answer: "KYC [501] failed because the name on the PAN does not match the KYC name…" — Meera clicks 501 to compare the two names |
| B10 | Arjun | Notifications bell | (only if the last check caught something) | Blanks it; records the lookup as flagged | Arjun: "Support Console lookup flagged: personal data caught in reference_no for Golden Angels" |

### Part C — if a release adds a field

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1–C2 | — | the release | A release adds `investors.nominee_name` | Treated as personal (its name looks personal) until placed | AI sees a stand-in for it |
| C3 | Developer | the personal-fields list | Places it | The machine's test suite fails until every personal-looking and text field is placed | Test failure naming the field |

### What you see

```
Golden Angels › Support Console                 🛡 Personal data hidden   Sonnet ▾
──────────────────────────────────────────────────────────────────────────────────
                                   Why did Anil Mehta's PAN verification fail?   Meera
                    🛡 Sent with 1 personal detail replaced: Anil Mehta → KYC #501
  ○ Looking up data
  ○ Looking up data

  Summary
  KYC 501 failed PAN verification because the name on the PAN does not match the
  name on the KYC. The PAN itself is present and correctly formed.

  Key figures
  PAN present: yes · PAN format: valid (10 characters) · Verification: name mismatch

  Details
  KYC [501] has pan_verified = false and status "name mismatch". KYC [502] holds the
  same PAN (same stand-in) and passed — compare the two names on the KYC pages.

  Where this comes from  app/packs/.../verify_pan_job.rb:42 · 1 lookup on investor_kycs
──────────────────────────────────────────────────────────────────────────────────
 Don't type personal details — paste the record's link or id instead.
 [ Ask about Golden Angels…                                              ] [Ask]
```

- The "same stand-in" fact: KYC 501 and 502 both show `‹PAN·a91c0b7e›`, so the PANs are equal.
- Names stay on CapHive's own screens: Meera clicks [501] and [502] to see the two names.

### What goes wrong

- **The last check catches a missed value.** A payment's reference number is not in the personal-fields
  list, but one reads "UPI/anil.mehta@okhdfc".
  - The UPI id matches the email pattern → blanked to `‹EMAIL›` before the AI sees it.
  - The field is not in the list, so this is a gap: the lookup is recorded as flagged; Arjun gets the
    bell alert.
  - **Fix:** a developer marks `reference_no` "cleaned" in the personal-fields list; the next release
    publishes it, and the same value is then blanked without an alert.
- **A name the console doesn't know.** A cleaned note says "call Sunita on 98450 12345".
  - The phone number is blanked to `‹PHONE›`.
  - "Sunita" is not an investor, KYC or user of the client → **not** caught (the known limit; see FAQ).
  - **Fix:** if such notes matter, the developer moves the field to "never shown".
- **A needed field is never shown.** An answer says "the import error text is not readable here".
  - **Fix:** the developer places that field in "cleaned"; troubleshooting reads it with personal values
    blanked.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Replay past lookups and place fields | Developer | Once, before go-live |
| 2 | Leave "Hide personal data" on, or switch it off knowingly | Support user | Every new conversation |
| 3 | Ask questions (paste links, not names) | Support user | Every time |
| 4 | Place a new personal-looking or text field | Developer | When a release adds one (the tests say so) |
| 5 | Act on a "personal data caught" alert | Super user + developer | Only when alerted |

---

## User Stories

### US-1: No personal values reach the AI from lookups

**As a** CapHive data-protection owner,
**I want** every personal value in a lookup result replaced by a stand-in,
**So that** the AI provider never receives an investor's or user's personal data.

**Acceptance criteria:**
- A lookup returning a KYC's name, PAN, bank account, email or phone gives the AI only stand-ins with facts.
- The same value gives the same stand-in within one conversation, and a different one in another conversation.
- Raw provider replies (PAN, bank, CKYC, AML) are never shown.
- A text field nobody has grouped is never shown.

### US-2: Troubleshooting still works

**As a** CapHive support user,
**I want** answers about figures, statuses, access, imports and duplicates to work as before,
**So that** I can still solve client problems with the console.

**Acceptance criteria:**
- Lookups that read only figures, statuses, dates and ids return exactly what they return today.
- Two KYCs sharing a PAN are reported as sharing it.
- A PAN with stray spaces or lowercase letters is reported as "same after tidying" as the clean one.
- An import's error text is shown with personal values blanked.
- Every record the answer mentions is a link, so the support user can see the real values.

### US-3: Values can't be pieced together

**As a** CapHive data-protection owner,
**I want** lookups that reveal a value bit by bit refused,
**So that** stand-ins can't be worked around.

**Acceptance criteria:**
- Searching a personal field by pattern ("starts with", "contains"), by range, or by part of it is refused.
- Sorting by a personal field is refused.
- Joining, combining or transforming a personal field (upper-casing, cutting, gluing, converting) is refused.
- Comparing two personal fields, checking for blank, and counting are allowed.

### US-4: Personal details in my question are cleaned

**As a** CapHive support user,
**I want** names, emails, PAN and numbers I type replaced before the question is sent,
**So that** I don't leak them by accident.

**Acceptance criteria:**
- A name, email or PAN matching exactly one record of the client becomes that record's id.
- One matching several records becomes "one of KYC #501, #777" (at most 5 listed).
- An email, PAN, phone, Aadhaar, bank number or IFSC matching no record becomes a marker such as `‹EMAIL›`.
- Under the question: "Sent with N personal details replaced: … → …".
- My question is shown and stored as I typed it.

### US-5: Know when something slipped through

**As a** CapHive super user,
**I want** an alert when the last check catches a personal value in a field the list does not cover,
**So that** the personal-fields list is fixed quickly.

**Acceptance criteria:**
- Bell alert: "Support Console lookup flagged: personal data caught in <field> for <client>".
- The lookup record shows outcome **ran**, **flagged** = yes and reason "personal data caught: <field>".
- Values blanked in a "cleaned" field are expected and raise no alert.

### US-6: Choose per conversation

**As a** CapHive support user,
**I want** to switch "Hide personal data from the AI" off for one conversation when I need the real values,
**So that** I can still troubleshoot a misspelt name or email when I decide to.

**Acceptance criteria:**
- A new conversation shows the switch, on by default.
- After the first question the switch is gone; the header shows "Personal data hidden" or "Personal
  data visible to the AI — chosen by <name>".
- With the switch off, questions, lookups and answers behave exactly as today.
- A follow-up — by me or another support user — cannot change the choice.
- Every lookup records whether personal data was hidden.
- Conversations started before the release show "Personal data visible to the AI — started before this
  option existed".

---

## UI Behavior

### Support Console — new conversation

```
 [✓] Hide personal data from the AI  ⓘ
 Don't type personal details — paste the record's link or id instead.
 [ Ask about Golden Angels…                                              ] [Ask]
```

- The switch shows only before the first question; ⓘ tooltip: "On: names, emails, PAN and bank details
  are replaced before the AI sees them. Off: the AI sees them, as before. You can't change this later in
  the conversation."
- Switched off, the help line hides (it only applies when personal data is hidden).

### Support Console — conversation header

- On: badge "🛡 Personal data hidden" (subtle green).
- Off: badge "Personal data visible to the AI" (subtle grey) with "chosen by Ravi" in its tooltip, or
  "started before this option existed" for older conversations.

### Support Console — question bubble

```
                                  Why did Anil Mehta's PAN verification fail?   Meera
                   🛡 Sent with 1 personal detail replaced: Anil Mehta → KYC #501
```

**Behavior notes:**
- The notice appears under the question once cleaning is done (before "Working…" changes to steps).
- No notice when nothing was replaced.
- The replacement list shows at most 5 items, then "and 3 more".
- Shown to anyone who opens the conversation (all are mapped support users of the client).

### Support Console — answer

- A stand-in written in an answer shows as a grey badge "hidden name" / "hidden PAN" (the code itself
  is not shown — it means nothing to a person).
- Record ids stay links, as today.

### Support Console — question box

- In a conversation with personal data hidden: one muted help line under the box, "Don't type personal
  details — paste the record's link or id instead."
- In a conversation with personal data visible: unchanged from today.

### Admin › Support Console queries

- Two new columns: **Personal data** (hidden / visible) and **Hidden values** (how many values each
  lookup showed the AI as stand-ins).
- New reason values: "personal field used to search", "personal field transformed", "personal field
  used to sort", "text field not readable", "list the columns you need", "personal data caught: <field>".
  A lookup the last check caught in a field outside the list is **flagged**.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Names of people who are not an investor, KYC or user of the client, typed in a question or inside a "cleaned" text field | Known limit — the question box asks for links; the group can be set to "never shown" |
| Showing the AI the spelling of a name or email | Not possible by design; the support user opens the record |
| Encrypting PAN / bank numbers in the database | Change `encrypt-investor-pii-at-rest` |
| Business names (the client's name, fund names, portfolio company names) | Not personal data; still shown |
| Document file contents | Already unreadable by the console |
| Which AI provider account the machine signs in with | Open question for operations (see design) |
| The other AI features (fund assistant, chat, portfolio agent) | A separate change if wanted |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Personal field in a lookup's output | Shown only as a stand-in with facts | — |
| Personal field in a condition | Only: is blank / not blank, equals / differs from another field, inside a list of another personal field | — |
| Personal field anywhere else | Refused | — |
| Text field | Shown, cleaned or never shown, per its group | Never shown until grouped |
| Personal-looking field not in the list | Treated as personal | Personal |
| Question | Cleaned before sending; stored as typed | — |
| Hide personal data switch | Set only with a conversation's first question; ignored on follow-ups | On |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Lookup reads only figures and statuses | Same answer as today |
| Lookup reads a KYC's PAN | AI sees a stand-in; answer reports "PAN present, valid format" |
| Two KYCs share a PAN | Answer says they share a PAN, with both ids linked |
| `WHERE full_name LIKE 'Anil%'` | Refused: "personal field used to search; compare it, count it, or use the record id" |
| Raw PAN check reply asked for | Refused: "text field not readable"; the AI uses the status fields |
| Import error text | Shown with names, emails, phones blanked |
| Question names one KYC | "Sent with 1 personal detail replaced: Anil Mehta → KYC #501" |
| Question names an unknown person | Sent as typed — the help line asks for links instead |
| Question has an email no record holds | Sent with `‹EMAIL›` in its place |
| Last check catches a value in a cleaned field | Value blanked; no alert |
| Last check catches a value in a field not in the list | Value blanked; Arjun gets the bell alert; lookup flagged |
| Conversation started with the switch off | Everything as today; header "Personal data visible to the AI — chosen by Ravi"; lookups recorded "visible" |
| Follow-up in a switched-off conversation by another support user | Still off; no way to switch it |
| Continue a conversation from before the release | Works as today, with the AI's memory; header "…started before this option existed" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Hide personal fields by stand-ins, or refuse any lookup that returns them? | **Stand-ins** — refusing would break the ~12 "label" lookups and duplicate hunts |
| 2 | Free-text fields | Three groups (safe / cleaned / never shown); ungrouped = never shown |
| 3 | A typed name in the question | Replaced by the record id when it matches the client's records |
| 4 | Always on, or a switch? | A switch per conversation, on by default, fixed after the first question; any support user may switch it off; the choice is recorded and shown |
| 5 | Business names (client, funds, companies) | Not personal; still shown. Investor and KYC names are all treated as personal, company or not — the console can't reliably tell which is which |
| 6 | A new personal-looking field | Treated as personal until a developer places it; the machine's tests fail until then — a release is never blocked |
| 7 | Conversations from before the release | Count as switched off and carry on as today; nothing is deleted |

---

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `support-console`: adds requirements for stand-ins with facts, the safe-use rules for personal
  fields, free-text groups, the last check and its alert, question cleaning with its notice, and the
  per-conversation "Hide personal data" switch; modifies "Every lookup is recorded" to record whether
  personal data was hidden and count the values shown as stand-ins.

---

## Impact

- The lookup checks and the data tool on the support machine (stand-ins, safe-use rules, last check).
- The question path in CapHive (cleaning, the notice under the question, the help line).
- The code bundle published with each release (gains the personal-fields list).
- The lookup record (one new count) and the existing super-user alert (one new reason).
- The Support Console screen: a switch on new conversations and a badge in the header.
- One small database change: two columns on the lookup record (hidden or visible, and the count).

---

## Benefits

1. Investors' and users' personal data no longer leaves CapHive for the AI provider.
2. Troubleshooting of figures, statuses, access, imports and duplicates works as before.
3. A support user can't leak a personal detail by typing it.
4. Gaps in the personal-fields list are caught and alerted, not silent.
5. A new field is protected from the first release that adds it.

---

## FAQ

| Question | Answer |
|---|---|
| Will support users notice anything? | Answers name records by id (as links) instead of by person; a note under a question lists anything replaced. |
| Can the console still find duplicate KYCs? | Yes — equal values get equal stand-ins. |
| Can it still explain a PAN or bank verification failure? | Yes from the status fields and facts (present, format valid); the person compares names on the KYC page. |
| What can it no longer do? | With personal data hidden: show a misspelling inside a name or email, or a typo in an email's domain. It points to the record instead — or start a conversation with the switch off. |
| What if I type a name that isn't an investor? | It is sent as typed. The help line asks you to paste the record link instead. |
| What happens to old conversations? | Nothing: they count as switched off and continue exactly as today. |
| Who can switch it off? | Any support user, when starting a conversation. The choice is shown in the header and recorded on every lookup. |
| Can I switch it on halfway through? | No — the AI would still remember what it saw. Start a new conversation. |
| Who is alerted when something slips through? | CapHive super users, by the existing bell. No client or investor is notified. |
| Does a release need anyone to approve new fields? | No release is blocked. A new personal-looking field is hidden until placed; the machine's tests remind the developer. |
| Is anything changed for clients or investors? | No. Their screens, emails and exports are unchanged. |
| Does it slow answers down? | Barely: the swap and the last check run on at most 200 rows; question cleaning runs in the background job. |
| How is it proved before go-live? | Every recorded production lookup is replayed under the new rules and each refusal reviewed. |

---

## Design Principle for the Next Phase

- Reuse what tenant-scope built: the same query parser and rebuilt statement, the hidden-column trick,
  the "blocked / flagged" lookup record and the existing flagged alert, and the release's code bundle
  for the personal-fields list.
- One list of personal fields and one set of detectors, read by both the support machine and
  CapHive — never two copies that drift.
- Complexity risks the design must face head-on:
  - **Tracing a column back to its field** through aliases, sub-queries, UNIONs and `SELECT *` — keep
    a small set of allowed shapes and refuse the rest; use the database's own column origin as a
    second source.
  - **Known-names matching** at the client's scale (~8,000 KYCs) — one indexed load per turn, no
    per-row queries.
  - **Interplay with PAN encryption** once that change lands — facts on an encrypted value.
