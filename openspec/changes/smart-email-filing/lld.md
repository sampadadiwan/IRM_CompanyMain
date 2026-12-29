# Smart Email Filing — Low-Level Design

> **Audience:** The developer reviewing the implementation plan.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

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

## Review Summary
- Sender check compares SendGrid's passing domain with the From domain ([Security Review](#security-review)).
- `IncomingEmailPolicy#show?` gets stricter for filed email ([Security Detail](#security-detail)).
- Two model callbacks are removed in favour of services ([File Map](#file-map)).
- `ApplicationMailer#send_mail` gets one line ([Method Contracts](#method-contracts)).

## File Map
Paths are under `app/packs/misc/incoming_emails/` unless shown.

| Box | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `controllers/incoming_emails_controller.rb` | Modified | Webhook hand-off, list scoping, move |
| ② | `services/email_filing.rb` | New | The switch, domain, record types |
| ② | `services/inbound_email.rb` | New | Parsing and sender check |
| ② | `services/inbound_email_route.rb` | New | Address → firm or record |
| ② | `services/firm_filing_name.rb` | New | Name rules |
| ③ | `services/firm_email_match.rb` | New | Matching |
| ④ | `services/inbound_email_receive.rb` | New | Save per route |
| ④ | `models/incoming_email.rb` | Modified | Scope, folder, callbacks removed |
| ⑤ | `controllers/needs_filing_controller.rb` | New | List |
| ⑤ | `services/incoming_email_move.rb` | New | File and move |
| ⑤ | `policies/incoming_email_policy.rb` | Modified | Access |
| ⑥ | `jobs/incoming_email_confirmation_job.rb`, `mailers/incoming_email_mailer.rb` | New | Confirmation |
| ⑦ | `models/record_email_address.rb`, `controllers/record_email_addresses_controller.rb` | New | Record addresses |
| ⑦ | `app/packs/core/base/mailers/application_mailer.rb` | Modified | Reply-to |
| ⑦ | custom notification model, policy, form | Modified | Checkbox |
| All | KYC, commitment, fund policies and pages; stakeholder page; sidebar | Modified | `file_mail?`, tab, sidebar link |
| ⑦ | `quick_capture/views/layouts/_quick_menu.html.erb`, `layouts/_breadcrumbs.html.erb` | Modified | "Email to this record" in the "+" and phone "…" menus |
| All | `docs/user_guides/*`, `user_guide_helper.rb` | New / Modified | Guides |

**Reviewer checks**
- [ ] Every class in the design has a file here

## Schema Detail

| Table.column | Change | Type | Null | Default | Index | Why |
|---|---|---|---|---|---|---|
| `incoming_emails.sender_user_id` | Added | bigint | yes | — | FK users | Outside senders have none |
| `incoming_emails.filing_reason` | Added | string 40 | yes | — | — | Older rows have none |
| `incoming_emails.filing_suggestions` | Added | json | yes | — | — | Short list of type and id |
| `incoming_emails.forwarded_from` | Added | string 255 | yes | — | — | Display |
| `incoming_emails.confirmation_sent_at` | Added | datetime | yes | — | — | Claim |
| `incoming_emails` | New index | — | — | — | `[entity_id, owner_id]` | Waiting list |
| `record_email_addresses.local_part` | Added | string 60 | no | — | unique | Lookup |
| `record_email_addresses.entity_id` | Added | bigint | no | — | FK | Scope |
| `record_email_addresses.owner_*` | Added | string 40, bigint | no | — | composite | Record |
| `record_email_addresses.retired_at` | Added | datetime | yes | — | — | Replaced |
| `custom_notifications.save_replies` | Added | boolean | no | false | — | Checkbox |

**Migration safety:** `incoming_emails` is small (hundreds of rows). Additive and reversible.

**Reviewer checks**
- [ ] `schema.rb` and `schema_test.rb` gain only these lines

## Method Contracts

| Method | Returns | Side effects | Idempotent? |
|---|---|---|---|
| `InboundEmailReceive.call(params)` | Saved emails | Rows, files, jobs | Yes, message id |
| `FirmEmailMatch.call(entity:, email:)` | owner, reason, suggestions, sender | None | Yes |
| `IncomingEmailMove.call(user:, incoming_email:, owner:)` | Trailblazer result | Owner, folder, files | Same target is refused |
| `RecordEmailAddress.for(record)` | Active address | May create one | Yes, record lock |
| `RecordEmailAddress.replace!(record)` | New address | Retires the old | No |
| `ApplicationMailer#add_record_reply_address` | — | Appends to `@reply_to` | Once per mail |

**Reviewer checks**
- [ ] Private mailer methods do not appear in the notification dropdown

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success | Failure |
|---|---|---|---|---|
| `needs_filing#index` | `page` | `IncomingEmailPolicy#needs_filing?` | List | 403 |
| `incoming_emails#index` | `owner_type`, `owner_id` | owner `file_mail?`, else admin | Frame | 403 |
| `incoming_emails#move_form` | `investor_id` | `move_form?` | Frame | 403 |
| `incoming_emails#move` | `target` (type and id) | `move?` + target `file_mail?` | Stream or redirect | 422 |
| `record_email_addresses#show` | `owner_type`, `owner_id` | owner `file_mail?` | Frame | 403 |
| `record_email_addresses#create` | same | same | Frame, new address | 403 |

**Reviewer checks**
- [ ] No action takes `entity_id`

## Queries and Indexes

| Where | Query | Index |
|---|---|---|
| Waiting list | `entity_id`, `owner_id IS NULL` | `[entity_id, owner_id]` |
| Route | `local_part IN (…)` | unique |
| Match, contacts | `InvestorAccess.approved` by entity and email | existing |
| Match, main email | `investors` by entity and `primary_email` | existing |

**Reviewer checks**
- [ ] No query per row on the list

## Transactions, Locking and Concurrency

| Operation | Scope | Lock | Race prevented |
|---|---|---|---|
| Save | One row | Message lookup; unique index when filed | Double delivery |
| Move | Email and files | `email.lock!` | Two people filing at once |
| New address | Retire and create | Record row | Two active addresses |
| Confirmation | One update | `confirmation_sent_at IS NULL` | Two confirmations |

**Reviewer checks**
- [ ] No email inside a transaction

## Background Jobs

| Job | Trigger | Retry | Discard on | Guard |
|---|---|---|---|---|
| `IncomingEmailConfirmationJob` | After save | Default | Record deleted | Claimed column |

**Reviewer checks**
- [ ] Running it twice sends one email

## External Integrations
N/A — SendGrid calls us; the endpoint is unchanged.

## Error Mapping and Logging

| Case | Handled by | User sees | Logged |
|---|---|---|---|
| Unknown address | Route | — | Warning, domain part only |
| Automatic mail | Receive | — | Info |
| Database error | Not rescued | — | 500, SendGrid retries |
| Move refused | Operation | Message in the popup | — |

**Reviewer checks**
- [ ] No log line has a full address or body

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Record access decides |
| Tenant isolation | Target must be in the email's firm |
| Secrets | `local_part` in `filter_parameters` |
| Output | Subjects escaped; body `sanitize`d as today |
| Mass assignment | Type and id only, type from a fixed map |

**Reviewer checks**
- [ ] Another firm's user is refused on every route

## Configuration and Rollout

| Item | Value |
|---|---|
| Env vars | Existing `INCOMING_EMAIL_DOMAIN`, `SENDGRID_INBOUND_ENFORCE` |
| Deploy order | Migrate, code, then enforce |
| Rollback | Turn enforcement off; saved emails stay |

**Reviewer checks**
- [ ] Safe to deploy with enforcement off

## Test Plumbing

| Feature | Uses |
|---|---|
| All five | `post_to_sendgrid`, extended with cc, envelope, DKIM domain and forwarded body |
| New steps | `features/step_definitions/integrations/email_filing_steps.rb` |

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `InboundEmail` | Value object | — |
| `FirmEmailMatch` | Service | `InvestorEmailMatcher` |
| `IncomingEmailMove` | Operation | `MailFilingCreate` |
| `RecordEmailAddress` | Model | `DealIngestAddress` |
| `IncomingEmailMailer` | Mailer | `IntegrationMailer` |

## Security Detail

| Action | Policy method | Loaded through | Scenario |
|---|---|---|---|
| View | `show?`: waiting → admin or sender; filed → record's `show?` in the firm | find + authorize | X6, X8 |
| File, move | `move?` and target `file_mail?` | Same firm | X6, X7 |
| Record address | `file_mail?` | Fixed type map | X9 |

`file_mail?` on KYC, commitment and fund = the user's own firm **and** `show?`.

| Item | Rule used | Covered by |
|---|---|---|
| 21 PII and secrets | `filter_parameters` `local_part` | — |
| 24 Inbound | `verified_sender?` | X1 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Yes | `none?` / `exists?` |
| Dedup in SQL | Yes | `distinct` |
| `account_entries` columns | N/A | Not read |
| Dates via `l(...)` | Yes | Screens and email |
| Date inputs | N/A | None |
| Entity-scoped, Pundit | Yes | Every action |
| MCP ontology | N/A | No tool changes |
| Cucumber only | Yes | Five features |
| Rubocop clean | Yes | Changed files |
| No query in a row loop | Yes | Query budget |
| Screens copy a reference | Yes | Screen standards |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
