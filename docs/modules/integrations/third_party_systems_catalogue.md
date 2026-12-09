# Third-party systems at VC / PE firms — catalogue

Research note, written 2026-11-19. **No code, no commitment.** This lists the systems our
prospective clients (VC and PE managers, their fund administrators and their portfolio
companies) already run, and what connecting each one would take.

Companion: the [Integrations overview](README.md) and [architecture](architecture.md) describe what CapHive has
built to connect to these systems. The existing notes go into more depth on two parts:
[Xero use cases](xero_integration_use_cases.md) (inbound) and
[Outbound data feeds](outbound_data_feeds_architecture.md) (push).

> **Check the vendor details at build time.** API limits, auth flows and marketplace rules
> change often. Read each entry as "what kind of integration this is", not as a spec.

---

## How to read each entry

| Column | Meaning |
|---|---|
| **Who uses it** | Which kind of client or which team inside a firm |
| **Connect via** | The API style and how authentication works |
| **Push / pull** | Whether data can come *in* to CapHive, go *out*, or both, and whether the system can notify us (webhooks) or we have to poll |
| **Watch out for** | The thing that usually costs the most effort |
| **Effort** | S / M / L for a first useful connector, assuming the roadmap's Phase 0 foundations exist |

---

## 1. CRM: fundraising (LPs) and deal flow

Every firm we speak to has one of these. It usually holds **prospects and relationships**, and
CapHive holds **committed investors and their money**. So the CRM integration is the one asked
for most often.

| System | Who uses it | Connect via | Push / pull | Watch out for | Effort |
|---|---|---|---|---|---|
| **Salesforce** (Sales Cloud, Financial Services Cloud) | Mid and large GPs, mainly for IR and fundraising. Many PE CRMs are packages built on top of it (see Altvia) | REST API, plus Bulk API 2.0 for large volumes. OAuth 2.0 through a Connected App / External Client App that the client installs in their org | Both. Change Data Capture or Platform Events can notify us of changes, so we don't have to poll | Every org is heavily customised (custom objects and fields), so field mapping has to be set up per client. Daily API call limits are per org. Distributing to many clients needs a managed package and AppExchange security review | L |
| **Microsoft Dynamics 365** (Sales / Customer Engagement) | Firms that standardise on Microsoft, common in Europe, the Middle East and India | Dataverse Web API (OData v4). Uses an Entra ID (Azure AD) app registration and an "application user" in the client's environment | Both. Change notifications come through webhooks or Azure Service Bus, registered as plugin steps | The client's IT department has to grant consent in Entra. Each environment has its own URL. Field names are schema names like `new_commitmentamount` | M–L |
| **HubSpot** | Smaller VCs, emerging managers, family offices | CRM API v3. OAuth public app, or a private-app token for a single client | Both. Webhooks for create, update and property changes | Custom objects only on Enterprise plans, so on lower tiers commitment data has to fit into properties on Company or Deal. Burst rate limits | M |
| **Affinity** | VC's own relationship-intelligence CRM, very common at early-stage funds | REST API with a per-user API key (Bearer) | Both. Webhooks for list entries and field values | Data is organised as lists and field values, not fixed objects. Authentication is a personal key rather than OAuth, so it belongs to a user and breaks when that person leaves | M |
| **DealCloud** (Intapp) | PE, private credit, investment banks. Mostly deal pipeline | REST API with OAuth client credentials. Schema-driven (entry types, entries) | Mainly pull deals, push portfolio outcomes. No general-purpose webhooks, so we poll | Every DealCloud site has its own schema, so we need a mapping UI rather than fixed code | M–L |
| **Altvia** (AIM, Fund CRM) | PE / VC IR teams | Built on Salesforce, so we connect through the Salesforce connector against Altvia's objects | Both | Free once Salesforce exists. Altvia has its own investor portal, which can overlap with ours | S (after Salesforce) |
| **Attio** | Newer VC funds | REST API with OAuth or an API key, and webhooks | Both | Flexible object model, so mapping is needed per client, like Affinity | M |
| **Zoho CRM** | India-based GPs and SMB managers | REST API with OAuth 2.0. **The API domain depends on the data centre** (.com / .in / .eu …) | Both. Webhooks through workflow rules or notifications | We already handle Zoho's regional domains and per-entity OAuth for Zoho Sign (`ZohoSignConnection`, `ZohoSignClient::REGIONS`), which shortens this | S–M |
| **Backstop** (ION) | Allocators, fund-of-funds and some GPs. CRM plus research | Vendor API (licensed). In practice usually scheduled exports | Mainly push holdings / performance to them | Getting API access is a commercial negotiation. Expect to exchange files (CSV over SFTP) | M |
| **Pipedrive / Copper / Folk** | Very small managers | REST API with OAuth or a key, and webhooks | Both | Long tail. Better covered by a unified API or Zapier than by our own connectors | S each, but rarely worth building ourselves |

**Common CRM use cases.** *Pull:* a won fundraising opportunity creates a draft investor and
commitment, and contacts become investor access users. *Push:* commitment, called, unfunded,
distributed, NAV and IRR per LP; KYC status; "capital call notice sent" as a timeline
activity; deep links back into CapHive (links rather than copies of documents).

---

## 2. Accounting / general ledger

There are two different buyers. The **fund's own books** (fund admin, small GPs) and the
**portfolio company's books** (VCs collecting KPIs). The Xero note explains both.

| System | Who uses it | Connect via | Push / pull | Watch out for | Effort |
|---|---|---|---|---|---|
| **Xero** | Small GPs and SPVs (fund books). Startups (portco books). UK, AU, NZ, India | Accounting API. OAuth 2.0 with one grant per org ("tenant") | Pull reports and journals. Push manual journals (Phase II) | Refresh tokens lapse after 60 days unused. Uncertified apps are capped at 25 connected orgs. Limited webhooks, so we poll. See the [Xero note](xero_integration_use_cases.md) | M |
| **QuickBooks Online** (Intuit) | US startups (portco KPIs), US emerging managers | Accounting API. OAuth 2.0 with one grant per company ("realm") | Both. Webhooks plus a Change Data Capture endpoint | Getting the app into production needs Intuit's app assessment. Sandbox and production are separate. Close in shape to Xero, so the two can share a design | M |
| **Oracle NetSuite** | Larger PE managers and later-stage portcos | SuiteTalk REST (with SuiteQL for reads) or SOAP. Token-Based Auth, or OAuth 2.0 machine-to-machine | Both. No webhooks out of the box (needs SuiteScript in the client's account) | Heavily customised per account (subsidiaries, segments). Concurrency limits depend on licence tier | L |
| **Sage Intacct** | US fund managers and fund admins, because its *dimensions* suit fund accounting | XML Web Services API (a REST API is newer). Sender ID plus company credentials | Both. Mostly polling | Needs a Sender ID licence from Sage. Dimensions (fund, entity, investor) have to be mapped carefully | M–L |
| **Dynamics 365 Business Central** | Mid-market firms on Microsoft | REST API v2.0 (OData). Entra ID OAuth | Both | Same Entra consent model as Dynamics 365 CRM, so the auth work can be shared | M |
| **Zoho Books** | India SMB managers and portcos | REST API. OAuth, data-centre specific domains | Both | The Zoho OAuth work can be shared with Zoho CRM and Zoho Sign | S–M |
| **Tally Prime** | **Very common at Indian GPs and portcos** | **No cloud API.** XML-over-HTTP to a Tally server on the client's network (often port 9000), or ODBC | Pull (and push vouchers) only through an agent installed on the client's machine, or through file exports | Needs an on-premise agent or a Tally partner connector, which we would have to ship, support and update. Usually start with the client uploading Tally XML/Excel exports through import | M (files) / L (agent) |
| **FIS Investran, BlackRock eFront, Allvue, Yardi, SS&C Geneva** | Fund administrators and large PE firms. These are *fund accounting* systems that partly overlap with CapHive | Mostly scheduled file exchange (CSV/XLSX over SFTP). APIs exist but depend on deployment and licence | Usually pull capital-account / GL positions from them, or push investor data to them | Done through the fund administrator rather than the GP. Agree the file layout once per administrator and reuse it across their clients | M per administrator |

**Common accounting use cases.** *Pull:* fund-level expenses and income become fund-level
`account_entries`, which go into allocation runs; portco P&L and balance sheet become
unapproved `kpis`. *Push:* capital-call and distribution journals, management-fee journals,
and allocation-run totals at fund level. **Risk when we push:** our next pull reads our own
postings back and counts them twice. The Xero note's Phase II section explains this.

---

## 3. Portfolio data, cap tables, market data

| System | Who uses it | Connect via | Push / pull | Watch out for | Effort |
|---|---|---|---|---|---|
| **Carta** | VC funds (cap tables, fund admin), US startups | Partner / Platform API with OAuth, but access needs Carta's approval | Pull cap-table and holding data | Access is decided by Carta. Carta also competes with us on fund admin | M (when access is granted) |
| **Pulley, Ledgy, Eqvista** | Startup cap tables | Partner APIs vary; often only exports | Pull | Long tail. Use file import first | S–M |
| **PitchBook, Preqin, Crunchbase** | Deal sourcing and benchmarking | Licensed REST APIs (PitchBook, Preqin), or an API key (Crunchbase) | Pull only, to enrich companies and investors | The client must hold the data licence. We use their key and must not resell or store more than the licence allows | S–M |
| **Standard Metrics, Chronograph, Visible** | Portfolio monitoring | APIs and exports | Pull KPIs | These overlap with CapHive's portfolio monitoring. Support coexistence by importing their data, not by mirroring both ways | M |

---

## 4. Banking, payments, treasury

Clients care about this because **reconciling capital calls is a large manual task**.

| System | Who uses it | Connect via | Push / pull | Watch out for | Effort |
|---|---|---|---|---|---|
| **Bank statement files** (MT940, CAMT.053, BAI2, CSV) | Every fund | SFTP or the bank's host-to-host channel. Often just uploaded by hand | Pull statements and match them to `capital_remittance_payments` | Each bank has its own format quirks. The matching rules (amount, reference, investor name) are where the value is | M |
| **Plaid** (US), **TrueLayer / open banking** (UK/EU), **Account Aggregator** (India) | Read-only bank feeds | Aggregator API with consent per account | Pull transactions | Coverage of business and fund accounts varies a lot by country and bank. India's AA framework is mostly for retail. Plaid fund bank feed for capital call matching: built (`plaid` connector, [plaid_bank_feed.md](plaid_bank_feed.md)) | M |
| **Modern Treasury, bank payment APIs** | Larger US managers that automate distributions | REST API with an API key, and webhooks | Push payment instructions, pull payment status | Moving money is high-risk. It needs approval workflows, dual control and audit. Do it later, not first | L |

---

## 5. Productivity, documents, identity, communication

| System | Who uses it | Connect via | Push / pull | Watch out for | Effort |
|---|---|---|---|---|---|
| **Microsoft 365** (Outlook, SharePoint, OneDrive, Teams) | Most firms | Microsoft Graph API with Entra ID OAuth (delegated or application permissions) | Both. Change notifications (subscriptions) available | **We already have an Outlook add-in** (`docs/modules/mail_addins/`). The new part is pushing generated documents to a SharePoint library, and calendar events. The same Entra app registration can serve Dynamics, Business Central and Graph | M |
| **Google Workspace** (Gmail, Drive, Calendar) | Newer VC funds | Google APIs with OAuth. Needs Google verification for sensitive scopes | Both. Push notifications for Drive and Calendar | **We already have a Gmail add-on.** Drive scopes beyond `drive.file` need a security assessment | M |
| **Box, Dropbox, Egnyte** | Document stores and data rooms | REST APIs with OAuth, and webhooks | Push generated documents, pull data-room files | Folder conventions differ per client, so they need configuring | S–M each |
| **E-signature: DocuSign, Zoho Sign, Digio, Adobe Sign** | Subscription and side-letter signing | Already integrated except Adobe Sign | Both | Done (DocuSign, Zoho Sign, Digio). Adobe Sign only if a client asks for it | — / M |
| **SSO: Okta, Entra ID, Google** | Firm employees (rarely LPs) | SAML 2.0 or OIDC, *as a relying party* | Login only, plus SCIM for user provisioning | We don't currently consume SAML or OIDC. We are an OIDC *provider* through Doorkeeper. Larger PE firms often require SSO and SCIM in procurement | M |
| **Slack, Microsoft Teams** | Internal alerts at the GP | Incoming webhooks or a bot app | Push only (calls overdue, KYC expiring, approvals pending) | Low effort and visible to clients. A good early option | S |
| **KYC / AML: CKYC (India), ComplyAdvantage, World-Check, Onfido, Persona** | Investor onboarding | Vendor REST APIs with API keys | Pull screening results | CKYC already exists. Others depend on region and client | M each |

---

## 6. Data warehouse, BI, integration platforms

| System | Who uses it | Connect via | Push / pull | Watch out for | Effort |
|---|---|---|---|---|---|
| **Snowflake, Databricks, BigQuery** | Large PE firms with data teams | **Best: we write NDJSON/Parquet to an S3 bucket they can read**, and their tooling loads it. Other options: Snowflake Secure Data Sharing, or a direct load | Push datasets | See [Outbound data feeds §15](outbound_data_feeds_architecture.md). A bucket in an open format covers this whole category at once | M once |
| **Power BI, Tableau, Excel** | All firms | An OData / JSON feed over our authenticated API, or the same bucket | Pull from their side | Power BI likes OData. Scheduled XLSX through `ReportSchedule` already exists | S–M |
| **The client's own iPaaS: MuleSoft, Boomi, Workato, Power Automate, Zapier, Make** | Enterprise IT (MuleSoft, Boomi, Workato); small firms (Zapier, Make, Power Automate) | They call our API and subscribe to our webhooks | Both, run by them | **The cheapest integration for us.** We only need a documented, stable API plus webhooks. A Zapier app or Power Automate connector gives "connects to 6,000 apps" in the sales pitch | S–M |

---

## 7. Unified APIs (one integration, many systems)

These vendors put one data model in front of many systems in a category. They matter for the
long tail and are an input to the roadmap's build-vs-buy decision.

| Vendor | Categories | Fit for us |
|---|---|---|
| **Merge** | CRM, accounting, file storage, HRIS, ticketing | Good for reading the CRM and accounting long tail. Custom objects and fields go through a "passthrough" that bypasses the common model |
| **Codat** | Accounting, banking, commerce (built for SMB lending) | **Strong fit for portco KPI pulls**: one connection gives Xero, QBO, NetSuite, Sage, Zoho Books and others with a normalised P&L and balance sheet |
| **Apideck, Rutter** | CRM, accounting, file storage / commerce, accounting | Alternatives to Merge and Codat. Compare coverage and price |
| **Embedded iPaaS: Paragon, Prismatic, Workato Embedded, Tray Embedded** | Any system | Lets *us* offer connectors built in their tool, hosted by them. Faster to cover many systems, but costs per connection and we depend on them as a vendor |

**What to check before using one of these:** price per connected account; **data residency
(production.in data must stay in India)**; whether it supports custom objects (Salesforce and
Dynamics clients always have them); and their SOC 2 report for our own vendor review. None of
them covers Tally.

---

## Quick reference: what is most often asked for

Ranked by how often the sales team hears about it and how much value it adds.

1. **CRM ↔ CapHive investor and commitment sync**: Salesforce, then HubSpot, then Dynamics 365, then Affinity
2. **Portco financials into KPIs**: Xero, QBO, then the long tail through Codat
3. **Fund GL in and out**: Xero / QBO for small GPs, NetSuite / Sage Intacct for larger ones, Tally (files) in India
4. **Documents to SharePoint / Drive**
5. **Data to the client's warehouse or BI**, through the S3 open-format drop
6. **Bank statement reconciliation** for capital calls
7. **SSO / SCIM**: a procurement requirement at larger firms rather than an integration feature
