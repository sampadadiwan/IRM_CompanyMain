# Integration roadmap: CapHive as the hub

Strategy note, written 2026-11-19. **No code, no commitment.** Proposals for individual
phases belong in `openspec/changes/`.

Companions:
- [Third-party systems catalogue](third_party_systems_catalogue.md): the systems this plan connects to.
- [Outbound data feeds architecture](outbound_data_feeds_architecture.md): how the *push* side works internally (trigger → read → egress, the outbox). This roadmap reuses it rather than repeating it.
- [Xero integration use cases](xero_integration_use_cases.md): a worked example of the *pull* side.

---

## 1. The position in one paragraph

Our clients will keep their CRM, their general ledger and their Microsoft or Google suite.
We should not try to replace any of them. CapHive becomes the **system of record for the fund
and investor domain**: commitments, capital calls, distributions, capital accounts, KYC,
investor documents, portfolio investments, valuations and KPIs. Every other system either
**feeds that domain** or **receives a projection of it**. We build the shared foundation once
(connections, identity mapping, sync log, events, open-format exports) and then add connectors
one at a time, choosing them by which sales deals they unblock rather than by a list.

```mermaid
flowchart LR
    subgraph IN["Systems that feed CapHive"]
        CRM_IN["CRM<br/>won LP opportunities,<br/>contacts, deal pipeline"]
        GL_IN["Accounting<br/>fund-level GL,<br/>portco P&L / BS"]
        BANK["Bank statements"]
        DATA["Market data<br/>PitchBook, Crunchbase"]
    end

    subgraph HUB["CapHive: system of record"]
        CORE["Funds · Investors · Commitments<br/>Calls · Distributions · Capital accounts<br/>KYC · Documents · Portfolio · KPIs"]
    end

    subgraph OUT["Systems that receive projections"]
        CRM_OUT["CRM<br/>LP positions, KYC status,<br/>activity, deep links"]
        GL_OUT["Accounting<br/>call / distribution /<br/>fee journals"]
        DOCS["SharePoint / Drive / Box"]
        WH["Warehouse / BI<br/>S3 open-format drop"]
        CHAT["Slack / Teams alerts"]
    end

    IN --> HUB --> OUT

    classDef hub fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
    class CORE hub
```

---

## 2. Principles

These rules are fixed. Each phase must follow them.

### 2.1 One owner per field, decided up front

"Two-way sync" is the request that most often causes integration projects to fail. We don't
offer it as open-ended sync. For each client we fill in an **ownership matrix**, and the
connector only ever writes the fields that the other system owns.

| Data | Default owner | CapHive does |
|---|---|---|
| Prospect LPs, fundraising pipeline, relationship notes | **CRM** | Nothing, until the LP commits |
| Investor legal identity, KYC, bank details, investor access | **CapHive** | Pushes KYC status to the CRM |
| Investor contact details (phone, address, relationship owner) | **Configurable per client** | Pulls from the CRM *or* pushes to it, never both |
| Commitments, calls, distributions, capital accounts, NAV, IRR | **CapHive** | Pushes summaries to the CRM, journals to the GL |
| Deal pipeline before investment | **CRM** (DealCloud / Affinity) | Pulls when a deal reaches "invested" |
| Portfolio investments, valuations, KPIs | **CapHive** | Pulls source financials from the portco GL into *unapproved* KPIs |
| Fund statutory books | **The GL** (or CapHive's `account_entries` for clients that keep their fund books in CapHive) | Pulls fund-level entries, pushes allocation output |
| Investor-facing documents | **CapHive** | Pushes copies or links to the document store |

If a client asks for both systems to edit the same field, the answer is to choose one owner
for it, not to build conflict resolution.

### 2.2 Data enters CapHive only through the import pipeline

Synced data is not a special path that skips our checks. A connector produces rows in the
same shape as an import template and hands them to the existing import services (the
`ImportUpload` → `Import*` services, about 90 of them today). We get validation, custom
fields, approvals, audit trail and the error report without writing them again. The
`client-onboarding` skill applies the same rule ("never by writing to the DB"). Where people
need to check the data first, rows arrive **unapproved**, as the Xero → KPI flow does.

### 2.3 Data leaves CapHive as a declared projection

Outbound payloads are defined once per entity. Connectors don't each make their own ad-hoc
`to_json`. The **MCP ontology** (`app/packs/ai/mcp_server/ontology/*.yml`, 16 entities) is
already a machine-checked description of our entities, fields, money units and relationships,
and `mcp_ontology.feature` already catches when it drifts from the models. It should become the
integration contract as well, so that MCP, the public API, webhooks and file drops all
describe a capital call the same way. See [Outbound feeds §6 and §17](outbound_data_feeds_architecture.md).

### 2.4 Every record keeps its identifiers in other systems

Every synced record keeps a mapping from (CapHive record → system → external id), plus when it
was last synced and a fingerprint of what was sent. This is what lets updates be idempotent,
what prevents duplicates when a sync is re-run, and what stops **echo loops** (we push a
journal to Xero, then next night's pull imports it back as new; see the Xero note's Phase II
section). One table has an `external_identifier` column today. This needs to become a
generic, many-to-many mapping.

### 2.5 Integrations depend on CapHive; CapHive never depends on them

The integration code lives in its own pack and attaches itself to the application models.
Business code never calls `Salesforce.push(...)`. If a connector is removed, the app still
boots and its tests still pass. Sync work runs on its own Sidekiq queue with its own
concurrency limits, so a slow vendor can't take capacity away from capital-call generation.
See [Outbound feeds §3 and §12](outbound_data_feeds_architecture.md).

### 2.6 Broken connections must be visible

OAuth grants lapse (Xero: 60 days unused), admins revoke apps, and API limits run out. A
connection that has stopped working looks the same as "nothing changed" unless we show it.
Every connection has a status (`connected` / `needs_reauth` / `failing`), a last-success time,
and an alert to the entity's admins. `ZohoSignConnection` already does this for one vendor
and is the pattern to copy.

### 2.7 Each region and each client is isolated

`production.in` and `production.us` each need their own OAuth app registrations, their own
stored secrets, and their own choice of vendors. Data from India must not go through a vendor
that processes it in the US unless the client agrees. Credentials are per entity, stored with
Rails encryption, and never shared between clients.

---

## 3. How a client gets connected: three ways, cheapest first

```mermaid
flowchart TB
    Q{"What does the client have?"}
    Q -->|"Their own MuleSoft / Boomi /<br/>Workato / Power Automate / Zapier"| T0["<b>Tier 0: Open platform</b><br/>They build the flow against<br/>our API + webhooks + S3 drop.<br/>We hold no credentials."]
    Q -->|"A top system:<br/>Salesforce, HubSpot, Dynamics,<br/>Xero, QBO, M365"| T1["<b>Tier 1: Native connector</b><br/>Built and supported by us.<br/>Configured in CapHive settings."]
    Q -->|"A long-tail system:<br/>Pipedrive, Zoho Books, FreshBooks, …"| T2["<b>Tier 2: Unified API / embedded iPaaS</b><br/>Codat / Merge / Paragon<br/>behind the same connection UI."]
    Q -->|"Tally, Investran, eFront,<br/>fund administrator"| T3["<b>Tier 3: File exchange</b><br/>Agreed CSV/XLSX layout over<br/>SFTP / S3 / upload, through import."]
```

- **Tier 0 is the foundation for everything else.** The native connectors are also built on
  the same API, events and projections. Larger clients usually prefer Tier 0 because their IT
  team keeps control of the flow.
- **Tier 1** covers the systems that come up in most sales conversations. We build them
  ourselves because the mapping depends on our domain (commitments, capital accounts), and a
  generic tool can't do that mapping well.
- **Tier 2** is bought rather than built, but only for categories where its common data model
  matches what we need (portco accounting through Codat fits well). It has to pass the
  data-residency check in §2.7.
- **Tier 3** is not a lesser option. For fund administrators and Tally users, an agreed file
  layout with automated pickup *is* the integration.

---

## 4. Phased roadmap

Sizes are relative (S ≈ weeks, M ≈ 1–2 months, L ≈ a quarter for one engineer). There are no
dates: a deal that needs a particular connector moves that connector up the list.

### Phase 0: Foundations (needed before any connector)

The goal is that any client with an iPaaS can integrate today, and every later connector is
mostly field mapping.

| # | Item | Why | Reuses | Size |
|---|---|---|---|---|
| 0.1 | **Published, versioned REST API** for the main entities, documented as OpenAPI generated from the ontology | This is Tier 0. Every iPaaS, Zapier app and native connector uses it | Doorkeeper bearer auth, the existing `.json` endpoints, MCP ontology | M |
| 0.2 | **API credentials for the client's systems** (OAuth client credentials or API keys per entity, with scopes), managed in entity settings | iPaaS and server-to-server callers can't do user login flows | Doorkeeper | S |
| 0.3 | **Outbound webhooks**: a client subscribes to events (`capital_call.issued`, `remittance.paid`, `distribution.paid`, `commitment.created`, `kyc.status_changed`, `document.signed`), payloads are HMAC-signed, retries back off, and every delivery is logged | Lets other systems react without polling us. This is the "event push" from the outbound feeds doc | Outbox design in [Outbound feeds §7](outbound_data_feeds_architecture.md), Sidekiq | M |
| 0.4 | **Open-format data drop**: scheduled NDJSON/Parquet (or CSV/XLSX) to a client-owned S3 bucket, or SFTP | Covers warehouses, BI and fund administrators in one build | `ReportSchedule`, `Report` templates, `XlsxExporter` | S–M |
| 0.5 | **Connection framework**: a per-entity `IntegrationConnection` (vendor, region, encrypted tokens, status, last success, scopes) with connect, reconnect and disconnect screens | Every Tier 1 and Tier 2 connector needs it | Generalise `ZohoSignConnection` | M |
| 0.6 | **External identity mapping** (§2.4) and a **sync run log** (per run: rows read, written, skipped, failed, with errors linked to the import error report) | Idempotent updates, no echo loops, and support can answer "why didn't X sync?" | `ImportUpload` error reporting | S–M |
| 0.7 | **Field-mapping configuration** per connection (their field ↔ our field, value lists, which side owns each field), stored as data | Salesforce, Dynamics and DealCloud are customised in every org | Custom fields / `FormType` metadata | M |

**Done when:** a client's Workato or Power Automate flow can read commitments, receive a signed
`capital_call.issued` webhook, and pick up a nightly Parquet file, all without any work by
our engineers.

### Phase 1: The first three native connectors

Chosen because they come up in the most sales conversations and each tests a different part
of the foundation.

| # | Connector | Direction and scope | Tests which foundation | Size |
|---|---|---|---|---|
| 1.1 | **Salesforce** (and so Altvia) | *Push:* per-LP position summary (commitment, called, unfunded, distributed, NAV) onto Account or a custom object, KYC status, activity on notices sent, deep links. *Pull:* a won opportunity creates a draft investor and commitment through import | Field mapping (0.7), identity map (0.6), the client's own customisations | L |
| 1.2 | **HubSpot** | The same use cases as Salesforce, mapped onto Company / Deal properties | Shows that 1.1's design was not Salesforce-specific | M |
| 1.3 | **Xero, both use cases** | As in the [Xero note](xero_integration_use_cases.md): pull fund GL into `account_entries`, pull portco P&L into unapproved KPIs | Connection lifecycle (0.5): token expiry, reconnect nudges, per-org limits | M |
| 1.4 | **Slack / Teams alerts** | Push selected notifications to a channel | Webhook/event layer (0.3) used inside our own product | S |

**Done when:** a pilot client's IR team sees live LP positions in their CRM without
re-keying, and a VC's portco financials arrive as KPIs waiting for approval.

### Phase 2: Microsoft stack, more accounting systems, documents

| # | Connector | Notes | Size |
|---|---|---|---|
| 2.1 | **Microsoft Entra app registration** shared by Dynamics 365, Business Central and Graph | One consent flow and one admin conversation per client unlock three integrations | S |
| 2.2 | **Dynamics 365 CRM** | Same use cases as Salesforce, using the field-mapping layer | M |
| 2.3 | **QuickBooks Online** | Same shape as Xero. Shares the portco KPI design | M |
| 2.4 | **SharePoint / OneDrive and Google Drive document push** | Generated notices and statements filed into the client's folder structure | M |
| 2.5 | **Affinity and DealCloud deal pipeline** | Pull invested deals into Portfolio. Push portfolio outcomes back | M each |
| 2.6 | **Push journals to Xero / QBO** | Capital-call, distribution and fee journals. Uses the echo protection from 0.6 | M |
| 2.7 | **SSO (SAML / OIDC as relying party) and SCIM** | Often a procurement blocker at large PE firms. Not a data integration, but it affects the same deals | M |

### Phase 3: Long tail and channels

| # | Item | Notes | Size |
|---|---|---|---|
| 3.1 | **Unified API for portco accounting** (Codat or similar) | NetSuite, Sage, Zoho Books, FreshBooks etc. for KPI pulls, behind our connection UI | M |
| 3.2 | **NetSuite and Sage Intacct fund-GL connectors** | Native, for larger managers whose fund books are there | L each |
| 3.3 | **Bank statement reconciliation** | Import MT940 / CAMT.053 / CSV files, then match automatically to remittances | M |
| 3.4 | **Tally**: file-based import templates first, an on-premise agent only if demand is proven | India-specific. The agent means on-premise software we have to support | S / L |
| 3.5 | **Fund administrator file layouts** (Investran, eFront and others) | Agree one layout per administrator and reuse it for all their clients | M each |
| 3.6 | **Marketplace listings**: Salesforce AppExchange, HubSpot Marketplace, Xero App Store, Zapier, Power Automate connector | Each has a certification or security review. Also a sales channel | M each |
| 3.7 | **Market data enrichment** (PitchBook / Crunchbase with the client's own licence) | Pull only, kept within the client's licence terms | S–M |

### Out of scope until a client asks for it and pays for it

- Starting payments from CapHive (Modern Treasury, bank APIs). It needs approval workflows,
  dual control and liability we don't carry today.
- General bidirectional sync with conflict resolution (§2.1 avoids the need for it).
- Running a JVM integration platform or Kafka ourselves (see
  [Outbound feeds §15–16](outbound_data_feeds_architecture.md)).

---

## 5. Build vs buy

| Option | When it is right | Cost |
|---|---|---|
| **Build natively** | Top systems where our domain mapping is the product (CRM position sync, fund GL) | Engineering time and long-term maintenance per connector |
| **Unified API** (Merge, Codat, Apideck) | Categories where the common model fits, especially portco financials | Per-connection fees, depending on a vendor, residency checks, custom fields only through passthrough |
| **Embedded iPaaS** (Paragon, Prismatic, Workato Embedded) | If many connector requests arrive faster than we can build them | Platform fee plus per-connection fees. The connector logic lives outside our codebase and tests |
| **The client's own iPaaS** (Tier 0) | Enterprise clients with an integration team | Almost nothing for us beyond a good API |

**Recommendation:** build Phase 0 and the Tier 1 connectors natively. Run a time-boxed pilot of
Codat for portco accounting in Phase 3. Don't adopt an embedded iPaaS until there is a backlog
of connector requests big enough to justify the fee.

---

## 6. Security and compliance requirements

These apply to every connector.

- **Least privilege.** Request only the scopes the use case needs. Read-only unless the
  connector writes.
- **Credential custody.** Tokens are encrypted per entity, shown once, can be rotated, and
  disconnecting removes them. Credentials are excluded from `audited`, as `ZohoSignConnection`
  already does.
- **Limit LP personal data in CRMs.** Push positions and status, not identity documents, bank
  details or tax ids. Link back to CapHive for anything sensitive.
- **Data residency.** Separate app registrations per region, and vendor-region checks for
  Tier 2.
- **Audit.** Every write coming in from a connector is attributed to a system actor for that
  connection, so the audit trail shows "written by Salesforce sync (connection #12)".
- **Vendor review.** Each Tier 2 vendor needs a SOC 2 report and a data processing agreement
  before it touches client data.
- **Kill switch.** An admin can pause a connection without losing its configuration.

---

## 7. Questions to ask a prospect (sales and onboarding)

Ask these early. The answers decide which tier the client falls into and which phase item
they depend on.

1. Which CRM, which GL, and which document store do they use? Which edition (HubSpot tier,
   Salesforce package such as Altvia)?
2. Do they have an integration team or a licensed iPaaS? If yes, offer Tier 0 first.
3. For each data area in §2.1, which system should own it?
4. Should data be **pushed to them as events** or **delivered as a dataset**? How fresh does it
   need to be (real-time, hourly, nightly)?
5. Do they need history loaded on day one, or only changes from go-live?
6. Who should see sync failures: their ops team, their fund administrator, or our support?
7. Region and residency constraints (India, EU, US)?
8. Do they need SSO / SCIM for procurement?

---

## 8. Success measures

- **Time to first sync** for a new client on a Tier 1 connector: target days, not weeks.
- **Re-keying removed**: count the fields per client that are no longer typed in twice.
- **Connection health**: share of connections in `connected` state, and how long it takes
  from a token lapse to a reconnect.
- **Sync accuracy**: failed rows per run, and duplicate records created (target zero, which
  the identity map should guarantee).
- **Commercial**: deals where an integration was a stated buying requirement, and win rate
  on those deals.

---

## 9. Decisions needed from leadership

1. **Do we adopt the field ownership matrix (§2.1) as policy**, so that we say "choose one
   owner" when a client asks for two-way sync?
2. **Phase 1 order.** Salesforce first (bigger clients, bigger build) or HubSpot first (faster
   to ship, smaller clients)? This depends on the current pipeline.
3. **Is the API a product?** Publishing a versioned API (0.1) means committing to keep it
   compatible. Is it included for all clients or sold as an add-on?
4. **Pricing**: are connectors included, sold per connector, or sold per tier?
5. **Codat pilot**: approve a time-boxed evaluation for portco KPIs, including the India
   residency check?
