# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**; (b) **N+1 check** under Prosopite; (c) the phase's Cucumber features green.
> Do not start the next phase until all three pass.
>
> IDs (H/E/X) are from [business-rules.md](business-rules.md). Files are from [lld.md › File Map](lld.md#file-map).
> Assumptions are listed in [design.md › Assumptions](design.md#assumptions).

## 1. Foundations and Digio spike

- [ ] 1.1 Spike against Digio UAT (needs Digio UAT access — **blocked until Digio provides it**): confirm multi-tenancy, OTP channel semantics, probable-match auth, "no changes" status, consent request expiry; record answers in design.md › Risks. Verify: answers written down.
- [x] 1.2 Migration `db/migrate/*_create_ckyc_2_0.rb`: `ckyc_connections`, `ckyc_identities`, `ckyc_submissions`, `ckyc_districts`, `investor_kycs.ckyc_identity_id` + `ckyc_details`, `kyc_datas.api_version`, `entity_settings.ckyc_officers`. Verify: `bin/rails db:migrate` and `db/schema.rb` diff.
- [x] 1.3 `Ckyc::Client` with all v4 methods, error classes and redaction. Verify: `bin/rails runner` smoke against WebMock stubs in the phase 2/3 features.
- [x] 1.4 Test fixtures `features/support/ckyc/*.json` and `features/support/ckyc_fake.rb` modelled on Digio's guide and Postman (assumption A14). Verify: used by phase 2 feature.
- [x] 1.5 UI review: no screens changed in this phase.
- [x] 1.6 N+1 check: no queries added in this phase.
- [x] 1.7 Green run: no feature in this phase; `bundle exec rubocop` on new files clean.

## 2. Connections

- [x] 2.1 `CkycConnection` model (enums, encryption, host allowlist, India-only, FI code check, status reset, `usable?`, `client`). Verify: E1, E2, E4, X3, X4.
- [x] 2.2 `Ckyc::ConnectionTest` with failure messages. Verify: H2, X1, X2.
- [x] 2.3 Administrate dashboard + `Admin::CkycConnectionsController` + `test_connection` route + show view with certificate downloads. Verify: H1, E5.
- [x] 2.4 Gate `enable_ckyc` in `EntityEnabled`; security event. Verify: H3, E3. (Refusing lookups on an unusable connection, X5, moved to 3.3 — it needs the v2 lookup.)
- [x] 2.5 `CkycCertificateExpiryJob` + schedule. Verify: E6.
- [x] 2.6 Write `features/misc/ckyc_connection.feature` (H1–H3, E1–E6, X1–X4).
- [x] 2.7 UI review: Admin › CKYC connections beside Admin › Entity settings. (Reviewed in headless Chromium 2026-12-02. Fixed: raw labels (Re, Api client, Mtls cert pem, not_tested, uat, "Ckyc") → locale names, LabelledSelectField for environment/status, "New CKYC connection" title; certificate dates no longer repeated above the Certificates table.)
- [x] 2.8 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/ckyc_connection.feature`; read `log/prosopite.log`.
- [x] 2.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/ckyc_connection.feature` green before phase 3.

## 3. Lookup on CKYC 2.0

- [x] 3.1 `CkycIdentity` model + `InvestorKyc#assign_ckyc_identity` (PAN normalisation, PAN change, no PAN). Verify: H10–H12, E10–E13.
- [x] 3.2 `Ckyc::Record` reader (v1 + v2); `KycData` readers delegate; `api_version`. Verify: H6, E19.
- [x] 3.3 `CkycKraService` v2 flow (search reuse, initiate, consent check, download, legal entity); OTP limits on identity. Verify: H4, H5, H7–H9, E7, E8, E14–E18, X5–X12.
- [x] 3.4 `KycDatasController` + views: drop phone, masked contacts, channel choice, "Consent already on file", "Fetched from CKYC 1.0". Verify: E9, E16.
- [x] 3.5 Remove 1.0 CKYC methods from `KycVerify`; rewrite `features/misc/ckyc_kra*.feature` CKYC steps to `CkycFake`. Verify: those features green.
- [x] 3.6 Write `features/misc/ckyc_lookup.feature` (H4–H12, E7–E20, X5–X12) and lookup rows of `features/security/ckyc_access.feature` (X23).
- [x] 3.7 UI review: OTP screen, choose screen, Compare beside current versions. (Reviewed in headless Chromium 2026-12-02. Fixed: flash repeated the card (contacts, record count); the banner now only names the record found. Card title icons spaced.)
- [x] 3.8 N+1 check under Prosopite for the lookup and ckyc_kra features.
- [x] 3.9 Green run of `ckyc_lookup`, `ckyc_kra*`, `security/ckyc_access` before phase 4.

## 4. Consent fallbacks

- [x] 4.1 Consent form templates + `Ckyc::ConsentDocuments` (generate, e-sign) + `send_consent_form` action. Verify: H14, E21.
- [x] 4.2 `signature_completed` hook → `CkycConsentDownloadJob` (re-initiate when expired). Verify: H15, E23.
- [x] 4.3 "Use uploaded form" path. Verify: E22.
- [x] 4.4 Face capture Stimulus + `face_auth` action + policy. Verify: H13, X13, X14, X27.
- [x] 4.5 Write `features/misc/ckyc_consent_fallbacks.feature` (H13–H15, E21–E23, X13–X14) + X27 in security feature.
- [x] 4.6 UI review: consent step beside OTP screen. (Reviewed in headless Chromium 2026-12-02 (fund and investor views). Fixed: flash repeated the no-contacts explanation. Live camera capture still needs a real device check: task 8.8.)
- [x] 4.7 N+1 check under Prosopite. (Only hit: the existing WithFolder folder walk when the first document is attached to a KYC.)
- [x] 4.8 Green run before phase 5.

## 5. Registration details

- [x] 5.1 `CkycDistrict` + `ckyc:import_districts` rake (dry run default, `EXECUTE=1`). Verify: rake prints counts.
- [x] 5.2 Verifying officers. Verify: H18. (Now the fund's users tagged `CkycOfficer` — task 9.10, A5, A31.)
- [x] 5.3 `Ckyc::RegistrationDetails` (fields, pre-fill order, validation, one-pass errors). Verify: H16, H17, E24–E29, E31.
- [x] 5.4 `ckyc_details` form + routes. Verify: E28, E30.
- [x] 5.5 Write `features/misc/ckyc_registration_details.feature` (H16–H18, E24–E31).
- [x] 5.6 UI review: form beside a FormCard form. (Reviewed in headless Chromium 2026-12-02: grouped sections, pre-filled, "Ready to register" banner; no change needed beyond title icon spacing.)
- [x] 5.7 N+1 check under Prosopite.
- [x] 5.8 Green run before phase 6.

## 6. Register and track

- [x] 6.1 `CkycSubmission` + status map + `apply_digio_status!`. Verify: E36, E37, E40.
- [x] 6.2 `Ckyc::RegistrationPayload` (JSON + files + undertaking + declaration, size check). Verify: E38, X16.
- [x] 6.3 `Ckyc::Submit` + `CkycSubmitJob` (lock, retries, "already in processing"). Verify: H20, E34, X17, X19.
- [x] 6.4 `CkycStatusPollJob` + schedule. Verify: H21, X15.
- [x] 6.5 CKYC panel, register action, resubmit, list column + filter, notifier. Verify: H19, H22, H23, H27–H29, E32, E33, E35, E39, E45–E48, X18.
- [x] 6.6 Write `features/misc/ckyc_registration.feature` + X24–X26, X28 in security feature. (X24 is a decision: phase 7.)
- [x] 6.7 UI review: panel beside `_bank_verification`; list column. (Reviewed in headless Chromium 2026-12-02: card sits between Contact & Banking and Other Details in the same style; list column fine. Fixed: "Sent Dec 02" → app date format.)
- [x] 6.8 N+1 check under Prosopite (KYC list).
- [x] 6.9 Green run before phase 7.

## 7. Possible duplicates and updates

- [x] 7.1 Matches fetch on AWAITING_DECISION + `CkycSubmissionsController#matches/decide` + `Ckyc::DecideMatch`. Verify: H24, H25, E41, X20–X22.
- [x] 7.2 `CkycDecisionExpiryJob`. Verify: E42.
- [x] 7.3 Update flow + `Ckyc::KycDiff`. Verify: H26, E43, E44.
- [x] 7.4 Write `features/misc/ckyc_duplicates_updates.feature`.
- [x] 7.5 UI review: matches page beside choose_ckyc_record. (Reviewed in headless Chromium 2026-12-02. Fixed: the fund's own applicant is now the first row to compare with; photos enlarged to 112px; update confirmation now shows each KYC's differing values side by side, the one sent highlighted.)
- [x] 7.6 N+1 check under Prosopite.
- [x] 7.7 Green run before phase 8.

## 8. Hosting and go-live

- [ ] 8.1 IRM-Infra: `ckyc_host` (EC2, EIP, SG, Postgres, S3, SQS) + `ckyc/provision_fund.sh`. Verify: `pulumi preview`. (IRM-Infra branch `ckyc-2-0-digio`: `ckyc_host.py` opt-in + `ckyc/provision_fund.sh`; `pulumi preview` NOT run — needs stack AWS credentials. Code done; open until the preview is checked.)
- [x] 8.2 Runbook `docs/operations/ckyc_host_runbook.md`.
- [x] 8.3 `post_deploy_steps/ckyc-2-0-digio.md` from design › Post-deploy steps.
- [x] 8.4 User guide `docs/user_guides/` page for CKYC lookup and registration; release note. (`docs/user_guides/ckyc_user_guide.md`, `docs/release_notes/V9.3.17.md` — renumber at release if taken.)
- [x] 8.5 UI review: no new screens.
- [x] 8.6 N+1 check: none.
- [x] 8.7 Green run of all ckyc features together. (238 scenarios with the touched security features; 170 in `features/misc/ckyc_*` + `features/security/ckyc_access.feature` after task 9.5.)
- [ ] 8.8 Live photo on a real phone and laptop (staging test plan B5): the camera opens, the photo is sent, CERSAI accepts it.
- [ ] 8.9 Confirm in Digio UAT and update the code or design if different (staging test plan Part 5): SUCCESS carries `ckyc_no` (A52); the "no changes" wording (A46); sizes after Digio's compression (A37); the API login used for possible duplicates (A18); the "no record" wording the connection test relies on (E51); the undertaking and declaration (A36); the 15-day search key (A39); the confirm-match status (A44).
- [ ] 8.10 Ops alert when status polling keeps failing for a connection, and a cap or alert for submissions polled for days (E54, X31). Today the poll only logs a warning.
- [ ] 8.11 Digio re-issues the UAT credentials (the first set was shared insecurely); needed before 1.1 and 8.9.

## 9. Whole-change checks

- [x] 9.1 Coverage: every H/E/X ID has exactly one `# <ID> —` scenario. (114 IDs incl. X29–X31 and E49–E54; E52 has two scenarios, one per side of the 1.0/2.0 rule.)
- [x] 9.2 Security checklist: each of the 24 rows in design.md's Security table verified. (Gaps found and fixed: submission attr_readonly, audited, CKYC paid-call throttle, PII filters + dev scrubber, district picker innerHTML, `back_to` X29. See A49, A50.)
- [x] 9.3 Brakeman + bundler-audit clean. (bundler-audit clean; no Brakeman warning from this change — the one left in a changed file, `investor_kycs_controller.rb:235` `constantize`, predates it.)
- [x] 9.4 `bundle exec rubocop` clean on changed files. (Clean on every line this change touched; older offenses in touched files and generated schema files left as they were.)
- [x] 9.5 Code review fixes (2026-12-03): 1.0 rows kept until a usable 2.0 connection (E52, A51); a 1.0 OTP row asks for a new lookup (E53); connection status resets on an environment change (E50); UAT on staging (E49, A53); the connection test accepts more "not found" wordings (E51); SUCCESS without a number keeps polling (E54, A52); any send error counts as an attempt (X30); poll survives an unusable connection (X31); district list narrowed by pincode alone (E28); "Sending to CKYC" shown before the first send; a clearer size message (X16).
- [x] 9.6 Second code review fixes (2026-12-03): foreign tax ids get no identity (X32); KYCs saved before the release can register, plus the `ckyc:link_identities` backfill (E55); matches page writes to the primary on a GET (X33); any 4xx counts as a refusal for registrations and decisions (X34, X35); rejected/failed win over a confirm-match flag (E56); cleared details stay cleared (E57); Aadhaar kept as last 4 digits (E58); JPG/PDF/TIFF only (X36); stale search references dropped (E59); a 1.0 record stays until 2.0 replaces it (E60). Each new scenario fails without its fix. (123 IDs; 183 CKYC scenarios.)
- [x] 9.7 Review of the 9.6 fixes (2026-12-03): a matched record's number isn't given to a rejected person (E56); details saved before a lookup still pre-fill, only fields emptied on purpose stay empty (E61); a refused registration search changes nothing (X37); only reference refusals drop a kept reference (E62); a 4xx that isn't JSON is a refusal (X38); file types checked again when sending (X39); the panel explains a foreign tax id (X40); the identity backfill skips a KYC with no fund; unused `ALLOWED_EXTENSIONS` removed. (131 IDs; 190 CKYC scenarios.)
- [x] 9.8 Found on staging (2026-12-03): when CERSAI refuses Digio's login, Digio answers success false with "search_results": null. Test connection counted that as Connected, and a lookup said "No CKYC record was found" and marked the data Not Found. Both now treat it as a refusal (X41, X42). (133 IDs.)
- [x] 9.9 Key backup: `ckyc:keys:backup` / `ckyc:keys:restore` / `ckyc:keys:show` (`lib/tasks/support/ckyc_key_vault.rb`), encrypted with the environment's credentials key (H30, X43–X45, A58). Staging `testbank` backed up and checked against the host by SHA-256.
- [x] 9.10 Verifying officers are the fund's employees tagged `CkycOfficer` (details in `users.json_fields`), not a list in entity settings. Migration `20261203100000` moves any list entry matching exactly one active employee and drops `entity_settings.ckyc_officers`. Only a company admin sets the tag or details. E63, E64, X46–X48.
