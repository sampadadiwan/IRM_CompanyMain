@integrations
Feature: Your Slack app — each firm's own Slack app
  A firm creates its own Slack app from CapHive's description and saves the app's keys; Slack needs no
  setup per region. Worked examples: openspec/changes/slack-firm-owned-app/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H1 — Happy path: the description, its link and its download name the firm's own address
  @integration_stubs @rack_test
  Scenario: H1 Description for the firm's own app
    When I open Your Slack app
    Then the Create app in Slack link opens Slack's create-app page with the description
    And the description sends Slack's requests to my firm's address and the sign-in back to CapHive
    When I download the Slack app description
    Then the download is the same description, named "caphive-slack-app.yaml"
    When I open Your Slack app
    Then the description names the same address as before

  # H2 — Happy path: the keys are saved, shown masked, encrypted and recorded
  @integration_stubs @rack_test
  Scenario: H2 Keys saved
    When I save valid Slack app details
    Then I should see "Slack app details saved. Next: connect a channel."
    And the Slack app keys show "Client ID 4829301746.7712093384 · Client Secret •••• · Signing Secret ••••"
    And the Slack app keys show "saved by Meera Shah on"
    And neither Slack secret appears in the page source
    And the Slack secrets are stored encrypted
    And a security event "integration.slack_app_saved" is recorded

  # E1 — Edge case: another app's Client ID is accepted once no channel uses the app; the workspace is cleared
  @integration_stubs @rack_test
  Scenario: E1 Different Client ID without channels
    Given my firm has saved Slack app details
    And my firm's Slack app is fixed to the workspace "T0ALPHA" "Alpha Capital"
    When I save Client ID "1111111111.2222222222" with new secrets
    Then I should see "Slack app details saved. Next: connect a channel."
    And my firm's Slack app has Client ID "1111111111.2222222222"
    And my firm's Slack app has no workspace

  # E2 — Edge case: blank secrets keep the saved ones
  @integration_stubs @rack_test
  Scenario: E2 Blank secrets on replace
    Given my firm has saved Slack app details
    When I save the Slack app details "4829301746.7712093384", "", ""
    Then I should see "Nothing changed: the Slack app details are as saved."
    And my firm's Slack app secrets are unchanged

  # E3 — Edge case: the description is shown as text, and its host is CapHive's even with a forged Host header
  @integration_stubs @rack_test
  Scenario: E3 Description escaped and on CapHive's host
    When I open Your Slack app with the Host header "evil.example.com"
    Then the description names the CapHive host, not "evil.example.com"
    And the page source shows the description's "note <investor>: <text>" as text

  # X1 — Error case: a key in the wrong format is refused under its field; nothing is saved
  @integration_stubs @rack_test
  Scenario: X1 Wrong format
    When I save the Slack app details "4829301746.7712093384", "abcdefghij0123456789", "8e1f4a7c0d3b6e9f2a5c8d1e4b7a0f3c"
    Then the field "slack_app_client_secret" says "Client Secret should be 32 letters and numbers — copy it from Basic Information › App Credentials in Slack."
    And my firm has no saved Slack app details

  # X3 — Error case: CapHive support signed in as the admin can't save keys
  @integration_stubs @rack_test
  Scenario: X3 Support signed in
    When CapHive support signed in as me saves Slack app details
    Then support is told "Slack app details can't be changed while CapHive support is signed in as you."
    And my firm has no saved Slack app details

  # X4 — Error case: another app's Client ID while a channel still uses the app
  @integration_stubs @rack_test
  Scenario: X4 Different Client ID with channels
    Given my firm has saved Slack app details
    And my entity has a Slack connection to "#fund-ops"
    When I save Client ID "1111111111.2222222222" with new secrets
    Then I should see "Disconnect your Slack channels before switching to a different Slack app."
    And my firm's Slack app has Client ID "4829301746.7712093384"
    And my firm's Slack app secrets are unchanged

  # X12 — Error case: no region Slack keys; Slack is still offered, through the firm's own app
  @integration_stubs @rack_test
  Scenario: X12 Catalogue without region keys
    Given Slack is not configured for this region
    When I open the Integrations page
    Then the Slack card shows "Set up your Slack app"
    And the Slack card does not show "Not set up in this region"
    Given my firm has saved Slack app details
    When I open the Integrations page
    Then the Slack card has a "Connect a channel" button
    And the Slack card has a "Your Slack app" link

  # E4 — Edge case: removing the app disconnects its channels (revoked at Slack) and deletes its keys
  @integration_stubs @rack_test
  Scenario: E4 Remove with two channels
    Given my firm has saved Slack app details
    And my entity has a Slack connection to "#fund-ops"
    And my entity also has a Slack connection to "#ir-team"
    And Slack accepts revoke requests for every channel
    When I open Your Slack app
    Then the remove confirmation reads "Remove your Slack app from CapHive? This disconnects 2 Slack channels and deletes the app's details from CapHive. Messages already posted stay in Slack."
    When I remove my Slack app
    Then I should see "Slack app removed. 2 channels disconnected."
    And the Slack connections "Slack · #fund-ops" and "Slack · #ir-team" are disconnected
    And Slack was asked to revoke 2 tokens
    And my firm has no Slack app
    And a security event "integration.slack_app_removed" is recorded

  # X5 — Error case: a direct Connect before the firm's app is set up is refused
  @integration_stubs @rack_test
  Scenario: X5 Connect without the firm's app
    Given my firm has not set up its Slack app
    When I post to "/integrations/slack/connect"
    Then I should see "Set up your Slack app first: Integrations › Slack › Set up."
    And my entity has 0 Slack connections
    And no sign-in was started


  # H3 — Happy path: replacing the Signing Secret clears the Saving check and is recorded
  @integration_stubs @rack_test
  Scenario: H3 Replace Signing Secret
    Given the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack verified a request from my firm's app at "10 Dec 2026 13:00"
    When I save the Slack app details "4829301746.7712093384", "", "0d9c8b7a6f5e4d3c2b1a0f9e8d7c6b5a"
    Then I should see "Slack app secrets replaced. Type /caphive help in Slack to check saving still works."
    And no Slack app has a check time
    And the Saving check on Your Slack app reads "Saving from Slack: not checked yet. Type /caphive help in Slack to check."
    And a security event "integration.slack_app_secrets_replaced" is recorded

  # H5 — Happy path: /caphive help proves saving works, and the page says when
  @integration_stubs @rack_test
  Scenario: H5 Saving check working
    Given the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack knows the workspace's users
    When at "10 Dec 2026 14:02" Raj types "/caphive help"
    Then Raj is told privately "Save to CapHive"
    And the Saving check on Your Slack app reads "Saving from Slack: working · checked 10 Dec 2026 14:02"

  # E5 — Edge case: before any request the check says so, on the page and on the Capture tab
  @integration_stubs @rack_test
  Scenario: E5 Not checked yet
    Given the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    Then the Saving check on Your Slack app reads "Saving from Slack: not checked yet. Type /caphive help in Slack to check."
    And the Saving check on the Capture tab of "Slack · #fund-ops" reads "Saving from Slack: not checked yet. Type /caphive help in Slack to check."

  # H12 — Happy path: saving from Slack starts off; the page says so and links each channel to its Capture tab
  @integration_stubs @rack_test
  Scenario: H12 Saving off until switched on
    Given the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And capture is switched off for "Slack · #fund-ops"
    When I open Your Slack app
    Then I should see "Saving from Slack starts switched off. Switch it on for a channel above (its Capture tab), then check."
    And Your Slack app says saving from Slack is off for "Slack · #fund-ops", linking to its Capture tab
    When saving from Slack is switched on for "Slack · #fund-ops"
    And I open Your Slack app
    Then Your Slack app says saving from Slack is on for "Slack · #fund-ops"

  # E6 — Edge case: a failed request after a working one shows the warning
  @integration_stubs @rack_test
  Scenario: E6 Failing after working
    Given the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack verified a request from my firm's app at "10 Dec 2026 13:00"
    When at "10 Dec 2026 14:02" a Slack command signed with a wrong secret arrives at my firm's address
    Then the inbound answer is 401
    And the Saving check on Your Slack app reads "Slack's last request couldn't be verified (10 Dec 2026 14:02). The Signing Secret saved here is probably wrong — replace it."
    And the Saving check on the Capture tab of "Slack · #fund-ops" reads "Slack's last request couldn't be verified (10 Dec 2026 14:02). The Signing Secret saved here is probably wrong — replace it."

  # E7 — Edge case: many requests write the check time at most once a minute
  @integration_stubs @rack_test
  Scenario: E7 Throttled check time
    Given the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack knows the workspace's users
    When 20 Slack commands from my firm's app arrive within 30 seconds, from "10 Dec 2026 14:02"
    Then the inbound answer is 200
    And my firm's Slack app was last verified at "10 Dec 2026 14:02"
