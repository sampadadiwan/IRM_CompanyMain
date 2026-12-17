# add-support-assistant — the code copy (card ⑥): built per revision without security or sign-in code,
# scanned for secrets before it is used, three revisions kept.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H13, H14, E20–E22, X25, X26)
@support_assistant @ai
Feature: Support Assistant code copy

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H13, X26 — Happy path: the copy is current, has its symbol index, and holds no security or sign-in code
  Scenario: Build
    Then the code copy "test0001" is current
    And the copy "test0001" holds "symbols.json"
    And the copy "test0001" holds "app/packs/funds/models/capital_commitment.rb"
    And the copy "test0001" does not hold "app/packs/funds/policies/capital_commitment_policy.rb"
    And the copy "test0001" does not hold "config/initializers/devise.rb"
    And the copy "test0001" does not hold "app/packs/core/services/two_factor_verifier.rb"

  # E21 — Edge case: building the same revision again changes nothing
  Scenario: Same revision again
    When the code copy "test0001" is built
    Then the build says "unchanged"
    And the code copy "test0001" is current

  # E20 — Edge case: three copies are kept
  Scenario: Keep three
    When the code copy "test0002" is built
    And the code copy "test0003" is built
    And the code copy "test0004" is built
    Then the code copy "test0004" is current
    And the copies kept are "test0002, test0003, test0004"

  # X25 — Error case: a secret stops the copy; the old one stays current and super users are alerted
  Scenario: Secret committed
    Given a CapHive super user "Priya Nair"
    When the code copy "test0002" is built with a secret in "lib/fixture_report.rake"
    Then the build says "scan_failed"
    And the code copy "test0001" is current
    And CapHive super users are alerted "Support Assistant code copy for test0002 not published: secret found in lib/fixture_report.rake"

  # X65 — Edge case: an unquoted secret in a YAML file stops the copy (the New Relic licence key was one)
  Scenario: Unquoted YAML secret
    Given a CapHive super user "Priya Nair"
    When the code copy "test0002" is built with the YAML line "api_key: 9f8e7d6c5b4a39281706f5e4d3c2b1a0" in "config/fixture_service.yml"
    Then the build says "scan_failed"
    And the code copy "test0001" is current
    And CapHive super users are alerted "Support Assistant code copy for test0002 not published: secret found in config/fixture_service.yml"

  # E54 — Edge case: an unquoted YAML name that is a column, not a secret, does not stop the copy
  Scenario: Unquoted YAML identifier
    When the code copy "test0002" is built with the YAML line "foreign_key: aggregate_portfolio_investment_id" in "config/fixture_service.yml"
    Then the code copy "test0002" is current

  # E22 — Edge case: every security-named file in the real tree is left out or reviewed as harmless
  Scenario: Security-named files are reviewed
    Then every security-named file in the app is left out of the copy or listed as not security code

  # X66 — Edge case: sign-in code, request guards and server-address docs are absent from a copy of the real tree
  Scenario: Sign-in code and server addresses left out
    Then a copy of this repository's working tree does not hold:
      | path                                                                    | kind                   |
      | app/packs/core/users/services/cross_site_trust.rb                       | sign-in between sites  |
      | app/packs/core/users/services/cross_site_link.rb                        | sign-in between sites  |
      | app/packs/core/users/services/cross_site_rejection.rb                   | sign-in between sites  |
      | app/packs/core/users/services/cross_instance_login.md                   | sign-in between sites  |
      | app/packs/core/users/jobs/cross_site_trust_check_job.rb                 | sign-in between sites  |
      | app/packs/core/users/controllers/users_sync_controller.rb               | sign-in between sites  |
      | app/packs/core/users/services/sync_api_client.rb                        | sign-in between sites  |
      | app/packs/core/users/services/user_sync_envelope_builder.rb             | sign-in between sites  |
      | app/packs/core/mobile/services/mobile_sign_in.rb                        | mobile sign-in         |
      | app/packs/core/workflow_templates/services/workflow_magic_link_verify.rb | magic links           |
      | app/packs/core/workflow_templates/services/workflow_magic_link_action.rb | magic links           |
      | app/packs/integrations/webhook/services/webhook_signature.rb             | inbound checks        |
      | app/packs/integrations/capture/services/integration_inbound_rate_limit.rb | inbound checks       |
      | app/packs/core/email_deliverability/controllers/ses_notifications_controller.rb | inbound checks |
      | app/packs/misc/incoming_emails/controllers/incoming_emails_controller.rb | inbound checks        |
      | lib/middleware/host_allowlist.rb                                         | request guards        |
      | config/initializers/csrf_switches.rb                                     | request guards        |
      | config/initializers/rack_params.rb                                       | request guards        |
      | docs/modules/accounting/fund_ledger_demo_fund.md                         | server addresses      |
      | docs/modules/investors/ckyc_2_0_onboarding_exponentia.md                 | server addresses      |
      | docs/modules/investors/ckyc_2_0_fund_onboarding.md                       | server addresses      |
      | config/ckyc/exponentia/hosts.yml                                         | server addresses      |
      | app/packs/core/entities/models/concerns/entity_setting_dev_password_reset.rb | default sign-in details |
    And that copy holds "app/packs/core/entities/models/entity_setting.rb" without "root_emails"
    And that copy holds "app/packs/core/documents/models/e_signature.rb"
    And that copy holds "docs/user_guides/esigning_user_guide.md"

  # X67 — Edge case: a new file that verifies a signature is dropped by its content, whatever its name
  Scenario: Security code found by content
    When the code copy "test0002" is built with "expected = OpenSSL::HMAC.hexdigest('SHA256', key, body)" in "app/packs/funds/services/fixture_callback.rb"
    Then the code copy "test0002" is current
    And the copy "test0002" does not hold "app/packs/funds/services/fixture_callback.rb"
    And the copy "test0002" holds "app/packs/funds/models/capital_commitment.rb"

  # H14 — Happy path: the Support Console's copy keeps its own rules (policies and sign-in code stay in it)
  Scenario: Support Console copy unchanged
    Then the Support Console's exclusions leave policies in its copy

  # X53 — Error case: this repository's own committed code builds a copy that passes the secret scan
  # (otherwise every deploy would keep the previous copy) and holds no security or sign-in code
  Scenario: The real code builds clean
    Then a copy of this repository's committed code passes the secret scan without security code

  # S-3, review finding 7 — Happy path: the infrastructure and schedule files are not in the copy; what stands in
  # for the schedule is a generated list of business jobs and when they run, built from the revision's own sidekiq
  # initializer (not Redis, which at deploy still holds the previous release's jobs)
  Scenario: Dropped files are absent and the jobs list is generated
    When the code copy "test0005" is built
    Then the build says "published"
    And the copy "test0005" does not hold "config/puma.rb"
    And the copy "test0005" does not hold "config/initializers/sidekiq.rb"
    And the copy "test0005" holds "config/support_assistant/scheduled_jobs.md"
    And the copy "test0005" lists 2 scheduled jobs, each with its timing
    And the copy "test0005" file "config/support_assistant/scheduled_jobs.md" shows "FixtureReminderJob — every 15 minutes"
    And the copy "test0005" file "config/support_assistant/scheduled_jobs.md" shows "FixtureRemittanceStatusJob — every day at"

  # S-3 — Not allowed: no ops job (the S3 check, the backup check), no command and no path in the list
  Scenario: The jobs list holds no ops job, command or path
    When the code copy "test0005" is built
    Then the copy "test0005" file "config/support_assistant/scheduled_jobs.md" does not show "S3CheckJob"
    And the copy "test0005" file "config/support_assistant/scheduled_jobs.md" does not show "DbBackupFreshnessJob"
    And the copy "test0005" file "config/support_assistant/scheduled_jobs.md" does not show "rake"
    And the copy "test0005" file "config/support_assistant/scheduled_jobs.md" does not show "/var/backups"

  # Round-2 finding 4 — Not allowed: the replay of the revision's initializer never reaches the real Sidekiq, never runs
  # a block other than a capsule's, and a ScriptError does not fail the build
  Scenario Outline: The jobs-list replay stays inside its stubs
    When the jobs list is replayed from an initializer that "<initializer>"
    Then the replayed jobs list is "<jobs>"

    Examples:
      | initializer                   | jobs |
      | names ::Sidekiq               |      |
      | raises a NotImplementedError  |      |
      | runs a block of its own       | Y    |
