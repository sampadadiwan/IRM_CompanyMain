# Smart Email Filing — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Screen mocks](mocks/index.html) · Design (written after the mocks are approved)
> **New to this? Start with the [Workflow Journey](#workflow-journey).**

> **Planning phase — no code changes.**

---

## Why

- CapHive can receive email and attach it to a record, but **no screen shows the address to use**.
- Email that can't be matched is **rejected and only logged**. Nobody at the firm sees it.
- Only the "To" line is read, so **CC and BCC don't work**.
- Filed emails are listed only on the stakeholder page, not on the KYC, commitment or fund.

## What Changes

1. **One address per firm.** Staff forward, CC or BCC emails to it.
2. **Needs Filing list.** Anything uncertain waits there with suggestions.
3. **Confirmation email** to the staff member who sent it, with a "Move it" link.
4. **"Email to this record"** in the breadcrumb "+" menu, with a private address for that record.
5. **"Save replies to the record" checkbox** on custom notifications. Only when it is ticked does that email's reply-to include the record's address.

Also:
- An **Emails tab** on KYC, commitment and fund pages, like the stakeholder's.
- **BREAKING:** old-style addresses (`individual_kyc.23@…`) can be guessed, so mail to them goes to Needs Filing instead of being attached automatically. The last one arrived on 30 September 2026.

### Key concepts

```mermaid
flowchart LR
    E["An email arrives"] --> F["Firm address"]
    E --> R["Record address"]
    F --> M{"Exactly one<br/>match?"}
    M -- "yes" --> S["Saved to<br/>the record"]
    M -- "no" --> N["Needs Filing"]
    R --> S
    N -- "staff choose" --> S
```

| Concept | What it means for you | Example |
|---|---|---|
| Firm address | One address for the whole firm; CapHive finds the record | `acme@prod.caphive.app` |
| Record address | A private address for one record, with a random code; no matching needed | `kyc-23-x7k2m9qd4t@prod.caphive.app` |
| Needs Filing | Emails that arrived but aren't attached to a record yet | "Meera has 2 KYCs" |
| Confirmation | An email telling staff where their email went | "Saved to KYC: Meera Shah" |
| Save replies to the record | A checkbox on a custom notification | "Please complete your KYC" |

**How the firm address finds the record** (fixed rules, no AI):

| # | Check | Result |
|---|---|---|
| 1 | Is the sender staff of this firm, and is the email genuinely from them? | No → Needs Filing |
| 2 | Look at every other address: To, CC, and the original sender inside a forwarded email | — |
| 3 | Do they point to exactly one stakeholder (a known contact, or the stakeholder's main email)? | No → Needs Filing |
| 4 | Do the subject or file names mention "KYC"? | No → saved to the stakeholder |
| 5 | Does that stakeholder have exactly one KYC? | Yes → saved to the KYC. No → Needs Filing |

- A shared email domain is only ever a **suggestion**; it never files by itself.
- The Gmail and Outlook add-ins keep their own sender-only matching, unchanged.

### Flow Diagram

Before: saving an investor's emailed document.

```mermaid
flowchart LR
    A["Investor emails<br/>a form"] --> B["Download it"] --> C["Find the record<br/>in CapHive"] --> D["Upload it"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D manual
```

After:

```mermaid
flowchart LR
    A["Investor emails<br/>a form"] --> B["Forward to the<br/>firm address"] --> C{"One match?"}
    C -- "yes" --> D["Saved;<br/>confirmation sent"]
    C -- "no" --> E["Pick it in<br/>Needs Filing"] --> D
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,D,E new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Anita | Company admin, Acme | Sets the firm address; clears Needs Filing |
| Ravi | Employee, Acme | Forwards emails |
| Meera | Investor in Fund I | Sends her KYC form |

### The journey on one page

```mermaid
flowchart TD
    subgraph PA["Part A — once"]
        A1["A1 Set the firm address"] --> A2["A2 Staff save it as a contact"]
        A3["A3 Tick 'Save replies' (optional)"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Ravi forwards the email"] --> B2{"B2 One match?"}
        B2 -- "yes" --> B3["B3 Saved and confirmed"]
        B2 -- "no" --> B4["B4 Choose in Needs Filing"] --> B3
        B5["B5 Meera replies to a CapHive email"] --> B6["B6 Saved to her KYC"]
    end
    subgraph PC["Part C — if it is wrong"]
        C1["C1 Move it"]
    end
    A2 --> B1
    A3 --> B5
    B3 --> C1
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Incoming email verification switched on | Otherwise anyone could post a fake email to CapHive | An existing security checklist step, done by operations |
| US region: its own incoming email domain | US and India share one today, and must not | An existing checklist item (R4); US stays off until then |

### Part A — once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Anita | Edit Entity › Email address for filing | Types `acme` | Refuses a name another firm uses | The full address, with Copy |
| A2 | Ravi | His email app | Saves the address as "CapHive" | — | — |
| A3 | Anita | Custom notification › step 4 | Ticks "Save replies to the record" | Applies to future sends only | The toggle is on |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Ravi | His email app | Forwards Meera's "Signed KYC form" | Checks it is really from Ravi, then finds Meera | — |
| B2 | — | — | — | Meera has one KYC: saved there. Two: waits | — |
| B3 | Ravi | His inbox | Reads the confirmation | — | "Saved to KYC: Meera Shah" |
| B4 | Anita or Ravi | Stakeholders › Needs Filing | Clicks a suggestion or "File…" | Moves the email and its files | The row disappears |
| B5 | Meera | Her email app | Replies to "Please complete your KYC" | Saves it to her KYC; Acme's usual reply address also gets it | — |

### Part C — if it is wrong

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Ravi | Confirmation › "Move it", or Emails tab › Move | Picks the right record | Moves the email and its files; records who moved it | It is in the new record's Emails tab |

### What goes wrong

- Meera has two KYCs → "Meera Shah has 2 KYCs, so we did not guess" → Ravi picks one.
- Someone outside Acme writes to the firm address → waits in Needs Filing; no confirmation is sent.
- An out-of-office reply arrives → ignored, so two systems never email each other in a loop.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Set the firm address | Anita | Once |
| 2 | Forward the email | Ravi | Every time |
| 3 | Choose a record | Ravi or Anita | Only when CapHive isn't sure |

---

## User Stories

- **US-1 Firm address:** as staff, I forward an email to one address so it is saved without uploading. *To, CC and BCC all work.*
- **US-2 Needs Filing:** as an admin, I see every unmatched email so none is lost. *Each row says why it is waiting.*
- **US-3 Confirmation:** as staff, I'm told where my email went so I can fix mistakes. *Staff only.*
- **US-4 Record address:** as staff, I copy a record's address so everything sent there lands on it. *It can be replaced if it leaks.*
- **US-5 Replies:** as an admin, I choose which notifications save replies. *Off by default.*

## UI Behavior

See the [mocks](mocks/index.html): settings, Needs Filing, file/move popup, confirmations, record page, custom notification checkbox.

## What This Feature Does NOT Cover

| Excluded | Why |
|---|---|
| Replies filed on the payment record itself | A call or distribution notice's replies are saved on the investor's commitment, which has the Emails tab |
| Reading attachments with AI to pick the record | Fixed rules first; can add suggestions later |
| Deals | They already have their own address, for notes and tasks |
| Add-in changes | Separate work |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Firm address name | Letters, numbers, dots, hyphens; not used by another firm; can't look like a record address | Blank (off) |
| Save replies to the record | On or off | Off |

## Behavior Rules

| Scenario | What the user sees |
|---|---|
| Same email arrives twice | Filed once |
| One email sent to two record addresses | Filed to both |
| Unknown person writes to a record address | Filed; files aren't credited to them as a user |
| Ravi can't see the matched stakeholder | Waits in Needs Filing; the confirmation doesn't name the stakeholder |
| Firm is in sandbox mode | Outgoing reply-to is unchanged |

## Resolved Design Decisions

| # | Decision | Recommended |
|---|---|---|
| 1 | Who sees Needs Filing? | Company admins see all; other staff see only emails they sent in |
| 2 | With "Save replies" on, does the team still get the reply? | Yes, both, so nobody misses an investor's reply |
| 3 | Do links in the confirmation act by themselves? | No, they open CapHive. Email scanners click links |
| 4 | Email from an investor straight to the firm address? | Always Needs Filing, never automatic |

## Capabilities

### New Capabilities
- `platform/email-filing`: firm and record addresses, matching, Needs Filing, confirmations, moving, reply saving.

### Modified Capabilities
None.

## Impact

Existing parts that change (**please approve these explicitly**):

| Part | Change |
|---|---|
| Shared email sending code | One addition: if the notification's checkbox is ticked, add the record's address to reply-to. All other emails are unchanged |
| Custom notifications | One new checkbox |
| Firm settings | The existing Mailbox setting is checked for format and uniqueness |
| Incoming email | Matching, waiting state, moving |
| New email | The confirmation is a separate new email |

## Benefits

1. No more download, search and upload.
2. No email disappears without anyone knowing.
3. Investors can answer by just replying.

## FAQ

| Question | Answer |
|---|---|
| Do existing notifications change? | No. The checkbox starts off |
| Can investors see filed emails? | No, not through the new tab or menu item |
| Does it cost AI credits? | No AI is used |
| What if a record address leaks? | "Get a new address"; mail to the old one then waits in Needs Filing |

## Design Principle for the Next Phase

- One filing path for every route (firm address, record address, move), reusing what the add-ins use.
- One matcher, extended for the firm address, not a second copy.
- Risks to settle in design: moving files between record folders, and file access after a move.
