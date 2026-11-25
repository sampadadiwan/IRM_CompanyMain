# CRM Connectors: HubSpot and Dynamics 365 — Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md) · [QA checklist](qa-checklist.md)
> Builds on [`salesforce-connector`](../salesforce-connector/proposal.md) (figures out, won deals in, matches, review),
> [`integration-field-mapping`](../integration-field-mapping/proposal.md) (choose the fields) and
> [`integration-simulated-systems`](../integration-simulated-systems/proposal.md) (every connector usable with no real account).
> Roadmap items 1.2 (HubSpot) and 2.2 (Dynamics 365) in `docs/modules/integrations/integration_roadmap.md`.

---

## Why

- Today the Integrations page lists **HubSpot** and **Dynamics 365** as "Coming soon". Smaller VCs, emerging
  managers and family offices keep their LP pipeline in HubSpot; firms that standardise on Microsoft keep it in
  Dynamics 365. Neither can use CapHive's CRM link, so their fundraising team re-types every won LP into CapHive and
  their investor-relations team re-types paid and called figures back into the CRM.
- Salesforce already does both jobs. The roadmap says HubSpot "shows that the design was not Salesforce-specific":
  this change proves it, and turns the field-mapping layer into something every CRM shares instead of a
  Salesforce-shaped one.

## What Changes

- **Two new connectors, the same jobs as Salesforce.** For each of HubSpot and Dynamics 365:
  - **Figures out.** Each commitment of a matched LP is one record in the CRM (committed, called, paid, unfunded,
    distributed, fund, folio, currency, a link back to CapHive). It is updated when a call is approved, a payment
    is verified, a distribution is approved, or an admin clicks **Send all figures**. Unchanged figures are not sent again.
  - **Won deals in.** Deals marked won in the CRM (HubSpot: deal stage *Closed won*; Dynamics: opportunity status
    *Won*) are fetched hourly and on **Sync now** into the connection's **Review** tab. An admin accepts one into a
    draft investor and commitment, exactly as with Salesforce.
  - **Matches.** Investors are paired with the CRM's companies (HubSpot) or accounts (Dynamics) by the same match
    keys: exact name, CapHive investor id, tax id (PAN / EIN / SSN), or a contact's email.
  - **Fields.** The **Fields** tab works for both: pick the object or table, load its fields, map CapHive's figures,
    and CapHive checks the mapping against the CRM's own description before saving it.
- **Simulated HubSpot and Dynamics 365.** Each ships a simulator with realistic requests, answers, errors and rate
  limits, so a firm, a demo or QA can use the whole connector with **no real account**. "Try a simulated connection"
  appears on the card when the region has no app registered yet ("Not set up in this region"), as for Salesforce.
- **Showcase.** Four new scenarios on Simulators › Scenarios: *LP pays → HubSpot updated*, *Deal won → draft LP
  (HubSpot)*, *LP pays → Dynamics 365 updated*, *Opportunity won → draft LP (Dynamics 365)*.
- **Shared, not copied.** Each connector now says what its own defaults are (object, external id, field names, won
  rule, what it calls an account). The field catalogue, the mapping check, the matcher's words and the Review tab read
  them from the connector. Salesforce's defaults are unchanged, so nothing changes for a Salesforce connection.

### Decisions (made while the product owner was away; recorded so they can be revisited)

| # | Decision | Why | Alternative not taken |
|---|---|---|---|
| A1 | **HubSpot figures go to a custom object**, `caphive_commitment` (addressed as `p_caphive_commitment`), one record per commitment, keyed by a unique property `caphive_id` | One LP often has several commitments; a record per commitment keeps each one's figures apart, like Salesforce's CapHive commitment object | **Company properties** (one set of figures per company) were the suggested fallback. Rejected: an LP with two commitments would have one overwrite the other. Portals without custom objects (they need an Enterprise HubSpot plan) can use the webhook connector; a firm can still point the Fields tab at any object that has a unique property |
| A2 | The HubSpot record is **associated** with the LP's company (HubSpot's default association) when it is created, rather than holding the company id in a property | That is how HubSpot links records: the commitment shows on the company's page | A "company id" text property: invisible in HubSpot's UI |
| A3 | **Dynamics 365 figures go to a custom table** `cap_commitment` with an **alternate key** `cap_caphiveid`, and a lookup `cap_accountid` to the account | Dataverse's alternate key is its "external id": upsert finds the same row every time | One PATCH per row: 20× the requests |
| A4 | Dynamics rows are sent with **UpsertMultiple** (100 rows per request) | One request per 100 commitments; all-or-nothing per request, which matches CapHive's "Failed with the reason" Activity entry | `$batch` multipart: harder to read in the API log for no gain |
| A5 | The **Dynamics org** (`https://<org>.crm.dynamics.com`) is typed in by the admin on **Connect**; the sign-in asks Microsoft Entra ID for that org only (`<org>/.default offline_access`) | One consent per org; the org is known before sign-in, so the token is for it | Listing the user's orgs through Microsoft's Global Discovery service: a second consent and a second token, and a picker for the rare multi-org firm |
| A6 | Only `*.crmN.dynamics.com` hosts are accepted (commercial cloud) | The org URL is used as the API host: anything else is refused before sign-in (security) | Government clouds (`*.crm.microsoftdynamics.us`): add when a client needs one |
| A7 | **Rate limits are honoured, not pre-empted.** A 429 is retried after the CRM's `Retry-After` (HubSpot: or its 10-second window); there is no daily-allowance guard like Salesforce's | HubSpot OAuth apps have no daily allowance, only a per-10-second one; Dynamics' limits are per 5 minutes. A pass that hits them waits and retries | Copying Salesforce's "skip when < 10% left" guard: nothing to measure |
| A8 | Reconnecting must sign in to the **same** HubSpot portal / Dynamics org | Otherwise figures would start going to a different firm's CRM | Silently switching: a data leak |

### Key concepts

All examples follow **Alpha Capital**, whose LP **Sunrise Family Office** committed **₹5 crore** to **Alpha Fund I**
(folio AF1-014) and has paid **₹2 crore**. Alpha's fundraising team uses HubSpot; its sister firm **Beta Partners**
uses Dynamics 365.

| Concept | What it is | Example |
|---|---|---|
| CRM account | The record for the LP in the CRM: a **company** in HubSpot, an **account** in Dynamics | HubSpot company "Sunrise Family Office" (id 18239472301) |
| Commitment record | One record per commitment, holding CapHive's figures | HubSpot `caphive_commitment` with `caphive_id` = `CH-4512`, `paid` = 20000000, associated with the Sunrise company |
| Won deal | A deal the CRM marks as won | HubSpot deal "Horizon — Fund I" moved to *Closed won*; Dynamics opportunity "Horizon — Fund I" closed as *Won* (`statecode` 1) |
| Org URL | Which Dynamics 365 environment Beta uses | `https://beta.crm4.dynamics.com` |
| Simulated CRM | CapHive's in-process copy of the CRM's API for one connection | "HubSpot · Simulated portal (simulated)", with a company per investor |

## How It Works

### 1. Connecting

| Step | HubSpot | Dynamics 365 |
|---|---|---|
| 1 | Settings › Integrations › HubSpot › **Connect** | Settings › Integrations › Dynamics 365: type the **org URL**, **Connect** |
| 2 | HubSpot asks which portal and to allow CapHive's scopes | Microsoft asks the admin to sign in and allow CapHive for that org |
| 3 | Connected: "HubSpot · Portal 4417012"; every CRM event subscribed | Connected: "Dynamics 365 · beta.crm4.dynamics.com" |

Without the region's app credentials the card shows "Not set up in this region" and **Try a simulated connection**.

### 2. Figures out (Sunrise pays ₹2 crore)

```mermaid
sequenceDiagram
    participant C as CapHive (payment verified)
    participant M as Mapping (defaults or the firm's)
    participant H as HubSpot / Dynamics
    C->>M: commitment 4512 changed
    M-->>C: {caphive_id: "CH-4512", paid: 20000000, …}
    C->>H: upsert by caphive_id (HubSpot batch upsert / Dynamics UpsertMultiple)
    H-->>C: record id, created or updated
    C->>H: (HubSpot, new record only) associate with the Sunrise company
```

### 3. Won deals in

The hourly fetch (and **Sync now**) asks for deals won since the last fetch. HubSpot: deals in stage *closedwon*
modified since then, with their company and owner. Dynamics: opportunities with status *Won* modified since then,
with their account and owner. Each becomes a Review item; an admin accepts it into a draft investor and commitment.

### 4. Matches and Fields

Exactly as for Salesforce. The Fields tab starts from the connector's own defaults (HubSpot: `p_caphive_commitment`,
`caphive_id`, `dealstage = closedwon`; Dynamics: `cap_commitment`, `cap_caphiveid`, `statecode = 1`).

## Impact

- **Firms:** two more CRMs connect. No change for Salesforce, Slack, Xero or webhook connections.
- **Support:** two setup guides (`docs/modules/integrations/hubspot_setup.md`, `dynamics_setup.md`) to share with a
  firm's CRM admin (create the object / table, then connect).
- **Ops:** per region, a HubSpot public app and a Microsoft Entra app registration (post-deploy steps). Until then the
  simulated connectors work.
- **Demos:** firms already prepared get "Prepare again to add the newer systems" on the Scenarios tab.

## Non-goals

- HubSpot company-properties fallback (A1); HubSpot private-app tokens; HubSpot webhooks (we poll, like Salesforce).
- Dynamics government clouds (A6); Dynamics Business Central (roadmap 2.x, a different product); Dataverse plug-ins.
- Two-way sync of figures (the CRM never writes figures back into CapHive). Reading CapHive's own figures back and
  putting right edits made in the CRM came later, in [`crm-two-way-read-back`](../crm-two-way-read-back/proposal.md).
