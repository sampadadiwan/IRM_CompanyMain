# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

> Before any cucumber run: Redis up on 6379; preload the test schema after the migration
> (`RAILS_ENV=test bin/rails db:test:load_schema` with the same `TEST_ENV_NUMBER`).

## 1. The firm's Slack app and setup page (boxes ① ②)

- [x] 1.1 Migration `create_slack_apps` and `SlackApp` model with encryption, audit, validations, `for_entity`, `by_token`, `keys_saved?`, `replace_keys!` (lld.md › Schema Detail, Method Contracts); `Entity has_one :slack_app`. Verify: `bin/rails db:migrate` and `db/schema.rb` / `db/schema_test.rb` show the table and both unique indexes.
- [x] 1.2 `SlackAppManifest.for` / `.create_link` with host from `BASE_URL` (lld.md › Method Contracts; design card ①). Verify: in `bin/rails runner`, the YAML parses and names `/integrations/inbound/slack/<token>` and `/integrations/oauth/slack/callback` on the BASE_URL host.
- [x] 1.3 `SlackAppPolicy`, `SlackAppsController` (show, manifest, update, destroy-stub refusing until phase 2), routes `resource :slack_app` (lld.md › Controllers, Security Detail). Verify: `bin/rails routes | grep slack_app` lists the four routes.
- [x] 1.4 `slack_apps/show` page copying `integration_webhooks/new` (FormCard): steps 1–3, masked secrets, field errors, tooltips; catalogue card shows Set up your Slack app / Connect a channel + Your Slack app and drops "Not set up in this region" for Slack (design › Screen standards). Verify: page renders for a company admin in dev.
- [x] 1.5 Security events `integration.slack_app_saved`, `integration.slack_app_secrets_replaced` in `SecurityEventCatalogue`; `DevPiiScrubber` nulls `slack_apps` secrets and client_id (lld.md › Security Detail). Verify: catalogue lists both kinds.
- [x] 1.6 Write `features/integrations/slack_app.feature` (header links design.md#worked-examples) with H1, H2, E1, E2, E3, X1, X3, X4, X12, and `features/security/integrations_slack_app.feature` with X2 (employee, other firm, direct requests); `# <ID> —` comment above each scenario; `:slack_app` factory.
- [x] 1.7 UI review: Your Slack app beside `integration_webhooks/new`; Slack catalogue card beside the other cards.
- [x] 1.8 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/slack_app.feature features/security/integrations_slack_app.feature`, read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/slack_app.feature features/security/integrations_slack_app.feature` (wait on the PID) green before phase 2.

## 2. Connect through the firm's app (box ③)

- [x] 2.1 `IntegrationProvider#sign_in_extra(params, connection, entity:)` and the controller call; update `DynamicsProvider#sign_in_extra` signature (lld.md › Method Contracts). Verify: `features/integrations/dynamics.feature` still green.
- [x] 2.2 `SlackProvider`: `configured?` true; `sign_in_extra` returns the firm's client_id or refuses; `authorize_url_for` uses it; `exchange_code` loads `SlackApp` by `entity_id`, maps Slack key errors to `Rejected` plain, raises `WrongAccount` on team mismatch; stop reading `Rails.application.credentials` and `test_credentials` (design D5, D6, D10). Verify: `grep -n "credentials.dig(:integrations, :slack" app/` returns nothing.
- [x] 2.3 `IntegrationOauthController#finish_sign_in`: use `e.plain`; `SlackApp#fix_workspace!` after create; welcome via new `IntegrationConnectionTestMessage` (extracted from `IntegrationConnectionsController#deliver_test_message`, which now calls it); `welcome_on_connect?` true for Slack; new `TEST_MESSAGE` text with the firm name (design D7). Verify: Send test message button still works in dev.
- [x] 2.4 `SlackAppsController#destroy`: disconnect every Slack connection of the firm (revoke), destroy the record, flash, `integration.slack_app_removed` event (design card ①). Verify: E4 scenario below.
- [x] 2.5 `IntegrationLiveCheck::CREDENTIALS["slack"]` → `required: []` with a firm-app readiness line; `features/support/integrations/slack_stubs.rb` creates a `SlackApp` instead of `SlackProvider.test_credentials`. Verify: `features/integrations/live_checks.feature` green.
- [x] 2.6 Extend `features/integrations/slack.feature` with H4, H6, E8, X6, X7, X15 and `slack_app.feature` with E4, X5; each with its `# <ID> —` comment.
- [x] 2.7 UI review: no new screens; check the connect flash and the Activity entry for the welcome on the connection page.
- [x] 2.8 N+1 check under Prosopite for `slack.feature` and `slack_app.feature`; fix every N+1 in this change's code.
- [x] 2.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/slack.feature features/integrations/slack_app.feature features/integrations/dynamics.feature features/integrations/live_checks.feature features/integrations/simulated_systems.feature` green before phase 3.

## 3. Front door and saving (boxes ④ ⑤)

- [x] 3.1 Route `post "integrations/inbound/:provider/:token"` (token constraint) beside the existing one; `IntegrationInboundController#create` looks up `SlackApp.by_token` (404 when unknown) and passes it to `verify_inbound!` (lld.md › Controllers). Verify: `bin/rails routes | grep inbound` shows both.
- [x] 3.2 `SlackProvider#verify_inbound!(request, slack_app:)`: with app → that app's secret only, `record_check!(:verified/:failed)`; without → simulated secret only; per-token rate limit on failures (design D3, D4, card ④). Verify: simulator capture still works on the Simulators page.
- [x] 3.3 `InboundRequest` gains `entity_id` and `app_account_key`; `IntegrationCaptureConnectionFinder` scopes by `entity_id` and requires the app's team (design card ⑤). Verify: `features/integrations/slack_capture.feature` existing scenarios green.
- [x] 3.4 `SlackApp#record_check!` (60 s throttle), `#saving_check`; `slack_apps/_saving_check` partial on Your Slack app and the connection's Capture tab; replacing secrets clears both times (design › Saving check). Verify: dev page shows "not checked yet" before any request.
- [x] 3.5 `features/support/integrations/slack_inbound_signing.rb` signs with the app's secret and posts to its token, with a helper for another firm's secret and no token.
- [x] 3.6 Extend `features/integrations/inbound_capture.feature` with E9, E10, E11, X8, X9, X10, X11, X13; `slack_capture.feature` with H7; `slack_app.feature` with H3, H5, E5, E6, E7; each with its `# <ID> —` comment.
- [x] 3.7 UI review: Saving check line on Your Slack app and on the Capture tab beside the existing `_capture` partial.
- [x] 3.8 N+1 check under Prosopite for the three features; fix every N+1 in this change's code.
- [x] 3.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/inbound_capture.feature features/integrations/slack_capture.feature features/integrations/slack_app.feature features/integrations/showcase.feature` green before phase 4.

## 4. Alerts: same-firm guard (box ⑥)

- [x] 4.1 `IntegrationDeliveryJob#foreign?` after `skipped?`: compare run, connection and payload entity ids; Failed "Not sent: this event belongs to another firm" + `ExceptionNotifier` (design D9). Verify: X14 scenario below.
- [x] 4.2 Rewrite `docs/modules/integrations/slack_setup.md` (firm-owned app only), `slack_app_manifest.md` (generated per firm), `live_testing/slack.md` and `live_testing/README.md` (no region credentials; set up the firm's app on the tunnel host).
- [x] 4.3 Extend `features/integrations/events.feature` with X14 and `slack.feature` with H8; each with its `# <ID> —` comment.
- [x] 4.4 N+1 check under Prosopite for `events.feature` and `slack.feature`; fix every N+1 in this change's code.
- [x] 4.5 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/events.feature features/integrations/slack.feature features/integrations/teams.feature features/integrations/webhook_deliver.feature` green.

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in design.md (H1–H12, E1–E13, X1–X16) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and bundler-audit clean for the change; `bundle exec rubocop` clean on modified files.
- [x] 5.3 Post-deploy steps: write `post_deploy_steps/slack-firm-owned-app.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 5.4 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build with a test Slack workspace and record the sign-off.

## 6. Found in local testing: saving starts off; form fields per kind

- [x] 6.1 Welcome and Send test message say how to switch saving on while it is off for the connection, and keep "To check saving to CapHive works, type /caphive help" once it is on (`SlackProvider#welcome_text`). Verify: `slack.feature` H4, E8, H9, H17.
- [x] 6.2 Your Slack app shows saving on/off per channel with a "switch it on" link to its Capture tab, a step-4 note while none is on, and the extra "What happens next" step. Verify: `slack_app.feature` H12.
- [x] 6.3 Save to CapHive form shows only the chosen kind's fields; "Save as" sends `block_actions`; `SlackInboundParser#kind_switch` → `IntegrationCapture#switch_kind` → `SlackProvider#switch_form` → `SlackClient#views_update` (hash_conflict ignored). Simulated Slack answers `views.update`; contract added. Verify: `slack_capture.feature` H10, H11, E12, E13, X16; `simulator_contracts.feature` green.
- [x] 6.4 Spec deltas (slack, slack-app, slack-capture), design worked examples and As built updated; `openspec validate slack-firm-owned-app` valid.
