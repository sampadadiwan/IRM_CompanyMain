# Tasks: KYC registry cleanup

Archived changes referred to below are under `openspec/changes/archive/2026-12-24-<name>/`.

## 1. Stop logging investor data

- [ ] 1.1 (After direct CKYC has worked on production for a week) Remove the CERSAI request and answer logging
      (`Ckyc::Cersai::ExchangeLog`) and `CKYC_LOG_EXCHANGES`. It writes PAN, date of birth, address, mobile and CKYC
      number to the Rails log; `CKYC_LOG_EXCHANGES=false` switches it off sooner without a code change.
      From ckyc-direct-cersai-1-3 task 8.2.
- [ ] 1.2 (After direct KRA has worked on production for a week) Remove `Kra::Cvl::ExchangeLog`, its calls and
      `KRA_LOG_EXCHANGES`. From kra-direct-cvl task 4.5.

## 2. CKYC connection

- [ ] 2.1 Remove all Digio-related CKYC fields from the CKYC connection: service URL, API client ID, API client
      secret, RE ID, branch code, region code, encryption certificate and mTLS certificate (admin form, show page,
      list, validations, then the columns). Direct lookups use only the entity's FI code, the environment, the signing
      key and the signing certificate. CKYC 2.0 code still reads some of them, so it goes or changes in the same piece
      of work. From ckyc-direct-cersai-1-3 task 8.1.
- [ ] 2.2 Write the main spec `openspec/specs/kyc/ckyc-connection/spec.md` for the connection as it is live for
      CKYC 1.0: start from ckyc-2-0-digio's ADDED requirements, apply ckyc-direct-cersai-1-3's MODIFIED ones, and
      drop what only CKYC 2.0 or Digio needs (see 2.1). Then fold ckyc-direct-cersai-1-3's `kyc/ckyc-1-0-lookup`
      delta (2 ADDED, 6 MODIFIED) into the main spec, which was left out when it was archived unsynced.
      Both deltas are in `openspec/changes/archive/2026-12-24-<name>/specs/kyc/`. Verify: `openspec validate --specs`.

## 3. restore-ckyc-1-0 leftovers

- [ ] 3.1 Post-deploy steps: write `post_deploy_steps/restore-ckyc-1-0.md` from restore-ckyc-1-0's design.md
      *Post-deploy steps* (`staging_in`, `production_in`; `production_us`: `None — CKYC is India-only`); run
      `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber
      features/core/post_deploy_steps.feature` green. From restore-ckyc-1-0 task 4.3.
- [ ] 3.2 Docs: a comment line (no value) for `CKYC_VERSION` next to `CKYC_ALLOWED_HOSTS` in `.env.production.in`
      and `.env.staging.in` ("unset = CKYC 1.0; 2 = CKYC 2.0, test servers only"); a "Parked: CKYC 1.0 is live,
      2.0 runs only with `CKYC_VERSION=2`" note at the top of the CKYC 2.0 doc (the original task named
      `docs/modules/investors/ckyc_2_0_architecture.md`, which doesn't exist; `ckyc_2_0_how_it_works.md` is the
      likely one); in `openspec/changes/archive/2026-12-24-ckyc-2-0-digio/proposal.md` decision 3 (archived and parked), note it was superseded by
      restore-ckyc-1-0. From restore-ckyc-1-0 task 4.4.
- [ ] 3.3 `bundle exec rubocop` on every Ruby file restore-ckyc-1-0 changed, clean, including
      `IRM/RelationBlankPresent`. From restore-ckyc-1-0 task 4.5.

## 4. Real CVL calls (with the user, who holds the credentials)

- [x] 4.1 One real Test connection against CVL, to settle how the sealed string sits in the body (a JSON string?)
      and how the AES key is written (base64?). Update `Transport` / `Cipher` and kra-direct-cvl's LLD if either
      assumption was wrong. From kra-direct-cvl task 1.7.
- [x] 4.2 One real lookup, to settle the date separator. Update `Gateway::DATE_FORMAT` if needed.
      From kra-direct-cvl task 2.5.
  - Done 24 Dec 2026: the user confirmed direct CVL KRA works on production with live data, so both
    assumptions (4.1) and the date separator (4.2) hold as built.

## 5. Infrastructure (someone with production AWS admin)

- [ ] 5.1 Raise the production Elastic IP limit per
      [prod-eip-limit.md](../archive/2026-12-24-ckyc-server-per-client/prod-eip-limit.md).
      From ckyc-server-per-client task 4.5.
