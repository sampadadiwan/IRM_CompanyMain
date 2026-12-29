# Granola Meeting Notes Sync — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/integrations/granola/spec.md) · [Business rules](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.**

> **Re-based 2026-12-23** on the Integrations framework ([architecture](../../../docs/modules/integrations/architecture.md)). This closes follow-up 4.4 of `integration-connections`. Granola's API was re-read the same day (v1.8.0).

---

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- One **pull** connector, `granola`, in the Integrations framework. **One way: Granola → CapHive.**
- The framework supplies the connection, schedule, retries, health, alerts, Activity and simulator.
- New code covers only what is special to Granola: matching attendees, filing notes, and a review page.

### The idea in one picture

```mermaid
flowchart LR
    A["① Connect<br/>paste a key"]
    B["② Read<br/>new and changed meetings"]
    C["③ Recognise<br/>do we hold it already?"]
    D["④ Match<br/>whose meeting is it?"]
    E["⑤ File<br/>write the note"]
    F["⑥ Review<br/>a person decides"]
    A -- "connection" --> B
    B -- "meeting" --> C
    C -- "new" --> D
    C -- "filed, changed" --> E
    D -- "one investor" --> E
    D -- "not certain" --> F
    F -- "chosen" --> E
```

### Key concepts

```mermaid
flowchart TB
    subgraph FW["Framework, exists today"]
        CON["Connection"] --> RUN["Pass"]
    end
    subgraph MT["One meeting"]
        ITEM["Meeting row"] --> LINK["Note link"]
    end
    RUN --> ITEM
    LINK --> NOTE["Note"]
```

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Connection | One Granola key and its health | Workspace, by Priya | `integration_connections` |
| Owner | Who the connection belongs to | Alpha Capital, or Raj | `owner_type`, `owner_id` |
| Pass | One read of what changed | Every 15 min | `integration_sync_runs` |
| Read point | Changes after this time are still to read | 14:15 less 2 min | `settings.cursor_at` |
| Meeting row | The one row per meeting per firm, no summary | "Co-invest sync", pending | `integration_review_items` |
| Note link | This note came from that meeting | Note 91 ↔ `not_abc/12` | `integration_record_links` |
| Fingerprint | Digest of the note's text as last written | — | `integration_record_links.fingerprint` |
| Holding connection | The one connection that keeps a meeting up to date | Raj's | The row's `integration_connection_id` |

#### Holding connection

- **What:** several keys can return one meeting; exactly one connection holds it.
- **Why:** framework rows are unique per connection, but a meeting must be filed once per firm.

| Held by | Also read by | Result |
|---|---|---|
| Nobody | Workspace | Workspace holds it |
| Workspace | The meeting owner's own connection | Owner's connection takes over |
| Owner's own connection | Workspace | Workspace skips it |
| A disconnected connection | Any live one | The live one takes over |
| Another partner's connection | Workspace | Workspace skips it |

- **Does not cover:** which investor. That is ④.

### Walkthrough: one example, start to finish

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon 09:00 | Priya connects the workspace | Connect (①) checks the key | Connected |
| 2 | Mon 09:01 | Last 90 days are read | Read (②) lists, then fetches each | Activity: read 40 |
| 3 | — | "Q3 check-in" with Jane | Match (④) finds Acme Pension; File (⑤) writes | **Filed** |
| 4 | — | "Co-invest sync" with Jane and Mark | Match (④) finds two | **To review** |
| 5 | Mon 10:00 | Priya ticks both investors | Review (⑥) calls File (⑤) | **Filed**, two notes |
| 6 | Tue | Raj connects his own key | Recognise (③): his connection takes over his meetings | Private notes added |
| 7 | Wed | Priya edits the Q3 note; later Granola changes | File (⑤) sees a different fingerprint | Note unchanged |
| 8 | Thu | The key is revoked | Read (②) is refused | **Needs reconnecting**, one alert |

**What to notice:** nothing is guessed, a person's edit always wins, and steps 1, 2 and 8 are framework behaviour.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One way | The client has GET methods only | [②](#-read) |
| 2 | No new tables | Two framework tables hold everything | [Data model](#data-model-and-schema-changes) |
| 3 | One row per meeting | It says filed, waiting, ignored or discarded | [③](#-recognise) |
| 4 | Summary is not stored twice | Fetched again when a person files | [⑥](#-review) |

**FAQ**

| Question | Answer |
|---|---|
| Is AI used? | No. Attendee emails are exact data |
| Does the notes code change? | No |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    A["① GranolaConnectionsController<br/>+ GranolaProvider<br/>+ IntegrationConnection<br/><i>checks and saves the key</i>"]:::mod
    B["② IntegrationPassJob<br/>→ GranolaSync + GranolaClient<br/><i>reads what changed</i>"]:::mod
    C["③ GranolaMeetingStore<br/><i>one row per meeting per firm</i>"]:::new
    D["④ GranolaMeetingMatch<br/><i>emails to investors</i>"]:::new
    E["⑤ GranolaNoteFiler<br/><i>only writer of notes</i>"]:::new
    F["⑥ GranolaMeetingsController<br/><i>file, discard, re-match</i>"]:::new
    A -- "connection" --> B
    B -- "payload" --> C
    C -- "new" --> D
    C -- "accepted" --> E
    D -- "one investor" --> E
    D -- "reason" --> F
    F -- "investor ids" --> E
```

Green is new, amber changes existing framework files. Files are in the [LLD](lld.md#file-map).

### What the framework replaces

| First version | Now | New code left |
|---|---|---|
| `granola_connections` table | `integration_connections` | — |
| `granola_meetings` table | `integration_review_items` | `ignored` status |
| `notes.granola_meeting_id`, `notes.granola_digest` | `integration_record_links` | — |
| `GranolaSyncAllJob`, cron entry | `IntegrationSweepJob` | — |
| `GranolaSyncJob`, claim, retries | `IntegrationPassJob` | `sync_pass` |
| Failure handling, 24-hour clock | `IntegrationConnection` health | — |
| `GranolaConnectionFailedNotifier`, mailer | `IntegrationConnectionNotifier` | Recipient for personal connections |
| Entity settings panel | Settings › Integrations | Key form |
| WebMock stub | Simulated system | `GranolaMockApi` |
| `Note#update_investor` change | Done in the filer | — |

### What each box does

| # | Real parts | What it does | When it runs | What it decides |
|---|---|---|---|---|
| ① | `GranolaConnectionsController`, `GranolaProvider`, `IntegrationConnectionPolicy` | Checks the key, creates or reconnects | Request | Who may connect; one live per owner |
| ② | `IntegrationPassJob`, `GranolaSync`, `GranolaClient` | Lists and fetches meetings | Sweep, Sync now | When to move the read point |
| ③ | `GranolaMeetingStore` | Finds or writes the meeting row | Per page, per meeting | Skip, take over, or continue |
| ④ | `GranolaMeetingMatch` | Emails → investors, contact, reason | Per meeting | File, wait or ignore |
| ⑤ | `GranolaNoteFiler` | Creates and refreshes notes | From ②, ⑥ | Edited, deleted or free to write |
| ⑥ | `GranolaMeetingsController`, `GranolaMeetingPolicy`, `GranolaRematchJob` | The review page | Request | Who sees which rows |

### One run, end to end

```mermaid
sequenceDiagram
    participant Sweep as IntegrationSweepJob
    participant Job as IntegrationPassJob
    participant Sync as GranolaSync
    participant API as GranolaClient
    participant Store as GranolaMeetingStore
    participant Match as GranolaMeetingMatch
    participant Filer as GranolaNoteFiler
    Sweep->>Job: perform_later(connection, schedule)
    Job->>Job: claim_pass!
    Job->>Sync: sync_pass(connection, run)
    loop each page of 30
        Sync->>API: list_notes(created_after, updated_after, cursor)
        Sync->>Store: known(ids), firm-wide
        loop each new or changed meeting
            Sync->>API: get_note(id)
            Sync->>Match: call(connection, payload)
            Match-->>Sync: one investor
            Sync->>Filer: file(row, payload, investors)
            Filer->>Filer: lock, note, link, row accepted
        end
    end
    Sync->>Sync: move the read point
    Sync-->>Job: read, written, skipped, failed
    Job->>Job: record_success!
```

### Lifecycles

Meeting row (stored in `integration_review_items.status`):

```mermaid
stateDiagram-v2
    [*] --> accepted: one investor
    [*] --> pending: not certain
    [*] --> ignored: nobody known
    ignored --> accepted: re-match or changed
    ignored --> pending: re-match or changed
    pending --> accepted: person files
    pending --> dismissed: person discards
    accepted --> accepted: Granola changed
    dismissed --> [*]
```

- Screen words: pending = To review, accepted = Filed, dismissed = Discarded.
- The connection's lifecycle is the framework's, unchanged.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Settings › Integrations | No Granola | Card, connection page, Activity | Company admins |
| My profile | — | **Granola** card | Fund team members, own profile |
| Stakeholders menu | Notes, Needs Filing | + **Granola Meetings** | Anyone who can see a Granola connection |
| Granola Meetings | — | New page | Same |
| Investor › Notes | Manual notes | + imported notes | As today |

The main journey is in the [proposal](proposal.md#workflow-journey).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Key form | form | `integration_webhooks/new` | Settings › Integrations › Connect Granola | — | none, full submit | — | — | Connect, Cancel | ⓘ on the field: where the key is | FormCard |
| Connection page | show | `integration_connections/show`, reused | existing; My profile › Granola for a non-admin | Meetings, Activity | existing | existing | existing | existing | existing | existing |
| Granola Meetings | index | `needs_filing/index` | Stakeholders › Granola Meetings | status pills, lazy | row and counts by stream | 4, equal to rows per status | search by title | File, Discard, Re-match | title ⓘ; empty state per tab | `mw-100` |
| Profile card | card | `plaid/_bank_feed_card` | My profile | — | none | — | — | Connect, or Open | ⓘ privacy warning | in the page |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One way, GET only | The user's rule; also the smallest permission |
| D2 | Meeting row = `IntegrationReviewItem` | Already unique per external id with a status and reviewer |
| D3 | One holding connection per meeting | Framework uniqueness is per connection |
| D4 | Personal connections: owner kind `User` | Partners' private notes need their own key |
| D5 | Own page, not the CRM Review tab | That tab creates commitments |
| D6 | Own filer, shared fingerprint | `IntegrationCaptureFiler` handles one typed message by its sender |
| D7 | Note code untouched | Business code never calls integrations |
| D8 | Polling, no webhooks | Registering one writes to Granola |
| D9 | Matching follows Smart email filing | One rule for "who is this about" |

#### D1. One way, GET only
- **Problem:** Granola's API now also imports, deletes and registers webhooks.
- **Decision:** `GranolaClient` has `list_notes` and `get_note` only. `revoke` on disconnect does nothing.
- **Why:**
  - Confirmed by the user on 2026-12-23.
  - A bug can't damage a partner's Granola.
- **Not chosen:** a two-way client "for later" — nobody asked for it.
- **Where:** `GranolaClient`; proved by E12.

#### D2. The meeting row is a review item
- **Problem:** we must remember every meeting, including ignored and discarded ones.
- **Decision:** one `IntegrationReviewItem` per meeting, `external_type` "Meeting", plus a new status `ignored`.
- **Why:**
  - Unique index, status, reviewer and 4 KB `fields` exist.
  - 4 KB leaves no room for a summary, so content minimisation is built in.
- **Not chosen:** a `granola_meetings` table — it repeats this one. `upsert_from!` is not used either: its return and flag rules are for deals.
- **Where:** `GranolaMeetingStore`.

#### D3. One holding connection
- **Problem:** Raj's key and the workspace key both return "Q3 check-in".
- **Decision:** the store looks across all the firm's Granola connections, using the table in [Holding connection](#holding-connection). Taking over creates the row and links on the new connection and deletes the old ones, in one transaction.
- **Why:**
  - Only the owner's key returns private notes, so it must win.
  - Otherwise a workspace read would erase them.
- **Not chosen:** a firm-wide unique index — it would change the table for every connector.
- **Where:** `GranolaMeetingStore`, under the lock in [Transactions](#transactions-and-queries).

#### D4. Connections that belong to a person
- **Problem:** the framework allows firm, fund and company owners, and only company admins.
- **Decision:** add `User` to `OWNER_TYPES`. The policy adds one rule: you may manage a connection you own. Alerts go to the owner.
- **Why:**
  - Granola notes are private by default; a workspace key misses them.
  - Confirmed by the user on 2026-12-23, as phase 5.
- **Not chosen:** firm-owned rows with a user id in settings — access would hang on a JSON value.
- **Where:** `IntegrationConnection`, `IntegrationConnectionPolicy`. **This changes shared code**, so it is its own phase (5). Phases 1–4 work without it.

#### D5. Own review page
- **Problem:** the Review tab's Accept form asks for a fund and an amount.
- **Decision:** a `Granola Meetings` page across connections.
- **Why:** one inbox for an admin with several connections, and no branches in CRM code.
- **Also in Integrations:** the connection page has a **Meetings** tab showing the same list for that connection (user, 2026-12-23).
- **Not chosen:** provider hooks in `IntegrationReviewItemsController` — two unrelated forms behind one action.
- **Where:** `GranolaMeetingsController`.

#### D6. Own filer
- **Problem:** Slack capture already files notes once and protects edits.
- **Decision:** reuse its record link and `plain_text_fingerprint`, not the filer.
- **Why:** capture recreates a deleted note, limits text to 10,000 characters, takes plain text and one owner. Granola needs the opposite of each.
- **Not chosen:** options on `IntegrationCaptureFiler` — four switches for one caller.
- **Where:** `GranolaNoteFiler`.

#### D7. Notes code untouched
- **Problem:** saving a note sets the investor's last interaction to the note's created date.
- **Decision:** the filer reads the date first and, in the same transaction, sets it to the later of that and the meeting date. The "until someone edits it" sentence is part of the note's text.
- **Why:** manual notes keep today's behaviour exactly.
- **Not chosen:** a Granola branch in `Note` — a core model would know about a connector.
- **Known limit:** editing an imported note by hand sets last interaction to its import date, as for every note today.
- **Where:** `GranolaNoteFiler`.

#### D8. Polling
- **Problem:** Granola added webhooks after the first version.
- **Decision:** poll every 15 minutes.
- **Why:** 15 minutes is enough, and registering an endpoint is a write (D1).
- **Not chosen:** asking admins to register it by hand — more setup for a few minutes gained.
- **Where:** `pass_interval`.

#### D9. Matching
- **Problem:** email filing has since set the house rule for matching people.
- **Decision:** approved contacts or primary email; staff excluded; merged-away stakeholders excluded; domain from `primary_email_domain`, never `InvestorEmailMatcher::GENERIC_DOMAINS`.
- **Why:** the same person must lead to the same investor in both features.
- **Not chosen:** calling `FirmEmailMatch` — it needs a verified email and picks KYCs.
- **Where:** `GranolaMeetingMatch`.

**FAQ**

| Question | Answer |
|---|---|
| Which shared files change? | Listed in the [LLD file map](lld.md#file-map); all small |
| Why not OAuth? | Granola's API uses keys. OAuth is only for its MCP server |

---

## 3. One card per box

### ① Connect

| Owns | Reads / receives | Produces |
|---|---|---|
| The key check and form | A pasted key | A connection, a queued pass |

- New provider hook `connect_by_key?` (default false). The catalogue card, the Reconnect link and `IntegrationSimulation` use it.
- `configured?` is true everywhere: there is no app to register.
- Checking the key is one `list_notes(page_size: 1)`.
- One live connection per owner, checked under the firm's row lock, as `IntegrationOrganisationChoice.connect!` does.

| Role | Workspace connection | Own personal connection | Another person's |
|---|---|---|---|
| Company admin | All | All | View, sync, pause, disconnect |
| Fund team member | None | All | None |
| Investor, advisor | None | None | None |
| Support signed in as the user | No connect or reconnect | Same | Same |

**Worked examples:** H1, H7, H9, E11, E22, X1–X3, X8, X9, X13, X14.

| Question | Answer |
|---|---|
| Can CapHive tell a personal key from a workspace key? | No, the API doesn't say. The form asks for the right one |

### ② Read

| Owns | Reads / receives | Produces |
|---|---|---|
| The read point and the HTTP calls | A connection | Payloads, counts |

```mermaid
flowchart TD
    S(["sync_pass"]) --> L["list: created_after = connected − 90 days<br/>updated_after = read point"]
    L --> K{"known and<br/>unchanged?"}
    K -- "yes" --> N
    K -- "no" --> Q{"500 fetched?"}
    Q -- "yes" --> H["stop; read point stays"]
    Q -- "no" --> G["get_note"] --> P["③ ④ ⑤"] --> N{"more?"}
    N -- "yes" --> K
    N -- "no" --> F{"any failed?"}
    F -- "no" --> M["read point = start − 2 min"]
    F -- "yes" --> R["raise Rejected with counts"]
```

- On the first pass there is no read point, so only `created_after` is sent.
- A stopped pass loses nothing: the next one skips rows it already holds.
- A failed meeting gives a Failed Activity entry but doesn't count against health.
- A 404 on `get_note` skips that meeting. Rows with `deleted_at` are skipped.

| Granola answers | Raised | Result |
|---|---|---|
| 401 | `Refused` | Needs reconnecting |
| 403 | `Refused` with a plain reason per code | Same, with the reason |
| 429 | `Transient` with Retry-After | Framework retry |
| 5xx, timeout | `Transient` | Framework retry; Sync failing after 24 h |
| Other 4xx | `Rejected` | Failed entry |

**Worked examples:** H3, E12, E15, E16, E20, X4, X5, X10, X12, X15.

| Question | Answer |
|---|---|
| Why 500? | At 5 requests a second that is well inside the 30-minute claim |

### ③ Recognise

| Owns | Reads / receives | Produces |
|---|---|---|
| The meeting row | Granola ids, payload | Skip, take over, or continue |

- `fields`: title, meeting time, owner, first 20 attendees and their count, reason, up to 5 suggested investor ids, link, Granola's `updated_at`.
- Unchanged means the stored `updated_at` equals the listed one.
- Dismissed rows are never touched. Pending rows update their suggestions only.

**Worked examples:** E1, E8, E18, E19, E23, E25, E27, E28.

| Question | Answer |
|---|---|
| What if a takeover fails part-way? | It is one transaction, so the old connection still holds the meeting |

### ④ Match

| Owns | Reads / receives | Produces |
|---|---|---|
| The decision | Attendee emails | Investors, contact, reason |

```mermaid
flowchart TD
    A(["attendee emails"]) --> B["remove firm staff"]
    B --> C{"anyone left?"}
    C -- "no" --> I(["ignored"])
    C -- "yes" --> D["approved contacts or primary email"]
    D --> E{"how many investors?"}
    E -- "1" --> W{"author may<br/>add a note?"}
    W -- "yes" --> F(["file"])
    W -- "no" --> R(["review"])
    E -- "2+" --> R
    E -- "0" --> G{"same company<br/>domain?"}
    G -- "yes" --> R
    G -- "no" --> I
```

- **Author:** the meeting owner if an active user of the firm, else the person who connected if active. With neither, it goes to review.
- The author check is `NotePolicy#create?`.

**Worked examples:** H2, H4, H5, E2, E3, E5, E13, E14.

| Question | Answer |
|---|---|
| Unknown colleague of a known contact? | Still filed; unknown people don't make it uncertain |

### ⑤ File

| Owns | Reads / receives | Produces |
|---|---|---|
| Every note written | Row, payload, investors | Notes, links, last interaction |

| Link | Note | Fingerprint | Action |
|---|---|---|---|
| None | — | — | Create |
| Exists | Exists | Same | Update |
| Exists | Exists | Different | Leave, count skipped |
| Exists | Gone | — | Leave, count skipped |
| Exists | Date changed by hand | Same | Leave, count skipped (E26) |
| Exists | Can't be saved: its contact left the investor | Same | Leave, count skipped (E24) |

- A workspace key never writes over a note that has the owner's private notes: it can't see them.

- Text: title, summary, "Private notes" when returned, source line with the Granola link.
- Markdown is rendered with HTML escaped and safe links only.
- The note's contact is the first matched approved contact of that investor, or none.

**Worked examples:** H2, H6, H8, E4–E7, E17, E24, E26.

| Question | Answer |
|---|---|
| If a reviewer files, who is the author? | The usual author; the reviewer when there is none. The reviewer's own access is checked, and the row records them |

### ⑥ Review

| Owns | Reads / receives | Produces |
|---|---|---|
| The page and its actions | Rows of connections the user can see | Calls to ⑤ |

| Verb and path | Does | Responds with |
|---|---|---|
| `GET /integrations/granola/meetings?status=` | One page of 25 | HTML |
| `POST …/:id/file` | Fetch the summary, file | Row removed, counts |
| `POST …/:id/discard` | Dismiss | Row removed, counts |
| `POST …/:id/rematch` | Fetch, match, route | Row removed or replaced |
| `POST …/rematch_all` | Queue `GranolaRematchJob` | Flash |

- Granola is called before any lock is taken.
- If Granola is busy: "Granola is busy. Try again shortly." Nothing changes.

**Worked examples:** H4, H5, E8–E10, E19, E21, X6, X7, X11.

| Question | Answer |
|---|---|
| Why isn't the summary shown before filing? | It isn't stored. **Open in Granola** shows it |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    direction LR
    namespace Framework {
        class IntegrationConnection {
            <<Model, OWNER_TYPES + User>>
        }
        class IntegrationPassJob {
            <<Job>>
        }
        class IntegrationReviewItem {
            <<Model, + ignored>>
        }
        class IntegrationRecordLink {
            <<Model>>
        }
        class IntegrationConnectionPolicy {
            <<Policy, + owner rule>>
        }
    }
    namespace Granola {
        class GranolaProvider {
            <<Provider>>
            +connect_by_key?()
            +connect!(owner, key, user)
            +reconnect_with!(connection, key, user)
            +sync_pass(connection, run)
        }
        class GranolaClient {
            <<HTTP, GET only>>
            +list_notes()
            +get_note(id)
        }
        class GranolaSync {
            <<Service>>
            +call()
        }
        class GranolaMeetingStore {
            <<Service>>
            +known(ids)
            +take_over!(row)
            +save!(payload, status)
        }
        class GranolaMeetingMatch {
            <<Service>>
            +call()
        }
        class GranolaNoteFiler {
            <<Service>>
            +file!()
            +refresh!()
        }
        class GranolaMeetingsController {
            <<Controller>>
        }
        class GranolaConnectionsController {
            <<Controller>>
        }
        class GranolaMeetingPolicy {
            <<Policy>>
        }
        class GranolaRematchJob {
            <<Job>>
        }
    }
    IntegrationPassJob --> GranolaProvider
    GranolaProvider --> GranolaSync
    GranolaSync --> GranolaClient
    GranolaSync --> GranolaMeetingStore
    GranolaSync --> GranolaMeetingMatch
    GranolaSync --> GranolaNoteFiler
    GranolaMeetingStore --> IntegrationReviewItem
    GranolaNoteFiler --> IntegrationRecordLink
    GranolaMeetingsController --> GranolaNoteFiler
    GranolaMeetingsController --> GranolaMeetingPolicy
    GranolaRematchJob --> GranolaMeetingMatch
    GranolaConnectionsController --> GranolaProvider
    GranolaConnectionsController --> IntegrationConnectionPolicy
    GranolaProvider --> IntegrationConnection
```

### Data model and schema changes

**No migration.** Existing columns are enough.

| Table | How Granola uses it |
|---|---|
| `integration_connections` | `credentials` = the key, encrypted. `settings` = `key_last4`, `cursor_at`. `external_account_id` is not used |
| `integration_review_items` | `external_type` "Meeting", `external_id` `not_…` (18 characters, limit 64), new status `ignored` (7, limit 10), `record` = first note |
| `integration_record_links` | `external_type` "Meeting", `external_id` `not_…/<investor id>`, `local` = the note, `origin` "external" |
| `entities.enabled_integrations` | `granola` appended as the last flag; off for every firm |

**Changes to existing models**

- `IntegrationConnection`: owner kind `User`; alerts to a `User` owner.
- `IntegrationReviewItem`: status `ignored`.
- `IntegrationPassJob`: a refusal keeps the connector's plain reason when the connector answers `explains_refusals?` (Granola only). The others still write "refused CapHive's access".

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | Connection id | Never syncs in the request |
| ② → ③ | Ids, then payload | Only ② and ⑥ call Granola |
| ③ → ④ | New, ignored or pending meeting | ④ reads only |
| ③ → ⑤ | Accepted row | Refresh only |
| ④ → ⑤ | Investors and contact | ⑤ is the only writer of notes |
| ④ → ⑥ | Reason and suggestions on the row | — |
| ⑥ → ⑤ | Investor ids and the reviewer | Policy checked first |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Needs reconnecting | Key refused | Company admins; the owner for a personal connection | Email + in-app | No | On | Per transition |
| Sync failing | 24 h without success | Same | Email + in-app | No | On | Per transition |

- **Investors:** none. These notes are internal.
- **New meetings to review:** none. The existing new-items alert speaks of won deals and would fire up to every 15 minutes. The page shows counts instead.
- No mailer changes: only the recipient list does.

### Cross-cutting concerns

#### Transactions and queries

| Operation | In a transaction? | Why |
|---|---|---|
| File, refresh or take over one meeting | Yes, with the firm's Granola connection rows locked in id order | Two connections can't file one meeting at once |
| Connect | Yes, firm row locked | One live connection per owner |
| Read point | Single update | Written only after a complete pass |

No request to Granola is made inside a transaction.

#### Exception handling and monitoring

| Failure | Who is told | Channel |
|---|---|---|
| Key rejected on Connect | The user | Form error |
| Refused in a pass | Admins, or the owner | Alert |
| Temporary failure | Nobody until 24 h | Activity |
| One meeting fails | CapHive | Exception mail + Failed entry |
| Unexpected error | CapHive | `IntegrationJobFailure` |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `integrations/granola`; depends on notes and investors, never the reverse | `integrations/plaid` | all |
| 2 | Thin controllers | Authorize, call a service, respond | `TallyConnectionsController` | ①⑥ |
| 3 | Single responsibility | HTTP, store, match and file are separate | Plaid client and sync | ②–⑤ |
| 4 | Reuse | Connection, pass, health, links, fingerprint | — | all |
| 5 | Configuration as data | Per-firm flag, `settings` | entitlements | ① |
| 6 | State machines | Row and connection statuses | `IntegrationReviewItem` | ③ |
| 7 | Append-only audit | Activity entries | `IntegrationSyncRun` | ② |
| 8 | Background work | Pass is idempotent, one at a time | `IntegrationPassJob` | ② |
| 9 | Notifications | Existing notifier | `IntegrationConnectionNotifier` | — |
| 10 | UI | Turbo rows, existing screens copied | Needs Filing | ⑥ |
| 11 | Queries | Batched per page, bounded | — | ③ |
| 12 | AI | Not needed — exact data | — | — |
| 13 | Rollout | Per firm; personal connections last | entitlements | — |
| 14 | YAGNI / DRY | No tables, no webhooks, no transcript | — | — |

#### Performance

**Query budget**

| Page / job | Rows | Queries | Preloads / grouped | Per-row lookups avoided |
|---|---|---|---|---|
| Granola Meetings | 25 | ≤ 12 | Suggested investors in one query; counts grouped | Investor name, policy per row |
| File, discard, re-match | 1 | ≤ 30 | — | — |
| Pass, per page | 30 | ≤ 3 | Rows by id in one query | One lookup per meeting |
| Pass, per new meeting | 1 | ≤ 40 (measured 37; mostly the note's own callbacks) | — | — |
| Sidebar link | — | ≤ 1 | Memoised per request | — |
| My profile card | 1 | ≤ 2 | — | — |

- Nothing touches the large tables.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | `authorize` on every action; the owner rule is explicit | ①⑥ | X2, X13, X14 |
| 2 | Tenant isolation | Connections by policy scope; rows through them; investors by scope and firm | ①⑥ | X6 |
| 3 | Mass assignment | Only `api_key`, `personal`, `simulated`, `investor_ids` are read; the owner is the signed-in user or their firm, never an id | ① | X2 |
| 4 | No code from data | Provider from the fixed registry | ① | existing |
| 5 | Injection | Bound parameters | ④ | existing scan |
| 6 | Background jobs | Take ids, reload, check the switches again | ② | existing |
| 7 | Files | N/A — attachments are not fetched | — | — |
| 8 | AI | N/A — no AI | — | — |
| 9 | Webhooks, tokens | N/A — nothing inbound | — | — |
| 10 | Rate limiting | 0.2 s between calls, 500 per pass, one pass at a time | ② | E16 |
| 11 | Audit and logging | Credentials left out of audits; summaries never logged | ① | H7 |
| 12 | Verification | Brakeman, bundler-audit, security feature | — | sec |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | N/A — none | — | — |
| 15 | Hosts and URLs | API host fixed; the note link must be `https` on `granola.ai` | ②⑤ | E17 |
| 16 | At the endpoint | Same policy behind hidden buttons | ①⑥ | X2, X11 |
| 17 | Impersonation | No connect or reconnect in a support session | ① | X8 |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | Connected, reconnected, disconnected | ① | H7 |
| 21 | PII and secrets | Key encrypted and filtered; `fields` already in `DevPiiScrubber` | ①③ | H7 |
| 22 | Emails with access | Links open signed-in pages | — | X4 |
| 23 | Front end | Escaped markdown, safe links | ⑤ | E17 |
| 24 | Inbound and switch-on | N/A — nothing inbound | — | — |

- **Privacy:** company admins can see the title, date and attendees of a partner's ignored meetings. The profile card says so before connecting.

### Worked examples

All 52 rows (H1–H9, E1–E28, X1–X15) are in [business-rules.md](business-rules.md).

### Testing

- Cucumber only, against the simulated Granola. Five features under `features/integrations/` and one under `features/security/`.
- `simulator_contracts.feature` covers the two client methods.

### Risks and open questions

- Fingerprints could differ after a Rails upgrade → notes stop updating; they are never overwritten.
- One shared email on two investors sends meetings to review → intended.
- Shared policy change → own phase, with the existing connection features re-run.
- A non-admin owner reaches more than intended → `update?` (all set-up screens) stays company admin only; an owner has a short list of actions (`manage?`). X14 posts to the set-up screens and checks no investor name comes back.
- A meeting that can never be saved keeps its sync Failed → the known causes are skipped instead (E24); any other is reported each time.

**Assumptions made while building** (no one was available to ask):

| # | Assumption | Change it by |
|---|---|---|
| A1 | Meetings that didn't change are not counted as skipped in Activity | `GranolaSync#read_page` |
| A2 | A firm may have one real and one simulated workspace connection at the same time | `GranolaProvider#connected?` |
| A3 | Company admins see the title, date and attendees of meetings read by a partner's key; the partner is told so before connecting | D4 |
| A4 | While a person is switched into another firm as an advisor, their own Granola is not read | `GranolaProvider#sync_pass` |

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Does Granola change `updated_at` when an old note is shared into a space later? | Not documented. Test with a real key in phase 2. If not, once a day read the last 14 days by `created_after` only | Check in phase 2 |
| 2 | Are `created_after` and `updated_after` combined? | Assumed yes; not stated. Older rows are also dropped in code | Check in phase 2 |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| granola-pilot | production | Admin › Entities › firm › Enabled integrations › tick **Granola** | Off by default | A pilot admin sees **Connect** |
| granola-guide-faqs | production | `bin/rails guide_faqs:import_markdown REFRESH=1`, then `bin/rails guide_search:reindex` | New FAQs | FAQ Manager lists them |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D3 and D4: the only parts the framework doesn't already do |
| How is it switched off? | Untick Granola for the firm. Notes stay |
