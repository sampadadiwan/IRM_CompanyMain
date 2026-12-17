# Remove KRA lookups via Digio — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change.

---

## Why

- KRA now goes straight to CVL with the fund's own login, and it works on production.
- A fund without a working CVL connection still falls back to Digio, silently. Nobody can tell from the screen which route answered.
- CKYC already has no such fallback: no connection, no lookup. KRA should behave the same.
- On 17 December 2026 one fund on production has KRA on, and it is connected to CVL. Staging has none. Nobody loses KRA by this.

## What Changes

- **BREAKING** A fund with KRA on but no usable KRA connection can't look investors up. The user sees "KRA isn't set up for this fund yet."
- A fund with a connected KRA connection sees no change at all.
- KRA records fetched in the past, including through Digio, stay readable and can still fill a KYC.
- The **KRA service provider** setting goes. It only ever told Digio which KRA to ask.
- Digio itself stays: PAN verification, bank verification and e-sign are untouched.

### Key concepts

```mermaid
flowchart TD
    A["Fund with KRA on"] --> B{"Has a KRA connection<br/>that is Connected,<br/>Live, with a Server IP?"}
    B -- "yes" --> C["Lookup at CVL"]
    B -- "no" --> D["No lookup<br/>'KRA isn't set up<br/>for this fund yet'"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class D new
```

| Concept | What it means for you | Example |
|---|---|---|
| KRA connection | The fund's own CVL login, added by CapHive | Admin › KRA connections |
| Usable connection | Connected, Live and with a Server IP | `Live · Connected · 10.0.1.111` |
| Stored answer | A KRA record fetched and saved earlier | A Digio lookup from November |

- **Usable connection, in detail**
  - What: the one condition for a KRA lookup to run.
  - Why: CVL answers only the fund's own login, from the fund's whitelisted server.
  - What it does NOT cover: viewing or copying a record that is already saved.
  - Example: changing the password makes the connection **Not tested**, so lookups stop until someone clicks **Test connection**.

### Flow Diagram

Before: no connection means Digio.

```mermaid
flowchart LR
    A["Look up KRA"] --> B{"Usable<br/>connection?"}
    B -- "yes" --> C["CVL"]
    B -- "no" --> D["Digio,<br/>on CapHive's account"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class D manual
```

After: no connection means no lookup.

```mermaid
flowchart LR
    A["Look up KRA"] --> B{"Usable<br/>connection?"}
    B -- "yes" --> C["CVL"]
    B -- "no" --> D["'KRA isn't set up<br/>for this fund yet'"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | CapHive super user | Connects the fund's CVL login, once |
| Meera | Fund's compliance user | Looks investors up |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund has a CVL login and has<br/>whitelisted its server's IP at CVL"]
    end
    subgraph PA["Part A — once"]
        A1["A1 Add the KRA connection"] --> A2["A2 Test connection"]
        A2 --> A3{"A3 Connected?"}
        A3 -- "no: fix it" --> A1
        A3 -- "yes" --> A4["A4 Switch KRA on<br/>for the fund"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Enter PAN and<br/>date of birth"] --> B2{"B2 Connection<br/>usable?"}
        B2 -- "yes" --> B3["B3 Record from CVL"]
        B2 -- "no" --> B4["B4 'KRA isn't set up'<br/>fill by hand"]
    end
    Z1 --> A1
    A4 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| The fund's CVL API user, password, keys | The lookup uses them | The fund, from CVL |
| The fund's server, whitelisted at CVL | CVL answers only that IP | CapHive infra, then the fund |

### Part A — once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Admin › KRA connections › New | Enter the login and Server IP | Saves it encrypted | Status **Not tested** |
| A2 | Priya | The connection › **Test connection** | Click | Logs in to CVL | **Connected**, or the reason |
| A3 | Priya | Same | If Failed, fix what it names | — | The message from the test |
| A4 | Priya | Admin › Entities › the fund | Switch KRA on | Saves; no other setting is asked for | KRA on |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | New KYC › lookup form | PAN, date of birth, **Next** | Checks the connection | The KRA step |
| B2 | — | — | — | Usable → asks CVL. Otherwise → no call | — |
| B3 | Meera | KRA step | Review, **Use selected** | As today | The KYC filled |
| B4 | Meera | KRA step | **Continue without KRA data** | Nothing is sent anywhere | The KYC form, empty |

### What you see

```
KRA lookup
┌──────────────────────────────────────────────────────────────┐
│ ⚠  KRA record not available                                  │
│    KRA isn't set up for this fund yet. Fill the KYC by hand, │
│    and ask CapHive support to connect the fund's KRA account.│
└──────────────────────────────────────────────────────────────┘
 ← Back                                [Continue without KRA data]
```

### What goes wrong

- The fund changes its CVL password. Priya enters the new one and doesn't click **Test connection**.
- The connection is **Not tested**, so Meera's next lookup says "KRA isn't set up for this fund yet."
- Today it would have gone to Digio and nobody would have noticed.
- Fix: Priya clicks **Test connection**. Meera tries again straight away.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add and test the KRA connection | CapHive super user | Once per fund |
| 2 | Switch KRA on | CapHive super user | Once per fund |
| 3 | Look the investor up | Fund user or investor | Every KYC |

---

## User Stories

### US-1: No silent fallback

**As a** CapHive operator, **I want** KRA to run only on the fund's own connection, **so that** a broken connection is noticed instead of quietly served by Digio.

**Acceptance criteria:**
- With no connection, or one that is Not tested, Failed or has no Server IP, no request leaves for Digio or CVL.
- The user sees "KRA isn't set up for this fund yet."

### US-2: Nothing else changes

**As a** fund user, **I want** my connected fund's lookups and my saved KRA records to work as they do today, **so that** this release is invisible to me.

**Acceptance criteria:**
- A connected fund's lookup, review and prefill behave as before.
- A record fetched through Digio earlier can still be opened and copied into a KYC.
- PAN verification and bank verification still work.

### US-3: One less setting

**As a** CapHive super user, **I want** to switch KRA on without choosing a service provider, **so that** I am not asked for a setting nothing reads.

**Acceptance criteria:**
- **KRA service provider** is gone from Admin › Entity settings.
- KRA switches on without it.

---

## UI Behavior

### KRA step, fund with no usable connection

See the mockup in [What you see](#what-you-see).

**Behavior notes:**
- No **Try again** and no PAN / date of birth retry form: trying again can't help.
- **Continue without KRA data** and **Back** stay. With CKYC on, **Continue to CKYC** stays.
- **Re-fetch** on a saved KRA record answers with the same message.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Removing Digio for PAN, bank verification or e-sign | Not planned |
| Deleting the service-provider column from the database | A later release, once this one has settled |
| Deleting Digio KRA keys from staging's credentials | Optional cleanup, later |
| Hiding the KRA step for a fund with no connection | Not asked for; CKYC doesn't hide its step either |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| KRA switch on a fund | No service provider required | Off |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| No KRA connection | "KRA isn't set up for this fund yet. Fill the KYC by hand, and ask CapHive support to connect the fund's KRA account." |
| Connection Not tested or Failed | The same message |
| Connection without a Server IP | The same message |
| UAT connection, on production | The same message |
| Saved answer still inside its reuse time | The saved answer, as today |
| API lookup, no usable connection | 422, `kra_failed`, the same message |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Keep Digio as a fallback? | No |
| 2 | What about records fetched through Digio? | Kept, readable and usable |
| 3 | Drop the provider column now? | Not yet, so a rollback is safe |
| 4 | Ship separately? | No, same PR as [kra-registered-prefill](../kra-registered-prefill/proposal.md) |

---

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `kyc/kra-lookup`: lookups go to CVL only; no Digio route, no service provider.
- `kyc/kra-connection`: a connection that isn't usable means no lookup, instead of a Digio lookup.

---

## Impact

- The KRA step and KRA re-fetch.
- Admin › Entity settings loses one field.
- The "CKYC and KRA" user guide and the KRA setup runbook.
- Existing automated tests for KRA move from Digio to CVL.
- No data migration, no emails, no new permissions.

---

## Benefits

1. One way KRA works, the same as CKYC.
2. A broken connection shows up on the first lookup.
3. No paid Digio KRA calls on CapHive's account.

---

## FAQ

| Question | Answer |
|---|---|
| Does any client lose KRA on the day? | No. The one fund with KRA on is connected. The check is repeated just before deploy |
| What happens to saved KRA data? | Nothing |
| Is Digio switched off? | Only for KRA |
| Can we go back? | Yes, by reverting the release. No data is changed or dropped |

---

## Design Principle for the Next Phase

- Most of the risk is in the tests: many existing KRA scenarios get their answer from a Digio stub. Deleting the code and the tests together would hide a regression.
- The design must move those tests onto CVL first, and only then delete.
