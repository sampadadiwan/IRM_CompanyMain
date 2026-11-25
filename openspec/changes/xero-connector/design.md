# Xero Connector: Design

> **Audience:** Engineers. **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [LLD](lld.md) · [Specs](specs/)
> **Builds on:** [`integration-connections`](../integration-connections/design.md), [`integration-simulated-systems`](../integration-simulated-systems/design.md), [`salesforce-connector`](../salesforce-connector/design.md) (pass job, review list, session renewal).

> **Planning phase: no code changes.**

---

## Contents

- [1. The idea](#1-the-idea) · [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names) · [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box) · [①](#-connect-link) [②](#-sign-in-and-organisation) [③](#-session-renewal) [④](#-xero-client-and-simulated-xero) [⑤](#-account-mapping) [⑥](#-daily-fetch) [⑦](#-kpi-sheet--kpi-import) [⑧](#-screens)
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
    G["⑦ KPI sheet → KPI import<br/><i>the existing import makes<br/>monthly reports, KPIs unapproved</i>"]
    H["⑧ Screens<br/><i>mapping tab,<br/>founder pages</i>"]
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
    MAP --> SHEET["KPI sheet"]
    MONTH --> SHEET
    SHEET -->|"existing KPI import"| KPI["KPI (unapproved)"]
    KPI -->|"approved, then<br/>Xero changes"| NEXT["New value waits, unapproved;<br/>approving replaces (KpiApprover)"]
```

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Connect link | A signed, 7-day, single-use address for one company | sent to kiran@rheatech.in | `integration_connect_links` (new) |
| Organisation | One set of books in Xero (Xero calls it a tenant) | Rhea Tech Pvt Ltd, tenant `a3b…` | connection `external_account_id` |
| Account mapping | One Xero account → one KPI, or ignored | 477 Wages → Operating expenses | `integration_account_mappings` (new) |
| Closed month | A month that has ended | on Nov 20: Aug, Sep, Oct | — |
| KPI sheet | Xero's month totals as rows of the KPI import template (Name, Period, Value, As Of, Notes) | Revenue · Month · 1240000 · 2026-10-31 | an `ImportUpload` (existing), type `Kpi`, owner the company |
| KPI from Xero | A KPI created by a Xero sheet's import, unapproved | Revenue Oct 2026 12,40,000 | `kpis.import_upload_id` (existing) |
| Correction to approve | Xero's new value for an approved KPI, staged as an unapproved KPI beside it | Revenue Oct: 12,40,000 approved, 12,90,000 to approve | `kpis` (existing import behaviour) |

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

#### Correction to approve

- **What:** Xero's new value for a KPI that is already approved.
- **Rules:** the existing KPI import keeps the approved KPI and stages the new value as an unapproved KPI
  for the same report and mapping; approving it replaces the approved value (`KpiApprover`); leaving it
  changes nothing. A later Xero change updates the staged value, never the approved one.
- **Does NOT:** need a Xero-specific review screen; it is the same path as a corrected spreadsheet upload.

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
| 6 | 09:41 | Meera: Sync now | ⑥ 3 API calls; ⑦ a 12-row KPI sheet → KPI import → Aug, Sep, Oct reports | 12 KPIs unapproved (4 × 3) |
| 7 | 10:00 | Raj approves Oct | `KpiApproveService` | Oct approved |
| 8 | Nov 21 06:00 | Accountant changed Oct Sales; daily fetch | ⑥ ⑦ a 1-row sheet (Oct Revenue; the rest unchanged, not sent) → import | Oct Revenue: 12,40,000 approved, 12,90,000 unapproved beside it |
| 9 | 09:00 | Raj approves Oct Revenue | `KpiApprover` copies 12,90,000 onto the approved KPI, removes the staged one | Oct Revenue 12,90,000 approved |
| 10 | Dec 1 | Access token expired at the fetch | ③ renew once, store rotated renewal | Same as row 8 (no impact) |
| 11 | Dec 5 | Kiran removes CapHive in Xero | ④ 403 → Refused | **Needs reconnecting**; one alert |

```
 Rhea Tech › KPI report Oct 2026 (Month, Actual)
 KPI       Value        Status
 Revenue   12,40,000    Approved
 Revenue   12,90,000    Unapproved   [Approve]       ← from the import "Xero · Rhea Tech · Oct 2026"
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
| One way in for KPIs | Xero's figures are a KPI sheet through the existing import; approval is the gate | [⑦](#-kpi-sheet--kpi-import) |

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
    C["③ IntegrationOauthSession<br/><i>renew under lock</i>"]:::mod
    D["④ XeroClient<br/>/ XeroMockApi<br/><i>reports, accounts</i>"]:::new
    E["⑤ IntegrationAccountMapping<br/>+ IntegrationMappingsController<br/><i>suggest, confirm</i>"]:::new
    F["⑥ XeroProvider#sync_pass<br/>(IntegrationPassJob)<br/><i>3 closed months</i>"]:::new
    G["⑦ XeroKpiSheet<br/>→ ImportUpload (Kpi)<br/><i>existing ImportKpi</i>"]:::new
    H["⑧ Mapping tab,<br/>founder pages"]:::mod
    A -->|"state(link_id)"| B
    B -->|"Grant + tenant"| C
    C -->|"access token"| D
    F -->|"GET Reports/…"| D
    F -->|"upsert accounts"| E
    E -->|"account → KPI"| G
    F -->|"month totals"| G
    E -->|"tab"| H
    click A "#-connect-link"
    click B "#-sign-in-and-organisation"
    click C "#-session-renewal"
    click D "#-xero-client-and-simulated-xero"
    click E "#-account-mapping"
    click F "#-daily-fetch"
    click G "#-kpi-sheet--kpi-import"
    click H "#-screens"
    classDef new fill:#e8f5e9,stroke:#2e7d32,color:#000
    classDef mod fill:#fff8e1,stroke:#f9a825,color:#000
```

### What each box does

| # | Box | Real parts | What it does | When | Decides | Details |
|---|---|---|---|---|---|---|
| ① | Connect link | `IntegrationConnectLink`, controller, mailer | issue, email, open, consume | admin sends; founder opens | valid? used? | [①](#-connect-link) |
| ② | Sign-in | `XeroProvider`, `IntegrationOrganisationChoice` | token, organisations, choose | callback | which organisation; duplicate? | [②](#-sign-in-and-organisation) |
| ③ | Session | `IntegrationOauthSession` (was `SalesforceSession`) | renew once, store rotated renewal | any 401 | renew or Refused | [③](#-session-renewal) |
| ④ | Client | `XeroClient`, `XeroMockApi` | Accounts, P&L, Balance sheet | each pass | error class | [④](#-xero-client-and-simulated-xero) |
| ⑤ | Mapping | `IntegrationAccountMapping`, `IntegrationMappingsController` | accounts seen, suggest, confirm | pass; admin | target per account | [⑤](#-account-mapping) |
| ⑥ | Fetch | `XeroProvider#sync_pass` via `IntegrationPassJob` | 3 calls, month totals | daily; Sync now | months, limit guard | [⑥](#-daily-fetch) |
| ⑦ | KPI sheet | `XeroKpiSheet` → `ImportUpload` (type `Kpi`) → existing `ImportKpi` | rows for changed figures; one import per pass | inside ⑥ | send or skip a row (unchanged) | [⑦](#-kpi-sheet--kpi-import) |
| ⑧ | Screens | Mapping tab, founder pages | — | admin, founder | — | [⑧](#-screens) |

### One run, end to end

```mermaid
sequenceDiagram
    participant Job as IntegrationPassJob
    participant XP as XeroProvider
    participant Cl as XeroClient
    participant X as Xero
    participant Map as IntegrationAccountMapping
    participant S as XeroKpiSheet
    participant IU as ImportUpload / ImportKpi
    Job->>XP: sync_pass(connection, run)
    XP->>Cl: accounts
    Cl->>X: GET Accounts (xero-tenant-id)
    XP->>Map: upsert accounts seen
    XP->>Cl: profit_and_loss(Oct, 3 months)
    XP->>Cl: balance_sheet(Oct 31, 3 months)
    XP->>S: totals {month → {mapping → amount}}
    S->>S: drop rows equal to the KPI CapHive holds
    S->>IU: create (xlsx, owner Rhea Tech, user: connected_by)
    IU->>IU: ImportUploadJob → ImportKpiService (existing rules)
    XP-->>Job: read 3, written 11 (rows sent), skipped 1; run.subject = the import
```

### Lifecycles

- **Connect link** (stored): `issued → used | expired | replaced` (expiry derived from `expires_at`).
- **Account mapping** (stored `status`): `unmapped → mapped | ignored`, editable both ways.
- **KPI:** the existing lifecycle (unapproved → approved through `KpiApprover`); nothing new.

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
| Connection page | tabs | Mapping, Activity (a fetch's entry links to its import); Sync now; Send connect link |
| Imports | list | each fetch that sent figures is an import "Xero · <company> · <months>", with its results file |
| Founder | 3 pages | link page, organisation picker, done page (no menus) |
| Email | founder | connect link |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats | Filter | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Mapping tab | pane | Matches tab (M2) | Integrations › connection | lazy pill | frame; confirm → stream + `user_alert` | Mapped / Ignored / Not mapped = grid | status filter | Suggest, Confirm, Add standard KPIs | ⓘ, empty state | yes |
| Founder link page | public | `devise` layout pages | none | — | full page | — | — | Connect Xero | short text | centered card |
| Organisation picker | public | same | none | — | full page | — | — | radio + Connect | — | centered |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | The connection's owner is the portfolio company; one organisation per company per firm | KPIs belong to the company |
| D2 | Connect links: random token, SHA-256 stored, 7 days, single use by conditional update | Userless, unreplayable |
| D3 | OAuth state carries the link (no user) for founder sign-ins | The callback has no session |
| D4 | Organisation choice: the grant waits encrypted in Redis (10 min) under a random choice id | No session to hold it; null cache in test |
| D5 | One `IntegrationOauthSession` for Salesforce and Xero; stores the renewal token when one is returned | Xero rotates renewal tokens |
| D6 | `integration_account_mappings` generic table (external account → target) | Sums and ignore don't fit record links |
| D7 | Xero's figures become a KPI sheet that goes through the existing KPI import (`ImportUpload` type `Kpi`) | One set of checks, errors and results for uploads and Xero |
| D8 | The import's rules decide: unapproved updated, approved never changed (new value staged), approval replaces | No silent changes, no second rule set |
| D9 | No new review kind; corrections are approved on the KPI report as today | Nothing new to learn |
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
- **Decision:** rename `SalesforceSession` → `IntegrationOauthSession`; `renew!` stores `access_token`
  and, if returned, the new `refresh_token`; Xero's token lifetime 30 min.
- **Where:** `IntegrationOauthSession`, `SalesforceClient`, `XeroClient`.

#### D6. Account mappings
- **Decision:** rows per (connection, external account id): code, name, account type, class, `target`
  (polymorphic, `InvestorKpiMapping`), `status`, `latest_amount`, `latest_period`; unique
  `[connection, external_id]`.
- **Not chosen:** `investor_kpi_mappings.reported_kpi_name` (one name per KPI, no ids, no ignore).
- **Where:** `IntegrationAccountMapping`.

#### D7. Through the KPI import
- **Decision:** each pass builds one sheet in the KPI import template — `Name` (the KPI mapping's
  `reported_kpi_name`), `Period` "Month", `Value` (the month's total), `As Of` (month end), `Notes`
  "From Xero" — and creates an `ImportUpload` (`import_type: "Kpi"`, owner the portfolio company, user
  the connection's `connected_by`, name "Xero · <company> · <months>"). `ImportUploadJob` runs
  `ImportKpiService` as for any upload: monthly `Actual` reports, KPIs unapproved, the sheet attached to
  each report, row errors in the results file.
- **Unchanged rows:** a row whose value equals the KPI CapHive holds for that report and mapping
  (unapproved, else approved) is not sent; no rows → no import.
- **No user:** if `connected_by` is gone, the pass is Skipped "Reconnect Xero: no one to run the import as".
- **Not chosen:** a Xero-specific KPI writer (a second set of KPI rules and messages; design review gap 3).
- **Where:** `XeroKpiSheet`, `XeroProvider#sync_pass`.

#### D8. Never silently change
- **Decision:** the existing import's rules: an approved KPI with the same value is skipped; a different
  value is staged as an unapproved KPI beside it; an unapproved KPI (from Xero or an earlier upload) is
  updated, as a second upload would.
- **Where:** `ImportKpi#save_row` (unchanged).

#### D9. No new review kind
- **Decision:** corrections are approved on the KPI report through `KpiApprover`, as for uploads; the
  M2 review list keeps only Salesforce opportunities.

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
| What if a company also uploads? | Both go through the same import: the latest sheet updates unapproved figures; approved ones never change, a new value waits unapproved. |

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
| `IntegrationOauthSession` | a failed token | new access (and renewal) token |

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

### ⑦ KPI sheet → KPI import

| Owns | Reads / receives | Produces |
|---|---|---|
| `XeroKpiSheet` | month totals per KPI mapping; existing KPIs of those reports | an xlsx in the KPI template; an `ImportUpload` |

```mermaid
flowchart TD
    T["month, KPI mapping, Xero total"] --> K{"equal to the KPI<br/>CapHive holds?"}
    K -->|"yes"| SK["skipped (not sent)"]
    K -->|"no"| R["row in the KPI sheet"]
    R --> IU["ImportUpload type Kpi<br/>→ ImportKpi (existing)"]
    IU --> N{"existing KPI?"}
    N -->|"none / unapproved"| U["create / update unapproved"]
    N -->|"approved, differs"| ST["stage unapproved beside it"]
```

**Worked examples:** H7, E9–E12, E19.

### ⑧ Screens

- Mapping tab on the connection; Activity entries of a fetch link to their import.
- Portfolio company › Misc › Connect Xero; founder pages.

**Worked examples:** H9, H10, E18, X11 (the approval half runs through the existing KPI screens).

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace connections {
        class IntegrationConnectLink { <<model>> +issue!() +consume!() +valid?() }
        class IntegrationOrganisationChoice { <<service>> +hold!() +fetch() +choose!() }
        class IntegrationOauthSession { <<service>> +renew!(failed_token) }
        class IntegrationAccountMapping { <<model>> +upsert_seen!() +suggest() +confirm!() }
    }
    namespace xero {
        class XeroProvider { <<connector>> +exchange_code() +organisations() +sync_pass() }
        class XeroClient { <<client>> +accounts() +profit_and_loss() +balance_sheet() }
        class XeroReportParser { <<service>> +totals(report) }
        class XeroKpiSheet { <<service>> +import!(connection, totals) }
        class XeroMockApi { <<mock>> +call(env) }
    }
    XeroProvider --> XeroClient
    XeroClient --> IntegrationOauthSession
    XeroProvider --> XeroReportParser
    XeroProvider --> XeroKpiSheet
    XeroKpiSheet --> ImportUpload : "type Kpi (existing ImportKpi)"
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

Existing, unchanged: `import_uploads` (one per fetch that sends figures, owner the company), `kpis`
(`import_upload_id` says which import wrote it), `IntegrationConnectionNotifier`.

### Component contracts

| From → To | Contract | Rule |
|---|---|---|
| ① → ② | state {provider, link_id, nonce} | link re-checked at callback |
| ② → ③ | Grant + tenant id | tokens only in encrypted credentials |
| ⑥ → ④ | `profit_and_loss(month, periods: 2)` | tenant header always |
| ⑥ → ⑤ | `IntegrationAccountMapping.upsert_seen!(connection, accounts)` | one statement |
| ⑤⑥ → ⑦ | `{month => {investor_kpi_mapping_id => amount}}` | no Xero data beyond totals |
| ⑦ → KPI import | `ImportUpload.create!(import_type: "Kpi", owner: company, user:, import_file: xlsx)` | the import's own rules; nothing bypasses it |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Connect link | admin clicks Send | the email the admin typed (founder/CFO) | email (`IntegrationMailer#connect_link`) | no | on | per Send |
| Needs reconnecting | refusal | company admins (M1) | bell + email | no | on | per transition |
| Import finished | the fetch's import completes | the connection's `connected_by` | bell (existing import notification) | no | on | per import (none on an unchanged day) |
| Investors | — | none: no investor is emailed by this change | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries
- KPI writes happen in the existing import job, after the pass; the pass itself only reads KPIs (one
  grouped query for the three reports) and creates the upload. No HTTP inside a transaction.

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
| 2 Thin controllers | link/mapping controllers render; services decide | M2 | ①⑤⑧ |
| 3 Single responsibility | client / parser / sheet split | Salesforce | ④⑥⑦ |
| 4 Reuse | pass job, session, the KPI import, KpiApprover, KPI reports | listed | all |
| 5 Configuration as data | account mappings | — | ⑤ |
| 6 State machines | link, mapping | M2 | ①⑤ |
| 7 Append-only | runs, items keep who/when | M2 | — |
| 8 Background | daily pass (existing sweep) | M2 | ⑥ |
| 9 Notifications | mailer for the link | M1 mailer | ① |
| 10 UI | lazy tabs, streams + `user_alert` | M2 | ⑧ |
| 11 Queries | one grouped KPI lookup per pass | M2 | ⑦ |
| 12 AI | not needed — rule suggestions | — | — |
| 13 Rollout | per firm; per company | — | — |
| 14 YAGNI | no budgets, no FX, no AI | — | — |

#### Security

| Item | How | Where | Test |
|---|---|---|---|
| 1 Authorization | admin actions authorize; links/mappings via the connection scope; corrections through the existing `KpiPolicy` | controllers | X2, X7 |
| 2 Tenant isolation | company and KPI mappings of the connection's entity only | ①⑤⑦ | X5, X6 |
| 3 Mass assignment | send-link: email only; mapping: target id + status | controllers | X6 |
| 4 No code from data | report parsing reads fixed keys | ④ | E20 |
| 5 Injection | none built; query params encoded | ④ | — |
| 6 Jobs | pass reloads connection, re-checks flag/status | ⑥ | E17 |
| 7 Files | N/A — no uploads | — | — |
| 8 AI | N/A | — | — |
| 9 Tokens, links | link: random, digest stored, 7 days, single use; OAuth state as M1 | ①② | E1, E2, X3 |
| 10 Rate limiting | anonymous throttle on link pages; Xero daily guard | ①⑥ | E16 |
| 11 Audit | who sent the link (`sent_by`); who approved a correction (`approved_by`, existing KPI approval) | ①⑧ | H1, H9 |
| 12 Verification | Brakeman; `features/security/integrations_xero.feature` | — | X2–X7, X12 |
| 13 Stored paths | N/A | — | — |
| 14 File names | N/A | — | — |
| 15 Hosts | only xero.com hosts; links built with `safe_sub_domain` | ①④ | H1 |
| 16 Endpoint | every action refuses non-admins directly | controllers | X7 |
| 17 Impersonation | no link sending or direct connect while support is signed in | ① | X4 |
| 18 Money | N/A — KPIs, approval unchanged | — | — |
| 19 Verification flags | KPI status set by the existing import, never from params | ⑦ | H7 |
| 20 Security events | `integration.connected` (M1) records `via: connect link`, against the admin who sent it | ② | H2 |
| 21 PII | link email in `filter_parameters`; scrubber blanks `integration_connect_links.email` | ① | — |
| 22 Emails that carry access | the link expires in 7 days, works once, grants only a Xero consent flow | ① | E1, E2 |
| 23 Front end | names escaped on founder pages | ① | E3 |
| 24 Inbound | the link page is the only unauthenticated entry; throttled; reveals names only | ① | E3 |

### Worked examples

In [business-rules.md](business-rules.md): § 1 connect (H1–H4, E1–E4, X1–X5), § 2 mapping (H5, H6,
E5–E7, X6, X7), § 3 fetch and KPIs (H7, H8, E8–E17, X8–X10), § 4 corrections (H9, H10, E18, X11),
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
| xero-app | production | Create the region's Xero app (redirects `/integrations/oauth/xero/callback` and `/integrations/connect/xero/callback`); add `integrations.xero.client_id/client_secret` | Real sign-in (admin and founder) | Xero shows Connect; skip until offered |
| xero-certification | production | Start Xero app certification | 25-org cap | Certified, or skipped with reason |
| showcase-prepare-again | production | Demo firms prepared before this release: Scenarios › Prepare again | Adds Showcase Portco + simulated Xero | Scenario runnable, or none |
| qa-checklist | staging_in | Run qa-checklist.md | Sign-off | Recorded |

### FAQ

| Question | Answer |
|---|---|
| Does QuickBooks fit? | Same shape: a provider, client, parser and mock; mapping and the KPI sheet → import are reused. |
| Why the KPI import and not a writer of its own? | One set of KPI checks, errors and results for uploads and Xero; corrections use the approval people already know (design review gap 3). |
