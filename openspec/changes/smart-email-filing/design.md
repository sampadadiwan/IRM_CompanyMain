# Smart Email Filing — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/platform/email-filing/spec.md) · [Business rules](business-rules.md) · [Mocks](mocks/index.html)

## Contents
- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model and schema changes](#data-model-and-schema-changes) · [Component contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting concerns](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds
- An email reaches CapHive, CapHive finds the record it belongs to, and saves it there with its files.
- If it isn't certain, the email waits for a person to choose.
- It extends today's SendGrid webhook and the mail add-ins' filing model (`IncomingEmail`).

### The idea in one picture

```mermaid
flowchart LR
    A["① Email arrives<br/>from staff or an investor"]
    B["② Read the address<br/>which firm or record?"]
    C["③ Find the match<br/>exactly one record?"]
    D["④ Save the email<br/>with its files"]
    E["⑤ Needs Filing<br/>a person chooses"]
    F["⑥ Confirm<br/>tell the sender"]
    G["⑦ Reply address<br/>replies come back"]
    A -- "email" --> B
    B -- "firm address" --> C
    B -- "record address" --> D
    C -- "certain" --> D
    C -- "not certain" --> E
    E -- "chosen" --> D
    D -- "result" --> F
    G -- "reply" --> A
```

### Key concepts

```mermaid
flowchart TB
    subgraph ADDR["Addresses"]
        FA["Firm address"]
        RA["Record address"]
        OA["Old-style address"]
    end
    subgraph MAIL["One saved email"]
        W["Waiting"] --> FI["Filed"]
    end
    FA --> W
    FA --> FI
    RA --> FI
    OA --> W
```

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Firm address | The firm's one address; CapHive finds the record | `acme@prod.caphive.app` | `entity_settings.mailbox` |
| Record address | One record's address, with a random code | `kyc-23-x7k2m9qd4t@…` | `record_email_addresses` |
| Old-style address | Type and id only, so guessable | `individual_kyc.23@…` | Not stored |
| Verified sender | SendGrid's own check passed **for the From domain** | Ravi from `acme.com` | Not stored |
| Waiting | A saved email with no record yet | "Meera has 2 KYCs" | `incoming_emails.owner_id` is NULL |
| Filed | A saved email with a record | On Meera's KYC | `incoming_emails.owner_*` |
| Filing reason | Why it was filed, or why it waits | `many_kycs` | `incoming_emails.filing_reason` |
| Suggestion | A likely record, found on arrival | KYC: Meera Shah | `incoming_emails.filing_suggestions` |
| Confirmation | The email telling staff the result | "Filed: Signed KYC form" | `incoming_emails.confirmation_sent_at` |

#### Verified sender
- **What:** proof that the email really came from the From address's domain.
- **Why:** anyone can type `ravi@acme.com` as the sender.

| SendGrid says | From | Verified? |
|---|---|---|
| DKIM pass for `acme.com` | `ravi@acme.com` | Yes |
| DKIM pass for `mail.acme.com` | `ravi@acme.com` | Yes, subdomain |
| SPF pass, envelope sender at `acme.com` | `ravi@acme.com` | Yes |
| DKIM pass for `evil.com` | `ravi@acme.com` | **No** |

- Only SendGrid's own `dkim`, `SPF` and `envelope` fields are read. The raw headers can contain lines the sender wrote.
- **Does not cover:** record addresses. Their secret code is the permission, because 28% of real senders were people CapHive didn't know.

### Walkthrough: one example, start to finish

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon 10:14 | Ravi forwards "Signed KYC form" to `acme@…` | Reading the address (②) finds Acme | — |
| 2 | Same moment | Meera is in the forwarded text | The match (③) finds one stakeholder with one KYC | **Filed** on her KYC |
| 3 | 10:15 | Ravi gets "Filed: Signed KYC form" | Confirm (⑥) | Same as row 2 |
| 4 | Tue | Meera now has a second KYC; Ravi forwards again | The match (③) finds two | **Waiting**, two suggestions |
| 5 | Tue | Anita picks "Shah Family Trust" | Needs Filing (⑤) calls the move | **Filed** on that KYC |
| 6 | Wed | It should have been the personal KYC | "Move" uses the same operation | **Filed** on the personal KYC |

**What to notice:** nothing is guessed, nothing is lost, and choosing and moving are the same action.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Certain or wait | No "probably" filing | [③](#-find-the-match) |
| 2 | Waiting = no record | No separate status to drift | [⑤](#-needs-filing) |
| 3 | A code is the permission | Record addresses can't be guessed | [②](#-read-the-address) |
| 4 | One switch | Works only where the webhook is verified | [D3](#d3-one-switch-webhook-verification) |

**FAQ**

| Question | Answer |
|---|---|
| Is AI used? | No, only fixed rules |
| Do the add-ins change? | No |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    A["① IncomingEmailsController#sendgrid<br/><i>checks the token</i>"]:::mod
    B["② InboundEmail + InboundEmailRoute<br/><i>reads and routes</i>"]:::new
    C["③ FirmEmailMatch<br/><i>finds one record or says why not</i>"]:::new
    D["④ InboundEmailReceive + IncomingEmail<br/><i>saves once, with files</i>"]:::mod
    E["⑤ Needs Filing + IncomingEmailMove<br/><i>a person chooses</i>"]:::new
    F["⑥ IncomingEmailConfirmationJob<br/><i>one email to staff</i>"]:::new
    G["⑦ RecordEmailAddress<br/><i>menu item and reply-to</i>"]:::new
    A -- "params" --> B
    B -- "firm" --> C
    B -- "record" --> D
    C -- "owner" --> D
    C -- "reason" --> E
    E -- "owner" --> D
    D -- "email id" --> F
    G -- "reply" --> A
```

**Green** new · **amber** modified.

### What each box does

| # | Box | What it does | When it runs | What it decides |
|---|---|---|---|---|
| ① | Webhook | Token check, deal mail, hand over | Request | Accept or refuse |
| ② | Read and route | Recipients, sender, forwarded sender | Request | Firm, record, old-style or unknown |
| ③ | Match | Firm address rules | Request | One record, or a reason and suggestions |
| ④ | Save | Email, files, dedup | Request | New or already saved |
| ⑤ | Needs Filing | List, file, move | Request | Who may see and choose |
| ⑥ | Confirm | Sends the result | Job | Send once |
| ⑦ | Record address | Creates, replaces; joins reply-to | Request / mail job | Which records have one |

### One run, end to end

```mermaid
sequenceDiagram
    participant SG as SendGrid
    participant C as IncomingEmailsController
    participant R as InboundEmailReceive
    participant M as FirmEmailMatch
    participant DB as IncomingEmail
    participant J as ConfirmationJob
    SG->>C: POST with token
    C->>R: call(params)
    R->>R: routes for To, CC, BCC
    R->>M: call(firm, email)
    M-->>R: owner, reason, suggestions
    R->>DB: save email and files
    R->>J: enqueue(email id)
    C-->>SG: 200
    J-->>J: email Ravi once
```

### Lifecycles

Derived from `owner_id`; nothing extra is stored.

```mermaid
stateDiagram-v2
    [*] --> Filed: one match
    [*] --> Waiting: not certain
    Waiting --> Filed: chosen
    Filed --> Filed: moved
    Waiting --> [*]: deleted
    Filed --> [*]: deleted
```

### What users see

| Where | Today | After | Who |
|---|---|---|---|
| Edit Entity | "Mailbox" text box | Name + fixed ending + Copy | Company admin |
| Stakeholders › Needs Filing | — | List, suggestions, File…, Delete | Admin: all. Staff: their own |
| KYC, commitment, fund | — | Emails tab | Staff who can see the record |
| Those pages + stakeholder | — | "Email to this record" in the breadcrumb **"+"** menu (and the phone "…" menu) | Same |
| Custom notification step 4 | — | "Save replies to the record" | Who edits it today |

Wireframes: [mocks](mocks/index.html). One wording change: "How it was filed" says **"Sent to this record's address"**, since CapHive can't tell a reply from a new email to the same address.

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter | Actions | Help | Width |
|---|---|---|---|---|---|---|---|---|---|---|
| Needs Filing | index | `capital_calls/_index` header, `incoming_emails/_index` table | Stakeholders › Needs Filing | — | File and delete remove the row | None; count badge | None; short work list | Suggestion, File…, Delete | Title ⓘ, empty state | full |
| File / Move | popup | `verify_bank_change_modal` | — | — | Loads in a frame | — | Stakeholder select | File Email, Cancel | Action card | modal |
| Emails tab | tab | `investors/_activity_panes` | page's | lazy pill | Frame | — | — | View, Move | Reason column | full |
| Email to this record | popup from the breadcrumb "+" menu | `layouts/_quick_menu` item, `layouts/_frame_popup` | — | — | Layout's `event_modal` frame | — | — | Copy, Open in email, New address | Warning text | modal |

**Help on every screen** (ships in the same phase as the screen)

| Screen | Tooltips (ⓘ) | Help text under fields / empty state |
|---|---|---|
| Edit Entity | What the address does | "Your team forwards or CCs emails here…"; why it is unavailable when verification is off |
| Needs Filing | Title; "Why it is here"; "Suggestions"; Delete | Blue explainer line; "Nothing waiting. Every email has been filed." |
| File / Move popup | — | "The email and its files move together. No one is emailed." |
| Emails tab | "How it was filed"; Move | "No emails yet" + how to send one |
| Email to this record | Menu item, and why it is greyed out when filing is off; New address | Who can use it; what replacing does |
| Custom notification | — | On / Off lines under the checkbox |

**User guide**

| Guide | Change |
|---|---|
| `email_filing_user_guide.md` (new) | Full guide with Where to find it, FAQ in the five standard groups, Related Guides; mapped to the page's guide icon |
| `gmail_addon_user_guide.md`, `outlook_setup_user_guide.md` | When to use the add-in or the address; Emails tabs |
| `custom_notifications_user_guide.md` | "Save replies to the record" |
| `entities_user_guide.md`, `investor_kyc_user_guide.md`, `capital_commitments_user_guide.md`, `investors_user_guide.md` | Short FAQ each, linking to the new guide |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Waiting means no record | One fact, no drift |
| D2 | Trust SendGrid's fields, matched to From | Headers can be forged |
| D3 | One switch: webhook verification | The sender check depends on it |
| D4 | Address codes in a table | Can be replaced |
| D5 | Firm address wins over a later deal name | No deal change |
| D6 | Staff access follows the record | One rule everywhere |
| D7 | Email folders carry no inherited access | Investors must not see them |
| D8 | Routing leaves the model | Callbacks hid the rules |

#### D1. Waiting means no record
- **Problem:** how to tell waiting from filed.
- **Decision:** `owner_id` NULL is waiting.
- **Why:** a status column could contradict `owner_id`.
- **Not chosen:** `status`, which repeats a known fact.
- **Where:** `IncomingEmail.needs_filing`.

#### D2. Trust SendGrid's fields, matched to From
- **Problem:** an attacker can pass DKIM for their own domain and write Ravi as the sender.
- **Decision:** the passing domain must equal the From domain or be its parent or subdomain.
- **Why:** this is the alignment idea behind DMARC.
- **Not chosen:** the deal mailbox's check, which accepts any pass and reads raw headers. It is left alone and listed under Risks.
- **Where:** `InboundEmail#verified_sender?`.

#### D3. One switch: webhook verification
- **Problem:** without the token, anyone could post a fake "verified" email.
- **Decision:** `EmailFiling.enabled?` is true only with `INCOMING_EMAIL_DOMAIN` set and `SENDGRID_INBOUND_ENFORCE=1`.
- **Why:** it can't be switched on unsafely, and US stays off because it can't enforce yet.
- **Not chosen:** a separate flag.
- **Where:** `EmailFiling`.

#### D4. Address codes in a table
- **Problem:** a leaked address must be replaceable.
- **Decision:** one row per address, `retired_at` when replaced. The code is 12 random characters from 29, about 58 bits.
- **Why:** an old address can still say which record it was for.
- **Not chosen:** a signature computed from the id, which can't be withdrawn for one record.
- **Where:** `RecordEmailAddress`.

#### D5. Firm address wins over a later deal name
- **Problem:** firms and deals share one domain.
- **Decision:** a firm can't take a deal's name. If a deal later takes a firm's name, the firm keeps the mail.
- **Why:** mail then lands in Needs Filing, where it is visible.
- **Not chosen:** a new check on the deal address model.
- **Where:** `FirmFilingName`, `IncomingEmailsController#sendgrid`.

#### D6. Staff access follows the record
- **Problem:** today any employee of the firm can open any filed email.
- **Decision:** a filed email is visible to those who can see its record; a waiting one to admins and its sender.
- **Why:** email can hold an investor's private documents.
- **Not chosen:** narrowing `IncomingEmailPolicy::Scope`, which the add-ins use before their own check.
- **Where:** `IncomingEmailPolicy`, `file_mail?` on three policies.

#### D7. Email folders carry no inherited access
- **Problem:** a new folder copies its parent's access rights, and a file copies its folder's.
- **Decision:** an email's folder drops the **inherited** investor grants each time it is set up. A grant a person made on that very folder stays.
- **Why:** staff reach files through the email, so nothing is lost.
- **Not chosen:** a private folder, which would also block employees.
- **Where:** `IncomingEmail#setup_document_folder`.

#### D8. Routing leaves the model
- **Problem:** `match_mailbox` and `set_owner` run as validations and can't return "why not".
- **Decision:** services do it; the callbacks go.
- **Why:** only the webhook relied on them.
- **Not chosen:** more callbacks.
- **Where:** `InboundEmailRoute`, `FirmEmailMatch`.

**FAQ**

| Question | Answer |
|---|---|
| Why process in the request? | It's a few indexed reads; SendGrid retries on failure |
| What about the investor presentations address? | Its branch can't be reached today. It stays off, because turning it on would start AI runs |

---

## 3. One card per box

### ① Webhook

| Owns | Receives | Produces |
|---|---|---|
| Token check, deal hand-off | SendGrid post | 200, or 401 |

- Order: token → firm or record address → deal address → everything else.
- An unknown address answers 200, so SendGrid doesn't retry it.

**Worked examples:** X3, X4 ([rules § 1](business-rules.md#1-receiving-and-matching--phase-1))

| Question | Answer |
|---|---|
| What if saving fails? | 500, and SendGrid retries |

### ② Read the address

| Owns | Reads | Produces |
|---|---|---|
| Parsing, routing | `envelope`, `to`, `cc`, `from`, body | One route per firm or record |

- BCC is only visible in `envelope.to`.
- Forwarded sender: the first "From:" line after a forward marker, from Gmail, Outlook or Apple Mail in English.
- Automatic mail stops here.
- A firm route is dropped when the same email also has a record route for that firm.

**Worked examples:** E1, E19–E21, X5

| Question | Answer |
|---|---|
| Forwarded in another language? | No match, so it waits |

### ③ Find the match

| Owns | Reads | Produces |
|---|---|---|
| Firm address rules | Contacts, stakeholders, KYCs | Owner or none, reason, suggestions |

```mermaid
flowchart TD
    A{"Verified<br/>staff?"} -- "no" --> W["Wait"]
    A -- "yes" --> B{"One<br/>stakeholder?"}
    B -- "no" --> W
    B -- "yes" --> C{"Sender may<br/>see it?"}
    C -- "no" --> W
    C -- "yes" --> D{"Mentions<br/>KYC?"}
    D -- "no" --> S["Stakeholder"]
    D -- "yes" --> E{"One KYC?"}
    E -- "yes" --> K["That KYC"]
    E -- "no" --> W
```

- Addresses considered: To, CC, forwarded sender. Outside senders' own address is used for suggestions only.
- Left out: CapHive addresses and the firm's own staff.
- `InvestorEmailMatcher` stays sender-only for the add-ins; its generic-domain list is reused.

**Worked examples:** H1, H2, E2–E6, E8, E9, X1

| Question | Answer |
|---|---|
| Why not file by domain? | One company can hold several stakeholders |

### ④ Save the email

| Owns | Receives | Produces |
|---|---|---|
| Email, files, dedup | Route and match | `IncomingEmail` |

- Dedup: message id + firm + record; for waiting emails, message id + firm.
- Files: existing `save_attachments` and its sender credit rule.
- Waiting files go to a folder of the email's own, `/Incoming Emails/Needs Filing/<id>`, removed once it is filed. Its files open only for those who may see the email.

**Worked examples:** E7, E22

| Question | Answer |
|---|---|
| No message id? | A digest of sender, subject, date and body is used |

### ⑤ Needs Filing

| Owns | Reads | Produces |
|---|---|---|
| List, file, move, delete | Waiting emails | Filed emails |

| Role | See waiting | File / move | See filed |
|---|---|---|---|
| Company admin | All of the firm's | To any record of the firm | Yes |
| Employee | Only those they sent in | To records they can see | If they can see the record |
| Investor, other firm | No | No | No |

- A move creates the new folder, moves this email's files, and keeps the old folder if other emails use it.

**Worked examples:** H4–H6, E10–E14, X6–X8

| Question | Answer |
|---|---|
| Is a move recorded? | Yes: who and when, in the audit trail |

### ⑥ Confirm

| Owns | Reads | Produces |
|---|---|---|
| One email per saved email | `sender_user_id` | Email, `confirmation_sent_at` |

- The row is claimed before sending, so a second run sends nothing.
- Marked as an automatic message, so other systems don't answer it.
- Names a record only if the recipient may see it.

**Worked examples:** H7, H8, E15–E17

| Question | Answer |
|---|---|
| Can links act on click? | No, they open a signed-in page |

### ⑦ Reply address

| Owns | Reads | Produces |
|---|---|---|
| Record addresses | Record | Popup, reply-to |

- `ApplicationMailer#send_mail` gets **one** addition: if the custom notification has `save_replies`, append the record's address.
- Skipped in sandbox and in previews.
- Offered for KYC, fund, capital call and distribution notifications.
- A call or distribution notice is about one investor's payment, which has no Emails tab. Its replies go to that investor's **commitment** (E26).

**Worked examples:** H9–H11, E18–E26, X9

| Question | Answer |
|---|---|
| Why keep the usual reply address? | So the team still sees the reply in its inbox |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Receive {
        class InboundEmail {
            +recipients
            +from_address
            +forwarded_from
            +verified_sender?
            +automatic?
        }
        class InboundEmailRoute {
            +for(email)
        }
        class FirmEmailMatch {
            +call(entity, email)
        }
        class InboundEmailReceive {
            +call(params)
        }
    }
    namespace Store {
        class IncomingEmail {
            +needs_filing
            +waiting?
            +release_folder!
        }
        class RecordEmailAddress {
            +for(record)
            +replace!(record)
        }
    }
    namespace Act {
        class IncomingEmailMove
        class IncomingEmailConfirmationJob
        class IncomingEmailMailer
    }
    InboundEmailReceive --> InboundEmail
    InboundEmailReceive --> InboundEmailRoute
    InboundEmailReceive --> FirmEmailMatch
    InboundEmailReceive --> IncomingEmail
    InboundEmailRoute --> RecordEmailAddress
    IncomingEmailMove --> IncomingEmail
    IncomingEmailConfirmationJob --> IncomingEmailMailer
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ incoming_emails : has
    entities ||--o{ record_email_addresses : has
    incoming_emails {
        bigint owner_id "NULL = waiting"
        bigint sender_user_id "NEW"
        string filing_reason "NEW"
        json filing_suggestions "NEW"
        string forwarded_from "NEW"
        datetime confirmation_sent_at "NEW"
    }
    record_email_addresses {
        bigint id PK
        bigint entity_id FK
        string owner_type
        bigint owner_id
        string local_part UK
        datetime retired_at
    }
    custom_notifications {
        boolean save_replies "NEW"
    }
```

**`incoming_emails`**: must say who sent it in and why it waits.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `sender_user_id` | Added, FK users | Who may see it while waiting; who gets the confirmation |
| `filing_reason` | Added, string 40 | "Why it is here" and "How it was filed" |
| `filing_suggestions` | Added, json | Worked out once, so the list doesn't search per row |
| `forwarded_from` | Added, string | Shown in the list |
| `confirmation_sent_at` | Added, datetime | Send once |
| `[entity_id, owner_id]` | New index | The waiting list |

**`record_email_addresses`** (new): private addresses that can be replaced.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added | Firm scoping |
| `owner_type`, `owner_id` | Added, indexed | The record |
| `local_part` | Added, unique, 60 | Lookup on arrival |
| `retired_at` | Added | Replaced addresses stop filing |

**`custom_notifications`**

| Column / index | What changed | Why it's needed |
|---|---|---|
| `save_replies` | Added, boolean, default false | The checkbox |

**Existing models changed** (approved in the proposal): `IncomingEmail`, `CustomNotification`, `EntitySetting` (name check), `ApplicationMailer` (one line and one private method), and `file_mail?` on the KYC, commitment and fund policies.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | SendGrid params | Parsed once |
| ② → ③ | Entity + `InboundEmail` | Firm routes only |
| ③ → ④ | owner, reason, suggestions | The match never writes |
| ⑤ → ④ | `IncomingEmailMove(user, email, owner)` | Only way to change the owner |
| ④ → ⑥ | Email id | After commit |
| ⑦ → ① | Address only | No direct call |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "Filed: …" | Filed on arrival | The verified staff sender | Email | No, internal | On | Yes, claimed row |
| "Needs filing: …" | Waiting on arrival | The verified staff sender | Email | No | On | Yes |
| KYC / fund / call / distribution custom notifications | As today | As today | As today | Yes | Reply-to changes only if ticked | As today |

- **Investors** get nothing new.
- Filing or moving by hand sends nothing; the person is on the screen.

### Cross-cutting concerns

#### Transactions and queries
- Saving an email and its suggestions is one row; files are saved after it, as today.
- A move updates the owner, folder and files in one transaction.

#### Exception handling and monitoring

| Failure | Result |
|---|---|
| Database error on arrival | 500; SendGrid retries; dedup makes that safe |
| One file refused | Email saved; logged, as today |
| Confirmation fails | Job retries; the claim is released |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `misc/incoming_emails` | — | ②–⑦ |
| 2 | Thin controllers | Services; Trailblazer for the move | `MailFilingCreate` | ④⑤ |
| 3 | Single responsibility | Parse, route, match and save are separate | — | ②–④ |
| 4 | Reuse | Folders, attachments, sender credit | `save_attachments` | ④ |
| 5 | Configuration as data | Firm name, checkbox | `EntitySetting` | ②⑦ |
| 6 | State machine | Derived: owner or none | — | ④ |
| 7 | Append-only | Retired addresses are kept; moves audited | `Trackable` | ⑤⑦ |
| 8 | Background work | Confirmation only | — | ⑥ |
| 9 | Notifications | Own mailer, fixed wording | `IntegrationMailer` | ⑥ |
| 10 | UI | Lazy frames, Bootstrap modals | see Screen standards | ⑤⑦ |
| 11 | Queries | Suggestions stored; owners batch-loaded | — | ⑤ |
| 12 | AI | Not needed: rules are enough | — | — |
| 13 | Rollout | Per region, by the switch | — | D3 |
| 14 | YAGNI | No rules editor, no thread matching | — | — |

#### Performance

| Page / frame / job | Rows | Queries budget | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| Needs Filing | 25 a page | ≤ 25 | Suggested records by type; file counts grouped | Policy per suggestion → one scope per type |
| Emails tab | 25 | ≤ 20 | File counts grouped | Owner is fixed |
| File popup | 1 | ≤ 20 | — | Records loaded after a stakeholder is chosen |
| Webhook, firm route | 1 | ≤ 40, without files | — | Addresses in one `IN` |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | `authorize` on every action; own rows via a scope | ⑤⑦ | X6–X9 |
| 2 | Tenant isolation | Target record must be in the email's firm | ⑤ | X6 |
| 3 | Mass assignment | Move takes a type and id only | ⑤ | X7 |
| 4 | No code from data | Fixed map of type names to models | ②⑤ | E21 |
| 5 | Injection | Bound values; subjects escaped; body sanitised as today | ⑤ | H4 |
| 6 | Background jobs | Takes an id; rechecks access before naming | ⑥ | E17 |
| 7 | Files | Existing upload checks and URLs | ④ | H1 |
| 8 | AI / LLM | N/A — none used | — | — |
| 9 | Webhooks, tokens | Token; unguessable, replaceable codes | ①⑦ | E20, X4 |
| 10 | Rate and cost | One confirmation per saved email; none to outsiders | ⑥ | E15, E16 |
| 11 | Audit and logging | Moves audited; addresses and bodies not logged | ⑤ | H6 |
| 12 | Verification | Brakeman, bundler-audit, direct-request scenarios | — | X6–X9 |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | Attachment names are labels only, as today | ④ | H1 |
| 15 | Hosts and URLs | Links use `safe_sub_domain` | ⑥ | H7 |
| 16 | Endpoint, not button | Same policy behind popup and action | ⑤⑦ | X7, X9 |
| 17 | Impersonation | N/A — no credentials granted | — | — |
| 18 | Second person on money | N/A — no money fields | — | — |
| 19 | Verification flags | N/A — filing never verifies a KYC | — | — |
| 20 | Security events | N/A — no roles or credentials | — | — |
| 21 | PII and secrets | `local_part` filtered from logs | ⑦ | — |
| 22 | Emails with access | Links need sign-in; no attachments | ⑥ | H7 |
| 23 | Front end | Existing clipboard controller; no `innerHTML` | ⑦ | H9 |
| 24 | Inbound and switch-on | Aligned DKIM or SPF; D3; post-deploy step | ② | X1, X4 |

### Worked examples
All 56 rows are in [business-rules.md](business-rules.md): H1–H11, E1–E36, X1–X9.

### Testing
- Cucumber only, posting through `post_to_sendgrid` as SendGrid does.
- Existing scenarios that expected old-style addresses or subject matching to file automatically change with the approved rule: `incoming_email.feature`, `sendgrid_inbound.feature` and the commitment one.

### Risks and open questions
- Unread list → the page is in the sidebar and in the bell menu, without a count (user decision, 2026-12-22).
- Existing unmatched emails will appear in the list → intended; they were invisible before.
- An existing `mailbox` value may be a full address → still recognised; the new check applies only when it changes.
- The deal mailbox accepts any DKIM pass, not just one for the sender's domain → outside this change; reported separately.

No open questions.

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| `enforce-webhook-in` | production_in | Follow `docs/operations/security_review_2026_10_flags.md` § 1, set `SENDGRID_INBOUND_ENFORCE=1` | Switches the feature on | Addresses show on a KYC |
| `enforce-webhook-staging` | staging_in | Same, for staging | Needed for QA | Same |
| `us-domain` | production_us | Leave off until R4 gives US its own domain | US shares India's domain | R4 done, then enforce |
| `guides` | production | `bin/rails guide_faqs:import_markdown REFRESH=1`, then `bin/rails guide_search:reindex` | The in-app FAQ and chatbot read synced entries | New guide's questions show on /faqs |
| `qa` | staging_in | Run `qa-checklist.md` | Real mailboxes | Signed off |
