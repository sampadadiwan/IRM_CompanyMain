# CRM Connectors: HubSpot and Dynamics 365 — Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

## 1. The idea

Salesforce proved the CRM jobs (figures out, won deals in, matches, review, field mapping). Two things in it were
Salesforce-shaped and lived in shared code: the **field catalogue's defaults** (`CapHive_Commitment__c`, `Opportunity`,
`IsWon`) and the **words** ("Salesforce has no object…", "Account", "opportunity"). This change moves both onto the
connector, then adds two connectors that reuse everything else.

```mermaid
flowchart LR
    P["① CRM hooks on IntegrationProvider<br/><i>crm_defaults, account_object,<br/>words, compatible types</i>"] --> CAT["② Field catalogue + mapping<br/><i>defaults from the connector</i>"]
    CAT --> CHK["IntegrationFieldMappingCheck<br/><i>describe → common shape</i>"]
    P --> FIG["③ IntegrationCrmFigures<br/><i>changed rows, remember</i>"]
    P --> WON["③ IntegrationCrmWonDeals<br/><i>review items, cursor, alert</i>"]
    FIG --> HS["④ HubspotProvider / HubspotClient"]
    WON --> HS
    FIG --> DY["⑤ DynamicsProvider / DynamicsClient"]
    WON --> DY
    HS -.->|"simulated"| HSM["⑥ HubspotMockApi"]
    DY -.->|"simulated"| DYM["⑥ DynamicsMockApi + ODataSubset"]
    HSM --> SC["⑦ Showcase scenarios"]
    DYM --> SC
```

Salesforce keeps its own code paths (`SalesforceCommitmentRows`, `SalesforceProvider#deliver_event/#sync_pass`)
untouched; its defaults are the base class's defaults, so its behaviour and every Salesforce feature are unchanged.

## 2. Cards

### ① CRM hooks on `IntegrationProvider`

| Hook | Default (= Salesforce) | HubSpot | Dynamics 365 |
|---|---|---|---|
| `crm_defaults` → `IntegrationFieldCatalogue::Defaults` | `CapHive_Commitment__c` / `CapHive_Id__c` / `Opportunity` / `IsWon = true` and today's fields | `p_caphive_commitment` / `caphive_id` / `deals` / `dealstage = closedwon` | `cap_commitment` / `cap_caphiveid` / `opportunity` / `statecode = 1` |
| `account_object` (match keys are fields of it) | `Account` | `companies` | `account` |
| `account_word` | Account | Company | Account |
| `deal_word` | opportunity | deal | opportunity |
| `compatible_types` | `IntegrationFieldMappingCheck::COMPATIBLE` | same | text and fixed exclude `picklist` (an option set takes a number, not text) |
| `same_account_on_reconnect?` (A8) | false (unchanged) | true | true |
| `sign_in_extra(params, connection)` / `authorize_url_for` / `exchange_code_for` | none: `authorize_url(state:)`, `exchange_code(...)` | none | the org URL (A5), checked, carried in the signed `state` |

**Describe shape.** `describe_object` returns CapHive's common description: `{ "name", "fields" => [{ "name",
"label", "type", "length", "externalId", "createable", "updateable", "referenceTo", "picklistValues" }] }` with
Salesforce's type words (`string textarea currency double int date datetime boolean picklist reference`). Each client
translates its CRM's answer into it, so the check and the Fields tab stay one implementation:

| HubSpot property (`/crm/v3/properties/{object}`) | Dynamics attribute (`EntityDefinitions`) | Common type |
|---|---|---|
| `string` + `text` | `String` | `string` |
| `string` + `textarea` | `Memo` | `textarea` |
| `number` | `Decimal`, `Double` / `Money` / `Integer` | `double` / `currency` / `int` |
| `date` / `datetime` | `DateTime` (DateOnly) / `DateTime` | `date` / `datetime` |
| `enumeration` + `booleancheckbox` | `Boolean` | `boolean` |
| `enumeration` | `Picklist`, `State`, `Status` (values as strings: "1") | `picklist` |
| — (HubSpot has no lookup property; see A2) | `Lookup` with `Targets` (`account` → `Account`) | `reference` |
| `hasUniqueValue: true` | attribute in an alternate key | `externalId: true` |
| `modificationMetadata.readOnlyValue` | `IsValidForCreate` / `IsValidForUpdate` | `createable` / `updateable` |

### ② Field catalogue and mapping

`IntegrationFieldCatalogue::Defaults = Data.define(:outbound_object, :external_id_field, :outbound, :inbound_object,
:inbound, :won_field, :won_value)`; `IntegrationFieldCatalogue.defaults(provider)` reads `provider.crm_defaults`.
`IntegrationFieldMapping.effective` and `.reset!` use the connection's connector's defaults; `fields(direction,
provider)` returns the catalogue rows with that connector's default field names. The constants stay (Salesforce code
and features read them). Messages name the connector (`"#{label} has no object X"`); for Salesforce they are
word-for-word today's.

| CapHive field | HubSpot default | Dynamics default |
|---|---|---|
| Account (matched) | — (association, A2) | `cap_accountid` (lookup → account, written as `cap_accountid@odata.bind: /accounts(<id>)`) |
| Fund · Folio · Currency | `fund` · `folio` · `currency` | `cap_fund` · `cap_folio` · `cap_currency` |
| Committed · Called · Paid · Unfunded · Distributed | `committed` · `called` · `paid` · `unfunded` · `distributed` | `cap_committed` · `cap_called` · `cap_paid` · `cap_unfunded` · `cap_distributed` |
| Link to CapHive | `caphive_url` | `cap_caphiveurl` |
| Deal name · amount · close date · stage | `dealname` · `amount` · `closedate` · `dealstage` | `name` · `actualvalue` · `actualclosedate` · `stepname` |
| Account · account name · owner | `company.hs_object_id` · `company.name` · `owner.name` | `parentaccountid.accountid` · `parentaccountid.name` · `owninguser.fullname` |

A dotted inbound name is a relationship, as for Salesforce (`Owner.Name`): HubSpot reads `company.<property>` from the
deal's primary associated company and `owner.name|email` from the owners API; Dynamics expands the navigation
property (`$expand=parentaccountid($select=name)`).

### ③ Shared CRM helpers (new; Salesforce keeps its own)

- `IntegrationCrmRows.for(connection, scope)` — the generic of `SalesforceCommitmentRows` (same values, same
  `CH-<id>` external id, same fingerprints), plus each row's matched account id for connectors that associate.
- `IntegrationCrmFigures.deliver(connection, payload) { |batch, mapping| accepted_rows_or_failures }` — which
  commitments the event touches, the changed rows (fingerprints per object, FM D9), batching, remembering accepted
  rows in one upsert, counts and the Rejected-with-counts error. Same semantics as `SalesforceProvider#deliver_event`.
- `IntegrationCrmWonDeals.store(connection, type, records)` — review-item upserts, counts, one alert, cursor.

### ④ HubSpot

| Job | Request |
|---|---|
| Sign-in | `https://app.hubspot.com/oauth/authorize` (scopes below) → `POST api.hubapi.com/oauth/v1/token` → `GET /oauth/v1/access-tokens/{token}` (`hub_id`, `hub_domain`) |
| Renew | `POST /oauth/v1/token grant_type=refresh_token` on a 401 (access tokens last 30 minutes); once per failed token under the row lock (`IntegrationOauthSession`) |
| Revoke | `DELETE /oauth/v1/refresh-tokens/{token}` |
| Figures | `POST /crm/v3/objects/{object}/batch/upsert` (≤ 100, `idProperty` = external id), then for created records `PUT /crm/v4/associations/{object}/companies/batch/associate/default` |
| Won deals | `POST /crm/v3/objects/deals/search` (`dealstage EQ closedwon`, `hs_lastmodifieddate GTE cursor`, ascending, 100 per page, `after`), `POST /crm/v4/associations/deals/companies/batch/read`, `POST /crm/v3/objects/companies/batch/read`, `GET /crm/v3/owners` |
| Matching | `POST /crm/v3/objects/companies/search` (`IN` on the key's property; `query` for Pick); email: contacts search, `associatedcompanyid` |
| Describe | `GET /crm/v3/properties/{object}` |

Scopes: `oauth crm.objects.companies.read crm.objects.contacts.read crm.objects.deals.read crm.objects.owners.read
crm.objects.custom.read crm.objects.custom.write crm.schemas.companies.read crm.schemas.deals.read crm.schemas.custom.read`.

**HubSpot's answers, classified** (`{ "status": "error", "message", "category", "errors"? }`):

| Answer | Class | Plain words |
|---|---|---|
| 401 (`EXPIRED_AUTHENTICATION`, `INVALID_AUTHENTICATION`) | renew once, then Refused | HubSpot refused CapHive's access |
| 403 `MISSING_SCOPES` | Refused | HubSpot refused CapHive's access (missing scopes) |
| 429 `RATE_LIMIT` | Transient, `retry_after` = `Retry-After` or `X-HubSpot-RateLimit-Interval-Milliseconds` / 1000 | — |
| 5xx, timeouts | Transient | — |
| 400 "Unable to infer object type from: …" / 404 | Rejected | Create the CapHive commitment object in HubSpot first |
| 400 `VALIDATION_ERROR` with `PROPERTY_DOESNT_EXIST` | Rejected | HubSpot rejected property `paid` |
| other 4xx | Rejected | HubSpot rejected the request (`category`) |

### ⑤ Dynamics 365

| Job | Request |
|---|---|
| Sign-in | `https://login.microsoftonline.com/organizations/oauth2/v2.0/authorize?…&scope=<org>/.default offline_access` → `POST …/oauth2/v2.0/token` → `GET <org>/api/data/v9.2/WhoAmI` (`OrganizationId`) |
| Renew | `POST …/token grant_type=refresh_token` with the same scope; Entra rotates the refresh token (stored in the same write) |
| Figures | `POST <org>/api/data/v9.2/{set}/Microsoft.Dynamics.CRM.UpsertMultiple` (`Targets`, ≤ 100, each with `@odata.type`, `@odata.id` by alternate key, lookups as `x@odata.bind`) |
| Won deals | `GET {opportunities}?$select=…&$expand=…&$filter=statecode eq 1 and modifiedon ge <cursor>&$orderby=modifiedon asc`, `Prefer: odata.maxpagesize=100`, following `@odata.nextLink` (≤ 10 pages) |
| Matching | `GET accounts?$select=accountid,name,<field>&$filter=<field> eq '…' or …`; Pick: `contains(name,'…')`; email: `contacts` with the `_parentcustomerid_value` formatted value |
| Describe | `GET EntityDefinitions(LogicalName='…')?$select=LogicalName,EntitySetName&$expand=Attributes(…),Keys(…)` (also gives the entity set name, cached per client) |

OData strings are quoted with doubled single quotes; names are checked API names (FM D5) before they reach a URL.

**Dataverse's answers, classified** (`{ "error": { "code", "message" } }`):

| Answer | Class | Plain words |
|---|---|---|
| 401 | renew once, then Refused | Dynamics 365 refused CapHive's access |
| 403 | Refused | Dynamics 365 refused CapHive's access |
| 429 (`0x80072322` …) | Transient, `retry_after` = `Retry-After` | — |
| 5xx, timeouts | Transient | — |
| 404 "Resource not found for the segment" / describe 404 | Rejected | Install the CapHive commitment table in Dynamics 365 first |
| 400 "The property 'x' does not exist" | Rejected | Dynamics 365 rejected column `x` |
| other 4xx | Rejected | Dynamics 365 rejected the request (`code`) |
| token endpoint `invalid_grant` (`AADSTS…`) | Refused | Dynamics 365 refused CapHive's access |

### ⑥ Simulators

Each has `simulator/schema.yml` (record rules), `seed.yml` (a prospect and an open deal), a dynamic seed (one
company / account per investor, as Salesforce) and a mock API with the vendor's URLs, shapes and errors:
`HubspotMockApi` (hosts `api.hubapi.com`) and `DynamicsMockApi` (hosts `login.microsoftonline.com`,
`simulated.crm.dynamics.com`), with `ODataSubset` for `$filter` (`eq ne gt ge lt le`, `and`, `or`, parentheses,
`contains`), `$select`, `$expand` (one level, via the schema's `reference_to`), `$orderby`, `$top` and paging. Faults
(refused, rate limited, unavailable, field rejected) answer in each vendor's shape (429 with `Retry-After`). Fields
flagged `association: true` in the HubSpot schema are associations, shown in the console but not properties. A new
id format `hubspot_id` (11 digits). The console gets **Mark Closed won** (HubSpot deals) and **Close as won** (Dynamics
opportunities) through one controller, `IntegrationCrmSimulatorController`, which asks the connector's mock for the
won fields. HubSpot's token-in-path URLs are masked in the API log.

### ⑦ Showcase

`IntegrationShowcaseSeed` adds simulated HubSpot and Dynamics connections; `complete?` needs them, so firms prepared
earlier are offered **Prepare again** (E1 of integration-showcase). Two generic scenario bases,
`ShowcaseCrmLpPays` and `ShowcaseCrmDealWon`, take the connection and the connector's record type and field names;
four scenarios subclass them. The Salesforce scenarios are unchanged.

### ⑧ Screens

- Integrations card: both connectors as Salesforce (Connect / Not set up in this region + Try a simulated connection).
  Dynamics' real Connect form carries an **Org URL** field.
- Matches, Review and Fields tabs: the connector's words (Company / deal); HubSpot's "Account (matched)" row says
  "Linked by association" instead of a picker.
- New-items alert and email: "3 won deals to review in HubSpot".

### ⑨ Security

| # | Item | How |
|---|---|---|
| S1 | Another firm's connection | Every tab and action loads the connection from `policy_scope` (existing); scenario X13 |
| S2 | Employees | Changes need `update?` (existing); scenario X14 |
| S3 | Org URL as API host (SSRF / redirect) | Only `https://<name>.crm[N].dynamics.com` is accepted, before any state or redirect; carried signed in `state`; never from the callback's query |
| S4 | Tokens in logs | HubSpot's `/oauth/v1/access-tokens/{token}` and `/refresh-tokens/{token}` paths are masked in the simulated API log; Authorization headers already are |
| S5 | Query injection | Field and object names must be API names (FM D5); OData strings doubled-quote escaped; HubSpot filters are JSON values |
| S6 | Wrong portal on reconnect (A8) | `IntegrationConnection#reconnect!` refuses a grant for a different external account when the connector requires the same one |
| S7 | Tax ids | Masked in the simulated log for HubSpot `IN` filters and Dataverse `$filter` as for SOQL (FM D7) |

## Post-deploy steps

See `post_deploy_steps/crm-connectors-hubspot-dynamics.md`: register the region's HubSpot public app and Microsoft
Entra app, put their ids in credentials (`integrations.hubspot.*`, `integrations.dynamics.*`), share the setup guides,
Prepare again in demo firms, run the QA checklist on staging.
