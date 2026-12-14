# GET pages query audit — funds + core packs (2026-12-08)

Status: **for manual review — no code changed yet.** Branch `query-reduction`.

## 1. The answer first

- **Two pages are badly broken on query count:**
  - `/folders`: 5,817 queries and 11 s for one page.
  - `/financial_statement_accounts/:id`: 725 queries.
- **About a dozen more pages have a classic N+1 query** (one extra query per row) that a preload fixes. Each of these is 40–190 queries.
- **Every full page pays ~11 layout queries before its own data**: favorites menu ×3, notification and event counts, support-assistant checks. About 5 of those can go.
- **29 GETs returned 500.**
  - About 12 are real bugs: missing policy method, unknown column, double render, routes to models that can't be soft-deleted.
  - The rest crash because a required parameter is missing. They should return 400/404, not 500.

## 2. Key concepts (read once)

| Term | Meaning here |
|---|---|
| **N+1** | The page loads N rows, then runs one more query *per row* to fetch something related (its user, its fund…). 100 rows → 101 queries. |
| **Too many queries (not N+1)** | Every query is "legitimate" but the page runs lots of separate small ones — e.g. 3 favorites queries that could be 1, or a count per stats card. |
| **Query cache ("cached")** | Inside one request Rails remembers `SELECT` results; a repeat is answered from memory. It costs no DB round trip but still costs Ruby time and builds a fresh object each time. Rails' `Completed … (N queries, M cached)` counts both. |
| **DB queries** | `queries − cached` = real round trips to MySQL. This is the number that hurts in production (network latency × count). |
| **Lazy turbo-frame** | A `<turbo-frame loading="lazy" src=…>` section is fetched only when it scrolls into view / its tab is opened — a separate request with its own queries. |
| **Preload / `includes`** | Load the related rows for *all* N rows in 1 query up front, so per-row access hits memory. |
| **Layout baseline** | Queries the page layout (sidebar, favorites, notifications bell, support assistant) runs on *every* full page, independent of the page's content. |

## 3. How it was measured

```mermaid
flowchart LR
  A[bin/rails routes] -->|GET routes of controllers in app/packs/funds + core| B[688 routes]
  B -->|fill :id with a real record of entity 157 / fund 11| C[crawler<br/>logged in as fm1@demofund.com]
  C -->|curl, one at a time, marker _qa=N| D[server :3001]
  D --> E[log/development.log]
  C -->|follow each page's turbo-frame src once| D
  E -->|slice per request: SQL lines + ↳ source line + Completed line| F[results.jsonl]
  F --> G[rank by queries / DB time<br/>group repeats by source line]
```

| Item | Value |
|---|---|
| Server | `localhost:3001`, development, small dev DB (MySQL `:3306`, *not* the prod dump) |
| User / entity / fund | `fm1@demofund.com` (employee) / entity 157 "Demo Fund" / fund 11 (most remittances) |
| Requests made | 1,155 (pages + their lazy frames); 942 × 200, 107 × 302, 41 × 400, 29 × 500, 28 × 404, 6 × 406, 2 × 422 |
| Skipped on purpose | GETs that act: `generate*`, `approve`, `allocate`, `merge`, `mark_done`, exports/downloads, cross-site / no-password login, OAuth, health checks; and **kanban** (per instruction) |
| Caveat | Row counts are dev-sized. An N+1 grows with rows, so production numbers on the same pages will be **higher**, not lower. |

## 4. N+1 hot spots (ranked)

Columns: **Total** = all queries Rails reported; **DB** = real round trips; **Time** = request time in dev.

| # | Page | Total / DB / Time | Repeated query (count) | Where | Why it repeats | Proposed fix | Expected after |
|---|---|---|---|---|---|---|---|
| 1 | `/folders` | **5,817 / 1,371 / 11.1 s** | `Folder Load WHERE id=?` ×2,901 + ×2,901 | `core/folders/views/folders/_folder.html.erb:12` (`folder.parent&.full_path`) and `core/folders/policies/folder_policy.rb:26` (`create?` → `record.parent`, called via `update?` for the Edit button) | Folder has **both** `has_ancestry` and `belongs_to :parent`. Ancestry's `parent` wins and queries every call, so the controller's `.includes(:parent)` is loaded and never read. Also all 2,903 folders render unpaginated. | Read the preloaded association (`folder.association(:parent).reader`) in the view, or derive the parent path from `full_path`; give the policy the preloaded parent; paginate the index. | ~10 queries, < 1 s |
| 2 | `/financial_statement_accounts/42` | **725 / 373 / 1.4 s** | `InvestmentInstrument` ×120, `Valuation` ×112, `InvestmentInstrument` (via `Valuation#currency`) ×86, `PortfolioInvestment` ×52, `SUM(quantity)` ×52, `SUM(from_quantity)` ×34, `Fund` ×28, `Entity` (`SourcePolicy.for`) ×28 | `funds/portfolios/models/concerns/portfolio_computations.rb:214` → `core/valuations/services/price_resolver.rb:52`; `funds/portfolios/models/aggregate_portfolio_investment.rb:118, 261–265`; `funds/financial_statements/services/ledger/fund_ledger_legs.rb:327`, `fund_ledger_leg_deriver.rb:62` | The ledger drill-down values each holding one at a time: price lookup, instrument, currency, buy/sell/conversion sums — per aggregate, per date. | Preload `investment_instrument` + `portfolio_company` on the holdings; memoize `SourcePolicy.for(fund)` per request; batch price lookups (one `valuations` query for all instruments, pick latest per instrument in Ruby); compute buy/sell/conversion quantities with one grouped `SUM … GROUP BY aggregate_portfolio_investment_id`. FS is not live in prod, so this can wait. | ~40 queries |
| 3 | `/side_letter_obligations/new` | 191 / 108 | `InvestmentInstrument` ×169 | `funds/side_letters/views/side_letter_obligations/_form.html.erb:60` → `PortfolioInvestment#to_s` (`portfolio_investment.rb:214`) | The "source" dropdown lists every portfolio investment; each label calls `investment_instrument`, which the query's `includes(:portfolio_company, :fund)` doesn't cover. | Add `:investment_instrument` to that `includes`. | ~25 |
| 4 | `/approval_responses` | 91 / 89 / 0.9 s | `CapitalCommitment` ×72 | `core/base/policies/application_policy.rb:126` (`get_model_with_access_rights` → `record.owner`) | The per-row policy check (action buttons) loads each response's polymorphic owner. | Add `:owner` to the controller's `includes` (`misc/approvals/controllers/approval_responses_controller.rb:8`). | ~20 |
| 5 | `/viewed_bies` | 307 / 23 | `User` ×294 | `core/documents/views/viewed_bies/_viewed_by.html.erb:5` | `viewed_by.user` per row; the index (`viewed_bies_controller.rb:7`) has no `includes` and no pagination. | `.includes(:user)` + paginate. | ~15 |
| 6 | `/workflow_instances` | 169 / 31 | `Fund` ×146 | `funds/evergreen/models/dealing_date.rb:130` (`DealingDate#to_s` → `fund.name`) | Each instance's workflowable label loads its dealing date's fund. | Preload `workflowable` and, for dealing dates, their `fund` (polymorphic preload with `Preloader` for the DealingDate subset). | ~20 |
| 7 | `/doc_checks` | 111 / 18 | `FormType` pluck ×35, `FormCustomField` pluck ×33, `Entity` ×24 | `core/investor_kycs/services/doc_checks/kyc.rb:167` and `:80`; `core/documents/models/doc_check.rb:61` | Each check row looks up the same KYC form types / fields for the same entity. | Memoize `kyc_form_type_ids(entity)` and `fields_for` per request (per entity id). | ~15 |
| 8 | `/funds/:id/show_email_list` (and `/documents/:id/show_email_list`) | 77 / 60 | `Investor` ×11 + ×7, `Role` ×5, `AccessRight` ×5, `COUNT` ×4 | `core/investor_accesses/models/investor_access.rb:33` (`investor_name`); `funds/funds/helpers/funds_helper.rb:233–234` (`ia.investor.advisor_notifiable?`), `:269` (a count per stats card); `application_policy.rb:228/239` | Investor accesses are loaded without their investor and user; the advisor check queries roles and access rights per access. | `includes(:investor, :user)` on the access list; preload the user roles once; compute the stats cards from the loaded list instead of separate COUNTs. | ~25 |
| 9 | `/workflow_templates` | 65 / 40 | `WorkflowAutoAssignmentRule` ×28, `Entity` ×8, `JourneySetup#plan` 4+4+3 | `core/workflow_templates/services/workflow_rule_chain.rb:52`; `journey_setup.rb:155–170` | `@rules ||=` memoizes per chain object, but a new chain is built for each template row. | Load rules once per (entity, workflowable_type) for the page and pass them in. | ~20 |
| 10 | `/expression_of_interests` | 48 / 30 | `InvestmentOpportunity` ×15, `COUNT` ×10 | `funds/investment_opportunities/models/expression_of_interest.rb:77` (`monetize … with_currency: eoi.investment_opportunity.currency`); `views/expression_of_interests/_stats.html.erb:20` (one `COUNT` per card) | Money columns need the opportunity's currency per row; stats run one count per status. | `includes(:investment_opportunity)`; one `group(:status).count` for the cards. | ~15 |
| 11 | `/portfolio_cashflows` | 51 / 16 | `AggregatePortfolioInvestment` ×24, `Fund` ×12 | `core/base/services/safe_attribute_path.rb:100` (grid column paths); `funds/portfolios/models/portfolio_cashflow.rb:17` (`monetize … i.fund.currency`) | Grid columns walk associations per row; money needs the fund's currency. | `includes(:fund, :aggregate_portfolio_investment)` in the index scope. | ~10 |
| 12 | `/deal_investors` | 61 / 19 | `Entity` ×40 (all cached) | `safe_attribute_path.rb:100` | A grid column reads `entity.<attr>` per row. Cached, so cheap on the DB, but 40 objects get built. | `includes(:entity)` (or skip: low DB cost). | ~20 total |
| 13 | `/notes` (and the notes frame on every show page) | 24 / 23 | One query per row for `user`, polymorphic `owner`, `rich_text_details` | `core/notes/views/notes/_index.html.erb:101` | No preload on the notes list. | `includes(:user, :owner).with_rich_text_details`. | ~14 |

### Worked example — `/folders` (item 1)

1. **Feature.** Settings › Folders lists every folder: name, parent path, full path, and an Edit button.
2. **Case.** Entity 157 has 2,903 folders.
3. **Before.** For each row:
   - `folder.parent&.full_path` runs `SELECT folders WHERE id = <parent_id>`.
   - `policy(folder).update?` → `create?` → `record.parent` runs the same query again.
   - Total: 2 × 2,901 queries + layout = 5,817 queries and 11 s. 1,371 of them actually hit MySQL; the rest come from the query cache.
4. **Why the existing `includes(:parent)` doesn't help.**
   - `belongs_to :parent` (folder.rb:24) preloads into the association cache.
   - `has_ancestry` (folder.rb:12) also defines `parent`, and its version wins.
   - Ancestry's `parent` never looks at the association cache; it queries every time.
5. **Fix.**
   - View: read the preloaded association, e.g. `folder.association(:parent).reader`. A safe alternative is to take `full_path` minus its last segment, with no lookup at all.
   - Policy: use the same preloaded parent (or `parent_id`) for the `parent_in_users_firms?` check.
   - Paginate the index.
6. **Same case after.** 1 query for the folders + 1 for the preloaded parents + ~11 layout queries ≈ 13 queries.
7. **Still works.**
   - Parent path text is unchanged.
   - The Edit button shows for the same rows, because the policy's checks are unchanged and only *where* the parent comes from changes.
   - Folders without a parent still show blank.

## 5. "Too many queries" that are not N+1

### 5a. Layout baseline — every full page

Measured on `/notes` (24 queries; 11 are the layout's own). Frame requests use `layouts/turbo_frame.html.erb` and pay only 2 (entity + user), so this applies to full page loads only.

| # | Query | Source | Needed? | Proposal |
|---|---|---|---|---|
| L1 | `Entity WHERE domain = 'localhost'` | `with_authentication.rb:241` `set_current_entity` | Only for custom domains (prod runs it per custom-domain request, incl. frames) | Cache domain → entity id in `Rails.cache` (5 min). |
| L2 | `User` | Devise `authenticate_user!` | Yes | — |
| L3 | `Role` (all roles of user) | first `has_role?` | Yes, once | — |
| L4 | `Entity id = 157` | `application_helper.rb:320` `cache_key` → `current_user.entity` | Yes, once | — |
| L5–L6 | `Favorite` ×2 (entity pins, my favorites) | `layouts/modernize/_favs.html.erb:21–22` | Same base scope twice | One query (`limit 20`) split in Ruby, or keep 2. Small win. |
| L7 | `Favorite` (heart state) | `favorites_helper.rb:49` | Same table a third time | Derive from the L5–L6 rows when the page's digest is among them; else keep. |
| L8 | `Noticed::Notification COUNT` | `_notifications.html.erb:3` | For the bell badge | Move the bell into a lazy frame, or cache the count per user, touched on new notification. |
| L9 | `Event COUNT` (upcoming) | `_notifications.html.erb:40` | Same | Same as L8. |
| L10 | `SupportAgent` (customer support) | `support_assistant_window_helper.rb:22` | Yes | Cache per entity. |
| L11 | `EntitySetting` + 2nd `Role` query with conditions | `ai/mcp_server/services/mcp_governance.rb:37–41` (`user.has_role?` issues SQL) | Duplicate of L3 | Use rolify's `has_cached_role?` (reads the loaded roles) and `current_user.entity.entity_setting` once. |

**Expected:** ~11 → ~6 per full page.

### 5b. Pages that are "many small queries"

| Page | Total (page + frames) / DB | What drives it | Proposal |
|---|---|---|---|
| `/funds/:id` (fund show) | page 26; with all 16 lazy frames 265 / 217 | 16 tabs, each a lazy frame with 10–20 queries of its own. Only visible tabs load, so a real visit pays page + 1–3 frames. | Fine as designed. Fix the notes and tasks frames' N+1 (item 13). |
| `/funds/:id/dashboard` | 57 / 48 (+5 frames: 117 / 104) | Charts built from separate queries: `FundRatio` ×6 (`fund_dashboard_helper.rb:27`), `CapitalCall` pluck ×6 (`:163`, one per series), `AccountEntry SUM` ×3 (`account_entry_charts_helper.rb:34`). | Load fund ratios once and group in Ruby; one `capital_calls` pluck for all series. Large-table rule: keep `account_entries` as grouped `SUM`s, never load rows. |
| `/compliance` | 53 / 41 (+6 frames: 168 / 142) | `ComplianceEntitySetup.for` ×5, `FundCompliancePack` loaded 4 + 4 + 3 times by different services, `ComplianceAccess.eligible_approvers` ×4 | Build one per-request context (setup, active packs, fund ids) and pass it to `ComplianceGettingStarted`, `ComplianceInputs`, `ComplianceFundsGrid`. |
| `/investor_kycs/:id` (+ individual / non-individual) | 53 / 47 | Journey evaluation on view: `WorkflowEvaluator` opens a transaction with `SELECT … FOR UPDATE` on the workflow instance (also `/dealing_dates/:id/journey`); doc-check assessment ×2; `entity_settings` ×2 | Evaluate the journey read-only on GET (lock only when it actually writes); memoize `DocChecks::Assessment` per record. |
| `/capital_commitments/:id` | 42 / 33 (+10 frames: 160 / 142) | `CommitmentDocuments#templates` runs twice (`commitment_documents.rb:57,60`), `FolderPolicy#create?` parent lookup ×3 (same ancestry issue as item 1), `EvergreenFund#evergreen?` loads entity ×2 | Memoize `templates`; folder-parent fix from item 1 applies here too. |
| `/investors/:id` | 29 (+13 frames: 150 / 136) | Many tabs, as on fund show | Covered by the per-frame fixes. |
| Repeated `Entity id = 157` reloads everywhere | 1–40 per page, mostly cached | Each record's own `belongs_to :entity` (policies, `SourcePolicy.for`, `DocCheck#field`, `WorkflowRuleChain.for_rule`, `evergreen?`) loads its own copy | Low priority (no DB cost). Where a policy only needs flags, use `current_user.entity` when `record.entity_id == current_user.entity_id`. |

## 6. Errors found

### 6a. Real bugs (crash even with correct parameters)

| Route | Error | Where | Likely fix |
|---|---|---|---|
| `GET /quick_link_steps` | `Mysql2::Error: Unknown column 'quick_link_steps.entity_id'` | `core/base/views/quick_link_steps/index.html.erb:29` (policy scope) | Scope through `quick_link` (join) instead of a column the table lacks. |
| `GET /ci_track_records` | `Pundit::PolicyScopingNotPerformedError` | controller `index`: `CiTrackRecord.all` | Use `policy_scope(CiTrackRecord)`. Today it fails closed (500), but `.all` is a cross-tenant read if the after-action check is ever removed. |
| `GET /deals/search` | `AbstractController::DoubleRenderError` | `deals_controller.rb:50` | Return after the first render / redirect. |
| `GET /investor_accesses/search` | `undefined method 'search?' for InvestorAccessPolicy` | `investor_accesses_controller.rb:25` | Add `search?` (delegate to `index?`), or remove the route. |
| `GET /investor_kycs/show_deleted` | `undefined method 'restore_deleted_individual_kyc_path'` | `layouts/deleted_index.html.erb:95` | STI subclass needs its route name mapped to `restore_deleted_investor_kyc_path`. |
| `GET /{quick_links,reminders,favorites,aml_reports,nudges,viewed_bies}/show_deleted` | `undefined method 'only_deleted'` | `application_controller.rb:101` | These models aren't soft-deletable; drop `show_deleted` from their routes. |
| `GET /fees?fund_id=…` | `undefined local variable 'owner'` | `core/fees/views/fees/_index.html.erb:4` | Pass `owner:` as a local (or use `local_assigns[:owner]`). |
| `GET /investors/report_detail` (no `investor_id`) | `Pundit::AuthorizationNotPerformedError` | `investors_controller.rb:265–275`: `find` raises inside `begin`, the rescue skips `authorize` | Don't rescue `RecordNotFound` there (let it 404). |
| `GET /portfolio_report_templates`, `/workflow_auto_assignment_rules` (html) | 406 missing html template | — | Fine if only reached as turbo-stream/json; otherwise add `respond_to`. Low. |

### 6b. 500 instead of 400/404 when a required parameter is missing

These pages are always opened with a parent id from the UI, so users don't hit this. A direct link or a bot gets a 500 and an exception email instead of a 4xx.

| Route | Error |
|---|---|
| `/excused_investors/new` | `entity_id` for nil (no capital call) |
| `/stock_adjustments/new` | `investment_instruments` for nil |
| `/fund_reports/new` | `name` for nil (no fund) |
| `/portfolio_investments/new`, `/portfolio_investment_snapshots/new` | `currency` for nil (no fund) |
| `/reports/new` | `URI(request.referer)` with no referer |
| `/documents/investor`, `/documents/folder` | `order` / `root_folder` for nil |
| `/doc_shares/new` | `entity_id` for nil in policy |
| `/notifications/new` | `form_with model: nil` |
| `/entities/search`, `/entities/:id/investor_view`, `/entities/new` | `each` / `name` for nil |
| `/dashboard_widgets/metadata_help` | `find` for nil |

Proposal: `params.require(:…)` / `find` (raising `ParameterMissing` → 400, `RecordNotFound` → 404) instead of navigating from `nil`. The other 41 × 400 seen in the crawl already do this correctly.

## 7. Suggested order

```mermaid
flowchart TD
  P1["1 · /folders ancestry parent + paginate<br/>5,817 → ~13"] --> P2["2 · Real-bug 500s (6a)"]
  P2 --> P3["3 · One-line preloads: items 3, 4, 5, 6, 10, 11, 13"]
  P3 --> P4["4 · Layout baseline L5–L11"]
  P4 --> P5["5 · Memoize per request: doc_checks, workflow_templates, compliance context, show_email_list"]
  P5 --> P6["6 · Missing-param 500 → 4xx (6b)"]
  P6 --> P7["7 · Financial statement account drill-down (FS not live)"]
```

Verification per step: re-run the same crawler (`/tmp/claude-1000/s/947445799071/scratchpad/crawl.py`) on the changed pages and compare queries; `PROSOPITE=1` on the server for any remaining repeats; then the pages' Cucumber features.

## 8. Outcome (same crawl re-run after the fixes, branch `query-reduction`)

Constraint applied: **no functional changes** — no pagination, no route removal, no lazy-loading UI, no locking changes.

| Measure | Before | After |
|---|---|---|
| All crawled requests: total queries | 22,961 | 15,399 |
| All crawled requests: DB queries | 16,443 | 14,232 |
| 500 responses | 29 (+2 `/messages` not caught by the first log scan) | 3 (`/messages`, `/messages/new`, `/entities/new`) |
| Pages that were 200 and now are not | — | 0 |

| Page | Before total / DB | After total / DB |
|---|---|---|
| `/folders` | 5,817 / 1,371 | 14 / 13 |
| `/financial_statement_accounts/42` | 725 / 373 | 460 / 288 |
| `/viewed_bies` | 307 / 23 | 13 / 12 |
| `/side_letter_obligations/new` | 191 / 108 | 22 / 21 |
| `/workflow_instances` | 169 / 31 | 20 / 19 |
| `/doc_checks` | 111 / 18 | 21 / 18 |
| `/approval_responses` | 91 / 89 | 19 / 17 |
| `/workflow_templates` | 65 / 40 | 30 / 29 |
| `/deal_investors` | 61 / 19 | 21 / 19 |
| `/portfolio_cashflows` | 51 / 16 | 17 / 15 |
| `/expression_of_interests` | 48 / 30 | 22 / 20 |
| `/compliance` | 53 / 41 | 44 / 36 |
| `/funds/11/show_email_list` | 77 / 60 | 62 / 55 |

Corrections to sections 4–5 found while fixing: `CommitmentDocuments#templates` runs twice with different tags (not a duplicate); the notes list already preloads (its 10 queries are one per association/owner type, constant in row count); layout favorites / notification / event counts sit inside the topbar fragment cache in production, so they only cost queries in dev.

Left for a separate decision (behaviour changes):

| Item | Why not done |
|---|---|
| `/messages`, `/messages/new` 500 | Routes exist (`config/routes/core.rb:370`) but there is no `MessagesController`; the fix is removing the routes. |
| `/entities/new` 500 | Linked from the CXO dashboard "Setup Company →" button; the action never builds `@entity` or authorizes — needs a decision on who may create a company. |
| `/investor_accesses/search` | Now refused (`search? → false`); enabling it would ship an unfinished feature. |
| Journey `SELECT … FOR UPDATE` on KYC / dealing-date GETs | Locking change. |
| Financial statement drill-down remaining ~288 queries | Inside `AggregatePortfolioInvestment#as_of`, the valuation engine allocations also use — a refactor. |
| `/funds/:id/show_email_list` per-contact permission checks, `/documents/:id/show_email_list` `Investor#notification_users` | Security / notification-send code paths. |

### Fixed afterwards (approved 2026-12-08): admin lists not scoped to the support user's clients

| Item | Detail |
|---|---|
| Cause | `BaseScope#resolve_admin` (`core/base/policies/base_scope.rb`) exempted `QuickLinkStepPolicy::Scope`; that policy has no Scope, so the constant resolved to `ApplicationPolicy::Scope` and every model without its own scope was listed whole. |
| Affected admin screens | Access Rights, Documents, E-Signatures, Folders, Investor Accesses, Valuations — visible to `support` / `super` users across all firms. |
| Fix | Match quick-link steps by model (`quick_link_steps?`), so those six fall through to the support-mapping rule like every other admin list. |
| Check (support user 51, mapped to 5 firms) | Each of the six now returns exactly the rows of the mapped firms (e.g. Folders 7,195 of 10,026; Access Rights 18,775 of 22,011). Quick-link steps, quick links, reports still list everything. |
| Noted, not changed | The mapping join returns a row twice when a user has the same firm mapped twice (pre-existing, every admin list). |

### Fixed afterwards: `/financial_statement_mappings?embedded=1&fund_id=:id` (reported from the dev log)

| Item | Detail |
|---|---|
| Cause | The statement preview values every holding at each quarter-end (`FundLedgerLegDeriver#unrealised_at`, 3 dates × 16 holdings). Each holding's investments asked for the same price again (`PriceResolver`), loaded the holding's instrument again per investment, and each valuation reloaded that instrument for its currency. `unrealised_at` keeps its answer in `Rails.cache`, which is `null_store` in dev — so dev pays on every view, production on the first view after holdings change. |
| Fix | `FinancialStatementCalculator#call` runs inside the existing `PriceResolver.with_cache` (cleared by Valuation writes; the calculation writes none). `AggregatePortfolioInvestment#as_of` hands each investment the holding's instrument and portfolio company (ids must match). `PriceResolver.lookup_uncached` hands the found valuation the instrument it was looked up by. |
| Result | 920 → 504 queries, 6.7 s → 1.9 s. `/financial_statement_accounts/42?tab=ledger` 460 → 316. Rendered HTML of the mappings, statement and account pages unchanged (only per-request tokens and an already-random ransack key order differ). |
| Left | 4 grouped quantity SUMs + 1 investment load per holding per date inside `as_of` — batching across holdings is an `as_of` refactor. |

## 9. Test run (2026-12-08)

| Run | Result |
|---|---|
| 372 related features (pcuc -n 4) | 4,400 scenarios: 4,390 passed, 10 failed |
| 9 of the 10 re-run serially (`financial_statement_unlock_guard`, `cfo_review`, `formula_sandbox:113`) | 9 passed — parallel-only timing ("Wait for the statements to finish generating") |
| `security_surface_drift_guard` SG-7 | Fails on `main` too: `deals_report_mailer/send_report.html.erb` changed in `a5d554c52f` without updating `raw_output_of_dynamic_values.yml` — not from this branch |
| 134 valuation / allocation / portfolio / financial-statement / fund-ledger features after the mappings fix (pcuc -n 4) | 1,687 scenarios, all passed |
