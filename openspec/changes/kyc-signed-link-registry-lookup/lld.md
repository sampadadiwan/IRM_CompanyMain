# KYC email link: finish the CKYC/KRA lookup without logging in — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links to its picture
> (①–⑦), decisions (D1–D9) and worked examples (H/E/X) instead of repeating them.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **Callback order in `KycDatasController`** — the link must resolve *before* `set_kyc_data` (which
  authorizes), and the KYC comparison must use `pluck`, not the authorized load, so a mismatch gives the
  410 page and not a Pundit redirect. See [Controllers](#controllers-params-and-responses).
- **One `skip_before_action` per controller** — the existing skip line in `InvestorKycsController` is
  replaced by one with the union list; two skip lines for the same callback are hard to reason about.
- **`compare_kyc_datas` on the link needs an existing KYC id** — a link never creates a KYC (D3).
- **`kyc_link_params` returns `{}` unless the concern resolved the request** — a stray `signed_id` in
  the URL is never echoed into links.
- **Investor guard (D8) runs after `authorize`, before `skipping`** — fund users get the 422 form; an
  investor without an investor id is already refused by Pundit.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ② Link check | `app/packs/core/investor_kycs/controllers/concerns/signed_kyc_link.rb` | New | Action lists, skip, resolve, compare, locked check, 410, `pundit_user`, `kyc_link_params` |
| ②③⑦ | `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` | Modified | `include SignedKycLink`; one skip line = existing link actions + `SignedKycLink` lookup actions; `set_investor_kyc` skips re-resolving when the concern did and reuses its 410; D7 redirect; D8 guard; flow redirects with `kyc_link_params`; `pundit_user` moves to the concern |
| ②③ | `app/packs/core/investor_kycs/controllers/kyc_datas_controller.rb` | Modified | `include SignedKycLink`; `back_to` paths keep the link |
| ⑥ | `app/packs/core/investor_kycs/helpers/kyc_link_helper.rb` | New | `kyc_link_field` (hidden `signed_id` input) |
| ⑥ | `investor_kycs/views/investor_kycs/_initial_form.html.erb` | Modified | hidden `signed_id` in the form |
| ⑥ | `investor_kycs/views/investor_kycs/_kra_retry_form.html.erb` | Modified | hidden `signed_id` |
| ⑥ | `investor_kycs/views/investor_kycs/fetch_kra_data.html.erb` | Modified | Back, KYC page, Use selected, Continue to CKYC, Continue without: `kyc_link_params` |
| ⑥ | `investor_kycs/views/kyc_datas/compare_ckyc_kra.html.erb` | Modified | `back_here`, assign, refresh, Continue without Selecting, KYC page links |
| ⑥ | `investor_kycs/views/kyc_datas/_field_review.html.erb` | Modified | form keeps `signed_id` |
| ⑥ | `investor_kycs/views/kyc_datas/enter_ckyc_otp.html.erb` | Modified | submit, resend, Back; "update mobile" link → lookup form for link visitors (D7) |
| ⑥ | `investor_kycs/views/kyc_datas/choose_ckyc_record.html.erb` | Modified | select form keeps `signed_id` |
| Tests | `features/kyc/kyc_signed_link_lookup.feature` | New | H1–H6, E1–E8, E10, X1–X8 |
| Tests | `features/step_definitions/kyc/kyc_signed_link_steps.rb` | New | link minting, opening, direct requests, query count |
| Tests | `features/kyc/kra_lookup_screens.feature` | Modified | X9, X10 |
| Tests | `features/security/allowlists/unauthenticated_actions.yml` | Modified | `KycDatasController` link actions with reasons |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/core/investor_kycs/...`) and Packwerk boundaries
- [ ] `grep -n "_path(\|_url(" ` over the 8 views shows every in-flow URL with `kyc_link_params` (or a form with `kyc_link_field`)

---

## Schema Detail

N/A — no tables or columns change.

---

## Method Contracts

**`SignedKycLink`** (controller concern, `extend ActiveSupport::Concern`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `LINK_ACTIONS` (constant) | — | `{ "investor_kycs" => %i[compare_kyc_datas download_kra_data fetch_ckyc_data assign_kyc_data], "kyc_datas" => %i[compare_ckyc_kra send_ckyc_otp download_ckyc_with_otp choose_ckyc_record select_ckyc_record refresh] }` — the lookup steps only; the existing link actions (`show`, `edit`, `update`, `doc_first_upload`, `processing`, `extract_docs_data`) keep their current code | — | — | — |
| `included` block | — | — | — | `prepend_before_action :resolve_signed_kyc_link, only: <this controller's lookup actions>, if: -> { params[:signed_id].present? }`; `helper_method :kyc_link_params`. The sign-in skip is NOT in the concern: each controller keeps ONE `skip_before_action :authenticate_user!` line (InvestorKycs: existing link actions + its lookup actions; KycDatas: its lookup actions) and the matching `before_action :authenticate_api_caller, if: :api_request?` (H31) | — |
| `resolve_signed_kyc_link` (private) | — | — | — | Sets `@signed_id_user`, `@investor_kyc`, `@signed_kyc_link = true`; or renders 410 / redirects (locked) | Yes (read only) |
| `step_investor_kyc_id` (private) | — | `Integer` or `nil` | — | `KycData` id → `pluck(:investor_kyc_id)` (1 query) | Yes |
| `render_invalid_signed_link` (private) | `reason:` Symbol | — | — | 410 inline page (moved from `set_investor_kyc`), info log | Yes |
| `pundit_user` | — | `@signed_id_user \|\| current_user` | — | — | Yes |
| `kyc_link_params` | — | `{ signed_id: params[:signed_id] }` when `@signed_kyc_link`, else `{}` | — | — | Yes |
| `authenticate_api_caller` (moved from `InvestorKycsController`) | — | — | — | `authenticate_user!` | Yes |

**`resolve_signed_kyc_link` steps**

```mermaid
flowchart TD
    A["find_by_signed_id_for_user(signed_id)"] --> B{"@signed_id_user<br/>and @investor_kyc?"}
    B -- "no" --> X["render_invalid_signed_link<br/>(:invalid)"]
    B -- "yes" --> C{"step_investor_kyc_id<br/>== @investor_kyc.id?"}
    C -- "no" --> Y["render_invalid_signed_link<br/>(:other_kyc)"]
    C -- "yes" --> D{"signed_id_investor?<br/>(KYC open)"}
    D -- "no" --> Z["redirect investor_kyc_url<br/>already submitted"]
    D -- "yes" --> E["@signed_kyc_link = true"]
```

- `step_investor_kyc_id` per action:

| Action | Value |
|---|---|
| `investor_kycs#download_kra_data`, `fetch_ckyc_data`, `assign_kyc_data` | `params[:id] == "shared" ? link KYC id : params[:id].to_i` |
| `investor_kycs#compare_kyc_datas` | `params.dig(scope, :id)` for scope in `individual_kyc`, `non_individual_kyc`, `investor_kyc` (first present); blank → `nil` (refused) |
| `kyc_datas#compare_ckyc_kra` | `params[:investor_kyc_id]` |
| `kyc_datas` member actions | `KycData.where(id: params[:id]).pick(:investor_kyc_id)` |

- The KRA step's Back goes to `edit?lookup=1&signed_id=…`, which the existing `edit` link handling already serves.

**`KycLinkHelper`** (view helper)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `kyc_link_field` | — | `hidden_field_tag(:signed_id, …)` or `""` | — | — | Yes |

**Reviewer checks**
- [ ] `resolve_signed_kyc_link` runs before `set_investor_kyc` / `set_kyc_data` (prepend) and before any `authorize`
- [ ] `set_investor_kyc` does not resolve the token a second time when `@signed_id_user` is already set
- [ ] Every refusal path stops the chain (`render` / `redirect_to` in a before_action halts)

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `InvestorKycs#compare_kyc_datas` (link) | unchanged `policy(@investor_kyc).permitted_attributes`; `signed_id` read outside the model params | `compare_kyc_datas?` | redirect `download_kra_data` / `fetch_ckyc_data` / `edit`, each with `kyc_link_params` | 410 (mismatch, no id), redirect (locked), 422 form (input errors) |
| `InvestorKycs#compare_kyc_datas` (new KYC, no investor — D8) | same | `compare_kyc_datas?` | — | HTML: `render :new, status: 422, locals: { form: "initial_form" }` with error on `investor_id` "must be chosen"; JSON: `422 { "investor_id": ["must be chosen"] }` |
| `InvestorKycs#download_kra_data` | — | `download_kra_data?` | page | 410 / redirect |
| `InvestorKycs#fetch_ckyc_data` | `phone` (unchanged) | `fetch_ckyc_data?` | OTP page / redirect `compare_path` with link | D7: link visitor without mobile → `edit_investor_kyc_path(@investor_kyc, lookup: 1, **kyc_link_params)` + alert |
| `InvestorKycs#assign_kyc_data` | `review[...]`, `investor_kyc[kyc_data_id]` (unchanged) | `assign_kyc_data?` | redirect `edit_investor_kyc_path(@investor_kyc, **kyc_link_params)` | locked fill → redirect edit with link + alert (unchanged message) |
| `KycDatas#compare_ckyc_kra` | `investor_kyc_id` | `compare_ckyc_kra?` | page | 410 |
| `KycDatas#send_ckyc_otp`, `download_ckyc_with_otp`, `choose_ckyc_record`, `select_ckyc_record`, `refresh` | `otp`, `request_id`, `record`, `back_to`, `force` (unchanged) | existing `KycDataPolicy` methods | redirect `back_to` (built with link) | 410 |

- `back_to` stays relative-only through `safe_back_to`; links built by the flow carry `signed_id` inside `back_to`, so `redirect_to back_to` keeps it.
- Breadcrumbs: unchanged (`set_investor_kyc` / `compare_ckyc_kra`); link visitors see them as today on the KYC form.
- No Turbo Stream responses involved: all flow forms are `turbo: false` today.

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] Permitted params can't set `entity_id`, `user_id` or other ownership fields (unchanged list)
- [ ] Actions that change one row or card answer `format.turbo_stream` — N/A, full-page forms as today
- [ ] Every page action sets breadcrumbs as today
- [ ] With `signed_id`, `compare_kyc_datas` without a KYC id returns 410 (never creates a KYC)

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Token → KYC | `InvestorKyc.find_by(id:)` | PK | 1 | — |
| Token → user | `User.active.find_by(email:)` | `index_users_on_email` | 1 | — |
| Entitlement | `InvestorAccess.approved.exists?(investor_id:, user_id:)` (+ policy fallback) | existing | 1 | — |
| KycData → KYC | `KycData.where(id:).pick(:investor_kyc_id)` | PK | 1 | — |

**Reviewer checks**
- [ ] Every query is scoped by `entity_id`, or explains why not — token-bound lookups by PK; the KYC is the token's
- [ ] No N+1 — no lists
- [ ] Design's Query budget rows: ≤ 4 extra queries per link step (E10)
- [ ] The phase's features run clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

N/A — no new writes; existing step writes and their transactions are unchanged.

---

## Background Jobs

N/A — no jobs.

---

## External Integrations

N/A — no new calls; CKYC/KRA calls are the existing `CkycKraService` ones.

---

## Error Mapping and Logging

| Exception / case | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Invalid / expired / tampered token, person not entitled, non-KYC model | `find_by_signed_id_for_user` returns nil | `render_invalid_signed_link(reason: :invalid)` | 410 "This link has expired or is invalid" | info `Rejected signed KYC link: invalid, action <c#a>` |
| Step's KYC ≠ link's KYC | concern | `render_invalid_signed_link(reason: :other_kyc)` | 410 same page | info `... other_kyc, link kyc <id>, step kyc <id>, action <c#a>` |
| Locked KYC | concern | redirect `investor_kyc_url(kyc, signed_id:)` | "This KYC has already been submitted and cannot be edited." | none |
| `Pundit::NotAuthorizedError` | `authorize` | existing `rescue_from` | existing | existing |
| New KYC, blank investor | `compare_kyc_datas` | D8 branch | "Investor must be chosen" | none |

- Log lines never include the token (Rails filters `signed_id` in params and redirect URLs; the concern logs ids only).

**Reviewer checks**
- [ ] No bare `rescue => e` added
- [ ] Log lines carry action and KYC ids, not the token or PAN

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged policy methods; `pundit_user` = link's person for link requests |
| Tenant isolation | Step's KYC compared with the token's KYC before any load that authorizes |
| Secrets | `signed_id` filtered in logs (existing `filter_parameters`); Rails `FilterRedirect#parameter_filtered_location` filters redirect logs |
| Input / output sanitisation | No new rendering of user text; hidden field escaped by `hidden_field_tag` |
| Mass assignment | Unchanged `permitted_attributes`; `signed_id` not a model attribute |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through any route, job or MCP tool (X1, X2, X7)
- [ ] Without `signed_id`, every listed action still requires sign-in (X6)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None (fixes a broken path) |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert the release; no data to clean up |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/kyc_signed_link_lookup.feature` | `features/support/digio_ckyc_v1.rb` (CKYC 1.0 fake), KRA fake (`kra_lookup_steps.rb` `fake_kra`) | existing entity/fund/investor/KYC steps | `Given Rahul has the KYC email link`; `Given the KYC email link expired`; `Given a tampered KYC email link`; `Given a KPI report link for the investor user`; `When I open the KYC email link`; `When I open the KYC email link while logged in as another investor`; `When the link is sent with the lookup of the other KYC`; `When the link is sent with the OTP of the other KYC's CKYC data`; `Then every flow link on the page keeps the KYC email link`; `Then I am on the link-expired page`; `Then the link step runs at most {int} more queries than without it` |
| `features/kyc/kra_lookup_screens.feature` | — | — | `When I open the blank new individual KYC page`; `When an API caller posts the lookup without an investor` |

- Direct requests reuse `submit_put_directly(path, fields, "post"|"put")` from `kra_lookup_steps.rb`.
- Query count: subscribe to `sql.active_record` around one `visit` (Capybara runs the app in-process).

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `SignedKycLink` | Controller concern | core/investor_kycs | `pundit_user`, `kyc_link_params` (+ callbacks) | `InvestorKycsController#set_investor_kyc`, `JsonTable` concern layout |
| `KycLinkHelper` | View helper | core/investor_kycs | `kyc_link_field` | `InvestorKycsHelper` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `InvestorKycs#compare_kyc_datas` + link | `compare_kyc_datas?` | token → KYC; `investor_kyc[id]` compared | record policy list | step KYC = link KYC | X1, X3, X4, X5, X7, X8 |
| `InvestorKycs#download_kra_data` + link | `download_kra_data?` | token | — | `params[:id]` = link KYC or `shared` | H3, X3 |
| `InvestorKycs#fetch_ckyc_data` + link | `fetch_ckyc_data?` | token | `phone` | same | H1, E7 |
| `InvestorKycs#assign_kyc_data` + link | `assign_kyc_data?` | token | `review`, `kyc_data_id` (own KYC's rows only, unchanged) | same | H2, H6 |
| `KycDatas#compare_ckyc_kra` + link | `compare_ckyc_kra?` | `investor_kyc_id` compared | — | step KYC = link KYC | E8, X6 |
| `KycDatas#send_ckyc_otp` / `download_ckyc_with_otp` / `choose_ckyc_record` / `select_ckyc_record` / `refresh` + link | existing `KycDataPolicy` | `pick(:investor_kyc_id)` compared, then `set_kyc_data` | unchanged | same | X2, E3, E6, H5 |
| `InvestorKycs#compare_kyc_datas` (D8) | `compare_kyc_datas?` | `InvestorKyc.new` | record policy list | investor required | X9, X10 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | path helpers only; `safe_back_to` for `back_to` | `kyc_datas_controller.rb` | existing |
| 16 Enforce at the endpoint | concern refusals before actions | `signed_kyc_link.rb` | X1, X2, X4 |
| 19 Verification flags | `InvestorKycPolicy#permitted_attributes` → `may_send_verification_flag?` (unchanged) | policy | existing |
| 21 PII and secrets | `filter_parameters` already has `signed_id` | `config/initializers/filter_parameter_logging.rb` | — |
| 22 Emails that carry access | same 30-day token, KYC-only steps | `investor_kyc_mailer.rb` | X3, X4 |
| 12 Verification | `unauthenticated_actions.yml` entries for `KycDatasController#compare_ckyc_kra`, `#send_ckyc_otp`, `#download_ckyc_with_otp`, `#choose_ckyc_record`, `#select_ckyc_record`, `#refresh` (conditional) | allowlist | `security_surface_drift_guard.feature` |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | `pick` / `exists?` only |
| Dedup in SQL, batch bulk operations | N/A | no bulk work |
| Select only needed columns for `account_entries` | N/A | not touched |
| Screen dates via `l(...)` | N/A | no new dates |
| Date inputs use `f.date_field` | N/A | unchanged forms |
| Every query entity-scoped; Pundit on every action | Applies | token-bound loads; `authorize` unchanged |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | two feature files |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | run on changed files |
| No query inside a row loop; `PROSOPITE=1` clean | Applies | no loops; E10 budget |
| Screens copy reference screens; no new CSS | Applies | no layout change |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
