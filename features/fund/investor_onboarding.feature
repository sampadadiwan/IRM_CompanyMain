Feature: Onboard Stakeholder
  One wizard (InvestorOnboardingsController / InvestorOnboard) that creates the stakeholder, its
  user, a blank KYC, a commitment and an investor advisor, then sends the KYC email.
  All or nothing: a failure in any part leaves nothing behind.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity

Scenario: Onboard a stakeholder through the wizard with a commitment and an advisor
  Given there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  When I onboard "Zed Capital" with email "zed@example.com" through the wizard with a commitment and the advisor "ada@vise.com"
  Then I should see the onboarding notice "Stakeholder, user, KYC, commitment, and investor advisor created."
  And the stakeholder "Zed Capital" should have an approved user "zed@example.com"
  And the stakeholder "Zed Capital" should have a blank "Individual" KYC
  And the stakeholder "Zed Capital" should have a commitment of 0 in the fund linked to its KYC
  And "ada@vise.com" should be an investor advisor of "Zed Capital" in the fund
  And "zed@example.com" should receive the KYC required email
  And "ada@vise.com" should receive the KYC required email

Scenario: Onboard only the stakeholder and its KYC
  When I onboard "Solo LP" with "add_user=true;kyc_type=Non Individual;add_commitment=false;send_notification=false"
  Then the onboarding should succeed
  And the stakeholder "Solo LP" should have a blank "Non Individual" KYC
  And the stakeholder "Solo LP" should have no commitments
  And "solo-lp@example.com" should not receive the KYC required email

Scenario: Send the fund's ad-hoc KYC notification
  Given the fund has an ad-hoc KYC notification "Welcome - please complete your KYC"
  When I onboard "Adhoc LP" with "add_user=true;add_commitment=true;notification_kind=adhoc"
  Then the onboarding should succeed
  And "adhoc-lp@example.com" should receive an email with subject containing "Welcome - please complete your KYC"
  And "adhoc-lp@example.com" should not receive the KYC required email

Scenario: A failure in the commitment saves nothing
  Given the fund has a commitment with folio id "F-TAKEN"
  When I onboard "Clash LP" with "add_user=true;add_commitment=true;folio_id=F-TAKEN"
  Then the onboarding should fail with "Commitment: Folio has already been taken"
  And there should be no stakeholder "Clash LP"
  And there should be no user "clash-lp@example.com"

Scenario: The KYC email needs someone to send it to
  When I onboard "Nobody LP" with "add_user=false;send_notification=true"
  Then the onboarding should fail with "KYC email needs someone to send it to"
  And there should be no stakeholder "Nobody LP"

Scenario: The advisor step prefills only advisors the company already works with
  Given there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  And there is an investor advisor "otto@elsewhere.com" named "Otto" "Else" at "Elsewhere Advisors"
  When I onboard "Known LP" with "add_user=true;add_commitment=true;add_advisor=true;advisor_email=ada@vise.com"
  Then the onboarding should succeed
  When I look up the advisor "ada@vise.com" in the onboarding wizard
  Then the advisor lookup should return "Ada" "Vise" at "Vise Advisors"
  When I look up the advisor "otto@elsewhere.com" in the onboarding wizard
  Then the advisor lookup should return nothing
  When I look up the advisor "nobody@nowhere.com" in the onboarding wizard
  Then the advisor lookup should return nothing
