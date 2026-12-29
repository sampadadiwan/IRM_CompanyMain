# Granola Meeting Notes Sync — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey).**

> **Planning phase — no code changes.**

> **Status (2026-12-23): re-based on the Integrations framework.** The first version (2026-09-30) came before
> Settings › Integrations existed and designed its own connection, sync and alerts. Those parts are gone.
> See [What changed from the first version](#what-changed-from-the-first-version).

---

## Why

- Funds record investor meetings in Granola, which writes a summary. The summary never reaches CapHive.
- The investor's Notes tab stays empty unless a partner copies the meeting in by hand.
- So the CRM history, "last interaction" and the note summaries miss most real conversations.

## What Changes

- Granola becomes one more system in **Settings › Integrations**, like Slack or HubSpot.
- **One way only: Granola → CapHive.** CapHive reads meetings. It never creates, edits or deletes anything in Granola.
- An admin connects the firm's **workspace** key. A partner can connect their **own** key from My profile.
- About every 15 minutes CapHive reads new and changed meetings and compares attendee emails with investor contacts.
- One certain investor → the summary is **filed** as a note. Not certain → it **waits for review**. No investor → **ignored**.

### Key concepts

```mermaid
flowchart LR
    G["Granola meeting"] --> C["Connection<br/>workspace or personal"]
    C --> M{"Which investor?"}
    M -- "exactly one" --> F["Filed<br/>a note"]
    M -- "not certain" --> R["To review"]
    M -- "nobody" --> I["Ignored"]
    R -- "person files" --> F
    I -- "Re-match" --> F
```

| Concept | What it means for you | Example |
|---|---|---|
| Workspace connection | The firm's key. Reads notes in the Granola spaces that allow API access | Connected by Priya, an admin |
| Personal connection | One partner's key. Also reads their private folders and private notes | Connected by Raj |
| Filed | A note now exists on the investor | "Q3 check-in" on Acme Pension |
| To review | CapHive found several or only likely investors | Attendees from two LPs |
| Ignored | No attendee is an investor contact. No summary is kept | An internal meeting |
| Re-match | Look again, after a contact is added | Sam added to Bluewater FO |
| Needs reconnecting | Granola refused the key; syncing has stopped | Key revoked |

### Flow Diagram

**Before**

```mermaid
flowchart LR
    A["Partner meets LP"] --> B["Granola writes summary"] --> C["Partner copies it<br/>by hand, sometimes"] --> D["Note in CapHive"]
    classDef manual fill:#f8d7da,stroke:#b02a37,color:#000
    class C manual
```

**After**

```mermaid
flowchart LR
    A["Partner meets LP"] --> B["Granola writes summary"] --> C["CapHive reads it<br/>about every 15 min"]
    C --> D["Note filed"]
    C --> E["To review"]
    C --> F["Ignored"]
    classDef auto fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D auto
```

### What changed from the first version

| Topic | First version | Now | Why |
|---|---|---|---|
| Where the workspace is connected | Entity settings | Settings › Integrations | Every system is connected there |
| Broken connection | "Needs attention" | "Needs reconnecting" / "Sync failing" | The framework's words and alerts |
| Who is alerted | The person who connected | Workspace: all company admins. Personal: its owner | Workspace alerts follow the framework |
| Sync history | Last sync line | Full **Activity** tab | Comes with the framework |
| Pause, simulated connection, per-firm switch | None | Included | Comes with the framework |
| Employees and the review page | Any meeting they own | Meetings from their **own** connection | Access follows the connection |
| "Edited in CapHive" | A line added when a note is edited | A fixed line on every imported note, and a count in Activity | Notes screens need no change |
| Contacts used | Every contact | **Approved** contacts and the investor's primary email | Same rule as Smart email filing |
| Where the key is found | Settings → API | **Connect → Personal / Workspace API keys** | Granola moved it |
| Granola push messages | "Not possible" | Possible now, left out | They need CapHive to register itself in Granola, and this is one way |

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| CapHive support | Staff | Switches Granola on for the firm |
| Priya | Company admin | Connects the workspace, reviews meetings |
| Raj | Partner, not an admin | Connects his own key |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z1["Granola switched on for the firm"]
    end
    subgraph PA["Part A — once"]
        A1["A1 Create a key in Granola"] --> A2["A2 Paste it in CapHive"]
        A2 --> A3{"A3 Key accepted?"}
        A3 -- "no" --> A1
        A3 -- "yes" --> A4["A4 Last 90 days read"]
    end
    subgraph PB["Part B — every meeting"]
        B1["B1 Meeting ends"] --> B2{"B2 One investor?"}
        B2 -- "yes" --> B3["B3 Note filed"]
        B2 -- "not certain" --> B4["B4 Choose investors"]
        B4 --> B3
        B2 -- "none" --> B5["B5 Ignored"]
    end
    subgraph PC["Part C — if something changes"]
        C1["C1 Add the contact"] --> C2["C2 Re-match"]
        C3["C3 Key revoked"] --> C4["C4 Reconnect"]
    end
    Z1 --> A1
    A4 --> B1
    B5 --> C1
    C2 --> B3
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Granola Business or Enterprise plan | API keys need it | Granola |
| Integrations and Granola on for the firm | Off by default | CapHive support, or **Ask to enable** |
| Investor contacts with emails, approved | Matching uses them | Stakeholder screens |

### Part A — once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Granola › Connect › Workspace API keys | Create a key | — | A key starting `grn_` |
| A2 | Priya | Settings › Integrations › Granola › **Connect** | Paste the key | Asks Granola if it works | — |
| A3 | — | Same form | — | Refused: saves nothing | "Granola rejected this API key. Check it and try again." |
| A4 | — | Connection page | — | Reads the last 90 days | **Connected**, then an Activity entry |
| A5 | Raj | My profile › Granola | Same with his personal key | Same | A card with status and last sync |

### Part B — every meeting

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Raj | Granola | Meets Jane of Acme Pension | — | Nothing yet |
| B2–B3 | — | — | — | Finds Jane → Acme Pension; files the note | Note on Acme Pension, last interaction updated |
| B4 | Priya | Stakeholders › **Granola Meetings** | Ticks investors, **File** | Reads the summary again, files one note each | Row leaves the list |
| B4 | Priya | Same | **Discard** | Never asks again | Row leaves the list |
| B5 | — | **Ignored** tab | — | Keeps title, date and attendees only | One row |

### Part C — if something changes

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1–C2 | Priya | Stakeholder, then **Ignored** | Adds Sam, clicks **Re-match** | Matches again | Filed, or moved to review |
| C3–C4 | Priya | Connection page | **Reconnect** with a new key | Continues from the last good sync | Connected |

### What you see

```
Granola Meetings                           [ To review 2 ] [ Ignored 5 ] [ Filed 41 ] [ Discarded 1 ]
┌──────────────────────────────────────────────────────────────────────────────┐
│ Co-invest sync     28/09/2026   Owner: Raj Menon              Open in Granola │
│ jane@acmepension.com, mark@acmepension.com                                    │
│ Why it waits: attendees belong to 2 investors                                 │
│ [x] Acme Pension  [x] Acme Co-invest SPV   Other: [ search… ]                 │
│                                                     [ File ]  [ Discard ]     │
└──────────────────────────────────────────────────────────────────────────────┘

Acme Pension › Notes
┌──────────────────────────────────────────────────────────────────────────────┐
│ 28/09/2026   By Raj Menon   With: Jane Doe                          granola   │
│ Q3 check-in                                                                   │
│ • Reaffirmed Fund III                                                         │
│ Private notes                                                                 │
│ • Pushy on fees                                                               │
│ From Granola: Q3 check-in, Sep 28, 2026. Later Granola changes update this    │
│ note until someone edits it in CapHive.                                       │
└──────────────────────────────────────────────────────────────────────────────┘
```

### What goes wrong

- Raj revokes his key. The next sync is refused, and the connection shows **Needs reconnecting**.
- Raj gets one email and one in-app alert. Nothing already filed changes.
- He clicks **Reconnect** and pastes a new key. Meetings from the gap are read, so nothing is lost.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch Granola on for the firm | CapHive support | Once |
| 2 | Paste the key | Priya or Raj | Once |
| 3 | Review uncertain meetings | Priya or Raj | When there are any |

---

## User Stories

### US-1: Connect my own Granola account

**As a** partner, **I want** to connect my key, **so that** my investor meetings file themselves.

- My profile has a **Granola** card with a key field and **Connect**.
- Before I connect, it warns that filed meetings, including private notes, are visible to company admins, and that admins also see the title, date and attendees of ignored meetings.
- The key is checked first and never shown again (`grn_••••1a2b`).
- The last 90 days are read on first connect.

### US-2: Connect the firm's workspace

**As a** company admin, **I want** to connect the workspace once, **so that** shared meetings are filed for everyone.

- Granola has a card in Settings › Integrations with **Connect**, only for company admins.
- The connection page has Sync now, Pause, Disconnect and Activity, as for other systems, plus a **Meetings** tab with what that connection read.
- Without Granola on for the firm, **Try a simulated connection** still works.

### US-3: A meeting with one LP is filed automatically

- A note appears within about 20 minutes of Granola finishing the summary.
- It has the title, summary, meeting date, contact, tag `granola` and a link to Granola.
- Reading the same meeting again never creates a second note.

### US-4: Review meetings CapHive couldn't place

- **Granola Meetings** lists them, newest first, with the reason and likely investors.
- I can file to one or more investors, or discard.
- Admins see every connection's meetings. A partner sees those from their own connection.

### US-5: Granola edits after the meeting

- An unedited note follows Granola. A note edited in CapHive is left alone.

### US-6: Know when the connection breaks

- One email and one in-app alert, then Reconnect continues from where it stopped.

---

## UI Behavior

- **Connect form:** one key field. Errors show in the form.
- **File** is refused with nothing ticked, on the screen and on the server.
- Filing, discarding and re-matching update the row and counts without a page reload.
- **Disconnect** keeps notes and history, and says so.
- The **Granola Meetings** menu link shows only when the user can see a Granola connection.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Anything sent from CapHive to Granola | Never — one way by decision |
| Granola push messages (webhooks) | Not planned; needs CapHive to register itself in Granola |
| Full transcripts, photos, screenshots | Not planned; the link opens them |
| Filing onto a deal's investor | Later — investor only for now |
| Creating contacts from unknown attendees | Later — add the contact, then Re-match |
| Deleting CapHive notes when Granola deletes a meeting | Not planned; CapHive keeps its copy |
| Tasks from action items | Later |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| API key | Required, starts with `grn_`, accepted by Granola | — |
| Workspace connection | One live per firm | — |
| Personal connection | One live per person | — |
| Investors when filing | At least one, of this firm, that the user can open | — |
| First read | Meetings created in the 90 days before connecting | 90 days |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| All known attendees belong to one investor | Filed, even if other attendees are unknown |
| Attendees belong to two or more investors | To review: "attendees belong to 2 investors" |
| Only the company email domain matches | To review: "only the email domain matches" |
| Only gmail.com or similar matches | Ignored |
| Only firm staff attended | Ignored |
| The note's author can't open the investor | To review: "the meeting's owner can't open this investor" |
| Same meeting from two keys | Filed once |
| The meeting owner's own key also has it | Their key wins, so their private notes are included |
| Granola changes, note not edited | Note updated |
| Granola changes, note edited in CapHive | Note unchanged; Activity counts it as skipped |
| Filed note deleted in CapHive | Never comes back |
| Discarded meeting changes | Stays discarded |
| Meeting owner has no CapHive login | Author is the person who connected; the note names the owner |
| Granola busy or down | Retried quietly; "Sync failing" after 24 hours |
| Granola plan lapsed | Needs reconnecting: "Granola says the workspace's subscription is not active" |
| One meeting can't be saved | The others are; Activity shows Failed with the count, and it is tried again |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Direction | **One way, Granola → CapHive** (confirmed 2026-12-23) |
| 2 | Foundation | Settings › Integrations framework, no separate plumbing |
| 3 | Whose key | **Both: workspace first, partners' own keys as phase 5** (confirmed 2026-12-23) |
| 4 | Auto-file or review | Auto-file only one certain investor |
| 5 | Several investors | Review; one note each |
| 6 | Content | Title, summary, private notes (own key), date, contact, link |
| 7 | Edits | CapHive edits win |
| 8 | Last interaction | Meeting date, never backwards |
| 9 | History | 90 days |
| 10 | Visibility | Notes as today. Meetings page follows the connection |
| 11 | Seen in Integrations | Every Granola connection, personal ones too for admins, is listed in **Settings › Integrations**, and its page has a **Meetings** tab (confirmed 2026-12-23) |

---

## Capabilities

### New Capabilities

- `integrations/granola`: connecting Granola, reading meetings, matching, filing, review and updates.

### Modified Capabilities

- `integrations/connections`: a connection can belong to a person, who manages it and gets its alerts.

---

## Impact

- **Settings › Integrations**, **My profile**, the Stakeholders menu, and one new page.
- **Notes**: more notes; the notes screens don't change.
- **External dependency**: Granola's public API, read only.
- **No new database tables or columns.**

---

## Benefits

1. Investor meetings reach the LP record without copying.
2. "Last interaction" reflects real meetings.
3. Nothing lands on the wrong investor by guesswork.
4. Admins manage Granola exactly as they manage other systems.

---

## FAQ

| Question | Answer |
|---|---|
| Does CapHive change anything in Granola? | No. It only reads |
| Do LPs see these notes? | No. Notes stay internal |
| Workspace or personal key? | Granola notes are private by default. A workspace key reads only spaces that allow it, so partners who keep notes private need their own key |
| My key works but nothing arrives. Why? | The notes may be outside the key's scope, or the key may be "Notes by ID", which lists nothing. Check the scopes in Granola |
| Can admins see my ignored meetings? | Yes: title, date and attendees, never the summary. The card says so before you connect |
| Does disconnecting delete notes? | No |
| What if I disconnect and connect again? | Meetings already filed are recognised, not duplicated |
| Does it need anything from CapHive per region? | No app registration or credentials, so IN and US work the same |

---

## Design Principle for the Next Phase

- Use the framework as it is. Add only what an API-key, person-owned connector really needs.
- Keep Granola's page separate from the CRM Review tab, which creates commitments.
- Don't touch the notes code.
