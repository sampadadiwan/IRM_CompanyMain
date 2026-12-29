# US SPV Bank Account and Wires — Low-Level Design

> **Audience:** reviewing developer. **Companions:** [Design](design.md) · [Rules](business-rules.md) · [Tasks](tasks.md). Planning only.

## Contents

[Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers](#controllers-params-and-responses) · [Queries](#queries-and-indexes) · [Transactions](#transactions-locking-and-concurrency) · [Jobs](#background-jobs) · [Integrations](#external-integrations) · [Errors](#error-mapping-and-logging) · [Security Detail](#security-detail) · [Rollout](#configuration-and-rollout) · [Tests](#test-plumbing) · [Patterns](#pattern-conformance) · [Project Rules](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- The full account number leaves the server in three places only: the check popup, the "Show bank details" popup and a call notice.
- `SpvMoneyAccess.checker?` is the one copy of the second-person rule.
- A state check in the model backs every policy, so a direct request can't skip a step.

## File Map

All new files are in `app/packs/funds/spv/` unless shown.

| Box | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `models/spv_bank_account.rb`, `services/spv_wire_instructions.rb` | New | Details; reader for notices |
| ② | `services/spv_money_access.rb`, `policies/spv_bank_account_policy.rb`, `policies/spv_wire_policy.rb` | New | Who may do what |
| ③ | `models/spv_setting.rb`, `policies/spv_setting_policy.rb`, `views/spvs/_details.html.erb` | Modified | Company link, `company?` rule |
| ④ | `models/spv_wire.rb`, `services/spv_wire_prepare.rb` | New | Wire |
| ⑤ | `services/spv_wire_evidence.rb` | New | Proof |
| ⑦ | `controllers/spv_money_controller.rb`, `spv_bank_accounts_controller.rb`, `spv_wires_controller.rb`, `services/spv_money_summary.rb`, `helpers/spv_money_helper.rb`, `views/spv_money/`, `spv_bank_accounts/`, `spv_wires/` | New | Screens |
| — | `notifiers/spv_wire_notifier.rb`, `mailers/spv_wire_mailer.rb`, `jobs/spv_wire_notice_job.rb` | New | Notices |
| — | `config/routes/spv_money.rb` + one `draw` line | New | Routes |
| — | `_owner_fund_details.html.erb`, `capital_remittance_doc_generator.rb`, `spv_conversion_undo.rb`, `security_event_catalogue.rb`, `filter_parameter_logging.rb`, `dev_pii_scrubber.rb` | Modified | As approved in design |

- [ ] Nothing changed outside this list

## Schema Detail

| Column | Type | Null / default | Why this type |
|---|---|---|---|
| `purpose`, `status` | string(10) | not null | Short fixed lists |
| `account_name`, `bank_name`, `contact_name`, `received_from` | string(100) | not null, except `received_from` | As `target_company` |
| `routing_number` | string(9) | not null | Leading zeros matter |
| `account_number` | string(510) | not null | Encrypted text is longer than the number |
| `swift_code` | string(11) | null | SWIFT maximum |
| `contact_phone` | string(30) | not null | Any format |
| `live_key` | string(40) | null, unique | `<fund_id>:<purpose>:<status>` while waiting or confirmed, else null, as `spv_conversions.active_io_id` |
| `number` | integer | not null | Next in the SPV, under the lock |
| `amount_cents` | decimal(20,2) | not null | As every money column |
| `currency` | string(5) | not null | Copied from the fund |
| `form_token` | string(36) | not null, unique | A UUID drawn with the form |
| `bank_reference` | string(40) | null | Longer than a Fedwire number |
| `note`, `closed_reason`, `reject_reason` | string(255) | null | One line |
| ids | bigint | not null, or null until it happens | Standard |

- [ ] Migration run only on the user's branch and database; schema files contain only these tables and one column

## Method Contracts

| Method | In | Out | Errors |
|---|---|---|---|
| `SpvMoneyAccess.viewer?/editor?(user, fund)` | user, fund | boolean | none |
| `SpvMoneyAccess.checker?(user, record)` | bank details or wire | editor, Approver role, not the maker (nor the support person behind the session), no support session | none |
| `SpvBankAccount#confirm!(by:, phone_checked:)` | user | true / false with errors | `false` unless waiting |
| `SpvBankAccount#reject!(by:, reason:)` | user, text | true / false | reason required |
| `SpvWirePrepare.call(fund:, user:, attrs:, token:)` | typed values | result with `wire` or `error` | refusals only |
| `SpvWire#approve!`, `#cancel!`, `#return!`, `#receive!`, `#link_purchase!` | user and values | true / false | wrong state is an error message |
| `SpvWireEvidence.call(wire:, user:, file:, sent_on:, reference:)` | — | result | refusals only |
| `SpvMoneySummary.new(fund)` | fund | `received`, `wired`, `paid_back`, `left`, `next_step` | none |
| `SpvWireInstructions.new(fund)` | fund | six readers | raises when none confirmed, on first read |

- Reject may also be done by the maker (it only withdraws the entry); it is recorded.
- [ ] Views print `masked_number`, except the two popups that record a security event and send `no-store`

## Controllers, Params and Responses

| Route | Action | Permitted params | Success | Failure |
|---|---|---|---|---|
| `funds/:fund_id/spv_money` | `show` | — | Lazy tab frame | Access denied |
| `funds/:fund_id/spv_bank_accounts` | `new`, `create` | purpose, account name, bank, routing, account number, SWIFT, contact | Popup closes, tab reloads | Reason in the popup |
| `spv_bank_accounts/:id/check` | `check`, `confirm`, `reject` | `phone_checked`, `reject_reason` | Same | Same |
| `funds/:fund_id/spv_company` | `edit`, `update` | `portfolio_company_id` | Same | Same |
| `funds/:fund_id/spv_wires` | `new`, `create` | amount, date, note, agreement, token | Goes to the wire | Reason in the popup |
| `spv_wires/:id` | `show` | — | Page | Access denied |
| `spv_wires/:id/approve`, `cancel`, `sent`, `received`, `returned`, `purchase` | GET draws the popup, PATCH saves | The fields of that popup | Page frame reloads | Reason in the popup |
| `spv_wires/:id/bank_details` | `POST` | — | Popup with the full number, `Cache-Control: no-store` | Access denied |

- [ ] An empty account number box is an error, never "keep the old one"
- [ ] The purchase link passes only permitted `portfolio_investment[...]` keys: fund, company, date, amount

## Queries and Indexes

| Query | Index |
|---|---|
| Live rows of an SPV | `spv_bank_accounts.fund_id` |
| Wires of an SPV, with sum of live ones | unique `fund_id, number` |
| Received; paid back | existing `fund_id` indexes |
| Wires of a purchase | `portfolio_investment_id` |

## Transactions, Locking and Concurrency

| Case | Handling |
|---|---|
| Two prepares | Fund row lock; unique `form_token` returns the first wire |
| Confirm while a wire is approved | Both take the fund lock first, so one sees the other's result |
| Two approvals | State read again under lock |
| Receipt upload fails | Document and wire roll back together |

- [ ] Lock order is fund, then record, everywhere

## Background Jobs

| Job | Args | Retry |
|---|---|---|
| `SpvWireNoticeJob` | kind, record id | Recipients worked out again; skipped if the state moved on |

## External Integrations

N/A — none. No request goes to any bank.

## Error Mapping and Logging

| Error | User sees | Reported |
|---|---|---|
| Refusal, invalid record | The message in the popup | No |
| Unique key clash | The existing record | No |
| Anything else | "Not saved. Something went wrong on our side." | `ErrorReport`, ids only |

## Security Detail

| Action | Policy method | Loaded through | Scenario |
|---|---|---|---|
| View tab, wire | `show?` → `viewer?` | `policy_scope(Fund)` / `policy_scope(SpvWire)` | X13 |
| Enter, prepare, mark, link | `create?`, `update?` → `editor?` | same | X13 |
| Check popup, confirm, approve | `confirm?`, `approve?` → `checker?`; the maker gets the popup without the number | same | X2, X13, X14 |
| Show bank details | `bank_details?`: editor, approved wire, no change waiting, no support session | same | X5, X14 |

- [ ] `DocumentPolicy` reaches wire files through `SpvWirePolicy#show?`; confirm an investor's direct document link is refused
- [ ] `spv.bank_details_viewed` has a catalogue label and advice

## Configuration and Rollout

- No new flag: `enable_spv` and `us_spv?`. `SpvMoneyAccess` answers no until the tables exist, as `SpvFilingAccess.ready?` does.

## Test Plumbing

- Reuse `spv_steps.rb`; grep step text first. Query-count step on an SPV with 50 wires.
- Check whether the call template check needs to know the new `spv_bank` key; if so, add it for US SPVs.

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `SpvBankAccount` | Append-only with a checker | `BankDetailChange` |
| `SpvWire` | Guarded states under lock | `PayoutBatch` |
| `SpvWireEvidence` | Service with a result | `SpvFilingEvidence` |
| `SpvMoneyAccess` | Access rule | `SpvFilingAccess` |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Yes | `none?` / `exists?` |
| Dates with `l(...)`, inputs with `date_field_tag` | Yes | All dates |
| Email dates `Mon dd, yyyy` | Yes | Bare `l(date)` in the view |
| Pundit on every action | Yes | Security Detail |
| Assistant tools only through the ontology | N/A | No tool added |
| Cucumber only, random `TEST_ENV_NUMBER` | Yes | Tasks |
| Rubocop clean | Yes | Own files only |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
