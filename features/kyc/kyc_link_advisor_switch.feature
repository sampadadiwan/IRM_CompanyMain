@kyc
Feature: An advisor with several clients completes a client's KYC from the KYC email link
  As an investor advisor acting for more than one investor
  I want the KYC email link for a client to put me in that client, signed in or not
  So that I can upload the documents, fill the form and send the KYC to the fund without an Access Denied

  # The advisor's persona (which client they are switched into) is saved on the user, not in the browser session, so a
  # link opened while switched into another client - signed in or not - used to run as that other client, and the KYC
  # page after Submit refused them. The link now switches them into the link's client, as the persona dropdown does.
  # Code: ApplicationController#switch_advisor_into_link_investor (H1, H2, H3, H4, H6) and the persona dropdown (H5).
  # The whole journey goes through the real screens; only the LLM is faked (kyc_advisor_doc_extraction_steps.rb).

  Background:
    Given Im logged in as a user "first_name=FundAdmin;email=fundadmin@advisorlink.example" for an entity "name=AdvisorLinkFund;entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is an existing investor "name=BetaInvestor" with "1" users
    And there is a fund "name=Advised Fund" for the entity
    And there is a KYC form type "IndividualKyc" for the entity with file custom fields:
      | label |
      | CML   |
    And the entity has kyc_doc_first_wizard enabled
    And the KYC doc extractor reads, validates and cross-checks the PAN, address and CML documents
    And the investor has a blank KYC for their commitment to the fund
    And the fund admin adds the advisor "asha@wealthdesk.example" to the commitment
    And the advisor "asha@wealthdesk.example" also advises "AlphaInvestor", another investor with a blank KYC for a commitment to the fund
    And the advisor's documents are in order

  # H1 — Not signed in, last switched into Alpha, opens Beta's link: switched into Beta, completes and sends Beta's KYC
  Scenario: H1 An advisor who is not signed in completes another client's KYC from the email link
    Given the advisor "asha@wealthdesk.example" was last switched into "AlphaInvestor"
    And the fund admin has sent the KYC form for "BetaInvestor"
    And I log out
    # ① Click the link
    When the advisor opens the "BetaInvestor" KYC link in their email
    Then I should see "You are now working as the advisor for BetaInvestor."
    And the persona shown is "BetaInvestor"
    And the advisor's saved persona is "BetaInvestor"
    And I should see "Upload KYC Documents"
    # ②–③ Documents, extraction, the form
    When the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    When the advisor completes the rest of the KYC form
    # ④–⑤ Submit, the document check's popup, Send To Fund
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    And the investor kyc submission_status should be "draft_saved"
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And I am not denied access
    And the investor kyc submission_status should be "completed"
    And the KYC is saved with what was read off the documents
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    # ⑥ The link again, now the KYC is sent: read-only
    When the advisor opens the "BetaInvestor" KYC link in their email
    Then I should see "This KYC has already been submitted and cannot be edited."
    And I am not denied access
    And I should not see "Submit KYC"
    # ⑦ Leaving the KYC pages: the link never signed them in
    When I go to the dashboard
    Then I am asked to sign in
    # Their next sign-in lands in Beta, where the link left them
    When I log in with email "asha@wealthdesk.example"
    And I go to the dashboard
    Then the persona shown is "BetaInvestor"

  # H2 — Signed in and switched into Alpha, opens Alpha's link: nothing switches, the journey is unchanged
  Scenario: H2 An advisor signed in as a client completes that client's own KYC from the email link
    Given the advisor "asha@wealthdesk.example" was last switched into "AlphaInvestor"
    And the fund admin has sent the KYC form for "AlphaInvestor"
    And I log out
    And I log in with email "asha@wealthdesk.example"
    # ① Click the link
    When the advisor opens the "AlphaInvestor" KYC link in their email
    Then I should not see "You are now working as the advisor for"
    And the persona shown is "AlphaInvestor"
    And I should see "Upload KYC Documents"
    # ②–⑤ Documents, extraction, the form, Submit, Send To Fund
    When the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And I am not denied access
    And the investor kyc submission_status should be "completed"
    And the KYC is saved with what was read off the documents
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    # ⑥ The link again: read-only
    When the advisor opens the "AlphaInvestor" KYC link in their email
    Then I should see "This KYC has already been submitted and cannot be edited."
    And I am not denied access
    # ⑦ Leaving the KYC pages: still Alpha
    When I go to the dashboard
    Then the persona shown is "AlphaInvestor"
    And the advisor's saved persona is "AlphaInvestor"

  # H3 — Signed in and switched into Alpha, opens Beta's link: switched into Beta, completes Beta's KYC, stays in Beta
  Scenario: H3 An advisor signed in as one client completes another client's KYC from the email link
    Given the advisor "asha@wealthdesk.example" was last switched into "AlphaInvestor"
    And the fund admin has sent the KYC form for "BetaInvestor"
    And I log out
    And I log in with email "asha@wealthdesk.example"
    And I go to the dashboard
    And the persona shown is "AlphaInvestor"
    # ① Click the link
    When the advisor opens the "BetaInvestor" KYC link in their email
    Then I should see "You are now working as the advisor for BetaInvestor."
    And the persona shown is "BetaInvestor"
    And the advisor's saved persona is "BetaInvestor"
    And I should see "Upload KYC Documents"
    # ②–⑤ Documents, extraction, the form, Submit, Send To Fund
    When the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And I am not denied access
    And the investor kyc submission_status should be "completed"
    And the KYC is saved with what was read off the documents
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    # ⑥ The link again: read-only
    When the advisor opens the "BetaInvestor" KYC link in their email
    Then I should see "This KYC has already been submitted and cannot be edited."
    And I am not denied access
    # ⑦ Leaving the KYC pages: still Beta, where the link put them
    When I go to the dashboard
    Then the persona shown is "BetaInvestor"
    And the advisor's saved persona is "BetaInvestor"

  # H4 — Signed in and switched into Alpha, opens the link for their OWN firm's KYC: back to Self (there is no grant on
  # one's own firm to switch into), completes and sends it, stays on Self
  Scenario: H4 An advisor signed in as a client completes their own firm's KYC from the email link
    Given the advisor "asha@wealthdesk.example"'s own firm "Wealth Desk" also invests in the fund, with a blank KYC for its commitment
    And the advisor "asha@wealthdesk.example" was last switched into "AlphaInvestor"
    And the fund admin has sent the KYC form for "Wealth Desk"
    And I log out
    And I log in with email "asha@wealthdesk.example"
    # ① Click the link
    When the advisor opens the "Wealth Desk" KYC link in their email
    Then I should see "You are now working as Self."
    And the persona shown is "Self"
    And the advisor's saved persona is "Self"
    And I should see "Upload KYC Documents"
    # ②–⑤ Documents, extraction, the form, Submit, Send To Fund
    When the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And I am not denied access
    And the investor kyc submission_status should be "completed"
    And the KYC is saved with what was read off the documents
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    # ⑥ The link again: read-only
    When the advisor opens the "Wealth Desk" KYC link in their email
    Then I should see "This KYC has already been submitted and cannot be edited."
    And I am not denied access
    # ⑦ Leaving the KYC pages: still Self
    When I go to the dashboard
    Then the persona shown is "Self"
    And the advisor's saved persona is "Self"

  # H5 — As H4, but the own firm is an "Investor Advisor" firm and the advisor is not signed in.
  # Such an advisor at home is switched into their first client by every page; on the KYC link's pages it must not be,
  # or the link's Self is undone and a visitor who is not signed in is sent to the sign-in page
  Scenario: H5 An advisor who is not signed in completes their own advisory firm's KYC from the email link
    Given the advisor "asha@wealthdesk.example"'s own advisory firm "Wealth Desk" also invests in the fund, with a blank KYC for its commitment
    And the advisor "asha@wealthdesk.example" was last switched into "AlphaInvestor"
    And the fund admin has sent the KYC form for "Wealth Desk"
    And I log out
    # ① Click the link
    When the advisor opens the "Wealth Desk" KYC link in their email
    Then I should see "You are now working as Self."
    And the persona shown is "Self"
    And the advisor's saved persona is "Self"
    And I should see "Upload KYC Documents"
    And I am still on the email link
    # ②–⑤ Documents, extraction, the form, Submit, Send To Fund
    When the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    And I am still on the email link
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And I am not denied access
    And the investor kyc submission_status should be "completed"
    And the KYC is saved with what was read off the documents
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    And the advisor's saved persona is "Self"
    # ⑥ The link again: read-only
    When the advisor opens the "Wealth Desk" KYC link in their email
    Then I should see "This KYC has already been submitted and cannot be edited."
    And I am not denied access
    And I am still on the email link
    # ⑦ Leaving the KYC pages: the link never signed them in
    When I go to the dashboard
    Then I am asked to sign in

  # H6 — Two clients' links open side by side, not signed in. Beta's form is open in one tab; opening Alpha's link in a
  # second tab moves the saved persona to Alpha. Back in Beta's tab, every step carries Beta's link, so each one puts the
  # advisor back in Beta before it is checked: the KYC is completed and sent with no Access Denied.
  Scenario: H6 An advisor completes one client's KYC while another client's KYC link is open in a second tab
    Given the advisor "asha@wealthdesk.example" was last switched into "AlphaInvestor"
    And the fund admin has sent the KYC form for "BetaInvestor"
    And the fund admin has sent the KYC form for "AlphaInvestor"
    And I log out
    # Beta's link in this tab
    When the advisor opens the "BetaInvestor" KYC link in their email
    Then I should see "You are now working as the advisor for BetaInvestor."
    And I should see "Upload KYC Documents"
    # Alpha's link in a second tab: the saved persona moves to Alpha
    When the advisor opens the "AlphaInvestor" KYC link in a second tab
    Then I should see "You are now working as the advisor for AlphaInvestor."
    And the persona shown is "AlphaInvestor"
    And the advisor's saved persona is "AlphaInvestor"
    # Back to Beta's tab, still showing Beta's upload step: the whole journey works from it
    When the advisor goes back to the "BetaInvestor" tab
    And the advisor uploads the PAN, address proof and CML and continues to the form
    Then the KYC form is filled with what was read off the documents
    And the persona shown is "BetaInvestor"
    When the advisor completes the rest of the KYC form
    And I click "Submit KYC"
    Then the "Send To Fund?" popup is open
    When I tick the send confirmation
    And I press "Send To Fund" in the open popup
    Then I should see "KYC sent to the fund"
    And I am not denied access
    And the investor kyc submission_status should be "completed"
    And the send is recorded for the advisor "asha@wealthdesk.example" with the issues ""
    And the advisor's saved persona is "BetaInvestor"
    # Alpha's KYC is untouched, its link still open in the other tab
    When the advisor goes back to the "AlphaInvestor" tab
    Then the investor kyc submission_status should be "link_sent"
