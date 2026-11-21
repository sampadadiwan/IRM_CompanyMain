# Xero Connector: Design

> **Audience:** Engineers. **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [LLD](lld.md) · [Specs](specs/)
> **Builds on:** [`integration-connections`](../integration-connections/design.md), [`integration-simulated-systems`](../integration-simulated-systems/design.md), [`salesforce-connector`](../salesforce-connector/design.md) (pass job, review list, session renewal).

> **Planning phase: no code changes.**

---

## Contents

- [1. The idea](#1-the-idea) · [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names) · [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box) · [①](#-connect-link) [②](#-sign-in-and-organisation) [③](#-session-renewal) [④](#-xero-client-and-simulated-xero) [⑤](#-account-mapping) [⑥](#-daily-fetch) [⑦](#-kpi-writer) [⑧](#-review-and-screens)
- [4. Reference](#4-reference) · [Class diagram](#class-diagram) · [Data model](#data-model-and-schema-changes) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A pull connector owned by a **portfolio company** (an `Investor` of category Portfolio Company):
  Xero's monthly P&L and bank balances become **unapproved monthly KPIs**, approved with the existing
  `KpiApproveService`.
- A **userless connect flow** for founders (signed link → Xero sign-in → organisation choice), and a
  generic **account mapping** table (Xero accounts → KPIs; later Salesforce fields → targets).
- It reuses M2's pass job, review list and session renewal (generalised), and M1's health and simulator.

### The idea in one picture

```mermaid
flowchart LR
    A["① Connect link<br/><i>founder opens it,<br/>no account needed</i>"]
    B["② Sign-in and organisation<br/><i>Xero consent,<br/>pick the company's books</i>"]
    C["③ Session renewal<br/><i>30-min access,<br/>rotating renewal</i>"]
    D["④ Xero API<br/><i>the real one, or the<br/>simulated Xero</i>"]
    E["⑤ Account mapping<br/><i>accounts → KPIs,<br/>confirmed once</i>"]
    F["⑥ Daily fetch<br/><i>last 3 closed months</i>"]
    G["⑦ KPI writer<br/><i>monthly reports,<br/>KPIs unapproved</i>"]
    H["⑧ Review and screens<br/><i>changed after approval,<br/>tabs, founder pages</i>"]
    A -->|"starts"| B
    B -->|"connection"| C
    C -->|"a session"| D
    F -->|"reads"| D
    F -->|"accounts seen"| E
    E -->|"which KPI"| G
    F -->|"month totals"| G
    G -->|"approved changed"| H
```

### Key concepts

```mermaid
flowchart TD
    LINK["Connect link"] --> CONN["Connection<br/>(owner: portfolio company,<br/>one organisation)"]
    CONN --> MAP["Account mapping"]
    CONN --> PASS["Daily fetch (pass)"]
    PASS --> MONTH["Closed month"]
    MAP --> KPI["KPI (unapproved, from Xero)"]
    MONTH --> KPI
    KPI -->|"approved, then<br/>Xero changes"| ITEM["Review item:<br/>changed after approval"]
```

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Connect link | A signed, 7-day, single-use address for one company | sent to kiran@rheatech.in | `integration_connect_links` (new) |
| Organisation | One set of books in Xero (Xero calls it a tenant) | Rhea Tech Pvt Ltd, tenant `a3b…` | connection `external_account_id` |
| Account mapping | One Xero account → one KPI, or ignored | 477 Wages → Operating expenses | `integration_account_mappings` (new) |
| Closed month | A month that has ended | on Nov 20: Aug, Sep, Oct | — |
| KPI from Xero | A KPI whose `source` is `xero`, created unapproved | Revenue Oct 2026 12,40,000 | `kpis` (existing) |
| Changed after approval | An approved or uploaded figure that Xero now shows differently | Revenue Oct: 12,40,000 → 12,90,000 | `integration_review_items` kind `KpiChange` |

#### Connect link

- **What:** a random 32-byte token (only its SHA-256 is stored) for one company, one fund, one
  connector; 7 days; used once. **Why:** founders aren't CapHive users.
- **Does NOT:** sign anyone in, show data beyond the fund's and company's names, or survive use.
- **Rules:** a new link for the same company and email replaces the previous one; using it sets
  `used_at` with a conditional update (single use under races).

```mermaid
sequenceDiagram
    actor Meera
    actor Kiran
    participant CH as CapHive
    participant X as Xero
    Meera->>CH: Send connect link (kiran@rheatech.in)
    CH-->>Kiran: email, link valid 7 days
    Kiran->>CH: opens link (no sign-in)
    CH->>X: authorize (state = link)
    X-->>CH: code
    CH->>X: token, then connections (organisations)
    CH-->>Kiran: pick Rhea Tech Pvt Ltd
    CH->>CH: connection saved, link used
```

#### Changed after approval

- **What:** a review item per (KPI, month) whose approved — or uploaded — value differs from Xero's.
- **Rules:** Apply → the KPI takes Xero's value, becomes unapproved and `source: xero`; Dismiss → nothing
  changes; a dismissed item returns only if Xero's value changes again.
- **Does NOT:** touch approved figures by itself.

### Walkthrough: one example, start to finish

**Setup:** Alpha Capital; Rhea Tech (portfolio company) with KPIs Revenue, COGS, Operating expenses,
Cash; Rhea's Xero has accounts 200 Sales, 260 Other revenue, 310 COGS, 477 Wages, 493 Travel, 090 Bank.
Clock Nov 20, 2026.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Nov 20 09:00 | Meera sends a connect link to Kiran | ① link row, email | Link valid until Nov 27 |
| 2 | 09:30 | Kiran opens it, signs in to Xero, allows | ② state = link; token; connections → 2 organisations | Organisation picker |
| 3 | 09:31 | Kiran picks Rhea Tech Pvt Ltd | ② connection (owner Rhea Tech), link used | **Connected** |
| 4 | 09:32 | Kiran opens the link again | ① used | "This link has expired. Ask Alpha Capital for a new one." |
| 5 | 09:40 | Meera: Mapping › Suggest › Confirm | ⑤ 6 accounts mapped by type | 6 mapped |
| 6 | 09:41 | Meera: Sync now | ⑥ 3 API calls; ⑦ Aug, Sep, Oct reports | 12 KPIs unapproved (4 × 3) |
| 7 | 10:00 | Raj approves Oct | `KpiApproveService` | Oct approved |
| 8 | Nov 21 06:00 | Accountant changed Oct Sales; daily fetch | ⑥ ⑦ Oct Revenue approved → ⑧ item; Sep unapproved → updated | Review: Revenue Oct 12,40,000 → 12,90,000 |
| 9 | 09:00 | Meera applies | ⑧ KPI 12,90,000, unapproved | Raj approves again |
| 10 | Dec 1 | Access token expired at the fetch | ③ renew once, store rotated renewal | Same as row 8 (no impact) |
| 11 | Dec 5 | Kiran removes CapHive in Xero | ④ 403 → Refused | **Needs reconnecting**; one alert |

```
 Review · Xero · Rhea Tech Pvt Ltd
 Figure    Month      CapHive (approved)   Xero          [Apply] [Dismiss]
 Revenue   Oct 2026   12,40,000            12,90,000
```

**What to notice**
- Nothing approved changes without a person; unapproved figures follow the books.
- The founder never needs a CapHive account; the link can't be replayed.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Userless connect | A link + Xero consent replaces a CapHive login | [①](#-connect-link) |
| One session service | Salesforce and Xero renew the same way; Xero rotates | [③](#-session-renewal) |
| Mapping as data | Accounts → KPIs, sums, ignore; generic table | [⑤](#-account-mapping) |
| Approval is the gate | Pulled KPIs are unapproved; approved ones go to review | [⑦](#-kpi-writer) |

**FAQ**

| Question | Answer |
|---|---|
| Why monthly reports and not quarterly? | Xero has monthly actuals; CapHive's KPI cumulation already builds Quarter/YTD/Year on approval. |
| Why not use Xero webhooks? | Xero's webhooks cover contacts and invoices, not reports. A daily poll costs ~4 calls per organisation. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    A["① IntegrationConnectLink<br/>+ IntegrationConnectLinksController<br/><i>send, open</i>"]:::new
    B["② XeroProvider#exchange_code<br/>+ IntegrationOrganisationChoice<br/><i>consent, tenants</i>"]:::new
    C["③ IntegrationOAuthSession<br/><i>renew under lock</i>"]:::mod
    D["④ XeroClient<br/>/ XeroMockApi<br/><i>reports, accounts</i>"]:::new
    E["⑤ IntegrationAccountMapping<br/>+ IntegrationMappingsController<br/><i>suggest, confirm</i>"]:::new
    F["⑥ XeroProvider#sync_pass<br/>(IntegrationPassJob)<br/><i>3 closed months</i>"]:::new
    G["⑦ XeroKpiWriter<br/><i>reports, KPIs</i>"]:::new
    H["⑧ IntegrationReviewKinds<br/>+ KpiChangeApply, tabs<br/><i>apply / dismiss</i>"]:::mod
    A -->|"state(link_id)"| B
    B -->|"Grant + tenant"| C
    C -->|"access token"| D
    F -->|"GET Reports/…"| D
    F -->|"upsert accounts"| E
    E -->|"account → KPI"| G
    F -->|"month totals"| G
    G -->|"upsert_from!(KpiChange)"| H
    click A "#-connect-link"
    click B "#-sign-in-and-organisation"
    click C "#-session-renewal"
    click D "#-xero-client-and-simulated-xero"
    click E "#-account-mapping"
    click F "#-daily-fetch"
    click G "#-kpi-writer"
    click H "#-review-and-screens"
    classDef new fill:#e8f5e9,stroke:#2e7d32,color:#000
    classDef mod fill:#fff8e1,stroke:#f9a825,color:#000
```

### What each box does

| # | Box | Real parts | What it does | When | Decides | Details |
|---|---|---|---|---|---|---|
| ① | Connect link | `IntegrationConnectLink`, controller, mailer | issue, email, open, consume | admin sends; founder opens | valid? used? | [①](#-connect-link) |
| ② | Sign-in | `XeroProvider`, `IntegrationOrganisationChoice` | token, organisations, choose | callback | which organisation; duplicate? | [②](#-sign-in-and-organisation) |
| ③ | Session | `IntegrationOAuthSession` (was `SalesforceSession`) | renew once, store rotated renewal | any 401 | renew or Refused | [③](#-session-renewal) |
| ④ | Client | `XeroClient`, `XeroMockApi` | Accounts, P&L, Balance sheet | each pass | error class | [④](#-xero-client-and-simulated-xero) |
| ⑤ | Mapping | `IntegrationAccountMapping`, `IntegrationMappingsController` | accounts seen, suggest, confirm | pass; admin | target per account | [⑤](#-account-mapping) |
| ⑥ | Fetch | `XeroProvider#sync_pass` via `IntegrationPassJob` | 3 calls, month totals | daily; Sync now | months, limit guard | [⑥](#-daily-fetch) |
| ⑦ | Writer | `XeroKpiWriter` | reports, KPIs, review items | inside ⑥ | create / update / review / skip | [⑦](#-kpi-writer) |
| ⑧ | Review, screens | `IntegrationReviewKinds`, `KpiChangeApply`, tabs | apply / dismiss | admin | — | [⑧](#-review-and-screens) |

### One run, end to end

```mermaid
sequenceDiagram
    participant Job as IntegrationPassJob
    participant XP as XeroProvider
    participant Cl as XeroClient
    participant X as Xero
    participant Map as IntegrationAccountMapping
    participant W as XeroKpiWriter
    participant RI as IntegrationReviewItem
    Job->>XP: sync_pass(connection, run)
    XP->>Cl: accounts
    Cl->>X: GET Accounts (xero-tenant-id)
    XP->>Map: upsert accounts seen
    XP->>Cl: profit_and_loss(Oct, 3 months)
    XP->>Cl: balance_sheet(Oct 31, 3 months)
    XP->>W: totals {month → {mapping → amount}}
    W->>W: Aug, Sep: create / update unapproved KPIs
    W->>RI: Oct Revenue approved, differs → KpiChange item
    XP-->>Job: read 3, written 11, skipped 0, failed 0
```

### Lifecycles

- **Connect link** (stored): `issued → used | expired | replaced` (expiry derived from `expires_at`).
- **Account mapping** (stored `status`): `unmapped → mapped | ignored`, editable both ways.
- **Review item:** M2 lifecycle; kind `KpiChange` adds Apply.

```mermaid
stateDiagram-v2
    [*] --> issued: Send link
    issued --> used: Founder connects
    issued --> expired: 7 days
    issued --> replaced: New link<br/>same company
```

### What users see

| At a glance | Screen | Change |
|---|---|---|
| Portfolio company › KPIs | header | Connect Xero (send link / connect myself) + health badge |
| Connection page | tabs | Mapping, Review, Activity; Sync now; Send connect link |
| Founder | 3 pages | link page, organisation picker, done page (no menus) |
| Email | founder | connect link |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats | Filter | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Mapping tab | pane | Matches tab (M2) | Integrations › connection | lazy pill | frame; confirm → stream + `user_alert` | Mapped / Ignored / Not mapped = grid | status filter | Suggest, Confirm, Add standard KPIs | ⓘ, empty state | yes |
| Review tab | pane | M2 Review tab | same | lazy pill | as M2 | per status | status | Apply / Dismiss for KpiChange | ⓘ | yes |
| Founder link page | public | `devise` layout pages | none | — | full page | — | — | Connect Xero | short text | centered card |
| Organisation picker | public | same | none | — | full page | — | — | radio + Connect | — | centered |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | The connection's owner is the portfolio company; one organisation per company per firm | KPIs belong to the company |
| D2 | Connect links: random token, SHA-256 stored, 7 days, single use by conditional update | Userless, unreplayable |
| D3 | OAuth state carries the link (no user) for founder sign-ins | The callback has no session |
| D4 | Organisation choice: the grant waits encrypted in Redis (10 min) under a random choice id | No session to hold it; null cache in test |
| D5 | One `IntegrationOAuthSession` for Salesforce and Xero; stores the renewal token when one is returned | Xero rotates renewal tokens |
| D6 | `integration_account_mappings` generic table (external account → target) | Sums and ignore don't fit record links |
| D7 | Monthly Actual KPI reports; KPIs `status: unapproved`, `source: xero` | Existing approval and cumulation apply |
| D8 | Approved or uploaded figures never change; differences become `KpiChange` review items | No silent changes |
| D9 | Review kinds registry: Opportunity → `IntegrationReviewAccept`, KpiChange → `KpiChangeApply` | The list stays generic |
| D10 | Daily pass, 3 closed months, 3 API calls; guard on `X-DayLimit-Remaining` | Corrections caught, limits respected |
| D11 | Simulated Xero computes reports from editable monthly amounts | Console edits drive real report shapes |
| D12 | No change to `PortfolioCompanyAgent`: a Xero month's report counts as submitted | The agent counts any report in the period |

#### D1. Owner and uniqueness
- **Problem:** two companies of one firm connected to the same books would double KPIs.
- **Decision:** `owner_types = ["Investor"]` (category Portfolio Company, validated); refuse a tenant id
  already on a non-disconnected Xero connection of the entity.
- **Where:** `XeroProvider`, `IntegrationOrganisationChoice`.

#### D2. Connect links
- **Problem:** founders have no account; email links leak.
- **Decision:** 32 random bytes, URL-safe; store `token_digest`; `expires_at` 7 days; `used_at` set by
  `update_all where used_at IS NULL`; a new link for the same company+email marks older ones replaced.
- **Not chosen:** MessageVerifier tokens (no single use, no revocation).
- **Where:** `IntegrationConnectLink`.

#### D3. Userless state
- **Problem:** `IntegrationOauthState` binds the user who started; a founder has none.
- **Decision:** a `link_id` variant: state = signed {provider, link_id, nonce}; callback trusts the link
  (still valid, same entity) instead of a session user; `connected_by` nil, `settings["connected_via_link"]`.
- **Where:** `IntegrationOauthState`, `IntegrationOauthController`.

#### D4. Organisation choice
- **Decision:** after the token exchange, `GET /connections` lists tenants; one → connect; several → store
  `{grant, tenants, link_id|user_id, entity_id}` encrypted (`ActiveSupport::MessageEncryptor`) in Redis
  for 10 minutes under a random id; the picker page shows names only; POST chooses.
- **Where:** `IntegrationOrganisationChoice`.

#### D5. One session service
- **Decision:** rename `SalesforceSession` → `IntegrationOAuthSession`; `renew!` stores `access_token`
  and, if returned, the new `refresh_token`; Xero's token lifetime 30 min.
- **Where:** `IntegrationOAuthSession`, `SalesforceClient`, `XeroClient`.

#### D6. Account mappings
- **Decision:** rows per (connection, external account id): code, name, account type, class, `target`
  (polymorphic, `InvestorKpiMapping`), `status`, `latest_amount`, `latest_period`; unique
  `[connection, external_id]`.
- **Not chosen:** `investor_kpi_mappings.reported_kpi_name` (one name per KPI, no ids, no ignore).
- **Where:** `IntegrationAccountMapping`.

#### D7. KPI reports and KPIs
- **Decision:** per month: `KpiReport.find_or_create_by!(entity, portfolio_company, as_of: month end,
  period: "Month", tag_list: "Actual")`; per mapped KPI: a `Kpi` (name = standard name,
  `investor_kpi_mapping_id`, `status: unapproved`, `source: xero`) created or updated while unapproved.
- **Where:** `XeroKpiWriter`.

#### D8. Never silently change
- **Decision:** an approved KPI, or one whose `source` isn't `xero`, with a different value → `KpiChange`
  item (`external_id: "<kpi id>"`, fields name, month, caphive_value, xero_value).
- **Where:** `XeroKpiWriter`, `IntegrationReviewItem`.

#### D9. Review kinds
- **Decision:** `IntegrationReviewKinds` maps `external_type` to its accept service and row partial;
  `KpiChangeApply` updates the KPI (value, `status: unapproved`, `source: xero`) as the admin under
  `KpiPolicy#update?`.
- **Where:** `IntegrationReviewItemsController`, `IntegrationReviewKinds`.

#### D10. Daily pass
- **Decision:** `pass_interval` 24 h; months = the 3 before the current; calls: Accounts, P&L (`periods=2,
  timeframe=MONTH`, latest month), Balance sheet (`date` = latest month end, `periods=2`); skip below
  10% of the daily limit.
- **Where:** `XeroProvider#sync_pass`.

#### D11. Simulated Xero
- **Decision:** records Organisation, Account, MonthlyAmount (account code, month, amount); reports are
  computed from them in Xero's report JSON (Header / Section / Row / SummaryRow with account attributes).
- **Where:** `app/packs/integrations/xero/simulator/`.

#### D12. Agent
- **Decision:** none; documented: a month filled by Xero (even unapproved) counts as submitted.

**FAQ**

| Question | Answer |
|---|---|
| Why not create quarterly reports directly? | Approval-time cumulation already does; creating them too would double count. |
| What if a company also uploads? | Uploaded KPIs are untouched; differences show in Review. |

---

## 3. One card per box

### ① Connect link

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationConnectLink`, links controller, `IntegrationMailer#connect_link` | admin's request; founder's click | link rows; email; OAuth start |

- Send: policy `send_connect_link?` = company admin of the entity, Integrations on, company in the
  entity, not impersonated (the link creates a long-lived grant — M1 rule).
- Open (`GET /integrations/connect/:token`, no sign-in): valid → page with fund and company names and a
  Connect button; invalid/expired/used → the expired message; no other data.
- Rate limit: link pages behind rack-attack's anonymous throttle.

**Worked examples:** H1, H2, E1–E3, X2–X5 ([§ 1](business-rules.md#1-connect)).

### ② Sign-in and organisation

| Owns | Reads / receives | Produces |
|---|---|---|
| `XeroProvider#authorize_url/exchange_code/organisations`, `IntegrationOrganisationChoice` | code; tenants | connection (owner company) |

- Scopes: `openid profile email accounting.reports.read accounting.settings.read offline_access`.
- `GET https://api.xero.com/connections` → tenants (`tenantType` ORGANISATION only).
- Duplicate tenant in the entity → "That Xero organisation is already connected to <company>."

**Worked examples:** H2–H4, E4, X1.

### ③ Session renewal

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationOAuthSession` | a failed token | new access (and renewal) token |

- As M2 D7 (lock, compare, renew once); additionally stores a returned `refresh_token` (Xero rotates).

**Worked examples:** E14, E15, X9.

### ④ Xero client and simulated Xero

| Xero answer | Class | Detail |
|---|---|---|
| 401 `TokenExpired` | renew once | — |
| 401 / 403 after renewal; `invalid_grant` | Refused | "Xero refused CapHive's access" |
| 429 (`Retry-After`, `X-Rate-Limit-Problem`) | Transient | retried |
| 5xx, timeouts | Transient | "Xero was unavailable" |
| 400 `ValidationException` | Rejected | "Xero rejected the request" |

- Every call sends `xero-tenant-id` and `Accept: application/json`; `X-DayLimit-Remaining` recorded.
- Simulated: `login.xero.com` (consent page), `identity.xero.com` (token: code / rotating refresh,
  revocation), `api.xero.com` (`/connections`, `/api.xro/2.0/Accounts`, `Reports/ProfitAndLoss`,
  `Reports/BalanceSheet`); faults map to Xero's answers.

**Worked examples:** E16, X8, X10, H11, E20, X12.

### ⑤ Account mapping

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationAccountMapping`, mappings controller, Mapping tab | accounts from ⑥; admin input | mappings |

| Xero account type | Suggested KPI (if the company has it) |
|---|---|
| REVENUE, SALES, OTHERINCOME | Revenue |
| DIRECTCOSTS | COGS |
| EXPENSE, OVERHEADS, DEPRECIATN | Operating expenses |
| BANK | Cash |

- Add standard KPIs: creates `InvestorKpiMapping` rows (Revenue, COGS, Gross profit, Operating expenses,
  Net profit, Cash) for the company where missing, through the existing model and policy.

**Worked examples:** H5, H6, E5–E7, X6, X7.

### ⑥ Daily fetch

| Owns | Reads / receives | Produces |
|---|---|---|
| `XeroProvider#sync_pass` | connection, mappings | totals per month; counts |

- Totals: P&L rows by `account` attribute per month column; Balance sheet rows for BANK accounts
  (closing balance per month); amounts × the mapping's sign (+1).

**Worked examples:** H7, H8, E8, E12, E13, E16, E17.

### ⑦ KPI writer

```mermaid
flowchart TD
    T["month, KPI, Xero total"] --> K{"KPI exists for<br/>month + mapping?"}
    K -->|"no"| C["create unapproved,<br/>source xero"]
    K -->|"yes"| S{"same value?"}
    S -->|"yes"| SK["skipped"]
    S -->|"no"| A{"approved, or<br/>not from Xero?"}
    A -->|"no"| U["update value"]
    A -->|"yes"| R["KpiChange<br/>review item"]
```

**Worked examples:** H7, E9–E11, E19.

### ⑧ Review and screens

- `KpiChange` row: figure, month, CapHive value (approved/uploaded), Xero value; Apply / Dismiss.
- Mapping and Review tabs on the connection; portfolio company KPI header gains Connect Xero.

**Worked examples:** H9, H10, E18, X11.

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace connections {
        class IntegrationConnectLink { <<model>> +issue!() +consume!() +valid?() }
        class IntegrationOrganisationChoice { <<service>> +hold!() +fetch() +choose!() }
        class IntegrationOAuthSession { <<service>> +renew!(failed_token) }
        class IntegrationAccountMapping { <<model>> +upsert_seen!() +suggest() +confirm!() }
        class IntegrationReviewKinds { <<registry>> +accept(item, user, params) }
        class KpiChangeApply { <<service>> +call(item, user) }
    }
    namespace xero {
        class XeroProvider { <<connector>> +exchange_code() +organisations() +sync_pass() }
        class XeroClient { <<client>> +accounts() +profit_and_loss() +balance_sheet() }
        class XeroReportParser { <<service>> +totals(report) }
        class XeroKpiWriter { <<service>> +write!(connection, totals) }
        class XeroMockApi { <<mock>> +call(env) }
    }
    XeroProvider --> XeroClient
    XeroClient --> IntegrationOAuthSession
    XeroProvider --> XeroReportParser
    XeroProvider --> XeroKpiWriter
    XeroKpiWriter --> IntegrationReviewKinds
```

### Data model and schema changes

```mermaid
erDiagram
    integration_connections ||--o{ integration_account_mappings : "maps"
    investors ||--o{ integration_connect_links : "invites"
    integration_account_mappings }o--o| investor_kpi_mappings : "targets"
```

**Schema changes**

`integration_connect_links` (new): founder links (D2).

| Column / index | What | Why |
|---|---|---|
| `entity_id`, `investor_id` (company), `provider` (30) | not null | scope |
| `email` (255) | not null | who it was sent to |
| `token_digest` (64), unique | not null | lookup without storing the token |
| `expires_at`, `used_at`, `replaced_at` | | lifecycle |
| `sent_by_id` | FK users | who sent it |
| `integration_connection_id` | nullable | the connection it made |

`integration_account_mappings` (new): accounts → targets (D6).

| Column / index | What | Why |
|---|---|---|
| `entity_id`, `integration_connection_id` | not null | scope |
| `external_id` (64), unique with connection | not null | Xero AccountID |
| `code` (20), `name` (150), `account_type` (30), `account_class` (20) | | shown and used for suggestions |
| `target_type` (40), `target_id` | nullable | the KPI mapping |
| `status` (10) | `unmapped` | unmapped / mapped / ignored |
| `latest_amount` decimal(20,2), `latest_period` date | | shown on the tab |
| `[connection, status]` | index | tab filter |

Existing: `kpis.source` gets `xero`; `IntegrationReviewItem` gains kind `KpiChange`;
`IntegrationConnectionNotifier` unchanged.

### Component contracts

| From → To | Contract | Rule |
|---|---|---|
| ① → ② | state {provider, link_id, nonce} | link re-checked at callback |
| ② → ③ | Grant + tenant id | tokens only in encrypted credentials |
| ⑥ → ④ | `profit_and_loss(month, periods: 2)` | tenant header always |
| ⑥ → ⑤ | `IntegrationAccountMapping.upsert_seen!(connection, accounts)` | one statement |
| ⑤⑥ → ⑦ | `{month => {investor_kpi_mapping_id => amount}}` | no Xero data beyond totals |
| ⑦ → ⑧ | `IntegrationReviewItem.upsert_from!(…, "KpiChange", kpi_id, fields)` | — |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Connect link | admin clicks Send | the email the admin typed (founder/CFO) | email (`IntegrationMailer#connect_link`) | no | on | per Send |
| Needs reconnecting | refusal | company admins (M1) | bell + email | no | on | per transition |
| Changed after approval | — | none (Review tab count) | — | — | — | — |
| Investors | — | none: no investor is emailed by this change | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries
- KPI writes per month in one transaction; no HTTP inside.

#### Performance

**Query budget**

| Page / job | Rows | Queries | Preloads | Avoided |
|---|---|---|---|---|
| Mapping tab | ≤ 200 accounts | ≤ 8 | targets one query | per-row target |
| Pass (3 months × 10 KPIs) | 30 | ≤ 15 | KPIs for the 3 reports one query; items one query | per-KPI find |
| Founder pages | 1 | ≤ 4 | — | — |

#### Architecture and design patterns

| Pattern | Applies | Example | Where |
|---|---|---|---|
| 1 Packs | `integrations/xero`; neutral parts in `connections` | Salesforce | all |
| 2 Thin controllers | link/mapping/review controllers render; services decide | M2 | ①⑤⑧ |
| 3 Single responsibility | client / parser / writer split | Salesforce | ④⑥⑦ |
| 4 Reuse | pass job, review list, session, KpiApproveService, KPI reports | listed | all |
| 5 Configuration as data | account mappings | — | ⑤ |
| 6 State machines | link, mapping, review item | M2 | ①⑤⑧ |
| 7 Append-only | runs, items keep who/when | M2 | — |
| 8 Background | daily pass (existing sweep) | M2 | ⑥ |
| 9 Notifications | mailer for the link | M1 mailer | ① |
| 10 UI | lazy tabs, streams + `user_alert` | M2 | ⑧ |
| 11 Queries | grouped lookups | M2 | ⑦ |
| 12 AI | not needed — rule suggestions | — | — |
| 13 Rollout | per firm; per company | — | — |
| 14 YAGNI | no budgets, no FX, no AI | — | — |

#### Security

| Item | How | Where | Test |
|---|---|---|---|
| 1 Authorization | admin actions authorize; links/mappings/items via the connection scope | controllers | X2, X7, X11 |
| 2 Tenant isolation | company and KPI mappings of the connection's entity only | ①⑤⑦ | X5, X6 |
| 3 Mass assignment | send-link: email only; mapping: target id + status | controllers | X6 |
| 4 No code from data | report parsing reads fixed keys | ④ | E20 |
| 5 Injection | none built; query params encoded | ④ | — |
| 6 Jobs | pass reloads connection, re-checks flag/status | ⑥ | E17 |
| 7 Files | N/A — no uploads | — | — |
| 8 AI | N/A | — | — |
| 9 Tokens, links | link: random, digest stored, 7 days, single use; OAuth state as M1 | ①② | E1, E2, X3 |
| 10 Rate limiting | anonymous throttle on link pages; Xero daily guard | ①⑥ | E16 |
| 11 Audit | who sent the link, who applied a change | ①⑧ | H1, H9 |
| 12 Verification | Brakeman; `features/security/integrations_xero.feature` | — | X2–X7, X11 |
| 13 Stored paths | N/A | — | — |
| 14 File names | N/A | — | — |
| 15 Hosts | only xero.com hosts; links built with `safe_sub_domain` | ①④ | H1 |
| 16 Endpoint | every action refuses non-admins directly | controllers | X7 |
| 17 Impersonation | no link sending or direct connect while support is signed in | ① | X4 |
| 18 Money | N/A — KPIs, approval unchanged | — | — |
| 19 Verification flags | KPI status set by the writer, never from params | ⑦ | H7 |
| 20 Security events | `integration.connected` (M1) records "via connect link" | ② | H2 |
| 21 PII | link email in `filter_parameters`; scrubber blanks `integration_connect_links.email` | ① | — |
| 22 Emails that carry access | the link expires in 7 days, works once, grants only a Xero consent flow | ① | E1, E2 |
| 23 Front end | names escaped on founder pages | ① | E3 |
| 24 Inbound | the link page is the only unauthenticated entry; throttled; reveals names only | ① | E3 |

### Worked examples

In [business-rules.md](business-rules.md): § 1 connect (H1–H4, E1–E4, X1–X5), § 2 mapping (H5, H6,
E5–E7, X6, X7), § 3 fetch and KPIs (H7, H8, E8–E17, X8–X10), § 4 review (H9, H10, E18, X11),
§ 5 agent (E19), § 6 simulated Xero (H11, E20, X12), § 7 showcase (H12).

### Testing

- Cucumber only; the connector runs against the simulated Xero; real OAuth hosts WebMock-stubbed once.
- Every scenario carries `# <ID> —`; code comments name their IDs.

### Risks and open questions

- **25-organisation cap for uncertified Xero apps** → certification before wide rollout (post-deploy).
- **Companies reporting in another currency** → flagged on the Mapping tab; FX later.
- **Draft months** (books not closed) → figures are unapproved until a person approves.

### Post-deploy steps

| Step id | Env | What | Why | Done when |
|---|---|---|---|---|
| xero-app | production | Create the region's Xero app (redirect `/integrations/oauth/xero/callback`); add `integrations.xero.client_id/client_secret` | Real sign-in | Xero shows Connect; skip until offered |
| xero-certification | production | Start Xero app certification | 25-org cap | Certified, or skipped with reason |
| qa-checklist | staging_in | Run qa-checklist.md | Sign-off | Recorded |

### FAQ

| Question | Answer |
|---|---|
| Does QuickBooks fit? | Same shape: a provider, client, parser and mock; mapping, writer and review are reused. |
