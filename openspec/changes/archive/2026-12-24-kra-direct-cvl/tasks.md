# Tasks

> **Phase gate:** a phase ends with its feature file, the UI review, the N+1 check and a green run, in that order. The next
> phase starts only after the green run.
>
> Every cucumber run: one worker, a fresh random `TEST_ENV_NUMBER` with its schema preloaded
> (`RAILS_ENV=test TEST_ENV_NUMBER=$n bin/rails db:test:load_schema`, then the same `$n`), Redis on 6379, and wait on the run's PID.
> Never commit CVL's documents, real credentials, real PANs or real answers.

## 1. A fund's CVL login, tested from Admin

- [x] 1.1 Migration for `kra_connections` with the unique `entity_id` index (LLD › Schema Detail). Verify: it migrates and rolls back, and only this table's hunk is staged from `db/schema.rb` and `db/schema_test.rb`.
- [x] 1.2 `KraConnection` model: encrypted secrets, validations including key length, status reset, `usable?`, `record_test!`, `claim_setup_alert!`, audit, security event; `Entity has_one`; `:kra_connection` factory (LLD › Method Contracts). Verify: a factory row saves and its secret columns are ciphertext in the database.
- [x] 1.3 `Kra::Cvl::Cipher`, `Kra::Cvl::Transport` (proxy, TLS minimum 1.2 with no maximum, two constant hosts, no retries) and `Kra::Cvl::ExchangeLog` with secrets masked (LLD › External Integrations). Verify: seal then open round-trips a hash, and a logged login line contains none of the four secrets.
- [x] 1.4 `Kra::Cvl::Session` and `Kra::Cvl::ConnectionTest`, with `KycVerify::KraSetupRefused` (LLD › Method Contracts). Verify: against `features/support/cvl_kra_fake.rb`, a test run marks a row Connected.
- [x] 1.5 Admin screens: policy, controller, dashboard with write-only secrets, views, routes, menu entry; `filter_parameters`, `DevPiiScrubber`, security event catalogue entry (LLD › Controllers, Security Detail). Verify: a super user can add and test a connection on `bin/dev`.
  - Status 16 Dec: done on the dev app in Chrome with the CVL call stubbed (add, failed test, edit, Connected, delete).
- [x] 1.6 Add the two CVL hosts to `config/ckyc/tinyproxy_setup.sh`'s filter and self-checks. Verify: `bash -n` passes and the two CERSAI lines are unchanged. Don't run it on any server.
- [ ] 1.7 (With the user, who holds the credentials) One real Test connection against CVL, to settle how the sealed string sits in the body and how the AES key is written (LLD › External Integrations). Verify: CVL returns a token; update `Transport` / `Cipher` and the LLD table if either assumption was wrong. If credentials or the IP whitelist aren't ready, record that here and continue on the fake.
  - Status 16 Dec: pending, deferred by the user. No real call made; work continues on the fake. Still unconfirmed: the sealed string as a JSON string in the body, the base64 AES key.
- [x] 1.8 Write `features/kyc/kra_direct_connection.feature` covering H1, E1, E2, E3, E8, X1, X2, X3, X4, each with its `# <ID> —` comment.
- [x] 1.9 UI review: screenshot index, show and form beside Admin › CKYC connections (design › Screen standards); fix anything that differs.
- [x] 1.10 N+1 check: run the feature with `PROSOPITE=1`, read `log/prosopite.log` (truncate first, never commit) and fix any N+1 in this change's code.
- [x] 1.11 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kra_direct_connection.feature` green, with rubocop clean on the changed Ruby files, before starting phase 2.
  - Status 16 Dec: re-run after 1.9 and 1.10, green (9/9), rubocop clean. The only Prosopite hits are the existing role check in Admin::ApplicationController.

## 2. A lookup that finds a record at CVL

- [x] 2.1 `Kra::Cvl::Translator.record` and `config/kra/cvl_codes.yml` for state and country names, unknown codes passing through (design ⑥). Verify: a made-up `KYC_DATA` comes out with the keys `KycData` reads. If CVL's code list hasn't arrived, ship the file with what is confirmed and note it in the setup doc.
- [x] 2.2 `Kra::Cvl::Gateway`: inquiry, holder from the first status digit, fetch with the date, PAN match, one renewal on `WEBERR-019` / `-020` (LLD › Method Contracts). Verify: against the fake, statuses `007`, `107` and `307` fetch from `CVLKRA`, `NDML` and `CAMS`.
- [x] 2.3 Route in `KycVerify#get_kra_pan_response`, and skip `kra_setup_missing_reason` and the `EntityEnabled` provider rule for a usable connection (design ②). Verify: a fund with no connection still calls Digio with the same request as on `main`.
- [x] 2.4 Save every direct lookup's requests and responses in the KYC's call log (`request_data` / `response_data`): inquiry and fetch, on success and on failure, including an account refusal or a time-out. Both responses are saved in full, including the inquiry's; no login call, token or secret. Because the inquiry names the PAN holder before the date of birth is checked, the debug rows in `kyc_datas/_show.html.erb` show only to support users (LLD › External Integrations). Verify: after a lookup against the fake, support sees both calls with `?debug=true`; after a `WEBERR-012` support sees the request, the inquiry answer and CVL's error; a fund user and the investor see none of it with `?debug=true`.
- [ ] 2.5 (With the user) One real lookup, to settle the date separator. Verify: the review screen shows the record; update `Gateway::DATE_FORMAT` and the LLD if needed. Same fallback as 1.7.
  - Status 16 Dec: pending, as 1.7. No real call made. Still unconfirmed: the date separator.
- [x] 2.6 Write `features/kyc/kra_direct_lookup.feature` covering H2, H3, H4, H5, E4, E5, E6, E7, E9, E10, E11, each with its `# <ID> —` comment.
- [x] 2.7 UI review: screenshot the KRA review for a direct answer beside the same screen for a Digio answer. Only the status line may differ.
- [x] 2.8 N+1 check: run the feature with `PROSOPITE=1` and fix any N+1 in this change's code.
- [x] 2.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kra_direct_lookup.feature` green, with rubocop clean, before starting phase 3.

## 3. A lookup that doesn't

- [x] 3.1 `Translator.failure` and `Translator.no_record`, and the gateway's mapping of statuses and error codes to them or to `RegistryUnavailable` (LLD › Error Mapping). Verify: each row of that table produces the sentence in its "User sees" column.
- [x] 3.2 `CkycKraService#get_kra_data` rescues `KraSetupRefused`: status Not Configured, fund-account message, `KraOpsMailer#setup_refused` once per fund per day (LLD › Error Mapping). Verify: two refusals on one day enqueue one email, with no PAN in it.
- [x] 3.3 Add X5, X6, X7 and X8 to `features/kyc/kra_direct_lookup.feature`, each with its `# <ID> —` comment. X5 includes re-opening a stored failure and seeing the same sentence without a CVL call.
- [x] 3.4 UI review: screenshot each failure message on the KRA step beside the Digio version of the same failure.
- [x] 3.5 N+1 check: run the feature with `PROSOPITE=1` and fix any N+1 in this change's code.
- [x] 3.6 Run both new features plus the existing `features/kyc/` KRA features green, with rubocop clean, before starting phase 4. (120 scenarios: 118 green in the full run; `ckyc_kra_errors.feature:104` and `ckyc_kra.feature:210` hit a blank page and pass when rerun alone.)

## 4. Whole-change checks

- [x] 4.1 Update `docs/operations/kra_direct_setup.md` for what was built: status, the laptop test, and anything 1.7 or 2.5 changed.
- [x] 4.2 Coverage: the H/E/X IDs in design.md › Worked examples and the `# <ID> —` comments in the two new feature files are the same set, one scenario per ID.
- [x] 4.3 Security checklist: each of the 24 rows in design.md › Security is implemented as written and its test is green (or its `N/A` still holds); Brakeman and bundler-audit clean for the change. (Brakeman: no new warnings. bundler-audit: advisories on existing gems only, `Gemfile.lock` untouched.)
- [x] 4.4 Post-deploy steps: write `post_deploy_steps/kra-direct-cvl.md` from design.md › Post-deploy steps; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green. (Lint clean, feature 23/23.)
- [ ] 4.5 (After direct KRA has worked on prod for a week) Remove `Kra::Cvl::ExchangeLog`, its calls and `KRA_LOG_EXCHANGES`.
- [ ] 4.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
