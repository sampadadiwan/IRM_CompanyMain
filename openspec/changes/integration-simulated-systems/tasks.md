# Tasks

> **Depends on:** `integration-connections` phase 1 (committed).
>
> **Phase gate:** each phase ends with (a) UI review of changed screens, (b) the N+1 check under
> Prosopite, and (c) a green run of the phase's features. IDs come from [business-rules.md](business-rules.md);
> every scenario has a `# <ID> — <path>` comment, and code branches name their IDs.

## 1. Mock API and simulated sign-in

- [x] 1.1 Migration for `integration_simulated_records` and `integration_simulated_api_calls` (LLD
      Schema Detail); hand-update both schema files; `db:clean_schema`.
- [x] 1.2 `IntegrationProvider#http_for` / `#http_for_simulated_signin` / `#mock_api_class`;
      `SlackClient(http:)`; remove every internal `Faraday.new` from clients.
- [x] 1.3 `IntegrationMockTransport` (Faraday adapter, Rack bridge, `NoMock`, always logs) and
      `IntegrationMockApis` registry. (IDs X1, E8)
- [x] 1.4 `IntegrationSimulatorSchema` + Slack `schema.yml` / `seed.yml`; `IntegrationSimulatedRecord`
      with seed and reset. (IDs E13)
- [x] 1.5 `SlackMockApi`: `oauth.v2.access`, webhooks, `auth.revoke`, `unknown_method`. (IDs H1, H2, X2–X4, E15)
- [x] 1.6 `IntegrationSimulatedApiCall` with masking and pruning. (ID H4)
- [x] 1.7 Simulated consent page and simulated `authorize_url`; `IntegrationSimulation` rewired to the
      headless consent and exchange; retire `SlackSimulator`; keep rake and Simulators page
      behaviour (re-run `features/integrations/simulators.feature` and `simulators_page.feature`).
      (IDs H1, E9, E15)
- [x] 1.8 `test_message` on the connection page for simulated connections, writing a `test_message`
      run with the outcome. (ID H2)
- [x] 1.8a `IntegrationMockCaller` + `SlackMockCaller` (D10): vendor-shaped, vendor-signed requests to
      `Rails.application` via `Rack::MockRequest`, logged as `direction: inbound`; refuses any other
      target. (IDs H8, X12)
- [x] 1.9 Write `features/integrations/simulated_systems.feature` (H1, H2, H4, H8, E6–E9, E13, E15, X1–X4, X12).
- [ ] 1.10 UI review: consent page and the Send test message button.
- [x] 1.11 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/simulated_systems.feature`.
- [x] 1.12 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/` green before phase 2.

## 2. Console, rules, faults and reset

- [ ] 2.1 `IntegrationSimulatorFault` with atomic `consume!`; Slack mock answers per fault kind.
      (IDs X5, X7, E10, E11)
- [ ] 2.2 Console controller, routes and views: tabs per record type, API log (with detail modal),
      Faults, Reset (Immediate Actions modal), record forms from the schema; "use sample data" note.
      (IDs H3, H5, H6, E1–E5, E14, X6)
- [ ] 2.3 "Open console" on Simulators rows.
- [ ] 2.4 `DevPiiScrubber` entries for both tables.
- [ ] 2.5 Write `features/integrations/simulator_console.feature` (H3, H5, H6, E1–E5, E10, E11, E14,
      X5–X7) and `features/security/integrations_simulated_systems.feature` (X8–X10).
- [ ] 2.6 UI review: console beside `capital_calls/show` and `funds/_owner_fund_details`.
- [ ] 2.7 N+1 check under Prosopite.
- [ ] 2.8 Run the phase's features green before phase 3.

## 3. Contract checks

- [ ] 3.1 Slack `contracts.yml` (5 checks covering every `SlackClient` endpoint); `IntegrationContractChecks`.
- [ ] 3.2 Catalogue check: every mock has schema, seed and contracts covering its client's endpoints. (ID E12)
- [ ] 3.3 `@contract_live` hook: skip without `integrations.slack.sandbox` credentials. (IDs H7, X11)
- [ ] 3.4 Write `features/integrations/simulator_contracts.feature` (H7, E12, X11) and run it green.
- [ ] 3.5 Guide: `docs/modules/integrations/adding_a_mock_api.md`: how a connector adds its mock,
      schema, seed and contracts (Salesforce worked example from design.md).

## 4. Whole-change checks

- [ ] 4.1 Coverage: every H/E/X ID has exactly one scenario, and vice versa.
- [ ] 4.2 Security checklist: the 24 rows in design.md; Brakeman and bundler-audit clean.
- [ ] 4.3 Post-deploy steps file: `post_deploy_steps/integration-simulated-systems.md` ("None — tables only used by simulated connections"); `bin/rails post_deploy:lint`.
- [ ] 4.4 (QA) Run qa-checklist.md on staging and sign off.
