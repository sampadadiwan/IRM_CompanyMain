# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** (when the phase adds or changes screens): screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check**: run the phase's features under Prosopite and fix every N+1 in this change's
> code; (c) run the phase's Cucumber features green. Do not start the next phase until all three
> pass. Fix the phase you're on rather than coming back later.
>
> Worked-example IDs come from [business-rules.md](business-rules.md). Every scenario carries a
> `# <ID> — <path>` comment, and every significant code branch names the IDs it implements.

## 1. Foundation: catalogue, connections, sign-in, health, screens (Slack connect only)

- [x] 1.1 Create the `app/packs/integrations` pack (`package.yml` depending on `core`, `funds`) with
      `connections/` and `slack/`. Verify: `bin/packwerk check` clean. (LLD File Map)
- [x] 1.2 Migration for `integration_connections`, `integration_sync_runs` and `integration_record_links`
      exactly as LLD Schema Detail. Hand-update `db/schema.rb` and `db/schema_test.rb`, then run
      `db:clean_schema`. Verify: `rvm 4.0.6 do bin/rails runner 'p IntegrationConnection.column_names'`.
- [x] 1.3 Append `enable_integrations` as the last `EntityEnabled` permissions flag (check `main`'s
      list first). Verify: the admin console shows the checkbox; existing flags keep their values on
      a dev entity.
- [x] 1.4 `IntegrationProviders`, `IntegrationProvider` (contract, `Grant`, `Refused`, `Transient`,
      `Rejected`, `Unknown`) and coming-soon entries. (LLD Method Contracts; IDs H1, E9, X7)
- [x] 1.5 `IntegrationConnection`: `encrypts :credentials`, `audited except: [:credentials]`,
      `attr_readonly :entity_id`, owner same-entity and connector-accepted owner kind validation (IDs E34, E35), and all transitions with
      conditional updates (IDs H4–H6, E5–E8, X2). `IntegrationConnectionPolicy` + Scope (IDs X3–X6, E11).
- [x] 1.6 `IntegrationOauthState` (IDs E2–E4) and `IntegrationOauthController#start/#callback` (IDs H2,
      H3, H6, E1, E10, X1, X6). Routes in `config/routes/integrations.rb`.
- [x] 1.7 `SlackProvider` sign-in parts + `SlackClient#oauth_access`, `#revoke` (webhook host
      check). Region credentials read through `configured?`.
- [x] 1.8 `IntegrationConnectionsController` index/show/pause/resume/destroy with turbo streams;
      views per design *Screen standards* (`.ios-toggle`, "Immediate Actions" disconnect modal);
      company-menu link behind `policy(IntegrationConnection).index?`.
- [x] 1.9 `IntegrationConnectionNotifier`, `EntityMailer#integration_needs_reconnect` /
      `#integration_sync_failing` + views; `SecurityEventCatalogue` kinds `integration.connected`,
      `.reconnected`, `.disconnected` with advice; `filter_parameters`; `DevPiiScrubber`.
- [x] 1.9a Built-in data feeds (D15): `IntegrationBuiltInFeeds.for(entity)` (rules mirror
      `FxFeedJob` / `PriceFeedJob`), `_built_in_feeds` section, `index?` widened to market data flags
      with connection parts still gated on `enable_integrations`; need-attention stat includes feeds.
      Write `features/integrations/built_in_feeds.feature` (H19, E39–E43) and add X18 to
      `features/security/integrations_access.feature`.
- [x] 1.9b Simulators (D16): `simulator_class` in the contract; `SlackSimulator`;
      `IntegrationConnection#connector` returns the simulator for simulated rows; "Simulated" badge;
      `IntegrationSimulation` + `lib/tasks/integrations_simulate.rake` (connect / fail / recover / remove,
      dry run unless `EXECUTE=1`, any environment). Write `features/integrations/simulators.feature`
      (H20, E44–E46, X19). Verify by hand: `rvm 4.0.6 do bin/rails "integrations:simulate:connect[slack,<id>]"`.
- [x] 1.9c Simulators page (D17): `IntegrationSimulators` tab registry, `IntegrationSimulatorPolicy`
      (super any entity; support only mapped entities; never while signed in as a client),
      `IntegrationSimulatorsController` (index, lazy tab, connect / fail / recover / remove), generic tab +
      Slack tab partial, Immediate Actions remove modal, profile-menu link (policy by symbol).
      `features/integrations/simulators_page.feature` (H21–H23, E47–E49, X20–X24).
- [x] 1.10 Write `features/integrations/connections.feature` (H1–H6, E1–E10, E34, X1, X2) and
      `features/security/integrations_access.feature` (X3–X7, E11, E35) with `SlackStubs` and factories.
- [ ] 1.11 UI review: Integrations index and connection show beside `capital_calls/_index` and
      `capital_calls/show`; fix differences.
- [x] 1.12 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/connections.feature features/security/integrations_access.feature`;
      truncate and read `log/prosopite.log` and fix this change's N+1s (never commit the log).
- [x] 1.13 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/connections.feature features/integrations/built_in_feeds.feature features/security/integrations_access.feature`
      (wait on the PID) and confirm green before starting phase 2.

## 2. Activity log, passes, matched records

- [x] 2.1 `IntegrationSyncRun` lifecycle (`start!` with `job_id` re-entry, terminal read-only,
      `display_status`). (IDs H7, X11)
- [ ] 2.2 (M2 — design log 9) `IntegrationPassJob` with `claim_pass!` / `release_pass!` and `retry_on Transient` with the
      1/2/5/10/15-minute waits and exhaustion handler. (IDs H8, E15, E16, E20, X8, X9)
- [x] 2.3 `IntegrationSweepJob` (requeue + Sync failing; due passes with M2): requeue Queued > 10 min, enqueue due pull passes, `mark_sync_failing!`
      at 24h; register cron `*/5 * * * *` in `config/initializers/sidekiq.rb`. (IDs E7, E13, E14, E19)
- [x] 2.4 `IntegrationRecordLink` with both unique indexes, `Conflict`, `fingerprint`, `ours?`.
      (IDs H9, E17, E18, E21, X10)
- [x] 2.5 Activity frame (paged 25), Sync now action for pull connectors; `IntegrationProviders.register_for_test!`.
- [x] 2.6 `features/support/integrations/test_fetcher_provider.rb` (scripted, `@integrations_test_fetcher`)
      and `features/integrations/sync_runs.feature` covering H7–H9, E13–E20, X8–X11; add E21 to
      `features/security/integrations_access.feature`.
- [ ] 2.7 UI review: Activity tab beside `funds/_owner_fund_details` lazy tabs.
- [x] 2.8 N+1 check under Prosopite for `sync_runs.feature`; fix this change's N+1s.
- [x] 2.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/sync_runs.feature features/security/integrations_access.feature`
      green before starting phase 3.

## 3. Business events and Slack messages

- [x] 3.1 `IntegrationEvents::CATALOGUE` (3 events) and `IntegrationEventObserver.attach!` from
      `config/initializers/integrations.rb` (`to_prepare`, attach-once guard, stash on save,
      publish on commit, clear on rollback). Verify: `git grep -il integration app/packs/funds` is empty.
      (IDs H10–H12, E22–E25)
- [x] 3.2 `IntegrationEventPayload` (PII-free; grouped remittance count; `safe_sub_domain` URLs) and
      `IntegrationEventPublisher` (flag check, one query, Skipped for paused, Queued then enqueue
      with rescue). (IDs E12, E26–E28, E30, X12, X13)
- [x] 3.3 `IntegrationDeliveryJob` (deliverable re-check, refusal vs transient vs rejected).
- [x] 3.4 `SlackMessageBuilder` (`rich_text` literals, escaped fallback, `I18n.l(…, format: :email, locale: :en)`,
      `money_to_currency`) and `SlackProvider#deliver_event` / `#test_message` with the error
      classification table. (IDs H14–H17, E31, E32, X14–X16)
- [x] 3.5a Investor-details opt-in: `#investor_details` action + route, `configure_investor_details?`,
      confirmation modal ("Immediate Actions" style), who/when display, security event kinds
      `integration.investor_details_on` / `_off`, and the detailed payment sentence in
      `SlackProvider` / `SlackMessageBuilder` (D14). (IDs H18, E36–E38, X17)
- [x] 3.5 Events tab (`update`, ∩ supported events) and inline Send test message. (IDs H13, E29, E33, X15)
- [x] 3.6 Write `features/integrations/events.feature` (H10–H13, E12, E22–E30, X12) and
      `features/integrations/slack.feature` (H14–H18, E31–E33, E36–E38, X14–X16); add X13 and X17 to
      `features/security/integrations_access.feature`.
- [ ] 3.7 UI review: Events tab and test-message flash beside `FormCard` and the reference show page.
- [x] 3.8 N+1 check under Prosopite for both features, including the approve-call and
      record-payment pages they drive; fix this change's N+1s and list shared-code ones.
- [x] 3.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/ features/security/integrations_access.feature` green.

## 4. Whole-change checks

- [ ] 4.1 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario in
      features/, and every such comment has an ID row.
- [ ] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as
      written and its test is green (or its `N/A — <reason>` still holds); Brakeman and
      bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 4.3 Post-deploy steps: write `post_deploy_steps/integration-connections.md` from design.md's
      *Post-deploy steps*; run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 4.4 Follow-ups recorded: update `openspec/changes/xero-pull-sync` and `granola-notes-sync` to
      use `IntegrationConnection`; open `salesforce-connector` and `dynamics-connector` proposals
      from design.md *Beyond Slack*.
- [ ] 4.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
