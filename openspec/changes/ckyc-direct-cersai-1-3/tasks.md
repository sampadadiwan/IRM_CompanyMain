# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

> **Every Cucumber run:** one worker, a fresh `TEST_ENV_NUMBER=$RANDOM`, the test schema preloaded
> with the same number (`RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema`), and
> Redis up on 6379. Wait on the run's PID (`cmd & p=$!; wait $p`). Logs go to `tmp/`.

> **Traceability:** every new scenario's name starts with its ID (`Scenario: H18 Golden signature`);
> feature and step files carry no comments. Code comments name the IDs whose path runs through them.
> No CERSAI, FI code, key or IP of a real client goes into the repo.

> **Direct only:** no route field or switch. Digio's code (`KycVerify`'s `api_*` helpers,
> `DigioCkycV1Fake`) stays in the repository, unused by CKYC 1.0 lookups. Nothing is deleted.

## 1. Seal and open (business-rules § 3, H and E rows)

- [x] 1.1 Pin the v1.3 wire format. From CERSAI's Secured Search and Secured Download v1.3 documents
      (local copies only, not committed), write down the endpoint paths, the request and response tag
      names, the auth-factor codes and the date/time format. Put them in a table under lld.md ›
      External Integrations, headed "Changed during the build". Verify: every tag `Request` and
      `Translator` will use is in the table.
- [x] 1.2 Copy `docs/operations/ckyc_1_3_digio/Cersai_pub_{uat,prod}.cer` to
      `config/ckyc/cersai_{uat,live}.cer` and add `Ckyc::Cersai::Registry` (lld Method Contracts ›
      Registry; design D6). Verify: `bin/rails runner 'p Ckyc::Cersai::Registry.for("live").certificate.not_after'`
      prints 24 Sep 2027.
- [x] 1.3 Make the test fixtures in `features/support/cersai_ckyc_fixtures/`:
      - test key pairs `acme-test`, `stray-test` and `cersai-test`;
      - the fixed search request (lld Test Plumbing) and its golden `SignatureValue` from `xmlsec1 --sign`;
      - a README with the exact commands.
      Verify: `xmlsec1 --verify` accepts the golden signed file.
- [x] 1.4 Add `Ckyc::Cersai::XmlSignature` with `sign` / `verify` for the one profile (lld External
      Integrations › Signature profile; design D4). Comments name H18, H19, E33. Verify: signing the
      fixed request reproduces the golden `SignatureValue`, and `xmlsec1 --verify` accepts our output.
- [x] 1.5 Add `Ckyc::Cersai::Envelope` with `seal` / `open` and the `CIPHER` constant (design D10;
      lld Method Contracts › Envelope). Comments name H20, E30. Verify: `seal` then `open` with the
      cersai-test key gives back the same PID.
- [x] 1.6 Add `Ckyc::Cersai::Request.build` for the 5 operations (design card ④ tables), with IST
      time (E31) and Nokogiri builder escaping (E32). Verify: each operation's XML has the tags from
      1.1's table.
- [x] 1.7 Add `Ckyc::Cersai::Response.read` following card ⑦'s decision flow (design D8), with
      `RegistryUnavailable#reason`. Comments name H21, X27, X29, X30. Verify: the four answer kinds in
      card ⑦ give `pid_doc`, `error_text` or `RegistryUnavailable` with the right reason.
- [x] 1.8 Write `features/support/cersai_ckyc_fake.rb` (lld Test Plumbing). It verifies our
      signature, decrypts the PID, and answers signed and encrypted. It also has switches for
      unsigned, wrong-signer and wrong-recipient answers, and the scripted answers
      `DigioCkycV1Fake` offers today (one record, several, none, wrong OTP, expired, resend limits,
      mobile mismatch). Verify: it refuses a request with one byte changed after signing.
- [x] 1.9 Write `features/kyc/ckyc_direct_envelope.feature` covering H18–H21 and E30–E33.
- [x] 1.10 UI review: no screens changed in this phase.
- [x] 1.11 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/ckyc_direct_envelope.feature`,
      then read `log/prosopite.log` (truncate first, never commit). Expect no queries from this
      phase's code.
- [x] 1.12 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/ckyc_direct_envelope.feature`
      and `bundle exec rubocop` on the new files; confirm both are green before starting phase 2.

## 2. Connection and its test (business-rules § 1, X28, E41, § 6 access rows)

- [x] 2.1 Add the migration on `ckyc_connections`: `signing_private_key`, `request_number`
      (not null, default 0), `setup_alerted_on`, and `service_url` / `api_client_id` made nullable
      (lld Schema Detail). Update `db/schema.rb` and `db/schema_test.rb`. Verify: migrate, roll back
      and migrate again on dev. `down` refuses while a row has no service URL or API login.
- [x] 2.2 Change `CkycConnection` (lld Method Contracts › CkycConnection; design D1, D3, D7, D9):
      - `encrypts :signing_private_key` and the blank-keeps setter with CRLF normalising;
      - drop the presence rules for `service_url`, `api_client_id`, `api_client_secret`; keep
        `service_url_allowed` when a URL is present;
      - key and certificate presence, key/cert match, unreadable key, expired certificate;
      - `usable?` also requires a signing key;
      - `signing_key`, `next_request_number!` (never reset, wraps after 99,999,999), `claim_setup_alert!`;
      - reset triggers on key, certificate and environment, `audited except:` additions, security
        event `change: "signing_key"`.

      Verify: on dev, a connection with test keys and no service URL saves, and a mismatched pair is
      refused.
- [x] 2.3 Add a test signing key and certificate to the `:ckyc_connection` factory, so the existing
      CKYC 1.0 features keep a usable connection (E9). Verify: `features/kyc/ckyc_1_0_lookup.feature`
      is still green, still on Digio's fake at this point.
- [x] 2.4 Update `CkycConnectionDashboard`: `signing_private_key` as `WriteOnlySecretField` on the
      form and show page; the Digio fields stay, no longer required (design card ① build notes; lld
      Controllers). Verify: in the browser, the form saves with only environment, key and certificate.
- [x] 2.5 Secrets and events (lld Security Detail items 20, 21):
      - add `signing_private_key` to `filter_parameter_logging.rb`;
      - add it to `DevPiiScrubber` as `:empty`;
      - add the catalogue text for `change: "signing_key"`.
      Verify: a save logs `[FILTERED]` for the key.
- [x] 2.6 Add `Ckyc::Cersai::Transport` (proxy from `CKYC_EGRESS_PROXY`, TLS 1.3, `KycVerify::TIMEOUTS`,
      no retries), `Ckyc::Cersai::Refusal` and `Translator.search` (design cards ⑤ and ⑧; lld
      External Integrations). Verify: a search against the fake returns the v1-shaped search hash.
- [x] 2.7 Add `Ckyc::Cersai::Gateway#search` and `#last_exchange` (lld Method Contracts › Gateway).
      Verify: two searches against the fake carry `00000001` and `00000002`.
- [x] 2.8 Point `Ckyc::ConnectionTest` at `Gateway#search` in place of `Ckyc::Client`, with the spec
      messages per refusal kind and the two `RegistryUnavailable` messages (lld Error Mapping).
      Comments name H2, H3, X8–X13, X28, X32. Verify: Test connection against the fake shows
      "Connected".
- [x] 2.9 Write the phase's features:
      - `features/kyc/ckyc_direct_connection.feature`: H1–H5, E1–E9, X1–X13, X28 and E41;
      - `features/security/ckyc_connection_access.feature`: X36, X38, X39, X40.
- [x] 2.10 UI review: screenshot the connection form and show page beside the other Administrate
      admin pages (design *Screen standards*). Fix any difference.
- [x] 2.11 N+1 check: run both features with `PROSOPITE=1` and read `log/prosopite.log`. Fix every
      N+1 in this change's code.
- [x] 2.12 Run `features/kyc/ckyc_direct_connection.feature`, `features/security/ckyc_connection_access.feature`,
      `features/kyc/ckyc_direct_envelope.feature` and the existing `features/kyc/ckyc_1_0_lookup.feature`
      green, one at a time. Also run rubocop on the changed files. Confirm all are green before
      starting phase 3.

## 3. Lookup (business-rules § 2, § 5, X27 X29 X30, X37, E42; existing CKYC 1.0 features)

- [x] 3.1 Add `Gateway#request_otp`, `#validate_otp`, `#resend_otp` and `#download_business`
      (design card ③ table, D7: validate and resend repeat the download's number). Verify: against
      the fake, ValidateOTP carries the download's `00000042`.
- [x] 3.2 Add `Translator.otp` and `.download` (design card ⑧ tables):
      - state codes through `CkycDistrict.state_name`;
      - `IN` → India, other codes kept;
      - image details;
      - no mobile line when the search has none.
      Verify: `Ckyc::Record` reads a translated download without errors.
- [x] 3.3 Change `KycVerify` (lld Method Contracts › KycVerify):
      - add `CkycSetupRefused`;
      - the 5 CKYC 1.0 methods call the gateway, with no Digio call; leave the `api_*` helpers in place;
      - `store_kyc_data` writes the gateway's `last_exchange`, with no XML, keys or signatures.
      Comments name H7, H15, H16. Verify: a fake lookup's call log contains no `Signature` element and
      no session key.
- [x] 3.4 Change `CkycKraService` (design card ② and D9; lld Error Mapping):
      - add `CKYC_SETUP_REFUSED`;
      - add the `CkycSetupRefused` branch in `unexpected_failure`;
      - `claim_setup_alert!`, then `CkycOpsMailer#setup_refused.deliver_later`.
      Comments name H13, E24, E25, X25. Verify: two refusals on dev send one email.
- [x] 3.5 Add `CkycOpsMailer#setup_refused` and its view (design Notifications): fund, step, kind,
      CERSAI text, no PAN, date via `I18n.l(…, format: :email)`. Verify: the mailer preview shows no
      PAN or investor name.
- [x] 3.6 Move the existing CKYC 1.0 features onto `CersaiCkycFake` (business-rules › Existing
      CKYC 1.0 scenarios; lld Test Plumbing):
      - `features/kyc/ckyc_1_0_lookup.feature`, `ckyc_1_0_robustness.feature` and the CKYC rows of
        `ckyc_kra_errors.feature`: re-point their "CKYC answers …" steps and the
        `allow_any_instance_of(KycVerify)` stubs at the CERSAI fake; keep scenario wording and IDs;
      - remove the 4 Digio-wire scenarios ("Sample requests", "Fund's own CKYC service",
        "Download only", "Digio's own 90 s rule"), each replaced by H8, H7, H15 and X21;
      - leave `features/support/digio_ckyc_v1.rb` in place.
      Verify: each feature is green, with 4 fewer scenarios in total than before.
- [x] 3.7 Write the phase's features:
      - `features/kyc/ckyc_direct_lookup.feature`: H6–H17, E10–E29, X14–X26, X27, X29, X30 and E42;
      - `features/kyc/ckyc_direct_transport.feature`: E38–E40, X32–X35;
      - add X37 to `features/security/ckyc_connection_access.feature`.
- [x] 3.8 UI review: no screens changed. Confirm the setup message shows in the same place and
      style as the other CKYC failure messages on the CKYC step.
- [x] 3.9 N+1 check: run the phase's features with `PROSOPITE=1` and fix every N+1 in this change's
      code. Assert the E42 budget.
- [x] 3.10 Run these green, one at a time, plus rubocop on the changed files, before starting
      phase 4:
      - the phase's features;
      - the ported features (`ckyc_1_0_lookup`, `ckyc_1_0_robustness`, `ckyc_kra_errors`);
      - the earlier phases' features.

## 4. Certificates and expiry (business-rules § 4)

- [x] 4.1 Extend `CkycCertificateExpiryJob` with CERSAI's certificate (lld Background Jobs): the
      `expiry_alerts["cersai"]` memo on every connection, one email naming all funds with a
      connection, and an unreadable file logged without stopping the fund alerts. Comments name
      H22, E35–E37, X31. Verify: on dev, travelling to 25 Aug 2027 and running the job sends one
      email.
- [x] 4.2 Add `CkycOpsMailer#cersai_certificate_expiring` and its view (design Notifications).
      Verify: the preview shows "Sep 24, 2027" and both fund names.
- [x] 4.3 Check that `#certificate` serves only `used_certificates` and never the key (E34). Change
      it only if needed. Verify: a request for `signing_private_key` gets a 404.
- [x] 4.4 Extend `features/kyc/ckyc_1_0_certificate_expiry.feature` with H22–H24, E34–E37 and X31.
- [x] 4.5 UI review: no screens changed. The certificate row on the show page is the existing one.
- [x] 4.6 N+1 check: run the feature with `PROSOPITE=1`. The job preloads entities.
- [x] 4.7 Run `features/kyc/ckyc_1_0_certificate_expiry.feature` green before starting phase 5.

## 5. Testbed proof (needs the user's go-ahead; the user or ops run every server change)

- [ ] 5.1 Ask the user to have ops run the post-deploy steps `proxy-install` … `clock-tls` on
      staging_in, and to confirm the staging CKYC host's IP and the test fund's certificate are
      approved on CERSAI's testbed. Verify: `proxy-check` gives the results in design ›
      Post-deploy steps.
- [ ] 5.2 On staging, ops add the test fund's signing key and certificate to its connection (UAT),
      then Test connection. Record the answers to Open questions 1–3 under design.md "Changed during
      the build": the certificate type, the AES mode, and whether CERSAI signs its error answers.
      Correct D8, D10 or the risks if the answers differ. Verify: the status is "Connected" on the
      testbed.
- [ ] 5.3 Run one full testbed lookup with CERSAI's published test data. If CERSAI's tags differ
      from 1.1's table, update the `Translator` mapping and the fake to match, using test data only.
      Verify: the comparison screen shows the test record's fields.
- [ ] 5.4 UI review: no screens changed in this phase.
- [ ] 5.5 N+1 check: no new code paths since phase 4, unless 5.3 changed some. In that case, re-run
      the phase 3 features with `PROSOPITE=1`.
- [ ] 5.6 Re-run every feature from phases 1–4 and the ported CKYC 1.0 features green, one at a
      time, before the whole-change checks.

## 6. Whole-change checks

- [x] 6.1 Coverage: business-rules.md has 106 IDs (H1–H24, E1–E42, X1–X40). Each has exactly one
      scenario in features/ whose name starts with the ID, and every such scenario has a row. The ported
      CKYC 1.0 scenarios pass, and the 4 replaced Digio-wire scenarios are gone.
- [x] 6.2 Security checklist: confirm each of the 24 rows in design.md's Security table is
      implemented as written and its test is green, or that its `N/A — <reason>` still holds. Run
      `bundle exec brakeman` and `bundle exec bundle-audit check --update`, and confirm both are
      clean for the change (docs/security/feature_security_checklist.md).
- [x] 6.3 Post-deploy steps: write `post_deploy_steps/ckyc-direct-cersai-1-3.md` from design.md's
      *Post-deploy steps*, with sections `production_in` (including `connect-fund` for every fund
      with a CKYC connection), `staging_in`, `production_us` (None) and `all`. Use placeholders such
      as `<private-ip>`, never real addresses. Run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 6.4 Run `bundle exec rubocop` on every changed Ruby file (including `IRM/RelationBlankPresent`)
      and confirm it is clean.
- [x] 6.5 Confirm the diff deletes no Digio code (`KycVerify`'s `api_*` helpers,
      `features/support/digio_ckyc_v1.rb`) and adds no client registration details (legal name,
      FI/region/branch codes, admin names, real IPs).
- [ ] 6.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the
      sign-off.

## 7. Added after the build

- [x] 7.1 Log each CERSAI request and answer (`Ckyc::Cersai::ExchangeLog`), OTP masked, photos left out;
      `CKYC_LOG_EXCHANGES=false` switches it off.
- [x] 7.2 CKYC 1.0 OTP download uses only the request number saved on that KYC's own record, never a posted one.
- [x] 7.3 tinyproxy check: `bin/rails ckyc:proxy:check` and `CkycProxyCheckJob` every 5 minutes, emailing ops
      after two failures in a row and again on recovery.

## 8. Later

- [ ] 8.1 Remove all Digio-related CKYC fields from the CKYC connection: service URL, API client ID, API client
      secret, RE ID, branch code, region code, encryption certificate and mTLS certificate (admin form, show page,
      list, validations, then the columns). Direct lookups use only the entity's FI code, the environment, the signing
      key and the signing certificate. CKYC 2.0 code still reads some of them, so it goes or changes in the same piece
      of work.
- [ ] 8.2 Remove the CERSAI request and answer logging (`Ckyc::Cersai::ExchangeLog`) once everything has worked on
      production for a week. It stays on in production until then. It writes investor data (PAN, date of birth, address,
      mobile, CKYC number) to the Rails log; `CKYC_LOG_EXCHANGES=false` switches it off sooner without a code change.
