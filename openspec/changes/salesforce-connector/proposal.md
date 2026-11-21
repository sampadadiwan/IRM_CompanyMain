# Salesforce Connector: Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey).**
> **Milestone:** M2 of the [integration showcase](../integration-showcase/proposal.md). Builds on
> [`integration-connections`](../integration-connections/proposal.md) and
> [`integration-simulated-systems`](../integration-simulated-systems/proposal.md).

> **Planning phase: no code changes.**

---

## Why

- Most of the VC and PE firms we talk to keep their LP relationships in **Salesforce**. Today the
  fund team retypes figures in both places: who committed, how much has been called and paid.
- Two jobs come up in every conversation:
  - **CapHive → Salesforce:** relationship managers want each LP's commitment, called, paid and
    unfunded figures on the LP's Salesforce record, kept current without anyone typing them.
  - **Salesforce → CapHive:** when fundraising marks an opportunity **Closed Won**, the fund team
    wants it to show up in CapHive ready to become an investor and a commitment, instead of an email.
- M1 proved Slack in both directions. Salesforce is the first system CapHive **reads from on a
  schedule**, so this change also builds the scheduled "fetch" engine every later connector reuses
  (Dynamics 365, HubSpot, Xero).
- We have no client Salesforce org, so a **simulated Salesforce** ships with it: demos and tests run
  against a faithful copy of Salesforce's API.

## What Changes

- **Connect Salesforce** from Settings › Integrations, by signing in to Salesforce (or to the
  simulated Salesforce). Same health, pause, reconnect and disconnect as Slack.
- **Matches:** each CapHive investor is matched once to its Salesforce **Account**. CapHive suggests
  matches by name, and an admin confirms them. Nothing is sent for an investor until it's matched.
- **Figures pushed to Salesforce:** for every matched investor, one **CapHive commitment** record per
  fund commitment appears on the LP's Account in Salesforce: fund, folio, currency, committed,
  called, paid, unfunded, distributed and a link back to CapHive. It updates when a call is
  approved, an LP pays in full or a distribution is approved, and on "Send all figures".
- **Won opportunities pulled into CapHive:** every hour (or on **Sync now**) CapHive reads the
  opportunities marked Closed Won since the last check. Each one lands in a **Review** list on the
  connection. Nothing is created in CapHive until a person accepts it.
- **Accepting** opens a short form, prefilled from Salesforce: the investor (an existing one or a new
  one), the fund, the committed amount and the folio id. Saving creates the investor (if new) and
  the commitment through CapHive's normal screens' rules. The commitment starts as **onboarding not
  completed**.
- **Simulated Salesforce:** its console shows Accounts, Contacts, Opportunities and CapHive
  commitments, with a **Mark Closed Won** button, faults (expired session, API limit, down,
  field rejected) and reset.
- **Two new showcase demos:** "LP pays → CRM updated" and "Opportunity won → draft LP".
- **For later connectors:** Dynamics 365 and HubSpot use the same matches, review list and
  scheduled fetch; only their vendor-specific part is new.

### Key concepts

```mermaid
flowchart LR
    C["Salesforce connection"] --> M["Matches<br/>investor ↔ Account"]
    M --> F["CapHive commitment<br/>records in Salesforce"]
    C --> P["Scheduled fetch<br/>(every hour, Sync now)"]
    P --> R["Review list<br/>won opportunities"]
    R -->|"Accept"| I["Investor + commitment<br/>in CapHive"]
    R -->|"Dismiss"| D["Dismissed"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Match | A CapHive investor paired with its Salesforce Account | Rhea Family Trust ↔ Account "Rhea Family Trust" |
| CapHive commitment record | A record CapHive keeps up to date on the Account, one per fund commitment | Alpha Growth Fund I · RHEA-01 · INR · committed 5,00,00,000 · paid 1,25,00,000 |
| Scheduled fetch | CapHive reading new changes from Salesforce on a timer | every 60 minutes, or when an admin clicks Sync now |
| Review list | Won opportunities waiting for a person to decide | "Nadia Holdings · Fund II · INR 2,00,00,000 · won Nov 18" |
| Accept / Dismiss | Turn a review item into CapHive records, or set it aside | Accept → investor + commitment; Dismiss → hidden |
| Simulated Salesforce | A copy of Salesforce's API inside CapHive, for demos and tests | Its console shows the Accounts CapHive updated |

**Matches**
- What: a one-time pairing so CapHive knows which Salesforce Account is which investor.
- Why: names differ between systems ("Rhea Family Trust" vs "Rhea Family Trust Pvt Ltd"), so a
  person confirms.
- Does NOT: create Accounts in Salesforce, or investors in CapHive.
- Example: 18 of 20 LPs match by exact name; the admin pairs the other two by hand.

**Review list**
- What: every Closed Won opportunity CapHive hasn't seen yet, waiting for Accept or Dismiss.
- Why: a won opportunity is often missing the fund or the final amount; a person checks it.
- Does NOT: create anything by itself, or change a commitment that already exists.
- Example: an opportunity changed in Salesforce after it was accepted shows "Changed in Salesforce
  since you accepted it" for the team to look at.

### Flow Diagram

*Keeping LP figures in Salesforce current.*

```mermaid
flowchart LR
    subgraph Before
        A1["LP pays in CapHive"] --> A2["RM asks fund ops<br/>for the figure"] --> A3["RM types it<br/>into Salesforce"]
    end
    subgraph After
        B1["LP pays in CapHive"] --> B2["CapHive updates the<br/>LP's commitment record<br/>in Salesforce"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#e8f5e9,stroke:#2e7d32,color:#000
    class A2,A3 manual
    class B2 new
```

*A won opportunity becoming a CapHive investor and commitment.*

```mermaid
flowchart LR
    subgraph Before
        C1["Opportunity won<br/>in Salesforce"] --> C2["Email to fund ops"] --> C3["Fund ops types the<br/>investor and commitment"]
    end
    subgraph After
        D1["Opportunity won<br/>in Salesforce"] --> D2["Appears in CapHive's<br/>Review list"] --> D3{"Accept?"}
        D3 -->|"yes"| D4["Investor + commitment<br/>prefilled, saved"]
        D3 -->|"no"| D5["Dismissed"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#e8f5e9,stroke:#2e7d32,color:#000
    class C2,C3 manual
    class D2,D3,D4 new
```

---

## Workflow Journey

**Who is involved**

| Person | Role | What they do here |
|---|---|---|
| Meera Shah | Alpha Capital, company admin | Connects Salesforce, confirms matches, reviews won opportunities |
| Raj Iyer | Fund operations | Records payments (as today) |
| Anika | Relationship manager, in Salesforce | Sees the figures; marks opportunities won |
| Salesforce admin (Alpha's) | Their org | Installs the CapHive commitment object once |

```mermaid
flowchart TD
    subgraph S0["Before you start (once, in Salesforce)"]
        Z1["Z1 Salesforce admin installs<br/>the CapHive commitment object"]
    end
    subgraph SA["Part A — once, in CapHive"]
        A1["A1 Connect Salesforce"] --> A2["A2 Matches tab:<br/>accept suggestions"]
        A2 --> A3{"All matched?"}
        A3 -->|"no"| A4["A4 Pair the rest by hand"] --> A3
        A3 -->|"yes"| A5["A5 Send all figures"]
    end
    subgraph SB["Part B — every time, automatically"]
        B1["B1 Raj records a payment"] --> B2["B2 Figures updated<br/>in Salesforce"]
        B3["B3 Anika marks an<br/>opportunity Closed Won"] --> B4["B4 Next fetch adds it<br/>to the Review list"]
    end
    subgraph SC["Part C — every time, by a person"]
        C1["C1 Meera opens Review"] --> C2{"Accept?"}
        C2 -->|"yes"| C3["C3 Check the form, Save"] --> C4["C4 Investor + commitment<br/>created, linked"]
        C2 -->|"no"| C5["C5 Dismiss"]
    end
    Z1 --> A1
    A5 --> B1
    B4 --> C1
```

**Before you start**
- Integrations is switched on for the firm (CapHive support).
- Alpha's Salesforce admin installs the **CapHive commitment** object (a short setup guide ships
  with this change). Without it, figures can't be sent; CapHive says so on the Matches tab.
- The simulated Salesforce needs none of this.

**Part A — once**

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Settings › Integrations › Salesforce › **Connect** | Signs in to Salesforce, allows access | Stores the connection | "Salesforce connected to Alpha Capital (alpha.my.salesforce.com)" |
| A2 | Meera | Connection › **Matches** | Clicks **Suggest matches** | Looks up Accounts with the same names | 18 suggested, 2 unmatched |
| A3 | Meera | Matches | Ticks the suggestions, **Confirm** | Saves the 18 matches | "18 investors matched" |
| A4 | Meera | Matches › unmatched row › **Pick Account** | Types "Rhea", picks "Rhea Family Trust Pvt Ltd" | Saves the match | Row moves to Matched |
| A5 | Meera | Matches › **Send all figures** | Confirms | Sends every matched investor's commitments | Activity: "Figures sent · 20 commitments · 0 failed" |

**Part B — automatic**

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Raj | Capital call › remittance | Records Rhea's full payment (as today) | Sends Rhea's updated figures | Nothing new for Raj |
| B2 | Anika | Salesforce › Account "Rhea Family Trust" | Opens the Account | — | CapHive commitment: paid 1,25,00,000 (was 0), unfunded 3,75,00,000 |
| B3 | Anika | Salesforce › Opportunity "Nadia — Fund II" | Sets Stage = Closed Won | — | — |
| B4 | — | (every 60 min) | — | Reads opportunities won since the last check | Connection › Review: 1 new |

**Part C — by a person**

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Connection › **Review** (or the alert) | Opens the list | — | "Nadia Holdings · Fund II · INR 2,00,00,000 · won Nov 18" |
| C2 | Meera | Review row › **Accept** | Opens the form | Prefills from Salesforce | Investor: **new** "Nadia Holdings"; Fund: pick; Amount 2,00,00,000; Folio |
| C3 | Meera | Form | Picks "Alpha Growth Fund II", folio "NADIA-01", **Save** | Creates the investor and the commitment (onboarding not completed), links them | "Nadia Holdings and a INR 2,00,00,000 commitment to Alpha Growth Fund II were created" |
| C5 | Meera | Review row › **Dismiss** | Confirms | Hides it | Row moves to Dismissed |

**What the user sees**

```
 Salesforce · Alpha Capital                                    [Sync now] [Send all figures]
 ┌ Health ─────┐ ┌ Matched ──────┐ ┌ To review ─┐ ┌ Last fetch ────────┐
 │ Connected   │ │ 20 of 20      │ │ 1          │ │ Nov 20, 10:00      │
 └─────────────┘ └───────────────┘ └────────────┘ └────────────────────┘
 [ Matches ] [ Review (1) ] [ Events ] [ Activity ]

 Review
 ┌──────────────────┬──────────────┬──────────────┬───────────┬─────────────────────┐
 │ Opportunity      │ Account      │ Amount       │ Won on    │                     │
 ├──────────────────┼──────────────┼──────────────┼───────────┼─────────────────────┤
 │ Nadia — Fund II  │ Nadia Hldgs  │ INR 2,00,00,000 │ Nov 18 │ [Accept] [Dismiss]  │
 └──────────────────┴──────────────┴──────────────┴───────────┴─────────────────────┘
```

Rhea's figures in Salesforce after her payment:

```
 Account: Rhea Family Trust › CapHive commitments
 Fund                 Folio    Ccy  Committed      Called         Paid           Unfunded
 Alpha Growth Fund I  RHEA-01  INR  5,00,00,000    1,25,00,000    1,25,00,000    3,75,00,000
                                                   unfunded = committed − called = 5,00,00,000 − 1,25,00,000
```

**What goes wrong**
- **Session expired / access removed:** CapHive refreshes the sign-in once; if Salesforce still
  refuses, the connection shows **Needs reconnecting**, admins get one alert, and figures wait.
  Meera clicks **Reconnect**; the next "Send all figures" catches up.
- **The CapHive commitment object isn't installed:** Matches tab shows "Install the CapHive
  commitment object in Salesforce first (setup guide)". Matching still works; sending waits.
- **Salesforce's daily API limit is nearly used up:** the fetch is skipped with "Salesforce API limit
  low (8% left)" in Activity, and resumes the next hour.

**Summary: the minimum actions**

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Install the CapHive commitment object | Salesforce admin | Once |
| 2 | Connect, confirm matches, Send all figures | Company admin | Once |
| 3 | Pair a new investor | Company admin | When a new LP is added |
| 4 | Accept or dismiss won opportunities | Company admin | As they arrive |

---

## User Stories

- As a **relationship manager**, I see each LP's committed, called, paid and unfunded figures on
  their Salesforce Account, current within minutes of a payment.
- As a **company admin**, I confirm which Salesforce Account each investor is, once.
- As **fund operations**, I get won opportunities in CapHive to accept, instead of an email.
- As a **company admin**, I can see every exchange with Salesforce and why one failed.
- As **sales**, I can demo all of this with no Salesforce org, using the simulated Salesforce.

## UI Behavior

- **Connection page tabs:** Matches, Review, Events, Activity (lazy tabs, like the fund page).
- **Matches:** Matched / Unmatched / Suggested filters; Suggest matches, Confirm, Pick Account (a
  search of Salesforce Accounts), Unmatch. Shows whether the CapHive commitment object is installed.
- **Review:** To review / Accepted / Dismissed; Accept opens the form in place; a "Changed in
  Salesforce" badge on accepted items whose opportunity changed afterwards.
- **Header buttons:** Sync now (fetch), Send all figures (push), Reconnect, Pause, Disconnect.
- **Alerts:** one in-app alert to company admins when a fetch adds won opportunities to review.
- **Simulated Salesforce console:** Accounts, Contacts, Opportunities, CapHive commitments, API log,
  Faults; **Mark Closed Won** on an opportunity.

## What This Feature Does NOT Cover

- Creating Accounts or Contacts in Salesforce, or changing standard Salesforce fields.
- Pulling anything other than won opportunities (no contacts, no activities, no notes).
- Field mapping onto a firm's own custom fields (a later change; the CapHive commitment object
  avoids it for now).
- Salesforce's Bulk API for very large first loads (thousands of LPs); "Send all figures" sends in
  batches of 200.
- Altvia or other Salesforce packages.
- Dynamics 365 and HubSpot (their own changes, on the same foundation).

## Validation Rules

- A match pairs one investor with one Account; an Account already matched to another investor is
  refused: "That Salesforce Account is already matched to <investor>."
- Accept needs a fund, a positive amount, and a folio id unique within the fund (the commitment
  screen's own rules apply and show their own messages).
- An existing investor chosen on Accept must be one the admin can access.

## Behavior Rules

- Figures are sent only for **matched** investors; unmatched ones are listed as "not matched".
- Each commitment has exactly one CapHive commitment record in Salesforce; sending again updates it.
- Unchanged figures are not sent again.
- A won opportunity appears in Review once; fetching it again doesn't add it twice.
- Records CapHive created in Salesforce are never read back as new.
- Paused, Needs reconnecting and Disconnected connections neither fetch nor send.
- A fetch already running makes Sync now say "Already running".
- Errors read in plain words in Activity: "Salesforce refused CapHive's access", "Salesforce API
  limit low", "Salesforce rejected field Paid_To_Date__c".

## Resolved Design Decisions

| Question | Decision |
|---|---|
| Where do figures go in Salesforce? | One CapHive commitment record per fund commitment, on the Account (keeps currencies per fund) |
| Does CapHive create Accounts? | No. Matching only |
| Does a won opportunity create records by itself? | No. Review list; a person accepts |
| How often does CapHive fetch? | Every 60 minutes, plus Sync now |
| Owner of the connection | The firm (one org per firm) |

## Capabilities

### New Capabilities

- `integrations/pull-passes`: scheduled and on-demand fetches for any connector that reads from
  another system — due checks, one at a time, retries, matched records, Activity.
- `integrations/crm-matching`: pairing CapHive investors with the other system's accounts, and the
  review list for records pulled in for a person to accept.
- `integrations/salesforce`: the Salesforce connector — sign-in, figures pushed, won opportunities
  pulled, its errors — and its simulated Salesforce.

### Modified Capabilities

- `integrations/showcase` (from `integration-showcase`, not yet archived): two M2 scenarios become
  available.

## Impact

- Settings › Integrations: Salesforce card; the connection page gains Matches and Review tabs.
- Simulators: a Salesforce tab and console.
- A new hourly background check (inside the existing integrations sweep).
- Investors and commitments: created only through Accept, with the usual rules; no change to
  existing screens.
- A short setup guide for the Salesforce admin (the CapHive commitment object).

## Benefits

- RMs see current LP figures in Salesforce without asking fund ops.
- Won deals reach CapHive the same hour, already filled in.
- Every exchange is visible and explained; nothing is silently overwritten.
- The same foundation makes Dynamics 365 and HubSpot much smaller changes.

## FAQ

**Q: Does CapHive ever change our Salesforce data?**
Only its own CapHive commitment records. It never edits Accounts, Contacts or Opportunities.

**Q: What if two investors have the same name as one Account?**
CapHive suggests nothing for ambiguous names; the admin pairs them by hand.

**Q: What happens on Disconnect?**
CapHive stops sending and fetching. The CapHive commitment records stay in Salesforce (they are
the firm's data now). Matches and Activity are kept in CapHive.

**Q: Is any investor data sent to Salesforce?**
Yes — the commitment figures on matched investors. That's the point of the feature; only matched
investors, only those figures. See [design security](design.md#security).

**Q: Can we try it without Salesforce?**
Yes: Simulators › Salesforce, or the Scenarios tab demos.

**Q: How do we roll it out?**
Per firm, by switching Integrations on and connecting. Each region has its own Salesforce connected
app (post-deploy step).

## Design Principle for the Next Phase

- **Reuse the M1 engine.** Connections, events, the delivery job, Activity, matched records and the
  simulator framework all exist; Salesforce adds a connector, a mock and two screens.
- **Watch for:** token refresh races (two jobs refreshing at once), API-limit awareness, sending in
  batches (a call approval touches every LP of a fund), and keeping the review list generic so
  Dynamics and HubSpot reuse it unchanged.
- **Keep it DRY:** the scheduled fetch is connector-neutral and proven with the test-only fetcher
  before Salesforce uses it.
