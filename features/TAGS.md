# Cucumber tags

Tags in this suite do **five different jobs**. Two of them change how a scenario runs, so
never rename or remove a tag until you know which kind it is.

```mermaid
flowchart LR
  T["A tag on a feature or scenario"] --> D{"Is it read by code?"}
  D -->|"Capybara driver switch"| DRV["Driver<br/>@rack_test, @javascript"]
  D -->|"Before / After / Around hook<br/>in features/support"| HK["Hook<br/>@integration_stubs, @stub-twilio,<br/>@sync-http, @report_builder …"]
  D -->|"No: only for --tags selection"| SEL{"Where does it sit?"}
  SEL -->|"Feature line, one per file"| AR["Area<br/>@funds, @kyc …"]
  SEL -->|"Feature line, optional"| TY["Type<br/>@security, @api, @import,<br/>@notification, @slow"]
  SEL -->|"Anywhere"| LB["Label<br/>@kpi_workflow, @rag_status …"]
  DRV:::danger
  HK:::danger
  classDef danger stroke:#c00,stroke-width:2px
```

| Kind | Read by | Safe to rename / remove? |
|---|---|---|
| **Driver** | Capybara (`capybara/cucumber` picks the driver from the tag name; `features/support/env.rb`) | No — changes browser vs in-process |
| **Hook** | `Before/After/Around('@tag')` in `features/support/*.rb` and step files (stubs, global resets) | Only together with its hook |
| **Area** | `--tags` only; enforced by `bin/rails cucumber:tags:lint` | Yes, but every file needs exactly one |
| **Type** | `--tags` only | Yes |
| **Label** | `--tags` only | Yes |

To check whether a tag is a hook tag:

```sh
grep -rnE "(Before|After|Around)\(['\"][^'\"]*@your_tag" features/
```

## Area tags — exactly one per feature file, no prefix

Put it on the tag line directly above `Feature:`, so every scenario in the file inherits it.
They mirror `app/packs`, with KYC, documents, reports, auth and ops split out because their
features are spread across many folders.

| Tag | What it covers |
|---|---|
| `@funds` | Funds, calls, distributions, commitments, ledger, evergreen, financial statements, portfolio investments, compliance, market data |
| `@startups` | Deals, startup investments, KPIs |
| `@secondaries` | Secondary sales, interests, offers |
| `@ai` | Assistants, AI chat, support agents, support console, MCP |
| `@integrations` | CRM, accounting, document storage, webhooks, Slack/Teams, simulators, e-sign webhooks |
| `@kyc` | Investor KYC, CKYC, KRA, AML |
| `@documents` | Documents, folders, data rooms, doc gen, doc checks, e-sign, viewer |
| `@reports` | Report builder, portfolio/entity reports |
| `@auth` | Login, sign-up, 2FA, sessions, password reset |
| `@ops` | Admin, DR, monitoring (MySQL, YJIT, clock sync), data box, site registry, website |
| `@mobile` | Mobile app |
| `@core` | Everything else: entities, users, investors, access rights, custom fields, dashboards, notifications, workflows, tasks, NDAs, quick capture |

### Folder = area

A feature lives under the folder named after its area tag (`features/funds/…` ↔ `@funds`).
Two folders are cross-cutting and hold features of every area: `api/` (bearer-token JSON
features, run on their own) and `security/` (with its own `step_definitions/` and `support/`).
The lint checks both rules.

```mermaid
flowchart TB
  F["features/"] --> FU["funds/<br/>capital_calls · distributions · commitments · ledger<br/>portfolio · reports · evergreen · financial_statements<br/>compliance · market_data · maker_checker · lp_portfolio"]
  F --> AI["ai/<br/>chat · support_agents · support_console · assistants …"]
  F --> ST["startups/<br/>deals · vc"]
  F --> RE["reports/<br/>report_builder"]
  F --> AU["auth/<br/>login"]
  F --> OP["ops/<br/>admin"]
  F --> FLAT["core/ · kyc/ · documents/ · integrations/<br/>secondaries/ · mobile/"]
  F --> X["api/ · security/<br/>(cross-cutting: any area)"]
```

`auth/login/` is a folder on purpose: `features/step_definitions/shared/login.rb` uses the real
sign-in form (not Warden's shortcut) for every scenario under `features/auth/login/`. Put a
feature there only if the login form itself is under test; other auth features go in `auth/`.

pcuc balances workers by each file's recorded runtime (`--group-by runtime`), not by folder, so
the layout is for finding things, not for speed. Moving a file does lose its timing (the record
in `tmp/pcuc_scenario_times.tsv` is keyed by path): rewrite the path there when you move one.

### Step definitions follow the same areas

A step file lives under `features/step_definitions/<area>/`, chosen by **who calls its steps**
(measured with a Cucumber dry run, 2026-12-08), not by its name:

| Where | When |
|---|---|
| `step_definitions/<area>/` | ≥ 60 % of the scenario steps it matches are in features of that area |
| `features/security/step_definitions/` | ≥ 60 % come from `features/security/` |
| `step_definitions/api/` | ≥ 60 % come from `features/api/` |
| `step_definitions/shared/` | no single owner (`login.rb`, `investor.rb`, `access_rights_cache_steps.rb` …) |

Existing topic sub-folders stay inside their area (`ai/cs_agent/`, `ai/support_agents/`,
`funds/compliance/`, `startups/deal_update_agent_v2/`).

Cucumber loads every `.rb` under `features/` wherever it sits, so a step file can't go missing by
moving. What a move *can* change is **load order** (alphabetical by path): if two files define the
same top-level method or constant, the one loaded last wins. Today that happens only for
`resolve_actor_list` (`core/workflow_instance_steps.rb` and `core/workflow_magic_link_steps.rb`;
the magic-link one, a superset, wins) and `CRORE_CENTS` (same value in two files). Keep such pairs
in one folder, or better, define the helper once.

A feature under `features/security/` gets the area it protects plus `@security`
(e.g. `security/integrations_xero.feature` → `@integrations @security`).

**No prefix, so no hook may use an area name.** Area tags are bare (`@funds`, not
`@area_funds`), so a `Before('@kyc')` hook would silently run for every KYC scenario.
`cucumber:tags:lint` refuses any `Before/After/Around` hook keyed on an area tag. That is why
the old `@integrations` hook tag (WebMock, fake Slack/QuickBooks/Zoho credentials, fake webhook
DNS) was renamed `@integration_stubs` on 2026-12-08: as a bare area tag it would otherwise have
switched those stubs on for the e-sign, Outlook and SendGrid features that don't expect them.

**Why underscores, never hyphens:** `bin/pcuc` pre-filters files by matching tags with
`@[A-Za-z0-9_]+`; a hyphenated tag is cut short there.

## Type tags — optional, cross-cutting

| Tag | Meaning |
|---|---|
| `@security` | Authorization, isolation and hardening checks (every file in `features/security/`) |
| `@api` | JSON / bearer-token API (every file in `features/api/`) |
| `@import` | The feature uploads or imports a spreadsheet |
| `@notification` | The feature asserts on emails, WhatsApp or other notifications |
| `@slow` | The file took ≥ 5 min in total in `tmp/pcuc_scenario_times.tsv` (pcuc's per-scenario timing record) |

| `@smoke` | One happy-path feature per area, each ≤ ~80 s: the quick "is anything badly broken" pass before a push |

`@smoke` files (2026-12-08): `funds/capital_calls/capital_call_journey`, `startups/deals/deal`,
`secondaries/secondary_sale_access`, `ai/chat/kpi_chat`, `integrations/connections`,
`kyc/investor_kyc_journey_end_to_end`, `documents/folder`, `reports/report_builder/wizard`,
`auth/login/login`, `ops/admin/support_client_mapping_lifecycle`, `mobile/mobile_devices`,
`core/user`. Swap a file in or out by moving the tag; keep it to one per area.

`@slow` is a snapshot from 2026-12-08. To refresh it, total the per-file times in
`tmp/pcuc_scenario_times.tsv` and move the tag.

## Examples

```sh
pcuc --tags @smoke                               # one happy path per area, a few minutes
pcuc --tags @funds                               # every fund feature, whichever folder it lives in
pcuc --tags '@kyc and not @slow'                 # quick KYC pass
pcuc --tags '@security and @integrations'        # integration security checks
pcuc --tags '@notification and not @javascript'  # browser-free notification subset
bin/rails cucumber:tags:lint                     # one area tag per live feature; no hook on an area tag
```

Fully commented-out ("parked") feature files have no live `Feature:` line; the lint skips
them, and they carry no area tag until they are restored.
