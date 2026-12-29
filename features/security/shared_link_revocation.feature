@core @security @notification
Feature: Shared links stop working once the recipient loses access, and each kind of link has its own key
  WHY THIS FEATURE EXISTS
  The "Fill in KYC" link (30 days) and the "Fill KPI Report" link (15 days) used to check only the
  signature, the purpose, the model allow-list and that the email belongs to an active user. A link
  kept working after the firm removed that person's investor access (SG1). The links, the document
  share links and the workflow "Review & Respond" links were also all signed with the raw app
  secret, kept apart only by a purpose string (SG3).

  The fix: ApplicationRecord.find_by_signed_id_for_user also asks the record's
  shared_link_allowed_for?(user) (InvestorKyc, KpiReport), and each kind of link is signed with a key
  derived for it alone (Rails.application.message_verifier :shared_access / :doc_share /
  :workflow_magic_link), with the old raw-secret verifier kept as a fallback so links already in
  inboxes keep working until they expire.
  Design and worked examples: docs/security/privilege_login_as_signed_links_fixes.md (SG1, SG3)

  # ---- SG1 KYC and KPI links follow the recipient's access ---------------------------------------

  # SG1-X1 — Edge case: Ravi's assistant got the "Fill in KYC" link, then the firm removed her investor access; the link still opened Ravi's KYC and accepted edits
  @security @kyc_magic_link
  Scenario: SG1-X1 A KYC link stops working once the recipient's investor access is removed
    Given there is a user "first_name=FundAdmin" for an entity "name=Golden Angels;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=Ravi" with "1" users
    And there is a KYC for the investor with submission_status "not_sent"
    And the email queue is cleared
    And the fund admin sends the KYC form to the investor
    And the investor user's access to the investor is removed
    When the investor user opens the "Fill in KYC" link from their KYC email
    Then I should see "Your access to this KYC is switched off"
    And I should not see a "Save Draft" button

  # SG1-X2 — Edge case: a portfolio company contact the fund has since removed could still open and fill the KPI report from the emailed link
  @security @kpi_magic_link
  Scenario: SG1-X2 A KPI link stops working once the recipient's access to the portfolio company is removed
    Given there is a user "first_name=FundAdmin" for an entity "name=VentureFund;entity_type=Investment Fund"
    And the fund entity has KPIs enabled
    And there is an existing portfolio company "name=TestStartup;category=Portfolio Company"
    And the portfolio company has an approved portco user "first_name=PortCoUser"
    And the target KPIs are "Revenue, EBITDA, No. of orders, Total shareholders equity"
    And a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "shell_created" and period "Month"
    And the email queue is cleared
    And the fund sends the KPI report's upload request to the portfolio company
    And the portco user's access to the portfolio company is removed
    When the portco user opens the "Fill KPI Report" link from their KPI reminder email
    Then I should see "Your access to this KPI report is switched off"

  # SG1-H1 — Happy path: an investor who still has approved access opens the emailed KYC link, uploads the documents (direct upload) and submits
  @security @kyc_magic_link
  Scenario: SG1-H1 An entitled investor still fills in, uploads documents and submits the KYC from the emailed link
    Given there is a user "first_name=FundAdmin" for an entity "name=Golden Angels;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=Ravi" with "1" users
    And there is a KYC for the investor with submission_status "not_sent"
    And the email queue is cleared
    And the fund admin sends the KYC form to the investor
    When the investor user opens the "Fill in KYC" link from their KYC email
    Then I should see a "Save Draft" button
    Given I fill the kyc form
    And I click "Submit KYC" and confirm the dialog
    Then the investor kyc submission_status should be "completed"
    And I should see the kyc documents "Upload PAN / Tax ID,Upload Address Proof"

  # SG1-H1 — Happy path: a portfolio company contact who still has approved access opens the emailed KPI link, uploads the workbook (direct upload) and can submit
  @security @kpi_magic_link
  Scenario: SG1-H1 An entitled portfolio company contact still uploads the KPI workbook from the emailed link
    Given there is a user "first_name=FundAdmin" for an entity "name=VentureFund;entity_type=Investment Fund"
    And the fund entity has KPIs enabled
    And there is an existing portfolio company "name=TestStartup;category=Portfolio Company"
    And the portfolio company has an approved portco user "first_name=PortCoUser"
    And the target KPIs are "Revenue, EBITDA, No. of orders, Total shareholders equity"
    And a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "shell_created" and period "Month"
    And the email queue is cleared
    And the fund sends the KPI report's upload request to the portfolio company
    When the portco user opens the "Fill KPI Report" link from their KPI reminder email
    And I pick the sample KPI workbook "02_success_template_shape.xlsx" in the file picker
    Then the workbook check panel shows "No blocking errors"
    And the workbook check panel shows "4/4 KPIs"
    And I go to the "Additional Details" step of the KPI report wizard
    And the "Submit Report" button should be enabled

  # ---- SG3 each kind of link has its own signing key ------------------------------------------------

  # SG3-H1 — Happy path: a "Fill in KYC" link minted before the change (raw secret_key_base verifier) is still in the investor's inbox and still opens
  @security @kyc_magic_link
  Scenario: SG3-H1 A KYC link minted before the signing change still opens
    Given there is a user "first_name=FundAdmin" for an entity "name=Golden Angels;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=Ravi" with "1" users
    And there is a KYC for the investor with submission_status "link_sent"
    And the investor user has a KYC link minted before the signing change
    When the investor user opens that KYC link
    Then I should see a "Save Draft" button

  # SG3-H1 — Happy path: a document share link and a workflow "Review & Respond" link minted before the change (raw SECRET_KEY_BASE, SHA256) still open
  @security
  Scenario: SG3-H1 A document share link and a workflow link minted before the signing change still open
    Given there is a user "" for an entity "name=Test Entity;entity_type=Company"
    And the user has role "company_admin"
    And a document named "Board Pack" exists for "Test Entity"
    And a doc share exists for "Board Pack" with email "lp@example.com" and email sent is true
    And the doc share has a token minted before the signing change
    And there is an actor user "bob@example.com" in the entity
    And there is a workflow template "name=LP Review" with 1 step "name=Initial Review;states=Approved,Rejected;quorum_rule=any_one;on_reject_rule=stop;actors=bob@example.com"
    And the entity has a folder "name=Fund Docs"
    And the folder "Fund Docs" has workflow template "LP Review"
    And the folder "Fund Docs" has an active workflow instance for "LP Review"
    And "bob@example.com" has a workflow link for the current step minted before the signing change
    When I visit the view link for the doc share with token "legacy_token"
    Then I should be able to view the document "Board Pack"
    When I open the workflow link
    Then the workflow link page shows the step "Initial Review"

  # SG3-X1 — Edge case: doc share and workflow links shared one raw secret, kept apart only by their purpose strings; a doc-share token must never open a workflow step, nor a workflow token a document
  @security
  Scenario: SG3-X1 A document share token is refused as a workflow link, and a workflow token as a document share link
    Given there is a user "" for an entity "name=Test Entity;entity_type=Company"
    And the user has role "company_admin"
    And a document named "Board Pack" exists for "Test Entity"
    And a doc share exists for "Board Pack" with email "lp@example.com" and email sent is true
    And the doc share has a token "valid_token"
    And there is an actor user "bob@example.com" in the entity
    And there is a workflow template "name=LP Review" with 1 step "name=Initial Review;states=Approved,Rejected;quorum_rule=any_one;on_reject_rule=stop;actors=bob@example.com"
    And the entity has a folder "name=Fund Docs"
    And the folder "Fund Docs" has workflow template "LP Review"
    And the folder "Fund Docs" has an active workflow instance for "LP Review"
    # Each token opens its own page, so the refusals below are about the key, not a broken token
    When "bob@example.com" opens the "Review & Respond" link from their workflow email
    Then the workflow link page shows the step "Initial Review"
    When I visit the view link for the doc share with token "valid_token"
    Then I should be able to view the document "Board Pack"
    # Swapped: neither token opens the other kind of link
    When I open the workflow link with the doc share's token
    Then the workflow link page says the link is invalid
    When I open the doc share view link with the workflow link's token
    Then I should see a "This link has expired or is invalid" page with status 404
