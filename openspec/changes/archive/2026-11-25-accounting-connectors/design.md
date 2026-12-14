# Accounting Connectors: QuickBooks Online, Zoho Books and Tally — Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

## 1. The idea

Xero proved "a portfolio company's books into KPIs". The parts of it that were Xero-shaped and lived in shared code —
the account-type suggestions, the KPI sheet's "From Xero" note and name, "That Xero organisation…" messages, the
founder callback that only knew `code` — move onto the connector. Three connectors then reuse everything else: connect
links, the organisation step, the Mapping tab, the pass job, the KPI import, the simulator machinery.

```mermaid
flowchart LR
    P["① Books hooks on IntegrationProvider<br/><i>callback params, words, suggestions,<br/>uploads_exports?, scheduled_passes?</i>"] --> B["IntegrationBooks.finish_pass!<br/>upsert_seen! → IntegrationKpiSheet"]
    P --> Q["② QuickbooksProvider / Client / ReportParser"]
    P --> Z["③ ZohoBooksProvider / Client / ReportParser"]
    P --> T["④ TallyProvider / TallyExportParser / TallyClient"]
    Q --> B
    Z --> B
    T --> B
    Q -.->|simulated| QM["⑤ QuickbooksMockApi"]
    Z -.->|simulated| ZM["⑤ ZohoBooksMockApi"]
    T -.->|sample export| TM["⑤ TallyMockApi (XML server)"]
    QM --> SC["⑥ Showcase scenarios"]
    ZM --> SC
    TM --> SC
```

Xero keeps its own pass (`XeroProvider#sync_pass`) and parser; only its KPI sheet moved (unchanged behaviour).

## 2. Cards

### ① Shared books layer

| Hook on `IntegrationProvider` | Default (= Xero) | QuickBooks | Zoho Books | Tally |
|---|---|---|---|---|
| `callback_params(params)` — what the vendor adds to the sign-in callback, checked | `{}` | `realmId` (digits only, ≤ 20) → `realm_id` | `accounts-server` (Zoho host list) → `accounts_server` | — |
| `simulated_callback_params(entity_id:, choice:)` — what the simulated consent page adds | `{}` | the simulated realm | `location=in`, `accounts-server=https://accounts.zoho.in` | — |
| `exchange_code_for(…, extra:, redirect_uri:)` — `extra` = signed state extra + callback params; `redirect_uri` for connect links | `exchange_code` | reads `realm_id` | reads `accounts_server` | refuses (no sign-in) |
| `vendor_name` / `organisation_word` / `organisation_phrase` | label / "organisation" (Xero: "Xero") | QuickBooks / company | Zoho Books / organisation | Tally / company |
| `account_suggestions` | `IntegrationAccountMapping::SUGGESTIONS` (Xero types) | AccountType | account_type | primary group |
| `mapping_note` / `mapping_empty_note` | "Each day CapHive reads the last three closed months…" | default | default | per upload / "after the first upload" |
| `uploads_exports?` | false | false | false | true |
| `scheduled_passes?` (the sweep starts passes) | true | true | true | false |
| `simulated_form_grant(owner)` | the webhook's `grant_for` | — | — | the simulated company |

Also shared:

- **`IntegrationKpiSheet`** (was `XeroKpiSheet`): the note is "From <label>", the import "<label> · <company> · <months>",
  the no-user skip "Reconnect <label>…". For Xero every string is identical.
- **`IntegrationBooks`**: `closed_months` (never the current one), `finish_pass!` (accounts to the Mapping tab with the
  latest month's amounts, totals per mapped KPI, one KPI sheet, the Activity entry links to the import), and the
  simulators' shared month curve.
- Every connector hands accounts to `IntegrationAccountMapping.upsert_seen!` in Xero's shape
  (`AccountID, Code, Name, Type, Class`), so the Mapping tab, Suggest and Confirm are unchanged.
- **Portfolio company page**: one *Connect <system>* item and one modal per system with `owner_types` Investor and
  `maps_accounts?` (`integration_company_books_providers`). Xero's modal ids are unchanged (`connect-xero-modal`, …).
- Messages that said "Xero" now name the connector: organisation already connected, sign-in can't see, link sign-in
  failed.

### ② QuickBooks Online

| Job | Request |
|---|---|
| Sign-in | `https://appcenter.intuit.com/connect/oauth2` (scope `com.intuit.quickbooks.accounting`) → callback `code`, `state`, `realmId` → `POST https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer` (Basic auth) → `GET /v3/company/{realm}/companyinfo/{realm}` (A2) |
| Renew | refresh_token grant on a 401 (1-hour tokens); a rotated refresh token is stored (`IntegrationOauthSession`) |
| Revoke | `POST https://developer.api.intuit.com/v2/oauth2/tokens/revoke` |
| Accounts | `GET /v3/company/{realm}/query?query=SELECT * FROM Account WHERE Active IN (true, false) STARTPOSITION n MAXRESULTS 1000` (pages of 1,000) |
| Figures | `GET …/reports/ProfitAndLoss` and `…/reports/BalanceSheet` with `start_date`, `end_date`, `summarize_column_by=Month`, `accounting_method=Accrual`; every call `minorversion=75` |

Host: `quickbooks.api.intuit.com` or `sandbox-quickbooks.api.intuit.com` (A3), stored on the connection as `api_host`
and checked by the client. **Parser**: month columns by `MetaData.StartDate` (the Total column has none); nested
sections are walked; only `Data` rows whose first cell has an account `id` count, so a parent account's own postings and
its sub-accounts stay separate and Summary rows are never added. Bank accounts (`AccountType` Bank) come from the
balance sheet (month-end balance). **Errors**: Intuit's `Fault`: 401 renew once then Refused, 403 Refused, 429/5xx
Transient, else Rejected with `Fault.Error[0].Detail`.

Suggestions: Income, Other Income → Revenue; Cost of Goods Sold → COGS; Expense, Other Expense → Operating expenses;
Bank → Cash.

### ③ Zoho Books

| Job | Request |
|---|---|
| Sign-in | `https://accounts.zoho.in/oauth/v2/auth` (scopes `ZohoBooks.settings.READ,ZohoBooks.accountants.READ,ZohoBooks.reports.READ`, `access_type=offline`, `prompt=consent`) → callback `code`, `location`, `accounts-server` → `POST {accounts-server}/oauth/v2/token` → `api_domain` → `GET {api_domain}/books/v3/organizations` |
| Organisation | one or several: Xero's organisation step (`IntegrationOrganisationChoice`) |
| Renew | refresh_token grant on a 401 at the connection's `accounts_server`; Zoho keeps the refresh token |
| Revoke | `POST {accounts_server}/oauth/v2/token/revoke?token=…` |
| Accounts | `GET /books/v3/chartofaccounts?organization_id&page&per_page=200` (until `has_more_page` is false) |
| Figures | per closed month: `GET /books/v3/reports/profitandloss?from_date&to_date&cash_based=false` and `GET /books/v3/reports/balancesheet?to_date` (6 calls) |

Header `Authorization: Zoho-oauthtoken …`. Zoho answers token errors with **HTTP 200** and `{"error": "invalid_code"}`:
treated as Refused. Books answers carry `code` (0 = success): 401/403 Refused (after one renewal), 429/5xx Transient,
else Rejected with Zoho's `message`. **Parser**: walks `account_transactions` at any depth; nodes with an `account_id`
are accounts (group totals never added); totals may be numbers or strings with separators.

Suggestions: income, other_income → Revenue; cost_of_goods_sold → COGS; expense, other_expense → Operating expenses;
bank, cash → Cash.

### ④ Tally

```mermaid
sequenceDiagram
    participant U as Admin / founder
    participant C as CapHive (TallyConnectionsController / connect link)
    participant P as TallyExportParser
    participant J as IntegrationPassJob
    U->>C: Master.xml + DayBook.xml (≤ 3 files, ≤ 20 MB each)
    C->>P: read (stream), check company name
    P-->>C: accounts, totals by month, months
    C->>J: queued pass whose payload holds the export
    J->>J: IntegrationBooks.finish_pass! → KPI import
```

- **Connect**: `POST /integrations/tally` (`owner_id`, `company_name`) → `TallyProvider#connect!` through
  `IntegrationOrganisationChoice.connect!` (the firm-wide "already connected" check). The company is identified by a
  digest of its name (case and spaces ignored). `simulated=1` creates a simulated company.
- **Upload**: `POST /integrations/tally/:id/upload` (`update?`), or the founder's `POST /integrations/connect/:token/upload`
  (public; the link connects the company — named by the export, or typed when the export doesn't say — and is used
  up in the same transaction). The export must name the connection's company when it names one.
- **Parser** (`TallyExportParser`): UTF-16 (byte-order mark) or UTF-8; a DTD or entity declaration is refused; control
  character references (`&#4;`) dropped; `Nokogiri::XML::Reader` element by element (GROUP, LEDGER, VOUCHER). Ledger
  type = primary group via GROUP masters. Cancelled, optional and deleted vouchers skipped. Entries: `ALLLEDGERENTRIES.LIST`
  if present else `LEDGERENTRIES.LIST`, plus `ACCOUNTINGALLOCATIONS.LIST` inside inventory entries. Amounts: Tally's
  negative debit; debit-natured groups negated, so income and expenses both read positive; a foreign-currency amount
  uses the value after "=". P&L ledgers: the month's sum. Balance-sheet ledgers: opening balance + entries up to the
  month end (A12). Months with vouchers, closed, latest 12 (A13). Ledger id: its GUID, else a digest of its name.
- **Stored export**: the upload's Activity entry payload keeps the accounts, the months and only the nonzero
  ledger-month figures (a missing figure reads as 0), so a large chart stays small.
- **Pass**: the run's payload export, or (Sync now) the export of `settings.tally_export_run_id`; nothing uploaded →
  Skipped "No Tally export uploaded yet". `scheduled_passes?` false keeps the sweep away (A10).
- **Connection page**: an upload card (`integration_connections/_export_upload`); a simulated company also offers
  *Sample Master.xml* / *Sample DayBook.xml* (`GET /integrations/tally/:id/sample`).

Suggestions: Sales Accounts, Direct Incomes, Indirect Incomes → Revenue; Purchase Accounts, Direct Expenses → COGS;
Indirect Expenses → Operating expenses; Bank Accounts, Cash-in-Hand → Cash.

### ⑤ Simulators

| Connector | Mock | Hosts | Records |
|---|---|---|---|
| QuickBooks | `QuickbooksMockApi` | oauth.platform.intuit.com, developer.api.intuit.com, both API hosts | Company, Account (id format `quickbooks_id`), MonthlyAmount |
| Zoho Books | `ZohoBooksMockApi` | accounts.zoho.in/.com/.eu, www.zohoapis.in/.com/.eu | Organization, Account (`zoho_id`), MonthlyAmount |
| Tally | `TallyMockApi` — TallyPrime's XML server for `TallyClient` ("All Masters", "Day Book" export requests; LINEERROR answers) | tally.simulated.caphive.test:9000 | Company, Group, Ledger, MonthlyAmount |

All apply the console's faults in the vendor's words (refused, rate limited, unavailable, field rejected). Reports are
built from MonthlyAmount rows; a bank account's amount is its month-end balance (the Tally mock derives the opening
balance and monthly movements from it, each month one Journal voucher against "Suspense A/c"). `contracts.yml` for each
covers every public client method; Tally's answers are XML (shape `string`) and have no live run.

### ⑥ Showcase

`IntegrationShowcase::BOOKS_KEYS = %w[quickbooks zoho_books tally]`; Prepare adds a portfolio company per system
(`IntegrationShowcaseSeed::BOOKS_PORTCO_NAMES`: "Showcase Retail" on QuickBooks Online, "Showcase SaaS" on Zoho Books,
"Showcase Traders" on Tally) with the standard KPIs and a simulated connection; `complete?` needs them (firms prepared
earlier see Prepare again). Each portco's email is `showcase+books-<10 hex>@example.com`: short enough that the MySQL
user-level lock name taken on the investor's email stays within MySQL's 64-character limit (found on the real path).
`ShowcaseBooksToKpis` is the generic of Xero's scenario (close books → map → fetch → approve → correct → fetch →
approve); Tally's fetch uploads the simulated company's sample export (`upload!(…, run_now: true)`, so the pass runs
inline and each step shows its result).

### ⑦ Security

| # | Item | How |
|---|---|---|
| S1 | Tampered realmId | Digits only, before any token call |
| S2 | A realm the token can't read | CompanyInfo with the new token; a refusal stops the sign-in, nothing saved |
| S3 | Who connects / sends links | `send_connect_link?` (company admin, Integrations on); never while support is signed in (real connections) |
| S4 | Simulated never the network | Mock transport only; Tally's client refuses any other address |
| S5 | Forged Zoho accounts server | Zoho host list (https, port 443, no path or userinfo) before the token call (it receives the client secret) |
| S6 | Forged Zoho API domain | Same list before the token is used |
| S7 | XML bombs / external entities | DTD or `<!ENTITY` refused unread; `NONET`; no entity substitution |
| S8 | Who uploads | `update?` on a connection loaded through `policy_scope` (another firm: not found) |
| S9 | Link replay | A link works once (conditional update); the upload page and POST check it |
| — | Upload size | ≤ 3 files, each ≤ 20 MB, checked before reading |
| — | Founder pages | Public, the link is the credential, rack-attack's `/integrations/connect/` throttle applies |

## Post-deploy steps

See `post_deploy_steps/accounting-connectors.md`: the region's Intuit app and Zoho client with both redirect URIs and
their credentials (`integrations.quickbooks.*`, `integrations.zoho_books.*`), restart web and Sidekiq (new pack
folders), Prepare again in demo firms, the QA checklist on staging.
